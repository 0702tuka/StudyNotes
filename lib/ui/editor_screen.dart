import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/pdf.dart' as pdfpkg;
import 'package:pdf/widgets.dart' as pw;

import '../ink/beautify.dart';
import '../ink/geometry_tools.dart';
import '../ink/ink_engine.dart';
import '../ink/shape_recognition.dart';
import '../ink/viewport_transform.dart';
import '../models/models.dart';
import '../models/page_ops.dart';
import '../services/storage.dart';
import '../services/library_provider.dart';
import '../services/mlkit_service.dart';
import '../services/object_links.dart';
import '../services/pdf_service.dart';
import '../services/romaji.dart';
import '../services/spellcheck.dart';
import '../services/pencilkit.dart';
import 'calculator.dart';
import 'drafting_tools.dart';
import 'math_drill_screen.dart';
import 'workbook_screen.dart';
import 'math_editor.dart';
import 'mlkit_models_screen.dart';
import 'text_tools_dialog.dart';
import 'chatgpt_screen.dart';
import 'color_palette.dart';
import 'paper_painter.dart';
import 'paper_picker.dart';
import 'recording_actions.dart';
import 'ruler.dart';
import 'pencilkit_screen.dart';
import 'graph_tool.dart';
import 'problem_screen.dart';
import 'stats_tool.dart';
import 'subject_tools.dart';
import 'tool_windows.dart';
import 'tools_screen.dart';
import 'flashcards_screen.dart';
import 'exam_screen.dart';
import 'timer_screen.dart';
import 'alarm_screen.dart';
import 'recording_screen.dart';
import 'analytics_screen.dart';
import 'ocr_cards_screen.dart';
import 'text_fonts.dart';
import 'theme.dart';

part 'editor_page_tools.dart';
part 'editor_batch2.dart';
part 'editor_phase4.dart';

enum Tool { pen, eraser, strokeEraser, lasso, shape, text, pan, laser, mask }

enum ShapeKind {
  line,
  rect,
  ellipse,
  arrow,
  triangle,
  polygon,
  table,
  axes,
  graph,
}

const penPalette = <int>[
  0xFF1A1A2E,
  0xFF000000,
  0xFF455A64,
  0xFF8A93A6,
  0xFFB0BEC5,
  0xFF4C7DD9,
  0xFF1565C0,
  0xFF2E9BE6,
  0xFF26A6A0,
  0xFF2FA36B,
  0xFF66BB6A,
  0xFF9CCC65,
  0xFFFFD93B,
  0xFFFFCA28,
  0xFFE08A2E,
  0xFFFF7043,
  0xFFE05252,
  0xFFD32F2F,
  0xFFD94C8A,
  0xFFEC407A,
  0xFFEF7AA0,
  0xFFAB47BC,
  0xFF7A5FD0,
  0xFF8A5A2B,
  0xFFFFFFFF,
];

/// Full pen color list: families (red, orange, …) each dark → light.
List<int> allPenColors() => allGroupedColors();

class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({
    super.key,
    required this.noteId,
    this.initialPage = 0,
    this.embedded = false,
    this.tabState,
    this.onTabState,
    this.syncIn,
  });
  final String noteId;
  final int initialPage;

  /// True when shown inside a workspace tab (no own tab bar / back).
  final bool embedded;

  /// Restored per-tab state (page, viewport, tool, pen).
  final Map<String, dynamic>? tabState;
  final void Function(Map<String, dynamic> state)? onTabState;

  /// Split-view sync input: viewport/page pushed from another pane.
  final ValueNotifier<Map<String, dynamic>?>? syncIn;

  /// Session-wide open-note tabs (note ids, in open order).
  static final List<String> openTabs = [];
  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  late final LibraryNotifier _notifier;

  /// Floating tool windows (graph, periodic table, ChatGPT…) that stay
  /// open on top of the note while writing.
  final _toolWindows = ToolWindowController();

  @override
  void initState() {
    super.initState();
    _notifier = ref.read(libraryProvider.notifier);
    if (!EditorScreen.openTabs.contains(widget.noteId)) {
      EditorScreen.openTabs.add(widget.noteId);
    }
    _pageIndex = widget.initialPage;
    final ts = widget.tabState;
    if (ts != null) {
      _pageIndex = (ts['page'] as num?)?.toInt() ?? _pageIndex;
      if (ts['scale'] is num && ts['dx'] is num && ts['dy'] is num) {
        _scale = (ts['scale'] as num).toDouble();
        _offset = Offset(
          (ts['dx'] as num).toDouble(),
          (ts['dy'] as num).toDouble(),
        );
        _fitPending = false;
      }
      _tool =
          Tool.values.where((t) => t.name == ts['tool']).firstOrNull ?? _tool;
      _pen =
          PenType.values.where((t) => t.name == ts['pen']).firstOrNull ?? _pen;
      _color = (ts['color'] as num?)?.toInt() ?? _color;
      _width = (ts['width'] as num?)?.toDouble() ?? _width;
      _opacity = (ts['opacity'] as num?)?.toDouble() ?? _opacity;
    }
    widget.syncIn?.addListener(_applySyncIn);
  }

  bool _applyingSync = false;
  String _lastReportedState = '';

  void _applySyncIn() {
    final m = widget.syncIn?.value;
    if (m == null || !mounted) return;
    _applyingSync = true;
    setState(() {
      if (m['page'] is num) {
        _pageIndex = (m['page'] as num).toInt().clamp(
          0,
          _note!.pages.length - 1,
        );
      }
      if (m['scale'] is num) _scale = (m['scale'] as num).toDouble();
      if (m['dx'] is num && m['dy'] is num) {
        _offset = Offset(
          (m['dx'] as num).toDouble(),
          (m['dy'] as num).toDouble(),
        );
      }
      _fitPending = false;
    });
    _applyingSync = false;
  }

  /// Report per-tab state to the workspace (for session restore and
  /// split-view sync). Cheap string compare avoids callback spam.
  void _reportTabState() {
    if (widget.onTabState == null || _applyingSync) return;
    final state = <String, dynamic>{
      'page': _pageIndex,
      'scale': _scale,
      'dx': _offset.dx,
      'dy': _offset.dy,
      'tool': _tool.name,
      'pen': _pen.name,
      'color': _color,
      'width': _width,
      'opacity': _opacity,
    };
    final key = state.toString();
    if (key == _lastReportedState) return;
    _lastReportedState = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onTabState?.call(state);
    });
  }

  int _pageIndex = 0;
  Tool _tool = Tool.pen;
  PenType _pen = PenType.ball;
  int _color = penPalette.first;
  double _width = 2.5;
  double _opacity = 1.0;
  double _eraserRadius = 18;
  ShapeKind _shape = ShapeKind.line;
  bool _redSheet = false;
  final Set<String> _revealed = {};
  final Set<String> _selected = {};
  final StrokeHistory _history = StrokeHistory();
  final ValueNotifier<int> _tick = ValueNotifier(0);

  /// Live-stroke repaint only (separate from the cached page surface).
  final ValueNotifier<int> _liveTick = ValueNotifier(0);

  // Viewport
  double _scale = 1;
  Offset _offset = Offset.zero;
  bool _fitPending = true;
  Size _viewport = Size.zero;

  // Active input
  final Map<int, Offset> _pointers = {};
  final Map<int, PointerDeviceKind> _kinds = {};
  List<InkPoint>? _livePoints;
  Stroke? _liveStroke;
  List<InkPoint>? _lasso;
  Offset? _shapeStart;
  Offset? _lastPanLocal;
  double _pinchStartDist = 0;
  double _pinchStartScale = 1;
  Offset _pinchStartMid = Offset.zero;
  Offset _pinchStartOffset = Offset.zero;
  DateTime _lastStylus = DateTime.fromMillisecondsSinceEpoch(0);
  final ValueNotifier<Offset?> _hover = ValueNotifier(null);
  double _hoverPressure = 0.5;

  // In-editor recording (explicit start only; saved to the recording tab).
  final _recorder = AudioRecorder();
  bool _recording = false;
  int _recordElapsed = 0;
  Timer? _recordTimer;
  DateTime? _recordStartedAt;
  bool _movingSelection = false;
  int? _activePointer;
  int? _panPointer;
  Timer? _textLongPressTimer;
  Offset? _longPressDownLocal;
  bool _longPressFired = false;
  TextItem? _draggingText;
  Offset? _dragTextLastCanvas;
  InkPoint? _lastMovePoint;
  bool _erasing = false;

  bool _sidebarOpen = false;
  // Study Desk toolbar: tray visibility + drag-to-dock offset.
  bool _penTrayOpen = true;
  Offset _toolbarDrag = Offset.zero;
  // Display mode / layers / smart eraser / structural undo.
  String _displayMode = 'normal';
  String? _activeLayerId;
  String _eraserMode = 'all';
  int? _eraserColor;
  PenType? _eraserPen;
  String? _eraserLayerId;
  bool _eraserAutoReturn = false;
  Tool? _toolBeforeEraser;
  String? _compareAttemptId;
  final List<String> _pageUndo = [];
  final List<String> _pageRedo = [];
  // Mini study timer inside the editor.
  int _miniSeconds = 0;
  bool _miniRunning = false;
  Timer? _miniTimer;
  DateTime? _miniStartedAt;
  // Polygon tool vertices in progress.
  final List<InkPoint> _polygonPoints = [];
  int _tableRows = 4;
  int _tableCols = 3;
  // Mask tool drag start.
  Offset? _maskStart;
  // Lasso clipboard / paste-at-tap.
  List<Stroke> _clipboard = [];
  bool _pastePending = false;
  // Recording sync: id assigned at record start so strokes can link.
  String? _pendingRecordingId;
  // Synced playback.
  AudioPlayer? _syncPlayerInstance;
  AudioPlayer get _syncPlayer => _syncPlayerInstance ??= AudioPlayer();
  String? _syncRecordingId;
  final Set<String> _syncHighlighted = {};
  StreamSubscription<Duration>? _syncSub;
  Offset? _panDownLocal;
  Stroke? _tapStroke;

  // Ruler (screen coordinates; null center = not placed yet).
  bool _rulerVisible = false;
  Offset? _rulerCenter;
  double _rulerAngle = 0;
  double? _rulerLength;
  String? _rulerDragMode; // 'move' | 'rotate' | 'close' | 'resize'
  bool _rulerSnapped = false;

  // Drafting overlays (compass / protractor / set square), screen coords.
  bool _compassVisible = false;
  Offset? _compassCenter;
  double _compassRadius = 140;
  double _compassArcSweep = 180;
  bool _protractorVisible = false;
  Offset? _protractorCenter;
  double _protractorAngle = 0;
  double _protractorTarget = 45;
  bool _triangleVisible = false;
  Offset? _triangleCenter;
  double _triangleAngle = 0;
  bool _triangle60 = false;
  bool _triangleSnapped = false;
  String? _draftDrag;

  // Hold-to-snap shape correction.
  Timer? _holdTimer;
  Offset? _holdAnchor;
  bool _holdSnappedShape = false;
  String? _holdLabel;

  // Zoom writing window (拡大筆記).
  bool _zoomVisible = false;
  Rect _zoomRect = const Rect.fromLTWH(80, 80, 360, 140);
  double _zoomHeight = 230;
  bool _zoomAutoAdvance = true;
  double _zoomLineStartX = 80;
  bool _zoomWriting = false;
  bool _objectMode = false;
  final Set<String> _selectedObjects = {};
  final Map<String, Timer> _objectTimers = {};
  String _selectionKind = 'auto';
  bool _symmetryDraw = false;
  bool _bezierMode = false;
  bool _snapEnabled = true;
  final List<int> _pageHistory = [];

  Note? get _note => ref.read(libraryProvider.notifier).noteById(widget.noteId);
  NotePage get _page =>
      _note!.pages[_pageIndex.clamp(0, _note!.pages.length - 1)];

  void _changed() {
    _maybeExpandInfinite();
    _note!.updatedAt = DateTime.now();
    ref.read(libraryProvider.notifier).mutate((_) {});
    _tick.value++;
  }

  bool _applyUndo(NotePage page) {
    final prev = _history.undo(page.strokes, currentTexts: page.texts);
    if (prev == null) return false;
    page.strokes
      ..clear()
      ..addAll(prev);
    final texts = _history.restoredTexts;
    if (texts != null) {
      page.texts
        ..clear()
        ..addAll(texts);
    }
    _changed();
    return true;
  }

  bool _applyRedo(NotePage page) {
    final next = _history.redo(page.strokes, currentTexts: page.texts);
    if (next == null) return false;
    page.strokes
      ..clear()
      ..addAll(next);
    final texts = _history.restoredTexts;
    if (texts != null) {
      page.texts
        ..clear()
        ..addAll(texts);
    }
    _changed();
    return true;
  }

  void _fit() {
    if (_viewport == Size.zero) return;
    final page = _page;
    if (_note?.isInfinite ?? false) {
      _scale = 0.9;
      _offset = Offset(
        _viewport.width / 2 - page.canvasWidth / 2 * _scale,
        _viewport.height / 2 - page.canvasHeight / 2 * _scale,
      );
      _fitPending = false;
      return;
    }
    final s =
        math.min(
          _viewport.width / page.canvasWidth,
          _viewport.height / page.canvasHeight,
        ) *
        0.96;
    _scale = s;
    _offset = Offset(
      (_viewport.width - page.canvasWidth * s) / 2,
      (_viewport.height - page.canvasHeight * s) / 2,
    );
    _fitPending = false;
  }

  double _pointerPressure(PointerEvent e) {
    if (e.pressureMax <= e.pressureMin) return 0.5;
    return ((e.pressure - e.pressureMin) / (e.pressureMax - e.pressureMin))
        .clamp(0.0, 1.0);
  }

  InkPoint _toCanvas(Offset local, PointerEvent e) {
    var p = screenToCanvas(local, _offset, _scale);
    final note = _note;
    if (note != null && note.isInfinite && note.gridSnap) {
      final g = _page.spacing <= 0 ? 32.0 : _page.spacing;
      p = Offset((p.dx / g).round() * g, (p.dy / g).round() * g);
    }
    return InkPoint(p.dx, p.dy, pressure: _pointerPressure(e), tilt: e.tilt);
  }

  /// Keep the pen-tip circle glued to the pointer. Hover events stop
  /// once the button is pressed, so down/move must update it too —
  /// otherwise the circle stays where the press started while the
  /// pointer (and line) move away from it.
  void _updateHover(PointerEvent e) {
    if (e.kind == PointerDeviceKind.touch) return;
    _hoverPressure = _pointerPressure(e);
    _hover.value = e.localPosition;
  }

  bool _isStylus(PointerDeviceKind k) =>
      k == PointerDeviceKind.stylus || k == PointerDeviceKind.invertedStylus;

  /// Hit-test text boxes using their real laid-out size (multi-line
  /// aware), with generous padding so they are easy to tap/long-press.
  TextItem? _textAt(InkPoint cp) {
    for (final t in _page.texts.reversed) {
      final tp = TextPainter(
        text: TextSpan(text: t.text, style: textItemStyle(t)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: math.max(60, _page.canvasWidth - t.x));
      final pad = 14 / _scale + 6;
      final rect = Rect.fromLTWH(t.x, t.y, tp.width, tp.height).inflate(pad);
      if (rect.contains(Offset(cp.x, cp.y))) return t;
    }
    return null;
  }

  void _cancelTextLongPress() {
    _textLongPressTimer?.cancel();
    _holdTimer?.cancel();
    _textLongPressTimer = null;
    _longPressDownLocal = null;
  }

  /// Long-pressing a text box with ANY tool opens edit/delete.
  void _armTextLongPress(PointerDownEvent e, InkPoint cp) {
    _cancelTextLongPress();
    _longPressFired = false;
    final hit = _textAt(cp);
    if (hit == null) return;
    _longPressDownLocal = e.localPosition;
    _textLongPressTimer = Timer(const Duration(milliseconds: 550), () {
      if (!mounted) return;
      _longPressFired = true;
      // Drop any in-progress stroke/pan so the menu is not fighting it.
      _liveStroke = null;
      _livePoints = null;
      _shapeStart = null;
      _lasso = null;
      _erasing = false;
      _movingSelection = false;
      _draggingText = null;
      _lastPanLocal = null;
      _tick.value++;
      _textMenu(hit);
    });
  }

  Future<void> _textMenu(TextItem t) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('テキストを編集'),
              onTap: () => Navigator.pop(ctx, 'edit'),
            ),
            ListTile(
              leading: Icon(
                t.erasable ? Icons.auto_fix_off : Icons.shield_outlined,
              ),
              title: Text(t.erasable ? '消しゴムで消せないようにする' : '消しゴムで消せるようにする'),
              subtitle: Text(t.erasable ? '今は消しゴムで消せます' : '今は消しゴムで消えません'),
              onTap: () => Navigator.pop(ctx, 'toggleErasable'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('テキストを削除', style: TextStyle(color: Colors.red)),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'edit') {
      await _editText(t, InkPoint(t.x, t.y));
    } else if (action == 'toggleErasable') {
      t.erasable = !t.erasable;
      _changed();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t.erasable ? '消しゴムで消せるようにしました' : '消しゴムで消えないようにしました'),
        ),
      );
    } else if (action == 'delete') {
      _page.texts.remove(t);
      _changed();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('テキストを削除しました')));
    }
  }

  void _onDown(PointerDownEvent e) {
    _updateHover(e);
    // A second touch (palm) while a stylus/mouse stroke is active must
    // not cancel the stroke; pinch zoom is two-finger touch only.
    if (_activePointer != null && e.pointer != _activePointer) {
      if (_isStylus(e.kind) &&
          _kinds[_activePointer] == PointerDeviceKind.touch) {
        // Stylus takes over from a finger pan/draw.
        _pointers.remove(_activePointer);
        _kinds.remove(_activePointer);
        _activePointer = null;
        _panPointer = null;
        _lastPanLocal = null;
        _liveStroke = null;
        _livePoints = null;
        _shapeStart = null;
        _draggingText = null;
      } else {
        return; // ignore palm / extra pointers entirely
      }
    }
    _pointers[e.pointer] = e.localPosition;
    _kinds[e.pointer] = e.kind;
    final settings = ref.read(libraryProvider)?.settings ?? AppSettings();
    if (_isStylus(e.kind)) _lastStylus = DateTime.now();

    // Two-finger pinch zoom (touch + touch only).
    if (_pointers.length == 2 &&
        _kinds.values.every((k) => k == PointerDeviceKind.touch)) {
      final pts = _pointers.values.toList();
      _pinchStartDist = (pts[0] - pts[1]).distance;
      _pinchStartScale = _scale;
      _pinchStartMid = (pts[0] + pts[1]) / 2;
      _pinchStartOffset = _offset;
      _cancelTextLongPress();
      _livePoints = null;
      _liveStroke = null;
      _shapeStart = null;
      _activePointer = null;
      _panPointer = null;
      _lastPanLocal = null;
      _draggingText = null;
      _tick.value++;
      return;
    }
    if (_pointers.length > 2) return;

    var cp = _toCanvas(e.localPosition, e);
    final finger = e.kind == PointerDeviceKind.touch;
    // Palm rejection: ignore touch right after stylus contact.
    if (finger &&
        settings.palmRejection &&
        DateTime.now().difference(_lastStylus).inMilliseconds < 600) {
      return;
    }
    // Drafting overlay handles consume the pointer first.
    if (_viewport != Size.zero) {
      String? draft;
      bool near(Offset h) => (e.localPosition - h).distance < 28;
      if (_compassVisible) {
        if (near(_compass.closeHandle)) {
          setState(() => _compassVisible = false);
          _activePointer = e.pointer;
          return;
        } else if (near(_compass.armEnd)) {
          draft = 'compassRadius';
        } else if (near(_compass.center)) {
          draft = 'compassMove';
        }
      }
      if (draft == null && _protractorVisible) {
        if (near(_protractor.closeHandle)) {
          setState(() => _protractorVisible = false);
          _activePointer = e.pointer;
          return;
        } else if (near(_protractor.rotateHandle)) {
          draft = 'protractorRotate';
        } else if (near(_protractor.center)) {
          draft = 'protractorMove';
        }
      }
      if (draft == null && _triangleVisible) {
        if (near(_triangleRuler.closeHandle)) {
          setState(() => _triangleVisible = false);
          _activePointer = e.pointer;
          return;
        } else if (near(_triangleRuler.rotateHandle)) {
          draft = 'triangleRotate';
        } else if (near(_triangleRuler.center)) {
          draft = 'triangleMove';
        }
      }
      if (draft != null) {
        _activePointer = e.pointer;
        _draftDrag = draft;
        return;
      }
    }
    // Ruler handles consume the pointer before any tool logic.
    if (_rulerVisible && _viewport != Size.zero) {
      final g = _ruler;
      String? mode;
      if ((e.localPosition - g.closeHandle).distance < 26) {
        mode = 'close';
      } else if ((e.localPosition - g.resizeHandle).distance < 26) {
        mode = 'resize';
      } else if ((e.localPosition - g.rotateHandle).distance < 26) {
        mode = 'rotate';
      } else if ((e.localPosition - g.moveHandle).distance < 26) {
        mode = 'move';
      }
      if (mode != null) {
        _activePointer = e.pointer;
        _rulerDragMode = mode;
        if (mode == 'close') {
          setState(() => _rulerVisible = false);
        }
        return;
      }
    }
    _armTextLongPress(e, cp);
    // Finger pans the view unless finger-drawing is on; text and shape
    // tools always work with a finger (explicit tool choice).
    if (finger &&
        !settings.fingerDraws &&
        _tool != Tool.text &&
        _tool != Tool.shape &&
        _tool != Tool.mask) {
      _panPointer = e.pointer;
      _activePointer = e.pointer;
      _lastPanLocal = e.localPosition;
      return;
    }
    if (_editingLocked) {
      _panPointer = e.pointer;
      _activePointer = e.pointer;
      _lastPanLocal = e.localPosition;
      return;
    }
    // Manuscript text mode: the keyboard writes, the pointer only pans.
    if (_page.isManuscript &&
        _page.manuscript.isTextMode &&
        _tool != Tool.pan) {
      _panPointer = e.pointer;
      _activePointer = e.pointer;
      _lastPanLocal = e.localPosition;
      return;
    }
    if (_tool == Tool.pan) {
      _panDownLocal = e.localPosition;
      _tapStroke = null;
      for (final st in _page.strokes) {
        if (st.recordingId != null &&
            st.distanceToPoint(cp) < 16 / _scale + 6) {
          _tapStroke = st;
          break;
        }
      }
      final hit = _textAt(cp);
      _activePointer = e.pointer;
      if (hit != null) {
        // Drag the text box itself with the move tool.
        _draggingText = hit;
        _dragTextLastCanvas = Offset(cp.x, cp.y);
      } else {
        _panPointer = e.pointer;
        _lastPanLocal = e.localPosition;
      }
      return;
    }

    if (_redSheet) {
      // Tap a mask / hidden stroke / text to reveal it.
      for (final m in _page.masks) {
        if (cp.x >= m.x &&
            cp.x <= m.x + m.width &&
            cp.y >= m.y &&
            cp.y <= m.y + m.height) {
          setState(() => _revealed.add(m.id));
          return;
        }
      }
      for (final s in _page.strokes) {
        if (PagePainter.isHiddenColor(s.colorValue, settings.redSheetColor) &&
            s.distanceToPoint(cp) < 24 / _scale + 10) {
          setState(() => _revealed.add(s.id));
          return;
        }
      }
      for (final t in _page.texts) {
        if (PagePainter.isHiddenColor(t.colorValue, settings.redSheetColor) &&
            _textAt(cp) == t) {
          setState(() => _revealed.add(t.id));
          return;
        }
      }
      return;
    }

    // The ruler covers the paper: a stroke cannot start on its body.
    // Only the snap zone along the top edge starts a (straight) line.
    if (_rulerVisible &&
        _viewport != Size.zero &&
        (_tool == Tool.pen || _tool == Tool.laser || _tool == Tool.shape) &&
        _ruler.containsPoint(e.localPosition) &&
        _ruler.distanceToEdge(e.localPosition) >= 14) {
      _cancelTextLongPress();
      _activePointer = e.pointer;
      return;
    }
    _activePointer = e.pointer;
    if (_pastePending && _clipboard.isNotEmpty) {
      _pastePending = false;
      _pasteClipboardAt(cp);
      _tick.value++;
      return;
    }
    if (_tool == Tool.shape && _shape == ShapeKind.polygon) {
      _polygonPoints.add(cp);
      _livePoints = [..._polygonPoints];
      _liveStroke = Stroke(
        pen: _pen,
        colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
        width: _width,
        points: _livePoints!,
        shape: true,
      );
      _liveTick.value++;
      return;
    }
    switch (_tool) {
      case Tool.pen:
      case Tool.laser:
        _rulerSnapped =
            _tool == Tool.pen &&
            _rulerVisible &&
            _viewport != Size.zero &&
            _ruler.distanceToEdge(e.localPosition) < 30;
        if (_rulerSnapped) cp = _snapToRuler(cp, e);
        _triangleSnapped =
            _tool == Tool.pen &&
            !_rulerSnapped &&
            _triangleVisible &&
            _viewport != Size.zero &&
            _triangleRuler.distanceToHypotenuse(e.localPosition) < 30;
        if (_triangleSnapped) cp = _snapToTriangle(cp);
        _holdSnappedShape = false;
        _holdLabel = null;
        _holdAnchor = e.localPosition;
        _armHoldSnap(e);
        _livePoints = [cp];
        _liveStroke = Stroke(
          pen: _pen,
          colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
          width: _width,
          points: _livePoints!,
        );
      case Tool.eraser:
      case Tool.strokeEraser:
        _history.push(_page.strokes, texts: _page.texts);
        _erasing = true;
        _applyEraser(cp);
      case Tool.lasso:
        // Dragging inside an existing selection moves it.
        if (_selected.isNotEmpty && _insideSelection(cp)) {
          _history.push(_page.strokes, texts: _page.texts);
          _movingSelection = true;
          _lastMovePoint = cp;
        } else {
          _selected.clear();
          _lasso = [cp];
        }
      case Tool.shape:
        _shapeStart = Offset(cp.x, cp.y);
        _livePoints = [cp, cp];
        _liveStroke = Stroke(
          pen: _pen,
          colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
          width: _width,
          points: _livePoints!,
          shape: true,
        );
      case Tool.text:
        _tapText(cp);
      case Tool.mask:
        _maskStart = Offset(cp.x, cp.y);
        _livePoints = [cp, cp];
        _liveStroke = Stroke(
          pen: PenType.highlighter,
          colorValue: 0xFFF2C94C,
          width: 2,
          points: _livePoints!,
          shape: true,
        );
      case Tool.pan:
        break;
    }
    _tick.value++;
    _liveTick.value++;
  }

  bool _insideSelection(InkPoint cp) {
    for (final s in _page.strokes) {
      if (!_selected.contains(s.id)) continue;
      final b = s.bounds;
      if (cp.x >= b.left - 12 &&
          cp.x <= b.right + 12 &&
          cp.y >= b.top - 12 &&
          cp.y <= b.bottom + 12) {
        return true;
      }
    }
    return false;
  }

  RulerGeometry get _ruler {
    final fallback = math.min(_viewport.width * 0.82, 680.0);
    final length = _rulerLength ?? (fallback < 220 ? 220 : fallback);
    return RulerGeometry(
      center: _rulerCenter ?? Offset(_viewport.width / 2, _viewport.height / 2),
      angle: _rulerAngle,
      length: length.clamp(180.0, 1100.0),
    );
  }

  CompassGeometry get _compass => CompassGeometry(
    center: _compassCenter ?? Offset(_viewport.width / 2, _viewport.height / 2),
    radius: _compassRadius,
  );

  ProtractorGeometry get _protractor => ProtractorGeometry(
    center:
        _protractorCenter ?? Offset(_viewport.width / 2, _viewport.height / 2),
    angle: _protractorAngle,
  );

  TriangleRulerGeometry get _triangleRuler => TriangleRulerGeometry(
    center:
        _triangleCenter ?? Offset(_viewport.width / 2, _viewport.height / 2),
    angle: _triangleAngle,
    kind60: _triangle60,
  );

  Offset _screenToCanvasOffset(Offset screen) => (screen - _offset) / _scale;

  /// Add a construction stroke (shape) with undo history.
  void _addShapeStroke(List<InkPoint> points) {
    if (points.length < 2) return;
    _history.push(_page.strokes, texts: _page.texts);
    _page.strokes.add(
      Stroke(
        pen: _pen,
        colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
        width: _width,
        points: points,
        shape: true,
        recordingId: _recording ? _pendingRecordingId : null,
        recordingOffsetMs: _recording ? _recordElapsed * 1000 : null,
      ),
    );
    _changed();
    setState(() {});
  }

  void _addSegment(Offset a, Offset b) =>
      _addShapeStroke([InkPoint(a.dx, a.dy), InkPoint(b.dx, b.dy)]);

  void _measureLabel(Offset at, String text) {
    _page.texts.add(
      TextItem(
        x: at.dx,
        y: at.dy,
        text: text,
        size: 17,
        colorValue: _color,
        bold: true,
      ),
    );
    _changed();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Snap a canvas point onto the ruler edge (screen-space projection).
  InkPoint _snapToRuler(InkPoint cp, PointerEvent e) {
    final screen = _offset + Offset(cp.x, cp.y) * _scale;
    final snapped = _ruler.projectOntoEdge(screen);
    final canvas = (snapped - _offset) / _scale;
    return InkPoint(canvas.dx, canvas.dy, pressure: cp.pressure, tilt: cp.tilt);
  }

  InkPoint _snapToTriangle(InkPoint cp) {
    final screen = _offset + Offset(cp.x, cp.y) * _scale;
    final snapped = _triangleRuler.projectOntoHypotenuse(screen);
    final canvas = (snapped - _offset) / _scale;
    return InkPoint(canvas.dx, canvas.dy, pressure: cp.pressure, tilt: cp.tilt);
  }

  /// Hold the pen still mid-stroke: after ~650 ms without moving,
  /// recognize the stroke so far and snap it to a clean shape.
  void _armHoldSnap(PointerEvent e) {
    _holdTimer?.cancel();
    final settings = ref.read(libraryProvider)?.settings ?? AppSettings();
    if (!settings.shapeHoldSnapEnabled || !settings.shapeSnapEnabled) return;
    if (_tool != Tool.pen || _pen == PenType.highlighter) return;
    _holdTimer = Timer(const Duration(milliseconds: 650), () {
      if (!mounted || _livePoints == null || _livePoints!.length < 8) return;
      final grid = settings.shapeGridSnapEnabled
          ? (_page.spacing <= 0 ? 32.0 : _page.spacing)
          : 0.0;
      final recognized = recognizeShapeV2(_livePoints!, grid: grid);
      if (recognized == null) return;
      _livePoints = recognized.points;
      _holdSnappedShape = true;
      _holdLabel = recognized.kind.label;
      _liveStroke = Stroke(
        pen: _pen,
        colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
        width: _width,
        points: _livePoints!,
        shape: true,
      );
      _liveTick.value++;
      setState(() {});
    });
  }

  void _applyEraser(InkPoint cp) {
    final r = _eraserRadius / _scale;
    final filter = _eraserFilter;
    final targets = _page.strokes
        .where((s) => filter.allowsStroke(_page, s))
        .toList();
    final kept = _page.strokes
        .where((s) => !filter.allowsStroke(_page, s))
        .toList();
    final result = _tool == Tool.eraser
        ? erasePartial(targets, cp, r)
        : eraseStrokes(targets, cp, r);
    _page.strokes
      ..clear()
      ..addAll(kept)
      ..addAll(result);
    // Text boxes are erased whole when the eraser touches them, unless
    // protected via the long-press menu (erasable == false). The history
    // snapshot taken at eraser-down includes texts, so undo restores them.
    _page.texts.removeWhere(
      (t) =>
          filter.allowsText(_page, t) &&
          _textRect(t).inflate(r).contains(Offset(cp.x, cp.y)),
    );
    _page.masks.removeWhere(
      (m) =>
          filter.allowsMask(_page, m) &&
          Rect.fromLTWH(
            m.x,
            m.y,
            m.width,
            m.height,
          ).inflate(r).contains(Offset(cp.x, cp.y)),
    );
    _tick.value++;
  }

  /// Laid-out bounds of a text box in canvas coordinates.
  Rect _textRect(TextItem t) {
    final available = math.max(60.0, _page.canvasWidth - t.x);
    final tp = TextPainter(
      text: TextSpan(text: displayText(t), style: textItemStyle(t)),
      textDirection: TextDirection.ltr,
      textAlign: textItemAlign(t),
    )..layout(maxWidth: textBoxWidth(t, available));
    return Rect.fromLTWH(t.x, t.y, tp.width, tp.height);
  }

  void _onMove(PointerMoveEvent e) {
    _updateHover(e);
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    if (_isStylus(e.kind)) _lastStylus = DateTime.now();
    if (_longPressDownLocal != null &&
        (e.localPosition - _longPressDownLocal!).distance > 14) {
      _cancelTextLongPress();
    }

    if (_pointers.length == 2 && _pinchStartDist > 0) {
      final pts = _pointers.values.toList();
      final dist = (pts[0] - pts[1]).distance;
      final mid = (pts[0] + pts[1]) / 2;
      final newScale = (_pinchStartScale * dist / _pinchStartDist).clamp(
        0.15,
        8.0,
      );
      // Keep the canvas point under the pinch midpoint stable.
      final canvasMid = (_pinchStartMid - _pinchStartOffset) / _pinchStartScale;
      setState(() {
        _scale = newScale;
        _offset = mid - canvasMid * newScale;
      });
      return;
    }
    if (_activePointer != null && e.pointer != _activePointer) return;

    if (_draftDrag != null && e.pointer == _activePointer) {
      setState(() {
        switch (_draftDrag) {
          case 'compassMove':
            _compassCenter = e.localPosition;
          case 'compassRadius':
            _compassRadius = (e.localPosition - _compass.center).distance.clamp(
              24.0,
              520.0,
            );
          case 'protractorMove':
            _protractorCenter = e.localPosition;
          case 'protractorRotate':
            final c = _protractor.center;
            _protractorAngle = RulerGeometry.snapHorizontalVertical(
              math.atan2(e.localPosition.dy - c.dy, e.localPosition.dx - c.dx),
            );
          case 'triangleMove':
            _triangleCenter = e.localPosition;
          case 'triangleRotate':
            final c = _triangleRuler.center;
            _triangleAngle = RulerGeometry.snapHorizontalVertical(
              math.atan2(e.localPosition.dy - c.dy, e.localPosition.dx - c.dx),
            );
        }
      });
      return;
    }
    if (_rulerDragMode != null && e.pointer == _activePointer) {
      setState(() {
        if (_rulerDragMode == 'move') {
          _rulerCenter = e.localPosition;
        } else if (_rulerDragMode == 'resize') {
          final rel = e.localPosition - _ruler.center;
          final axis = Offset(math.cos(_rulerAngle), math.sin(_rulerAngle));
          _rulerLength = ((rel.dx * axis.dx + rel.dy * axis.dy).abs() * 2 + 8)
              .clamp(180.0, 1100.0);
        } else if (_rulerDragMode == 'rotate') {
          final c = _ruler.center;
          _rulerAngle = RulerGeometry.snapHorizontalVertical(
            math.atan2(e.localPosition.dy - c.dy, e.localPosition.dx - c.dx),
          );
        }
      });
      return;
    }
    if (_draggingText != null && _dragTextLastCanvas != null) {
      final cp = _toCanvas(e.localPosition, e);
      _draggingText!.x += cp.x - _dragTextLastCanvas!.dx;
      _draggingText!.y += cp.y - _dragTextLastCanvas!.dy;
      _dragTextLastCanvas = Offset(cp.x, cp.y);
      _tick.value++;
      return;
    }

    if (_lastPanLocal != null && e.pointer == _panPointer) {
      setState(() {
        _offset += e.localPosition - _lastPanLocal!;
        _lastPanLocal = e.localPosition;
      });
      return;
    }

    final cp = _toCanvas(e.localPosition, e);
    if (_erasing) {
      _applyEraser(cp);
      return;
    }
    if (_movingSelection && _lastMovePoint != null) {
      final dx = cp.x - _lastMovePoint!.x;
      final dy = cp.y - _lastMovePoint!.y;
      for (var i = 0; i < _page.strokes.length; i++) {
        final s = _page.strokes[i];
        if (!_selected.contains(s.id)) continue;
        _page.strokes[i] = Stroke(
          id: s.id,
          pen: s.pen,
          colorValue: s.colorValue,
          width: s.width,
          shape: s.shape,
          points: s.points
              .map(
                (p) => InkPoint(
                  p.x + dx,
                  p.y + dy,
                  pressure: p.pressure,
                  tilt: p.tilt,
                  t: p.t,
                ),
              )
              .toList(),
        );
      }
      _lastMovePoint = cp;
      _tick.value++;
      return;
    }
    if (_lasso != null) {
      // Thin lasso points; repaint only the live layer.
      if (cp.distanceTo(_lasso!.last) >= 2 / _scale) {
        _lasso!.add(cp);
        _liveTick.value++;
      }
      return;
    }
    if (_tool == Tool.mask && _maskStart != null) {
      _livePoints = _rectPoints(_maskStart!, Offset(cp.x, cp.y));
      _liveStroke = Stroke(
        pen: PenType.highlighter,
        colorValue: 0xFFF2C94C,
        width: 2,
        points: _livePoints!,
        shape: true,
      );
      _liveTick.value++;
      return;
    }
    if (_tool == Tool.shape &&
        _shapeStart != null &&
        _shape != ShapeKind.polygon) {
      _livePoints = _shapePoints(_shapeStart!, Offset(cp.x, cp.y));
      _liveStroke = Stroke(
        pen: _pen,
        colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
        width: _width,
        points: _livePoints!,
        shape: true,
      );
      _liveTick.value++;
      return;
    }
    if (_livePoints != null) {
      if (_holdAnchor != null &&
          (e.localPosition - _holdAnchor!).distance > 7) {
        _holdAnchor = e.localPosition;
        if (!_holdSnappedShape) _armHoldSnap(e);
      }
      final point = _rulerSnapped
          ? _snapToRuler(cp, e)
          : _triangleSnapped
          ? _snapToTriangle(cp)
          : cp;
      final last = _livePoints!.last;
      if (point.distanceTo(last) >= 0.4 / _scale) {
        _livePoints!.add(point);
        _liveTick.value++;
      }
    }
  }

  List<InkPoint> _rectPoints(Offset a, Offset b) {
    InkPoint p(Offset o) => InkPoint(o.dx, o.dy);
    return [p(a), p(Offset(b.dx, a.dy)), p(b), p(Offset(a.dx, b.dy)), p(a)];
  }

  /// Stroke paths for table / axes / graph shapes inside rect a-b.
  List<List<InkPoint>> _complexShapePaths(Offset a, Offset b) {
    final l = math.min(a.dx, b.dx), r = math.max(a.dx, b.dx);
    final t = math.min(a.dy, b.dy), bot = math.max(a.dy, b.dy);
    InkPoint p(double x, double y) => InkPoint(x, y);
    final paths = <List<InkPoint>>[];
    switch (_shape) {
      case ShapeKind.table:
        for (var i = 0; i <= _tableRows; i++) {
          final y = t + (bot - t) * i / _tableRows;
          paths.add([p(l, y), p(r, y)]);
        }
        for (var i = 0; i <= _tableCols; i++) {
          final x = l + (r - l) * i / _tableCols;
          paths.add([p(x, t), p(x, bot)]);
        }
      case ShapeKind.axes:
      case ShapeKind.graph:
        final ox = _shape == ShapeKind.graph ? l + (r - l) * 0.12 : (l + r) / 2;
        final oy = _shape == ShapeKind.graph
            ? bot - (bot - t) * 0.12
            : (t + bot) / 2;
        if (_shape == ShapeKind.graph) {
          for (var i = 1; i < 5; i++) {
            final x = ox + (r - ox) * i / 5;
            final y = oy - (oy - t) * i / 5;
            paths.add([p(x, t), p(x, oy)]);
            paths.add([p(ox, y), p(r, y)]);
          }
        }
        // Axes with arrowheads and tick marks.
        paths.add([
          p(l, oy),
          p(r, oy),
          p(r - 14, oy - 6),
          p(r, oy),
          p(r - 14, oy + 6),
        ]);
        paths.add([
          p(ox, bot),
          p(ox, t),
          p(ox - 6, t + 14),
          p(ox, t),
          p(ox + 6, t + 14),
        ]);
        for (var i = 1; i <= 4; i++) {
          final x = ox + (r - ox) * i / 5;
          paths.add([p(x, oy - 5), p(x, oy + 5)]);
          final y = oy - (oy - t) * i / 5;
          paths.add([p(ox - 5, y), p(ox + 5, y)]);
        }
      default:
        break;
    }
    return paths;
  }

  void _finishPolygon() {
    if (_polygonPoints.length < 3) {
      _polygonPoints.clear();
      _liveStroke = null;
      _livePoints = null;
      _tick.value++;
      return;
    }
    _history.push(_page.strokes, texts: _page.texts);
    _page.strokes.add(
      Stroke(
        pen: _pen,
        colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
        width: _width,
        points: [..._polygonPoints, _polygonPoints.first],
        shape: true,
        recordingId: _recording ? _pendingRecordingId : null,
        recordingOffsetMs: _recording ? _recordElapsed * 1000 : null,
      ),
    );
    _polygonPoints.clear();
    _liveStroke = null;
    _livePoints = null;
    _changed();
    setState(() {});
  }

  void _pasteClipboardAt(InkPoint center) {
    if (_clipboard.isEmpty) return;
    var l = double.infinity, t = double.infinity;
    var r = -double.infinity, b = -double.infinity;
    for (final s in _clipboard) {
      final bd = s.bounds;
      l = math.min(l, bd.left);
      t = math.min(t, bd.top);
      r = math.max(r, bd.right);
      b = math.max(b, bd.bottom);
    }
    final dx = center.x - (l + r) / 2;
    final dy = center.y - (t + b) / 2;
    _history.push(_page.strokes, texts: _page.texts);
    final pasted = _clipboard
        .map(
          (s) => Stroke(
            pen: s.pen,
            colorValue: s.colorValue,
            width: s.width,
            shape: s.shape,
            points: s.points
                .map(
                  (pt) => InkPoint(
                    pt.x + dx,
                    pt.y + dy,
                    pressure: pt.pressure,
                    tilt: pt.tilt,
                    t: pt.t,
                  ),
                )
                .toList(),
          ),
        )
        .toList();
    _page.strokes.addAll(pasted);
    setState(() {
      _selected
        ..clear()
        ..addAll(pasted.map((s) => s.id));
    });
    _changed();
  }

  List<InkPoint> _shapePoints(Offset a, Offset b) {
    InkPoint p(Offset o) => InkPoint(o.dx, o.dy);
    switch (_shape) {
      case ShapeKind.line:
        return [p(a), p(b)];
      case ShapeKind.rect:
        return [p(a), p(Offset(b.dx, a.dy)), p(b), p(Offset(a.dx, b.dy)), p(a)];
      case ShapeKind.triangle:
        return [
          p(Offset((a.dx + b.dx) / 2, a.dy)),
          p(Offset(b.dx, b.dy)),
          p(Offset(a.dx, b.dy)),
          p(Offset((a.dx + b.dx) / 2, a.dy)),
        ];
      case ShapeKind.ellipse:
        final pts = <InkPoint>[];
        final cx = (a.dx + b.dx) / 2, cy = (a.dy + b.dy) / 2;
        final rx = (b.dx - a.dx).abs() / 2, ry = (b.dy - a.dy).abs() / 2;
        for (var i = 0; i <= 48; i++) {
          final t = i / 48 * 2 * math.pi;
          pts.add(InkPoint(cx + rx * math.cos(t), cy + ry * math.sin(t)));
        }
        return pts;
      case ShapeKind.polygon:
      case ShapeKind.table:
      case ShapeKind.axes:
      case ShapeKind.graph:
        return _rectPoints(a, b);
      case ShapeKind.arrow:
        final dir = b - a;
        final len = dir.distance == 0 ? 1.0 : dir.distance;
        final u = dir / len;
        final n = Offset(-u.dy, u.dx);
        final head = math.min(26.0, len * 0.3);
        return [
          p(a),
          p(b),
          p(b - u * head + n * head * 0.45),
          p(b),
          p(b - u * head - n * head * 0.45),
        ];
    }
  }

  void _onUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    _kinds.remove(e.pointer);
    _cancelTextLongPress();
    if (_pointers.length < 2) _pinchStartDist = 0;
    // Only the pointer that started the action finishes it; a palm
    // lifting must not finalize (or discard) a shape mid-drag.
    if (_activePointer != null && e.pointer != _activePointer) return;
    _activePointer = null;
    if (e.pointer == _panPointer) {
      _panPointer = null;
      _lastPanLocal = null;
    }
    if (_draftDrag != null) {
      _draftDrag = null;
      return;
    }
    if (_rulerDragMode != null) {
      _rulerDragMode = null;
      return;
    }
    if (_longPressFired) {
      _longPressFired = false;
      return;
    }
    if (_erasing) {
      _erasing = false;
      if (_eraserAutoReturn && _toolBeforeEraser != null) {
        setState(() => _tool = _toolBeforeEraser!);
      }
      _changed();
    }
    if (_tool == Tool.mask && _maskStart != null && _livePoints != null) {
      final a = _maskStart!;
      final pts = _livePoints!;
      var maxX = a.dx, maxY = a.dy, minX = a.dx, minY = a.dy;
      for (final pt in pts) {
        maxX = math.max(maxX, pt.x);
        maxY = math.max(maxY, pt.y);
        minX = math.min(minX, pt.x);
        minY = math.min(minY, pt.y);
      }
      if (maxX - minX > 8 && maxY - minY > 8) {
        _page.masks.add(
          MaskRect(
            x: minX,
            y: minY,
            width: maxX - minX,
            height: maxY - minY,
            colorValue: _color == penPalette.first ? 0xFFF2C94C : _color,
            tape: ref.read(libraryProvider)?.settings.maskTapeDefault ?? false,
          ),
        );
        _changed();
      }
      _maskStart = null;
      _liveStroke = null;
      _livePoints = null;
      _tick.value++;
      _liveTick.value++;
      return;
    }
    if (_tapStroke != null &&
        _panDownLocal != null &&
        (e.localPosition - _panDownLocal!).distance < 8) {
      final st = _tapStroke!;
      _tapStroke = null;
      _panDownLocal = null;
      _playSynced(st.recordingId!, st.recordingOffsetMs ?? 0);
    }
    if (_draggingText != null) {
      _draggingText = null;
      _dragTextLastCanvas = null;
      _changed();
      return;
    }
    if (_erasing) {
      _erasing = false;
      _changed();
      return;
    }
    if (_movingSelection) {
      _movingSelection = false;
      _changed();
      return;
    }
    if (_lasso != null) {
      final found = strokesInPolygon(_page.strokes, _lasso!);
      setState(() {
        _selected
          ..clear()
          ..addAll(found.map((s) => s.id));
        _lasso = null;
      });
      _tick.value++;
      _liveTick.value++;
      return;
    }
    if (_liveStroke != null && _livePoints != null) {
      // Ignore accidental taps with the shape tool (no drag = no shape).
      var tooSmall = false;
      if (_tool == Tool.shape && _shapeStart != null) {
        var maxDx = 0.0, maxDy = 0.0;
        for (final pt in _livePoints!) {
          maxDx = math.max(maxDx, (pt.x - _shapeStart!.dx).abs());
          maxDy = math.max(maxDy, (pt.y - _shapeStart!.dy).abs());
        }
        tooSmall = maxDx < 3 && maxDy < 3;
      }
      if (_tool != Tool.laser && _livePoints!.isNotEmpty && !tooSmall) {
        _history.push(_page.strokes, texts: _page.texts);
        final settings = ref.read(libraryProvider)?.settings ?? AppSettings();
        var pts = _tool == Tool.shape || _holdSnappedShape
            ? _livePoints!
            : smoothStrokePoints(_livePoints!, settings.smoothingStrength);
        var isShape = _tool == Tool.shape || _holdSnappedShape;
        if (_tool == Tool.pen &&
            !_holdSnappedShape &&
            _pen != PenType.highlighter &&
            settings.shapeSnapEnabled) {
          final grid = settings.shapeGridSnapEnabled
              ? (_page.spacing <= 0 ? 32.0 : _page.spacing)
              : 0.0;
          final recognized = recognizeShapeV2(_livePoints!, grid: grid);
          if (recognized != null) {
            pts = recognized.points;
            isShape = true;
            _holdLabel = recognized.kind.label;
          }
        }
        if (_rulerSnapped && pts.length >= 2) {
          final len = InkPoint(
            pts.first.x,
            pts.first.y,
          ).distanceTo(InkPoint(pts.last.x, pts.last.y));
          final label = '長さ ${formatCm(len)}';
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(label)));
            }
          });
        }
        if (_tool == Tool.shape &&
            (_shape == ShapeKind.table ||
                _shape == ShapeKind.axes ||
                _shape == ShapeKind.graph) &&
            _shapeStart != null) {
          final end = _livePoints!.length > 2
              ? Offset(_livePoints![2].x, _livePoints![2].y)
              : _shapeStart!;
          for (final path in _complexShapePaths(_shapeStart!, end)) {
            _page.strokes.add(
              Stroke(
                pen: _pen,
                colorValue: Color(_color)
                    .withValues(alpha: _opacity)
                    .toARGB32(),
                width: _width,
                points: path,
                shape: true,
                recordingId: _recording ? _pendingRecordingId : null,
                recordingOffsetMs: _recording ? _recordElapsed * 1000 : null,
                layerId: _activeLayerId,
              ),
            );
          }
          if (_shape == ShapeKind.graph) {
            _page.texts.add(
              TextItem(
                x: math.max(_shapeStart!.dx, end.dx) - 18,
                y:
                    math.min(_shapeStart!.dy, end.dy) +
                    (end.dy - _shapeStart!.dy).abs() * 0.82,
                text: 'x',
                size: 18,
                colorValue: _color,
              ),
            );
            _page.texts.add(
              TextItem(
                x:
                    math.min(_shapeStart!.dx, end.dx) +
                    (end.dx - _shapeStart!.dx).abs() * 0.14,
                y: math.min(_shapeStart!.dy, end.dy),
                text: 'y',
                size: 18,
                colorValue: _color,
              ),
            );
          }
        } else {
          var finalPts = pts;
          if (_bezierMode && pts.length > 3) {
            // Chaikin corner-cutting approximates a Bezier-smooth curve.
            for (var pass = 0; pass < 2; pass++) {
              final out = <InkPoint>[finalPts.first];
              for (var i = 0; i < finalPts.length - 1; i++) {
                final a = finalPts[i], b = finalPts[i + 1];
                out.add(
                  InkPoint(
                    a.x * 0.75 + b.x * 0.25,
                    a.y * 0.75 + b.y * 0.25,
                    pressure: a.pressure,
                    t: a.t,
                  ),
                );
                out.add(
                  InkPoint(
                    a.x * 0.25 + b.x * 0.75,
                    a.y * 0.25 + b.y * 0.75,
                    pressure: b.pressure,
                    t: b.t,
                  ),
                );
              }
              out.add(finalPts.last);
              finalPts = out;
            }
          }
          _page.strokes.add(
            Stroke(
              pen: _pen,
              colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
              width: _width,
              points: finalPts,
              shape: isShape,
              recordingId: _recording ? _pendingRecordingId : null,
              recordingOffsetMs: _recording ? _recordElapsed * 1000 : null,
              layerId: _activeLayerId,
            ),
          );
          if (_symmetryDraw) {
            final axis = _page.canvasWidth / 2;
            _page.strokes.add(
              Stroke(
                pen: _pen,
                colorValue: Color(_color)
                    .withValues(alpha: _opacity)
                    .toARGB32(),
                width: _width,
                shape: isShape,
                layerId: _activeLayerId,
                points: finalPts
                    .map(
                      (pt) => InkPoint(
                        axis * 2 - pt.x,
                        pt.y,
                        pressure: pt.pressure,
                        tilt: pt.tilt,
                        t: pt.t,
                      ),
                    )
                    .toList(),
              ),
            );
          }
        }
        _changed();
        _msMaybePrepareNext(pts);
      }
      _liveStroke = null;
      _livePoints = null;
      _shapeStart = null;
      _rulerSnapped = false;
      _triangleSnapped = false;
      _holdTimer?.cancel();
      _holdAnchor = null;
      _holdSnappedShape = false;
      _tick.value++;
      _liveTick.value++;
    }
  }

  Future<void> _tapText(InkPoint cp) => _editText(_textAt(cp), cp);

  Future<void> _editText(TextItem? existing, InkPoint cp) async {
    final controller = TextEditingController(text: existing?.text ?? '');
    var size = existing?.size ?? 20.0;
    var bold = existing?.bold ?? false;
    var erasable = existing?.erasable ?? true;
    String? fontKey = existing?.fontFamily;
    var italic = existing?.italic ?? false;
    var underline = existing?.underline ?? false;
    var align = existing?.align ?? 'left';
    var bullet = existing?.bullet ?? 'none';
    var mathMode = existing?.math ?? false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final preview = TextItem(
            x: 0,
            y: 0,
            text: controller.text.isEmpty ? 'あいうえお ABC 123' : controller.text,
            size: size,
            bold: bold,
            fontFamily: fontKey,
            italic: italic,
            underline: underline,
            align: align,
            bullet: bullet,
            math: mathMode,
          );
          return AlertDialog(
            title: Text(existing == null ? 'テキストを追加' : 'テキストを編集'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    autofocus: true,
                    maxLines: 4,
                    decoration: const InputDecoration(hintText: 'テキストを入力'),
                    onChanged: (_) => setLocal(() {}),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: const Icon(Icons.spellcheck_outlined, size: 18),
                      label: const Text('スペルチェック・ローマ字変換・漢字の読み'),
                      onPressed: () async {
                        final converted = await showTextToolsDialog(
                          ctx,
                          initialText: controller.text,
                        );
                        if (converted != null) {
                          controller.text = converted;
                          setLocal(() {});
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      displayText(preview),
                      textAlign: textItemAlign(preview),
                      style: textItemStyle(
                        preview,
                        color: null,
                      ).copyWith(color: Theme.of(ctx).colorScheme.onSurface),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text('フォント', style: TextStyle(fontSize: 13)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final opt in textFontOptions)
                        ChoiceChip(
                          label: Text(
                            opt.label,
                            style: TextStyle(
                              fontFamily: opt.family,
                              fontFamilyFallback: opt.fallback.isEmpty
                                  ? null
                                  : opt.fallback,
                            ),
                          ),
                          selected: fontKey == opt.key,
                          onSelected: (_) => setLocal(() => fontKey = opt.key),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      const Text('サイズ'),
                      Expanded(
                        child: Slider(
                          value: size,
                          min: 10,
                          max: 64,
                          onChanged: (v) => setLocal(() => size = v),
                        ),
                      ),
                      Text(size.round().toString()),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      FilterChip(
                        label: const Text('太字'),
                        selected: bold,
                        onSelected: (v) => setLocal(() => bold = v),
                      ),
                      FilterChip(
                        label: const Text('斜体'),
                        selected: italic,
                        onSelected: (v) => setLocal(() => italic = v),
                      ),
                      FilterChip(
                        label: const Text('下線'),
                        selected: underline,
                        onSelected: (v) => setLocal(() => underline = v),
                      ),
                      FilterChip(
                        label: const Text('数式'),
                        selected: mathMode,
                        onSelected: (v) => setLocal(() => mathMode = v),
                      ),
                    ],
                  ),
                  if (mathMode)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        r'数式の書き方: rac{a}{b} 分数 / x^2 累乗 / x_n 添字 / \sqrt{x} ルート / \pi 円周率',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('文字揃え'),
                      const SizedBox(width: 8),
                      for (final (v, label) in const [
                        ('left', '左'),
                        ('center', '中央'),
                        ('right', '右'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(label),
                            selected: align == v,
                            onSelected: (_) => setLocal(() => align = v),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('箇条書き'),
                      const SizedBox(width: 8),
                      for (final (v, label) in const [
                        ('none', 'なし'),
                        ('dot', '・'),
                        ('number', '1.'),
                        ('check', '☐'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(label),
                            selected: bullet == v,
                            onSelected: (_) => setLocal(() => bullet = v),
                          ),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    title: const Text('消しゴムで消せる'),
                    subtitle: const Text('オフにすると消しゴムで消えません'),
                    value: erasable,
                    onChanged: (v) => setLocal(() => erasable = v),
                  ),
                ],
              ),
            ),
            actions: [
              if (existing != null)
                TextButton.icon(
                  onPressed: () {
                    _page.texts.remove(existing);
                    _changed();
                    Navigator.pop(ctx, false);
                  },
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  label: const Text('削除', style: TextStyle(color: Colors.red)),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('キャンセル'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('保存'),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true && controller.text.trim().isEmpty && existing != null) {
      _page.texts.remove(existing);
      _changed();
    } else if (ok == true && controller.text.trim().isNotEmpty) {
      if (existing != null) {
        existing
          ..text = controller.text
          ..size = size
          ..bold = bold
          ..erasable = erasable
          ..fontFamily = fontKey
          ..italic = italic
          ..underline = underline
          ..align = align
          ..bullet = bullet
          ..math = mathMode;
      } else {
        _page.texts.add(
          TextItem(
            x: cp.x,
            y: cp.y,
            text: controller.text,
            size: size,
            colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
            bold: bold,
            erasable: erasable,
            fontFamily: fontKey,
            italic: italic,
            underline: underline,
            align: align,
            bullet: bullet,
            math: mathMode,
          ),
        );
      }
      _changed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    final note = _note;
    if (lib == null || note == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    _pageIndex = _pageIndex.clamp(0, note.pages.length - 1);
    if (_pageHistory.isEmpty || _pageHistory.last != _pageIndex) {
      _pageHistory.add(_pageIndex);
      if (_pageHistory.length > 30) _pageHistory.removeAt(0);
    }
    final page = _page;
    _reportTabState();
    final wide = MediaQuery.sizeOf(context).width >= 600;

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (_msFocus.hasFocus) return KeyEventResult.ignored;
        // Typing inside a floating tool window (or any text field)
        // must not trigger note shortcuts like page arrows / undo.
        final focusContext = FocusManager.instance.primaryFocus?.context;
        if (focusContext != null &&
            focusContext.findAncestorWidgetOfExactType<EditableText>() !=
                null) {
          return KeyEventResult.ignored;
        }
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final ctrl =
            HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed;
        final key = event.logicalKey;
        if (ctrl && key == LogicalKeyboardKey.keyZ) {
          final done = HardwareKeyboard.instance.isShiftPressed
              ? _applyRedo(page)
              : _applyUndo(page);
          if (done) setState(() {});
          return KeyEventResult.handled;
        }
        if (ctrl && key == LogicalKeyboardKey.keyY) {
          if (_applyRedo(page)) setState(() {});
          return KeyEventResult.handled;
        }
        if (ctrl && key == LogicalKeyboardKey.keyS) {
          _notifier.saveNow();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowRight &&
            _pageIndex < note.pages.length - 1) {
          setState(() {
            _pageIndex++;
            _fitPending = true;
          });
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowLeft && _pageIndex > 0) {
          setState(() {
            _pageIndex--;
            _fitPending = true;
          });
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: PopScope(
        canPop: !_recording,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final stop = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('録音中です'),
              content: const Text('録音を停止して保存し、ノートを閉じますか？'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('録音を続ける'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('停止して保存'),
                ),
              ],
            ),
          );
          if (stop == true && mounted) {
            await _toggleRecording();
            if (mounted) Navigator.pop(context);
          }
        },
        child: Scaffold(
          appBar: AppBar(
            backgroundColor: Theme.of(context).colorScheme.primary,
            foregroundColor: Colors.white,
            title: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                note.title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            actions: [
              IconButton(
                tooltip: '元に戻す',
                icon: const Icon(Icons.undo),
                onPressed: _history.canUndo || _pageUndo.isNotEmpty
                    ? () {
                        if (_pageUndoApply()) return;
                        if (_applyUndo(page)) setState(() {});
                      }
                    : null,
              ),
              IconButton(
                tooltip: 'やり直す',
                icon: const Icon(Icons.redo),
                onPressed: _history.canRedo || _pageRedo.isNotEmpty
                    ? () {
                        if (_pageRedoApply()) return;
                        if (_applyRedo(page)) setState(() {});
                      }
                    : null,
              ),
              IconButton(
                tooltip: _redSheet ? '赤シートを外す' : '赤シート',
                icon: Icon(
                  Icons.rectangle,
                  color: _redSheet ? Colors.red : null,
                ),
                onPressed: () => setState(() {
                  _redSheet = !_redSheet;
                  _revealed.clear();
                }),
              ),
              IconButton(
                tooltip: '画面に合わせる',
                icon: const Icon(Icons.fit_screen),
                onPressed: () => setState(_fit),
              ),
              PopupMenuButton<String>(
                onSelected: _menuAction,
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'margin', child: Text('余白を追加・調整')),
                  const PopupMenuItem(value: 'paper', child: Text('用紙設定')),
                  const PopupMenuItem(
                    value: 'paperSize',
                    child: Text('紙のサイズ（書ける範囲）'),
                  ),
                  const PopupMenuItem(value: 'image', child: Text('画像を挿入')),
                  const PopupMenuItem(value: 'card', child: Text('暗記カードを作成')),
                  const PopupMenuItem(
                    value: 'export',
                    child: Text('PDFに書き出し・共有'),
                  ),
                  const PopupMenuItem(
                    value: 'pdfSearch',
                    child: Text('PDF内検索'),
                  ),
                  const PopupMenuItem(
                    value: 'pdfText',
                    child: Text('このページの本文を表示'),
                  ),
                  const PopupMenuItem(
                    value: 'chatgpt',
                    child: Text('ChatGPTをウィンドウで開く（ノート内容をコピー）'),
                  ),
                  const PopupMenuItem(
                    value: 'imageCamera',
                    child: Text('カメラで撮影して挿入'),
                  ),
                  const PopupMenuItem(
                    value: 'redSheetColor',
                    child: Text('赤シートで隠す色を変更'),
                  ),
                  const PopupMenuItem(
                    value: 'syncPlay',
                    child: Text('録音と同期再生'),
                  ),
                  const PopupMenuItem(value: 'ruler', child: Text('定規を表示／隠す')),
                  const PopupMenuItem(
                    value: 'calculator',
                    child: Text('計算機をウィンドウで開く'),
                  ),
                  PopupMenuItem(
                    value: 'record',
                    child: Text(_recording ? '録音を停止して保存' : '録音を開始'),
                  ),
                  if (PencilKit.isIOSPlatform)
                    const PopupMenuItem(
                      value: 'pencilkit',
                      child: Text('PencilKitキャンバスを開く'),
                    ),
                  PopupMenuItem(
                    value: 'zoomWindow',
                    child: Text(_zoomVisible ? '拡大筆記ウィンドウを閉じる' : '拡大筆記ウィンドウ'),
                  ),
                  if (note.isInfinite) ...[
                    const PopupMenuItem(
                      value: 'canvasBg',
                      child: Text('キャンバス背景・グリッド設定'),
                    ),
                    const PopupMenuItem(
                      value: 'canvasBookmark',
                      child: Text('ブックマーク'),
                    ),
                    const PopupMenuItem(
                      value: 'canvasExport',
                      child: Text('範囲を画像／PDF出力'),
                    ),
                  ],
                  const PopupMenuItem(
                    value: 'bookmark',
                    child: Text('このページにしおり'),
                  ),
                  const PopupMenuItem(
                    value: 'displayMode',
                    child: Text('表示モード'),
                  ),
                  const PopupMenuItem(
                    value: 'layers',
                    child: Text('レイヤー・解答履歴'),
                  ),
                  const PopupMenuItem(
                    value: 'smartEraser',
                    child: Text('スマート消しゴム'),
                  ),
                  const PopupMenuItem(
                    value: 'smartMargin',
                    child: Text('スマート余白・部分拡張'),
                  ),
                  const PopupMenuItem(
                    value: 'partialTemplate',
                    child: Text('部分テンプレート'),
                  ),
                  const PopupMenuItem(
                    value: 'customPaper',
                    child: Text('カスタム用紙メーカー'),
                  ),
                  const PopupMenuItem(
                    value: 'problems',
                    child: Text('問題・復習を開く'),
                  ),
                  const PopupMenuItem(
                    value: 'registerProblem',
                    child: Text('問題として登録'),
                  ),
                  const PopupMenuItem(
                    value: 'clipProblem',
                    child: Text('PDFを切り抜いて問題登録'),
                  ),
                  const PopupMenuItem(
                    value: 'pdfEdit',
                    child: Text('PDF編集（色・分割・紐付け）'),
                  ),
                  const PopupMenuItem(
                    value: 'addObject',
                    child: Text('動的オブジェクトを追加'),
                  ),
                  const PopupMenuItem(
                    value: 'subjectTools',
                    child: Text('ツールを開く（グラフ・周期表・ChatGPTなど）'),
                  ),
                  const PopupMenuItem(
                    value: 'advancedEdit',
                    child: Text('高度な編集（対称・ベジェ・吸着）'),
                  ),
                  const PopupMenuItem(
                    value: 'beautifyPage',
                    child: Text('美文字補正（ページ全体）'),
                  ),
                  const PopupMenuItem(
                    value: 'inkModels',
                    child: Text('文字認識モデルの管理'),
                  ),
                  const PopupMenuItem(
                    value: 'operability',
                    child: Text('操作性（プリセット・位置・リプレイ）'),
                  ),
                ],
              ),
            ],
          ),
          body: DropTarget(
            onDragDone: (details) async {
              for (final f in details.files) {
                await _insertImageFile(f.path);
              }
            },
            child: Stack(
              children: [
                Column(
                  children: [
                    if (!widget.embedded && EditorScreen.openTabs.length > 1)
                      _tabBar(),
                    if (page.isManuscript) _manuscriptBar(note, page),
                    if (_recording) _recordingBar(),
                    if (_selected.isNotEmpty) _selectionBar(),
                    if (_compassVisible) _compassBar(),
                    if (_protractorVisible) _protractorBar(),
                    if (_triangleVisible) _triangleBar(),
                    Expanded(
                      child: Row(
                        children: [
                          if (_sidebarOpen) _sidebar(note),
                          Expanded(
                            child: LayoutBuilder(
                              builder: (ctx, constraints) {
                                _viewport = constraints.biggest;
                                if (_fitPending) {
                                  WidgetsBinding.instance.addPostFrameCallback((
                                    _,
                                  ) {
                                    if (mounted) setState(_fit);
                                  });
                                }
                                return ClipRect(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors:
                                            Theme.of(context).brightness ==
                                                Brightness.dark
                                            ? const [
                                                Color(0xFF1C1E24),
                                                Color(0xFF14161C),
                                              ]
                                            : [
                                                Theme.of(context)
                                                    .colorScheme
                                                    .primaryContainer
                                                    .withValues(alpha: 0.55),
                                                Theme.of(context)
                                                    .scaffoldBackgroundColor,
                                                Theme.of(context)
                                                    .colorScheme
                                                    .tertiaryContainer
                                                    .withValues(alpha: 0.45),
                                              ],
                                      ),
                                    ),
                                    child: MouseRegion(
                                      // Hide the OS pointer where the circle is the
                                      // pointer, so the two never disagree.
                                      cursor:
                                          _tool == Tool.pen ||
                                              _tool == Tool.shape ||
                                              _tool == Tool.laser ||
                                              _tool == Tool.eraser ||
                                              _tool == Tool.strokeEraser
                                          ? SystemMouseCursors.none
                                          : SystemMouseCursors.basic,
                                      onExit: (_) => _hover.value = null,
                                      child: Listener(
                                        behavior: HitTestBehavior.opaque,
                                        onPointerDown: _onDown,
                                        onPointerMove: _onMove,
                                        onPointerUp: _onUp,
                                        onPointerCancel: _onUp,
                                        onPointerHover: _updateHover,
                                        onPointerSignal: (e) {
                                          if (e is PointerScrollEvent) {
                                            final factor = e.scrollDelta.dy < 0
                                                ? 1.1
                                                : 0.9;
                                            setState(() {
                                              final before =
                                                  (e.localPosition - _offset) /
                                                  _scale;
                                              _scale = (_scale * factor).clamp(
                                                0.1,
                                                6.0,
                                              );
                                              _offset =
                                                  e.localPosition -
                                                  before * _scale;
                                            });
                                          }
                                        },
                                        child: Stack(
                                          children: [
                                            Positioned(
                                              left: _offset.dx,
                                              top: _offset.dy,
                                              width: page.canvasWidth * _scale,
                                              height:
                                                  page.canvasHeight * _scale,
                                              child: Transform.scale(
                                                scale: _scale,
                                                alignment: Alignment.topLeft,
                                                child: OverflowBox(
                                                  alignment: Alignment.topLeft,
                                                  minWidth: page.canvasWidth,
                                                  maxWidth: page.canvasWidth,
                                                  minHeight: page.canvasHeight,
                                                  maxHeight: page.canvasHeight,
                                                  child: SizedBox(
                                                    width: page.canvasWidth,
                                                    height: page.canvasHeight,
                                                    child: Stack(
                                                      children: [
                                                        Positioned.fill(
                                                          child: DecoratedBox(
                                                            decoration: BoxDecoration(
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    10 / _scale,
                                                                  ),
                                                              boxShadow: [
                                                                BoxShadow(
                                                                  color: Colors
                                                                      .black
                                                                      .withValues(
                                                                        alpha:
                                                                            0.22,
                                                                      ),
                                                                  blurRadius:
                                                                      28 /
                                                                      _scale,
                                                                  offset: Offset(
                                                                    0,
                                                                    8 / _scale,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                            child: ClipRRect(
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    10 / _scale,
                                                                  ),
                                                              child:
                                                                  _pageSurface(
                                                                    page,
                                                                  ),
                                                            ),
                                                          ),
                                                        ),
                                                        for (final img in page.images.where(
                                                          (im) =>
                                                              page.layerVisible(
                                                                page.layerIdForImage(
                                                                  im,
                                                                ),
                                                              ) &&
                                                              !_hiddenLayerKinds
                                                                  .contains(
                                                                    page
                                                                        .layerById(
                                                                          page.layerIdForImage(
                                                                            im,
                                                                          ),
                                                                        )
                                                                        ?.kind,
                                                                  ),
                                                        ))
                                                          Positioned(
                                                            left: img.x,
                                                            top: img.y,
                                                            width: img.width,
                                                            height: img.height,
                                                            child: GestureDetector(
                                                              onPanUpdate:
                                                                  _tool ==
                                                                      Tool.pan
                                                                  ? (d) {
                                                                      img.x += d
                                                                          .delta
                                                                          .dx;
                                                                      img.y += d
                                                                          .delta
                                                                          .dy;
                                                                      _tick
                                                                          .value++;
                                                                    }
                                                                  : null,
                                                              onPanEnd: (_) =>
                                                                  _changed(),
                                                              onLongPress: () =>
                                                                  _imageMenu(
                                                                    img,
                                                                  ),
                                                              child: Opacity(
                                                                opacity:
                                                                    img.opacity *
                                                                    page.layerOpacity(
                                                                      page.layerIdForImage(
                                                                        img,
                                                                      ),
                                                                    ),
                                                                child: Transform.rotate(
                                                                  angle: img
                                                                      .rotation,
                                                                  child: ClipRect(
                                                                    child: Align(
                                                                      alignment: Alignment(
                                                                        -1 +
                                                                            2 *
                                                                                img.cropLeft /
                                                                                (1 - img.cropLeft - img.cropRight).clamp(0.05, 1),
                                                                        -1 +
                                                                            2 *
                                                                                img.cropTop /
                                                                                (1 - img.cropTop - img.cropBottom).clamp(0.05, 1),
                                                                      ),
                                                                      widthFactor:
                                                                          (1 - img.cropLeft - img.cropRight).clamp(
                                                                            0.05,
                                                                            1,
                                                                          ),
                                                                      heightFactor:
                                                                          (1 - img.cropTop - img.cropBottom).clamp(
                                                                            0.05,
                                                                            1,
                                                                          ),
                                                                      child:
                                                                          _adjustedImage(
                                                                            img,
                                                                          ),
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        if (_objectMode)
                                                          for (final t
                                                              in page
                                                                  .partialTemplates)
                                                            if (!t.fixed)
                                                              Positioned(
                                                                left: t.x,
                                                                top: t.y,
                                                                width: t.width,
                                                                height:
                                                                    t.height,
                                                                child: GestureDetector(
                                                                  behavior:
                                                                      HitTestBehavior
                                                                          .opaque,
                                                                  onPanUpdate: (d) {
                                                                    t.x += d
                                                                        .delta
                                                                        .dx;
                                                                    t.y += d
                                                                        .delta
                                                                        .dy;
                                                                    _tick
                                                                        .value++;
                                                                    setState(
                                                                      () {},
                                                                    );
                                                                  },
                                                                  onPanEnd: (
                                                                    _,
                                                                  ) => _changed(),
                                                                  child: Container(
                                                                    decoration: BoxDecoration(
                                                                      border: Border.all(
                                                                        color: const Color(
                                                                          0xFF4C7DD9,
                                                                        ),
                                                                        width:
                                                                            1.5,
                                                                      ),
                                                                    ),
                                                                    alignment:
                                                                        Alignment
                                                                            .topLeft,
                                                                    child: const Icon(
                                                                      Icons
                                                                          .open_with,
                                                                      size: 18,
                                                                      color: Color(
                                                                        0xFF4C7DD9,
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                        for (final o
                                                            in page.objects)
                                                          _dynamicObjectWidget(
                                                            o,
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            // Live ink layer: same transform as
                                            // the page, repainted alone on
                                            // pointer moves.
                                            Positioned(
                                              left: _offset.dx,
                                              top: _offset.dy,
                                              width: page.canvasWidth * _scale,
                                              height:
                                                  page.canvasHeight * _scale,
                                              child: Transform.scale(
                                                scale: _scale,
                                                alignment: Alignment.topLeft,
                                                child: OverflowBox(
                                                  alignment: Alignment.topLeft,
                                                  minWidth: page.canvasWidth,
                                                  maxWidth: page.canvasWidth,
                                                  minHeight: page.canvasHeight,
                                                  maxHeight: page.canvasHeight,
                                                  child: SizedBox(
                                                    width: page.canvasWidth,
                                                    height: page.canvasHeight,
                                                    child: IgnorePointer(
                                                      child: ValueListenableBuilder<int>(
                                                        valueListenable:
                                                            _liveTick,
                                                        builder: (ctx, _, _) =>
                                                            CustomPaint(
                                                              painter: LiveInkPainter(
                                                                liveStroke:
                                                                    _liveStroke,
                                                                lassoPolygon:
                                                                    _lasso,
                                                              ),
                                                              size:
                                                                  Size.infinite,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            // Positioned.fill: a bare non-positioned
                                            // child would shrink the Stack and kill
                                            // hit testing for the whole canvas.
                                            Positioned.fill(
                                              child: IgnorePointer(
                                                child: ValueListenableBuilder<Offset?>(
                                                  valueListenable: _hover,
                                                  builder: (ctx, hover, _) {
                                                    final showCircle =
                                                        hover != null &&
                                                        (_tool == Tool.pen ||
                                                            _tool ==
                                                                Tool.shape ||
                                                            _tool ==
                                                                Tool.laser ||
                                                            _tool ==
                                                                Tool.eraser ||
                                                            _tool ==
                                                                Tool.strokeEraser);
                                                    if (!showCircle) {
                                                      return const SizedBox.expand();
                                                    }
                                                    // While ruler-snapped the line is
                                                    // drawn on the ruler edge, so the
                                                    // circle sits there too.
                                                    final center = _rulerSnapped
                                                        ? _ruler
                                                              .projectOntoEdge(
                                                                hover,
                                                              )
                                                        : hover;
                                                    final diameter =
                                                        _tool == Tool.eraser ||
                                                            _tool ==
                                                                Tool.strokeEraser
                                                        ? eraserCircleDiameter(
                                                            _eraserRadius,
                                                          )
                                                        : penCircleDiameter(
                                                            pen: _pen,
                                                            width: _width,
                                                            pressure:
                                                                _hoverPressure,
                                                            scale: _scale,
                                                          );
                                                    final d = diameter < 2
                                                        ? 2.0
                                                        : diameter;
                                                    return Stack(
                                                      children: [
                                                        Positioned(
                                                          left:
                                                              center.dx - d / 2,
                                                          top:
                                                              center.dy - d / 2,
                                                          child: Container(
                                                            width: d,
                                                            height: d,
                                                            decoration: BoxDecoration(
                                                              shape: BoxShape
                                                                  .circle,
                                                              border: Border.all(
                                                                color:
                                                                    const Color(
                                                                      0xFF4C7DD9,
                                                                    ),
                                                                width: 1.5,
                                                              ),
                                                            ),
                                                            child: Center(
                                                              child: Container(
                                                                width: 2,
                                                                height: 2,
                                                                decoration: const BoxDecoration(
                                                                  shape: BoxShape
                                                                      .circle,
                                                                  color: Color(
                                                                    0xFF4C7DD9,
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    );
                                                  },
                                                ),
                                              ),
                                            ),
                                            if (_rulerVisible)
                                              Positioned.fill(
                                                child: IgnorePointer(
                                                  child: CustomPaint(
                                                    painter: RulerPainter(
                                                      _ruler,
                                                      Theme.of(context)
                                                          .colorScheme
                                                          .primary,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            if (_compassVisible)
                                              Positioned.fill(
                                                child: IgnorePointer(
                                                  child: CustomPaint(
                                                    painter: CompassPainter(
                                                      _compass,
                                                      Theme.of(context)
                                                          .colorScheme
                                                          .primary,
                                                      radiusLabel: formatCm(
                                                        _compassRadius / _scale,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            if (_protractorVisible)
                                              Positioned.fill(
                                                child: IgnorePointer(
                                                  child: CustomPaint(
                                                    painter: ProtractorPainter(
                                                      _protractor,
                                                      Theme.of(context)
                                                          .colorScheme
                                                          .primary,
                                                      targetDeg:
                                                          _protractorTarget,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            if (_triangleVisible)
                                              Positioned.fill(
                                                child: IgnorePointer(
                                                  child: CustomPaint(
                                                    painter:
                                                        TriangleRulerPainter(
                                                          _triangleRuler,
                                                          Theme.of(context)
                                                              .colorScheme
                                                              .primary,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            if (_holdLabel != null)
                                              Positioned(
                                                left: 12,
                                                bottom: 12,
                                                child: Chip(
                                                  avatar: const Icon(
                                                    Icons.auto_fix_high,
                                                    size: 16,
                                                  ),
                                                  label: Text(
                                                    '$_holdLabelに補正しました',
                                                  ),
                                                ),
                                              ),
                                            if (_zoomVisible)
                                              Positioned(
                                                left:
                                                    _offset.dx +
                                                    _zoomRect.left * _scale,
                                                top:
                                                    _offset.dy +
                                                    _zoomRect.top * _scale,
                                                width: _zoomRect.width * _scale,
                                                height:
                                                    _zoomRect.height * _scale,
                                                child: IgnorePointer(
                                                  child: Container(
                                                    decoration: BoxDecoration(
                                                      border: Border.all(
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .primary,
                                                        width: 2,
                                                      ),
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .primary
                                                          .withValues(
                                                            alpha: 0.06,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            if (note.isInfinite) _minimap(note),
                                            if (_redSheet)
                                              Positioned(
                                                left: 12,
                                                top: 12,
                                                child: Chip(
                                                  avatar: const Icon(
                                                    Icons.visibility_off,
                                                    size: 16,
                                                  ),
                                                  label: const Text(
                                                    '赤シート中：赤文字をタップで表示',
                                                  ),
                                                  deleteIcon: const Icon(
                                                    Icons.refresh,
                                                    size: 16,
                                                  ),
                                                  onDeleted: () =>
                                                      setState(_revealed.clear),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_zoomVisible) _zoomWindow(note),
                    if (!note.isInfinite) _pageBar(note),
                  ],
                ),
                if (_displayMode != 'focus') _toolbarOverlay(wide),
                if (_displayMode == 'focus') _focusExitButton(),
                _floatingToolbox(),
                ToolWindowLayer(controller: _toolWindows),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Infinite canvas: the page is a large coordinate field; when ink
  /// approaches an edge the field grows and everything shifts, so the
  /// user can write forever in any direction without hitting a wall.
  void _maybeExpandInfinite() {
    final note = _note;
    if (note == null || !note.isInfinite) return;
    final page = _page;
    Rect? content;
    if (page.strokes.isNotEmpty) {
      final b = page.strokes.last.bounds;
      content = Rect.fromLTRB(b.left, b.top, b.right, b.bottom);
    }
    if (content == null) return;
    const margin = 500.0;
    const grow = 2400.0;
    var shiftX = 0.0, shiftY = 0.0;
    if (content.left < margin) shiftX = grow;
    if (content.top < margin) shiftY = grow;
    if (content.right > page.width - margin) page.width += grow;
    if (content.bottom > page.height - margin) page.height += grow;
    if (shiftX == 0 && shiftY == 0) return;
    page.width += shiftX;
    page.height += shiftY;
    for (var i = 0; i < page.strokes.length; i++) {
      final st = page.strokes[i];
      page.strokes[i] = Stroke(
        id: st.id,
        pen: st.pen,
        colorValue: st.colorValue,
        width: st.width,
        shape: st.shape,
        recordingId: st.recordingId,
        recordingOffsetMs: st.recordingOffsetMs,
        points: st.points
            .map(
              (pt) => InkPoint(
                pt.x + shiftX,
                pt.y + shiftY,
                pressure: pt.pressure,
                tilt: pt.tilt,
                t: pt.t,
              ),
            )
            .toList(),
      );
    }
    for (final t in page.texts) {
      t.x += shiftX;
      t.y += shiftY;
    }
    for (final im in page.images) {
      im.x += shiftX;
      im.y += shiftY;
    }
    for (final m in page.masks) {
      m.x += shiftX;
      m.y += shiftY;
    }
    for (final b in note.canvasBookmarks) {
      b.x += shiftX;
      b.y += shiftY;
    }
    _zoomRect = _zoomRect.shift(Offset(shiftX, shiftY));
    _zoomLineStartX += shiftX;
    _offset -= Offset(shiftX, shiftY) * _scale;
  }

  Rect get _contentBounds {
    final page = _page;
    Rect? r;
    for (final st in page.strokes) {
      final b = st.bounds;
      final br = Rect.fromLTRB(b.left, b.top, b.right, b.bottom);
      r = r == null ? br : r.expandToInclude(br);
    }
    for (final t in page.texts) {
      final tr = Rect.fromLTWH(t.x, t.y, 200, 40);
      r = r == null ? tr : r.expandToInclude(tr);
    }
    for (final im in page.images) {
      final ir = Rect.fromLTWH(im.x, im.y, im.width, im.height);
      r = r == null ? ir : r.expandToInclude(ir);
    }
    return r ??
        Rect.fromCenter(
          center: Offset(page.canvasWidth / 2, page.canvasHeight / 2),
          width: 800,
          height: 600,
        );
  }

  Widget _minimap(Note note) {
    final page = _page;
    final bounds = _contentBounds.inflate(200);
    final view = Rect.fromLTWH(
      -_offset.dx / _scale,
      -_offset.dy / _scale,
      _viewport.width / _scale,
      _viewport.height / _scale,
    );
    return Positioned(
      right: 12,
      bottom: 12,
      child: GestureDetector(
        onTapDown: (d) {
          final fx = d.localPosition.dx / 150, fy = d.localPosition.dy / 110;
          final target = Offset(
            bounds.left + bounds.width * fx,
            bounds.top + bounds.height * fy,
          );
          setState(() {
            _offset =
                Offset(_viewport.width / 2, _viewport.height / 2) -
                target * _scale;
          });
        },
        child: Container(
          width: 150,
          height: 110,
          decoration: BoxDecoration(
            color: Theme.of(context).cardTheme.color?.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.black26),
          ),
          child: CustomPaint(
            painter: _MinimapPainter(
              page,
              bounds,
              view,
              Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _canvasBgSheet() async {
    final note = _note!;
    final page = _page;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'キャンバス背景・グリッド',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (label, tpl) in [
                      ('無地', PaperTemplate.blank),
                      ('方眼', PaperTemplate.grid),
                      ('ドット', PaperTemplate.dots),
                      ('横罫線', PaperTemplate.lined),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: page.paper == tpl,
                        onSelected: (_) => setLocal(() {
                          page.paper = tpl;
                          _changed();
                          setState(() {});
                        }),
                      ),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(width: 110, child: Text('グリッド間隔')),
                    Expanded(
                      child: Slider(
                        value: page.spacing.clamp(12, 96),
                        min: 12,
                        max: 96,
                        onChanged: (v) => setLocal(() {
                          page.spacing = v;
                          _changed();
                          setState(() {});
                        }),
                      ),
                    ),
                    Text('${page.spacing.round()}'),
                  ],
                ),
                SwitchListTile(
                  title: const Text('グリッドに吸着'),
                  value: note.gridSnap,
                  onChanged: (v) => setLocal(() {
                    note.gridSnap = v;
                    _changed();
                  }),
                ),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: () async {
                        final c = await showColorPalette(
                          ctx,
                          title: '背景色',
                          current: page.paperColorValue,
                        );
                        if (c != null) {
                          setLocal(() {
                            page.paperColorValue = c;
                          });
                          _changed();
                          setState(() {});
                        }
                      },
                      child: const Text('背景色'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: () async {
                        final c = await showColorPalette(
                          ctx,
                          title: 'グリッド色',
                          current: page.lineColorValue,
                        );
                        if (c != null) {
                          setLocal(() {
                            page.lineColorValue = c;
                          });
                          _changed();
                          setState(() {});
                        }
                      },
                      child: const Text('グリッド色'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _canvasBookmarkSheet() async {
    final note = _note!;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.bookmark_add_outlined),
              title: const Text('現在の位置をブックマーク'),
              onTap: () async {
                Navigator.pop(ctx);
                final controller = TextEditingController(
                  text: 'ブックマーク${note.canvasBookmarks.length + 1}',
                );
                final label = await showDialog<String>(
                  context: context,
                  builder: (dctx) => AlertDialog(
                    title: const Text('ブックマーク名'),
                    content: TextField(controller: controller, autofocus: true),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dctx),
                        child: const Text('キャンセル'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dctx, controller.text),
                        child: const Text('追加'),
                      ),
                    ],
                  ),
                );
                if (label == null || label.trim().isEmpty) return;
                final center =
                    (Offset(_viewport.width / 2, _viewport.height / 2) -
                        _offset) /
                    _scale;
                note.canvasBookmarks.add(
                  CanvasBookmark(
                    label: label.trim(),
                    x: center.dx,
                    y: center.dy,
                    scale: _scale,
                  ),
                );
                _changed();
              },
            ),
            for (final b in note.canvasBookmarks)
              ListTile(
                leading: const Icon(Icons.bookmark_outline),
                title: Text(b.label),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    note.canvasBookmarks.remove(b);
                    _changed();
                    Navigator.pop(ctx);
                  },
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _scale = b.scale;
                    _offset =
                        Offset(_viewport.width / 2, _viewport.height / 2) -
                        Offset(b.x, b.y) * _scale;
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _canvasExportSheet() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                '範囲を出力',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('表示範囲を画像（PNG）'),
              onTap: () => Navigator.pop(ctx, 'viewPng'),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('表示範囲をPDF'),
              onTap: () => Navigator.pop(ctx, 'viewPdf'),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('書いた範囲すべてを画像（PNG）'),
              onTap: () => Navigator.pop(ctx, 'allPng'),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('書いた範囲すべてをPDF'),
              onTap: () => Navigator.pop(ctx, 'allPdf'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final viewRect = Rect.fromLTWH(
      -_offset.dx / _scale,
      -_offset.dy / _scale,
      _viewport.width / _scale,
      _viewport.height / _scale,
    );
    final rect = choice.startsWith('view')
        ? viewRect
        : _contentBounds.inflate(40);
    final png = await _renderCanvasRect(rect);
    if (png == null || !mounted) return;
    if (choice.endsWith('Png')) {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              png,
              name: '${_note!.title}.png',
              mimeType: 'image/png',
            ),
          ],
          subject: _note!.title,
        ),
      );
    } else {
      final doc = pw.Document();
      doc.addPage(
        pw.Page(
          pageFormat: pdfpkg.PdfPageFormat(rect.width, rect.height),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.fill),
        ),
      );
      final bytes = await doc.save();
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: '${_note!.title}.pdf',
              mimeType: 'application/pdf',
            ),
          ],
          subject: _note!.title,
        ),
      );
    }
  }

  Future<Uint8List?> _renderCanvasRect(Rect rect) async {
    final page = _page;
    final scale = (2400 / rect.width).clamp(0.2, 2.0);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(scale);
    canvas.translate(-rect.left, -rect.top);
    canvas.drawRect(rect, Paint()..color = Color(page.paperColorValue));
    paintPaper(
      canvas,
      rect,
      page.paper,
      Color(page.lineColorValue),
      page.spacing,
      lineWidth: page.lineWidth,
      manuscript: page.isManuscript ? page.manuscript : null,
    );
    if (page.isManuscript && page.manuscriptText.isNotEmpty) {
      paintManuscriptText(
        canvas,
        Size(page.canvasWidth, page.canvasHeight),
        page,
      );
    }
    for (final im in page.images) {
      final img = await _decodeImageFile(im.path);
      if (img != null) {
        canvas.save();
        canvas.translate(im.x + im.width / 2, im.y + im.height / 2);
        canvas.rotate(im.rotation);
        canvas.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          Rect.fromCenter(
            center: Offset.zero,
            width: im.width,
            height: im.height,
          ),
          Paint()..color = Colors.white.withValues(alpha: im.opacity),
        );
        canvas.restore();
      }
    }
    for (final st in page.strokes) {
      {
        final b = st.bounds;
        if (Rect.fromLTRB(b.left, b.top, b.right, b.bottom).overlaps(rect))
          paintStroke(canvas, st);
      }
    }
    for (final t in page.texts) {
      final tp = TextPainter(
        text: TextSpan(text: displayText(t), style: textItemStyle(t)),
        textDirection: TextDirection.ltr,
        textAlign: textItemAlign(t),
      )..layout(maxWidth: 1200);
      tp.paint(canvas, Offset(t.x, t.y));
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (rect.width * scale).round().clamp(1, 6000),
      (rect.height * scale).round().clamp(1, 6000),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  /// Zoom writing window: magnified view of [_zoomRect]; input is
  /// forwarded to the main canvas handlers with synthesized events so
  /// every tool (pen pressure, eraser, lasso) behaves identically and
  /// ink appears on the note in real time.
  Widget _zoomWindow(Note note) {
    final leftHanded = ref.read(libraryProvider)?.settings.leftHanded ?? false;
    final controls = SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: '倍率を上げる（範囲を狭く）',
            icon: const Icon(Icons.zoom_in),
            onPressed: () => setState(() {
              _zoomRect = Rect.fromCenter(
                center: _zoomRect.center,
                width: (_zoomRect.width * 0.75).clamp(90, 1600),
                height: (_zoomRect.height * 0.75).clamp(45, 800),
              );
            }),
          ),
          IconButton(
            tooltip: '倍率を下げる（範囲を広く）',
            icon: const Icon(Icons.zoom_out),
            onPressed: () => setState(() {
              _zoomRect = Rect.fromCenter(
                center: _zoomRect.center,
                width: (_zoomRect.width * 1.33).clamp(90, 1600),
                height: (_zoomRect.height * 1.33).clamp(45, 800),
              );
            }),
          ),
          IconButton(
            tooltip: _zoomAutoAdvance ? '自動横送りON' : '自動横送りOFF',
            icon: Icon(
              _zoomAutoAdvance
                  ? Icons.keyboard_double_arrow_right
                  : Icons.pause_circle_outline,
            ),
            onPressed: () =>
                setState(() => _zoomAutoAdvance = !_zoomAutoAdvance),
          ),
          IconButton(
            tooltip: '左利き／右利き切替',
            icon: const Icon(Icons.swap_horiz),
            onPressed: () {
              final settings = ref.read(libraryProvider)!.settings;
              ref.read(libraryProvider.notifier).mutate((l) {
                l.settings.leftHanded = !settings.leftHanded;
              });
              setState(() {});
            },
          ),
          IconButton(
            tooltip: '閉じる',
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _zoomVisible = false),
          ),
        ],
      ),
    );
    final canvasArea = Expanded(
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          final size = constraints.biggest;
          Offset toCanvas(Offset local) => Offset(
            _zoomRect.left + local.dx / size.width * _zoomRect.width,
            _zoomRect.top + local.dy / size.height * _zoomRect.height,
          );
          PointerDownEvent synthDown(PointerDownEvent e) {
            final c = toCanvas(e.localPosition);
            return PointerDownEvent(
              pointer: e.pointer,
              position: _offset + c * _scale,
              kind: e.kind,
              pressure: e.pressure,
              pressureMin: e.pressureMin,
              pressureMax: e.pressureMax,
              tilt: e.tilt,
              buttons: e.buttons,
            );
          }

          PointerMoveEvent synthMove(PointerMoveEvent e) {
            final c = toCanvas(e.localPosition);
            return PointerMoveEvent(
              pointer: e.pointer,
              position: _offset + c * _scale,
              kind: e.kind,
              pressure: e.pressure,
              pressureMin: e.pressureMin,
              pressureMax: e.pressureMax,
              tilt: e.tilt,
              buttons: e.buttons,
            );
          }

          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              _zoomWriting = true;
              _onDown(synthDown(e));
            },
            onPointerMove: (e) => _onMove(synthMove(e)),
            onPointerUp: (e) {
              _onUp(
                PointerUpEvent(
                  pointer: e.pointer,
                  position: e.position,
                  kind: e.kind,
                ),
              );
              _zoomAdvance();
              _zoomWriting = false;
            },
            onPointerCancel: (e) {
              _onUp(
                PointerCancelEvent(
                  pointer: e.pointer,
                  position: e.position,
                  kind: e.kind,
                ),
              );
              _zoomWriting = false;
            },
            child: ValueListenableBuilder<int>(
              valueListenable: _tick,
              builder: (ctx, _, _) => ValueListenableBuilder<int>(
                valueListenable: _liveTick,
                builder: (ctx, _, _) => CustomPaint(
                  painter: _ZoomPainter(_page, _zoomRect, _liveStroke),
                  size: Size.infinite,
                ),
              ),
            ),
          );
        },
      ),
    );
    return Container(
      height: _zoomHeight,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: (d) => setState(() {
              // Dragging the header moves the writing range on the note.
              _zoomRect = _zoomRect.shift(
                Offset(-d.delta.dx / _scale, -d.delta.dy / _scale),
              );
              _zoomLineStartX = _zoomRect.left;
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  const Icon(Icons.drag_handle, size: 18),
                  const SizedBox(width: 6),
                  const Text(
                    '拡大筆記（ドラッグで範囲移動）',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '左へ',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => setState(
                      () => _zoomRect = _zoomRect.shift(
                        Offset(-_zoomRect.width * 0.6, 0),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '右へ',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => setState(
                      () => _zoomRect = _zoomRect.shift(
                        Offset(_zoomRect.width * 0.6, 0),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '改行',
                    icon: const Icon(Icons.keyboard_return),
                    onPressed: () => setState(() {
                      _zoomRect = Rect.fromLTWH(
                        _zoomLineStartX,
                        _zoomRect.top + _zoomRect.height * 0.85,
                        _zoomRect.width,
                        _zoomRect.height,
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                if (leftHanded) controls,
                canvasArea,
                if (!leftHanded) controls,
              ],
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (d) => setState(() {
              _zoomHeight = (_zoomHeight + d.delta.dy).clamp(150, 520);
            }),
            child: const SizedBox(
              height: 14,
              child: Center(child: Icon(Icons.horizontal_rule, size: 18)),
            ),
          ),
        ],
      ),
    );
  }

  /// After a stroke in the zoom window, advance the writing range:
  /// near the right edge scrolls right; past the bottom wraps to the
  /// next line (auto-advance + auto line break).
  void _zoomAdvance() {
    if (!_zoomAutoAdvance || !_zoomWriting) return;
    final page = _page;
    if (page.strokes.isEmpty) return;
    final b = page.strokes.last.bounds;
    if (b.right > _zoomRect.right - _zoomRect.width * 0.18) {
      setState(() {
        _zoomRect = _zoomRect.shift(Offset(_zoomRect.width * 0.62, 0));
      });
    }
    if (b.bottom > _zoomRect.bottom - _zoomRect.height * 0.12) {
      setState(() {
        _zoomRect = Rect.fromLTWH(
          _zoomLineStartX,
          _zoomRect.top + _zoomRect.height * 0.85,
          _zoomRect.width,
          _zoomRect.height,
        );
      });
    }
  }

  Widget _pageSurface(NotePage page) {
    return ValueListenableBuilder<int>(
      valueListenable: _tick,
      builder: (ctx, tick, _) {
        final hideColor =
            ref.read(libraryProvider)?.settings.redSheetColor ?? 0xFFE05252;
        // Static layer only: the live stroke is painted by
        // LiveInkPainter above, so drawing never repaints this surface.
        PagePainter make({ui.Image? pdf, ui.Image? tpl, ui.Image? bg}) =>
            PagePainter(
              page: page,
              revision: tick,
              // Cull off-viewport strokes on every page kind, not just
              // infinite canvas. Tile-quantized so small pans do not
              // trigger a repaint (shouldRepaint compares the rect).
              visibleRect: _viewport == Size.zero
                  ? null
                  : Rect.fromLTWH(
                      ((-_offset.dx / _scale) / 512).floor() * 512,
                      ((-_offset.dy / _scale) / 512).floor() * 512,
                      _viewport.width / _scale + 1024,
                      _viewport.height / _scale + 1024,
                    ),
              pdfImage: pdf,
              templateImage: tpl,
              customBgImage: bg,
              selectedStrokeIds: _selected,
              redSheet: _redSheet,
              revealedIds: _revealed,
              hideColorValue: hideColor,
              highlightedStrokeIds: _syncHighlighted,
              hiddenLayerKinds: _hiddenLayerKinds,
              dimLayerKinds: _dimLayerKinds,
              compareStrokes: _compareAttemptId == null
                  ? const []
                  : page.answerAttempts
                        .where((a) => a.id == _compareAttemptId)
                        .expand((a) => a.strokes)
                        .toList(),
            );
        if (page.isPdf) {
          return FutureBuilder<ui.Image?>(
            future: PdfService.renderPage(
              page.pdfPath!,
              page.pdfPageIndex ?? 0,
              1600,
            ),
            builder: (ctx, snap) => RepaintBoundary(
              child: CustomPaint(
                painter: make(pdf: snap.data),
                size: Size.infinite,
              ),
            ),
          );
        }
        if (page.templatePdfPath != null) {
          return FutureBuilder<ui.Image?>(
            future: PdfService.renderPage(page.templatePdfPath!, 0, 1400),
            builder: (ctx, snap) => RepaintBoundary(
              child: CustomPaint(
                painter: make(tpl: snap.data),
                size: Size.infinite,
              ),
            ),
          );
        }
        if (page.templateImagePath != null) {
          return FutureBuilder<ui.Image?>(
            future: _decodeImageFile(page.templateImagePath!),
            builder: (ctx, snap) => RepaintBoundary(
              child: CustomPaint(
                painter: make(tpl: snap.data),
                size: Size.infinite,
              ),
            ),
          );
        }
        final bgPath = page.customDesign?.backgroundImagePath;
        if (bgPath != null) {
          return FutureBuilder<ui.Image?>(
            future: _decodeImageFile(bgPath),
            builder: (ctx, snap) => RepaintBoundary(
              child: CustomPaint(
                painter: make(bg: snap.data),
                size: Size.infinite,
              ),
            ),
          );
        }
        return RepaintBoundary(
          child: CustomPaint(painter: make(), size: Size.infinite),
        );
      },
    );
  }

  final Map<String, Future<ui.Image?>> _imageCache = {};
  Future<ui.Image?> _decodeImageFile(String path) {
    // Bounded decode (page background never needs more than ~1600px)
    // and a small cache so template images cannot grow memory forever.
    if (_imageCache.length > 8 && !_imageCache.containsKey(path)) {
      _imageCache.remove(_imageCache.keys.first);
    }
    return _imageCache.putIfAbsent(path, () async {
      try {
        final bytes = await File(path).readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1600);
        final frame = await codec.getNextFrame();
        return frame.image;
      } catch (_) {
        return null;
      }
    });
  }

  /// Open-note tabs (session-wide): switch / close.
  Widget _tabBar() {
    final lib = ref.read(libraryProvider);
    return Container(
      height: 40,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final id in EditorScreen.openTabs)
            Builder(
              builder: (ctx) {
                Note? n;
                for (final x in lib?.notes ?? const <Note>[]) {
                  if (x.id == id) n = x;
                }
                final active = id == widget.noteId;
                return InkWell(
                  onTap: active
                      ? null
                      : () {
                          _notifier.saveNow();
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) => EditorScreen(noteId: id),
                            ),
                          );
                        },
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(6, 5, 0, 5),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: active
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: active
                            ? Theme.of(context).colorScheme.primary
                            : Colors.black12,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          n?.title ?? 'ノート',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: active
                                ? FontWeight.w700
                                : FontWeight.normal,
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () {
                            EditorScreen.openTabs.remove(id);
                            if (active) {
                              if (EditorScreen.openTabs.isNotEmpty) {
                                Navigator.pushReplacement(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => EditorScreen(
                                      noteId: EditorScreen.openTabs.last,
                                    ),
                                  ),
                                );
                              } else {
                                Navigator.pop(context);
                              }
                            } else {
                              setState(() {});
                            }
                          },
                          child: const Icon(Icons.close, size: 15),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  /// Page thumbnail sidebar (open/close), drag to reorder pages.
  Widget _sidebar(Note note) {
    return Container(
      width: 118,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: ReorderableListView.builder(
        padding: const EdgeInsets.all(8),
        itemCount: note.pages.length,
        onReorder: (oldIndex, newIndex) {
          setState(() {
            if (newIndex > oldIndex) newIndex--;
            final page = note.pages.removeAt(oldIndex);
            note.pages.insert(newIndex, page);
            _pageIndex = newIndex;
            _fitPending = true;
          });
          _changed();
        },
        itemBuilder: (ctx, i) {
          final p = note.pages[i];
          return GestureDetector(
            key: ValueKey(p.id),
            onTap: () => setState(() {
              _pageIndex = i;
              _fitPending = true;
              _selected.clear();
              _history.clear();
            }),
            onLongPress: () => _pageMenu(i),
            child: Container(
              height: 132,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: Color(p.paperColorValue),
                border: Border.all(
                  color: i == _pageIndex
                      ? const Color(0xFF4C7DD9)
                      : Colors.grey.shade400,
                  width: i == _pageIndex ? 2.5 : 1,
                ),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _ThumbPainter(p)),
                  ),
                  Positioned(
                    right: 4,
                    bottom: 2,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black54,
                      ),
                    ),
                  ),
                  const Positioned(
                    left: 2,
                    top: 2,
                    child: Icon(
                      Icons.drag_handle,
                      size: 15,
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Pen settings panel like CollaNote/Goodnotes: pen cards with wave
  /// preview, color grid, width and opacity sliders.

  /// The 5 kept toolbar colors from settings (padded/truncated to 5).
  List<int> _keptColors() {
    final kept =
        ref.read(libraryProvider)?.settings.keptPenColors ??
        defaultKeptPenColors;
    return [
      for (var i = 0; i < 5; i++)
        i < kept.length ? kept[i] : defaultKeptPenColors[i],
    ];
  }

  /// Long-press a color in the list to swap it into one of the 5 kept
  /// toolbar slots.
  Future<void> _keepColor(
    int color, [
    void Function(void Function())? refresh,
  ]) async {
    final kept = _keptColors();
    if (kept.contains(color)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('すでにキープされています')));
      return;
    }
    final slot = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('キープ色と入れ替える'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('入れ替える色を選んでください'),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < kept.length; i++)
                  InkWell(
                    onTap: () => Navigator.pop(ctx, i),
                    child: Container(
                      width: 40,
                      height: 40,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: Color(kept[i]),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.grey.shade400),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('キャンセル'),
          ),
        ],
      ),
    );
    if (slot == null || !mounted) return;
    final next = [...kept];
    next[slot] = color;
    ref
        .read(libraryProvider.notifier)
        .mutate((lib) => lib.settings.keptPenColors = next);
    refresh?.call(() {});
    setState(() => _color = color);
  }

  /// Color list opened from the toolbar 「＋」: tap to use, long-press
  /// to keep in the toolbar's 5 slots.
  Future<void> _colorListSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'ペンの色',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('完了'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'タップで使う／長押しでツールバーの5色と入れ替え（★がキープ中）',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
                const SizedBox(height: 14),
                groupedColorRows(
                  selected: _color,
                  onTap: (c) {
                    setLocal(() {});
                    setState(() {
                      _color = c;
                      if (_tool == Tool.eraser || _tool == Tool.strokeEraser) {
                        _tool = Tool.pen;
                      }
                    });
                  },
                  onLongPress: (c) => _keepColor(c, setLocal),
                  trailing: (c) => _color == c
                      ? Icon(
                          Icons.check,
                          size: 18,
                          color: Color(c).computeLuminance() > 0.6
                              ? Colors.black
                              : Colors.white,
                        )
                      : _keptColors().contains(c)
                      ? Icon(
                          Icons.star,
                          size: 14,
                          color: Color(c).computeLuminance() > 0.6
                              ? Colors.black54
                              : Colors.white70,
                        )
                      : null,
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.add_circle_outline),
                    label: const Text('自由な色を作る'),
                    onPressed: () async {
                      final picked = await showColorPalette(
                        ctx,
                        title: 'ペンの色',
                        current: _color,
                      );
                      if (picked != null && mounted) {
                        setLocal(() {});
                        setState(() => _color = picked);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _penSettingsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          void apply(void Function() fn) {
            setLocal(fn);
            setState(() {});
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'ペンの設定',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('完了'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 104,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final pen in PenType.values)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => apply(() {
                                _pen = pen;
                                _tool = Tool.pen;
                                if (pen == PenType.highlighter &&
                                    _color == penPalette.first) {
                                  _color = 0xFFFFD93B;
                                }
                              }),
                              child: Container(
                                width: 86,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: _pen == pen
                                        ? Theme.of(ctx).colorScheme.primary
                                        : Colors.black12,
                                    width: _pen == pen ? 2.5 : 1,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: CustomPaint(
                                        painter: _WavePainter(
                                          Color(_color),
                                          pen,
                                        ),
                                        size: const Size(86, 64),
                                      ),
                                    ),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _pen == pen
                                            ? Theme.of(ctx).colorScheme.primary
                                            : Theme.of(ctx)
                                                  .colorScheme
                                                  .primaryContainer,
                                        borderRadius:
                                            const BorderRadius.vertical(
                                              bottom: Radius.circular(15),
                                            ),
                                      ),
                                      child: Text(
                                        pen.label,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: _pen == pen
                                              ? Colors.white
                                              : Theme.of(ctx)
                                                    .colorScheme
                                                    .onPrimaryContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  groupedColorRows(
                    selected: _color,
                    onTap: (c) => apply(() => _color = c),
                    onLongPress: (c) => _keepColor(c, setLocal),
                    trailing: (c) => _color == c
                        ? Icon(
                            Icons.check,
                            size: 18,
                            color: Color(c).computeLuminance() > 0.6
                                ? Colors.black
                                : Colors.white,
                          )
                        : _keptColors().contains(c)
                        ? Icon(
                            Icons.star,
                            size: 14,
                            color: Color(c).computeLuminance() > 0.6
                                ? Colors.black54
                                : Colors.white70,
                          )
                        : null,
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: const Icon(Icons.add_circle_outline),
                      label: const Text('自由な色を作る'),
                      onPressed: () async {
                        final picked = await showColorPalette(
                          ctx,
                          title: 'ペンの色',
                          current: _color,
                        );
                        if (picked != null) {
                          apply(() => _color = picked);
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const SizedBox(width: 52, child: Text('幅')),
                      Expanded(
                        child: Slider(
                          value: _width,
                          min: 0.8,
                          max: 14,
                          onChanged: (v) => apply(() => _width = v),
                        ),
                      ),
                      SizedBox(
                        width: 44,
                        child: Text(_width.toStringAsFixed(1)),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const SizedBox(width: 52, child: Text('透明度')),
                      Expanded(
                        child: Slider(
                          value: _opacity,
                          min: 0.1,
                          max: 1.0,
                          onChanged: (v) => apply(() => _opacity = v),
                        ),
                      ),
                      SizedBox(
                        width: 44,
                        child: Text('${(_opacity * 100).round()}%'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _shapeKindSheet() async {
    final kind = await showModalBottomSheet<ShapeKind>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (k, icon, label) in const [
              (ShapeKind.line, Icons.horizontal_rule, '直線'),
              (ShapeKind.rect, Icons.crop_square, '四角形'),
              (ShapeKind.ellipse, Icons.circle_outlined, '楕円'),
              (ShapeKind.triangle, Icons.change_history, '三角形'),
              (ShapeKind.arrow, Icons.arrow_forward, '矢印'),
              (ShapeKind.polygon, Icons.pentagon_outlined, '多角形'),
              (ShapeKind.table, Icons.table_chart_outlined, '表'),
              (ShapeKind.axes, Icons.show_chart, '座標軸'),
              (ShapeKind.graph, Icons.grid_on, 'グラフ'),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                trailing: _shape == k ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, k),
              ),
          ],
        ),
      ),
    );
    if (kind != null && mounted) {
      setState(() {
        _shape = kind;
        _tool = Tool.shape;
      });
    }
  }

  // ---- 原稿用紙 (manuscript paper) ----
  final TextEditingController _msController = TextEditingController();
  final FocusNode _msFocus = FocusNode();
  String? _msControllerGroup;
  bool _msPanelOpen = true;

  /// Pages forming one flowing composition with [page], in note order.
  List<NotePage> _msGroup(Note note, NotePage page) {
    if (page.manuscriptGroupId == null) return [page];
    return [
      for (final p in note.pages)
        if (p.isManuscript && p.manuscriptGroupId == page.manuscriptGroupId) p,
    ];
  }

  void _msEnsureGroup(NotePage page) {
    page.manuscriptSettings ??= ManuscriptSettings();
    page.manuscriptGroupId ??= newId();
  }

  void _msSyncIndices(List<NotePage> group) {
    for (var i = 0; i < group.length; i++) {
      group[i].manuscriptPageIndex = i;
    }
  }

  /// Apply [text] to the whole group: reflow, auto-add sheets when the
  /// composition overflows, drop trailing empty sheets when it shrinks
  /// (sheets with handwriting are never removed), and follow the
  /// cursor to its sheet.
  void _msApplyText(Note note, NotePage page, String text, {int? cursor}) {
    _msEnsureGroup(page);
    final settings = page.manuscript;
    final layout = layoutManuscript(text, settings);
    final group = _msGroup(note, page);
    // Auto-add sheets.
    while (group.length < layout.pageCount) {
      final last = group.last;
      final sheet = NotePage(
        width: last.width,
        height: last.height,
        paper: PaperTemplate.manuscript,
        paperColorValue: last.paperColorValue,
        lineColorValue: last.lineColorValue,
        spacing: last.spacing,
        lineWidth: last.lineWidth,
        paperInset: last.paperInset,
        manuscriptSettings: settings.copy(),
        manuscriptText: text,
        manuscriptGroupId: page.manuscriptGroupId,
      );
      note.pages.insert(note.pages.indexOf(last) + 1, sheet);
      group.add(sheet);
    }
    // Drop trailing sheets no longer needed (never with ink/objects).
    while (group.length > layout.pageCount && group.length > 1) {
      final last = group.last;
      if (last.strokes.isNotEmpty ||
          last.texts.isNotEmpty ||
          last.images.isNotEmpty ||
          last.masks.isNotEmpty) {
        break;
      }
      note.pages.remove(last);
      group.removeLast();
    }
    for (final p in group) {
      p.manuscriptText = text;
      p.manuscriptSettings = settings.copy();
    }
    _msSyncIndices(group);
    final targetSheet = cursor != null
        ? layout.pageForSourceOffset(cursor).clamp(0, group.length - 1)
        : page.manuscriptPageIndex.clamp(0, group.length - 1);
    final targetIndex = note.pages.indexOf(group[targetSheet]);
    if (targetIndex >= 0 && targetIndex != _pageIndex) {
      _pageIndex = targetIndex;
      _fitPending = true;
    }
    _pageIndex = _pageIndex.clamp(0, note.pages.length - 1);
  }

  void _msOnTextChanged(String text) {
    final note = _note!;
    final page = _page;
    final cursor = _msController.selection.baseOffset;
    setState(() {
      _msApplyText(note, page, text, cursor: cursor < 0 ? null : cursor);
    });
    _changed();
  }

  void _msSetMode(Note note, NotePage page, String mode) {
    _msEnsureGroup(page);
    setState(() {
      for (final p in _msGroup(note, page)) {
        p.manuscriptSettings = page.manuscript.copy()..inputMode = mode;
      }
      _msPanelOpen = mode == 'text';
    });
    _changed();
  }

  /// Handwriting near the last column: prepare the next sheet so the
  /// writer can move on manually without breaking flow.
  void _msMaybePrepareNext(List<InkPoint> pts) {
    final page = _page;
    if (!page.isManuscript || page.manuscript.isTextMode || pts.isEmpty) {
      return;
    }
    final note = _note!;
    _msEnsureGroup(page);
    final group = _msGroup(note, page);
    if (page.manuscriptPageIndex < group.length - 1) return;
    final geo = ManuscriptGeometry.fit(
      page.canvasWidth,
      page.canvasHeight,
      page.manuscript,
      inset: page.paperInset,
    );
    final last = pts.last;
    final cell = geo.cellAt(last.x, last.y);
    if (cell == null || cell.$1 < geo.lines - 2) return;
    final sheet = NotePage(
      width: page.width,
      height: page.height,
      paper: PaperTemplate.manuscript,
      paperColorValue: page.paperColorValue,
      lineColorValue: page.lineColorValue,
      spacing: page.spacing,
      lineWidth: page.lineWidth,
      paperInset: page.paperInset,
      manuscriptSettings: page.manuscript.copy(),
      manuscriptText: page.manuscriptText,
      manuscriptGroupId: page.manuscriptGroupId,
    );
    note.pages.insert(note.pages.indexOf(page) + 1, sheet);
    _msSyncIndices(_msGroup(note, page));
    _changed();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('次の原稿用紙を用意しました（▶で移動）')));
      }
    });
  }

  Future<void> _msSettingsDialog(Note note, NotePage page) async {
    _msEnsureGroup(page);
    final cur = page.manuscript;
    final cellsCtl = TextEditingController(text: '${cur.cellsPerLine}');
    final totalCtl = TextEditingController(text: '${cur.totalCells}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final cells = int.tryParse(cellsCtl.text) ?? cur.cellsPerLine;
          final total = int.tryParse(totalCtl.text) ?? cur.totalCells;
          final lines = cells > 0 ? (total / cells).ceil() : 0;
          return AlertDialog(
            title: const Text('原稿用紙の設定'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final preset in [200, 400, 600, 800])
                      ChoiceChip(
                        label: Text('$presetマス'),
                        selected: total == preset && cells == 20,
                        onSelected: (_) => setLocal(() {
                          cellsCtl.text = '20';
                          totalCtl.text = '$preset';
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: cellsCtl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '縦1行のマス数',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setLocal(() {}),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: totalCtl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '1枚の総マス数',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setLocal(() {}),
                ),
                const SizedBox(height: 8),
                Text('→ $lines行 × $cellsマス（1枚 $totalマス）'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('キャンセル'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('適用'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true || !mounted) return;
    final cells = (int.tryParse(cellsCtl.text) ?? 20).clamp(5, 40);
    final total = (int.tryParse(totalCtl.text) ?? 400).clamp(20, 2000);
    setState(() {
      page.manuscriptSettings = ManuscriptSettings(
        cellsPerLine: cells,
        totalCells: total,
        inputMode: cur.inputMode,
      );
      _msApplyText(note, page, page.manuscriptText);
    });
    _changed();
  }

  Widget _manuscriptBar(Note note, NotePage page) {
    _msEnsureGroup(page);
    final settings = page.manuscript;
    final group = _msGroup(note, page);
    _msSyncIndices(group);
    final layout = layoutManuscript(page.manuscriptText, settings);
    final sheet = page.manuscriptPageIndex.clamp(0, layout.pageCount - 1);
    final counts = settings.isTextMode
        ? '${layout.charCount}文字 ・ 使用 ${layout.usedCells}マス ・ '
              'この用紙 残り ${layout.remainingOnPage(sheet)}マス ・ '
              '${sheet + 1}/${layout.pageCount}枚'
        : '手書き ・ ${page.manuscriptPageIndex + 1}/${group.length}枚 ・ '
              '1枚 ${settings.totalCells}マス';
    // Keep the text field in sync when switching sheets/groups.
    if (_msControllerGroup != page.manuscriptGroupId ||
        (_msController.text != page.manuscriptText && !_msFocus.hasFocus)) {
      _msControllerGroup = page.manuscriptGroupId;
      _msController.value = TextEditingValue(
        text: page.manuscriptText,
        selection: TextSelection.collapsed(offset: page.manuscriptText.length),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 2,
            children: [
              const Icon(Icons.description_outlined, size: 18),
              const SizedBox(width: 6),
              Text(
                '原稿用紙 ${settings.cellsPerLine}×${settings.lines}'
                '=${settings.totalCells}マス',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'text',
                    icon: Icon(Icons.keyboard_outlined, size: 16),
                    label: Text('テキスト'),
                  ),
                  ButtonSegment(
                    value: 'hand',
                    icon: Icon(Icons.draw_outlined, size: 16),
                    label: Text('手書き'),
                  ),
                ],
                selected: {settings.inputMode},
                onSelectionChanged: (s) => _msSetMode(note, page, s.first),
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
              ),
              Text(
                counts,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
              if (settings.isTextMode)
                IconButton(
                  tooltip: _msPanelOpen ? '入力欄を隠す' : '入力欄を表示',
                  icon: Icon(
                    _msPanelOpen
                        ? Icons.keyboard_hide_outlined
                        : Icons.keyboard_outlined,
                  ),
                  onPressed: () => setState(() => _msPanelOpen = !_msPanelOpen),
                ),
              IconButton(
                tooltip: '原稿用紙の設定',
                icon: const Icon(Icons.tune_outlined),
                onPressed: () => _msSettingsDialog(note, page),
              ),
            ],
          ),
          if (settings.isTextMode && _msPanelOpen)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: TextField(
                controller: _msController,
                focusNode: _msFocus,
                maxLines: 4,
                minLines: 2,
                decoration: const InputDecoration(
                  hintText: 'ここに入力するとマスに自動配置されます（改行で段落・禁則処理あり）',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: _msOnTextChanged,
              ),
            ),
        ],
      ),
    );
  }

  // ---- Study Desk toolbar: floating pill (max 8), pen tray, contextual
  // bar, drag to dock on any edge, focus mode with a single small button.

  String get _toolbarDock {
    final pos = ref.read(libraryProvider)?.settings.toolbarPosition ?? 'top';
    return const ['top', 'bottom', 'left', 'right'].contains(pos) ? pos : 'top';
  }

  bool get _toolbarVertical =>
      _toolbarDock == 'left' || _toolbarDock == 'right';

  /// Overlay placement for the floating toolbar + tray.
  Widget _toolbarOverlay(bool wide) {
    final dock = _toolbarDock;
    final vertical = _toolbarVertical;
    final bar = Transform.translate(
      offset: _toolbarDrag,
      child: vertical
          ? Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (dock == 'right') _contextTray(vertical: true),
                _toolbar(wide),
                if (dock == 'left') _contextTray(vertical: true),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dock == 'bottom') _contextTray(vertical: false),
                _toolbar(wide),
                if (dock == 'top') _contextTray(vertical: false),
              ],
            ),
    );
    // Keep clear of the contextual bars stacked at the top of the canvas
    // (manuscript / recording / selection / drafting).
    final topInset = 8.0 +
        (_page.isManuscript ? 56 : 0) +
        (_recording ? 48 : 0) +
        (_selected.isNotEmpty ? 48 : 0) +
        (_compassVisible ? 48 : 0) +
        (_protractorVisible ? 48 : 0) +
        (_triangleVisible ? 48 : 0);
    return Positioned(
      left: dock == 'left' ? 8 : (vertical ? null : 0),
      right: dock == 'right' ? 8 : (vertical ? null : 0),
      top: dock == 'top' ? topInset : (vertical ? 0 : null),
      bottom: dock == 'bottom' ? 64 : (vertical ? 0 : null),
      child: vertical
          ? Center(child: bar)
          : Align(alignment: Alignment.topCenter, child: bar),
    );
  }

  /// Small round button shown in focus mode to bring the UI back.
  Widget _focusExitButton() {
    return Positioned(
      right: 14,
      bottom: 70,
      child: Material(
        elevation: 3,
        shape: const CircleBorder(),
        color: Theme.of(context).cardTheme.color,
        child: IconButton(
          tooltip: '集中モードを終了',
          icon: const Icon(Icons.visibility_outlined),
          onPressed: () => setState(() => _displayMode = 'normal'),
        ),
      ),
    );
  }

  void _dockToolbar(Offset globalPosition) {
    final size = MediaQuery.sizeOf(context);
    final dx = globalPosition.dx / size.width;
    final dy = globalPosition.dy / size.height;
    final distances = <String, double>{
      'left': dx,
      'right': 1 - dx,
      'top': dy,
      'bottom': 1 - dy,
    };
    final dock = distances.entries
        .reduce((a, b) => a.value < b.value ? a : b)
        .key;
    ref.read(libraryProvider.notifier).mutate((lib) {
      lib.settings.toolbarPosition = dock;
    });
    setState(() => _toolbarDrag = Offset.zero);
  }

  Widget _toolbar(bool wide) {
    final vertical = _toolbarVertical;
    final scheme = Theme.of(context).colorScheme;
    final tokens = StudyTokens.of(context);

    Widget btn({
      required IconData icon,
      required String tip,
      required bool selected,
      required VoidCallback onTap,
      VoidCallback? onLongPress,
    }) {
      return Tooltip(
        message: tip,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          onLongPress: onLongPress,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 44,
            height: 44,
            margin: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: selected
                  ? LinearGradient(
                      colors: [scheme.primary, scheme.tertiary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: scheme.primary.withValues(alpha: 0.35),
                        blurRadius: 9,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              icon,
              size: 22,
              color: selected ? Colors.white : scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    void selectTool(Tool t) {
      setState(() {
        if ((t == Tool.eraser || t == Tool.strokeEraser) &&
            _tool != Tool.eraser &&
            _tool != Tool.strokeEraser) {
          _toolBeforeEraser = _tool;
        }
        _tool = t;
        _penTrayOpen = true;
      });
    }

    final isPen = _tool == Tool.pen && _pen != PenType.highlighter;
    final isHighlighter = _tool == Tool.pen && _pen == PenType.highlighter;
    final items = <Widget>[
      // Drag handle: drag the pill to any edge to dock it there.
      GestureDetector(
        onPanUpdate: (d) => setState(() => _toolbarDrag += d.delta),
        onPanEnd: (d) => _dockToolbar(d.globalPosition),
        child: Tooltip(
          message: 'ドラッグで上下左右に移動',
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(
              vertical ? Icons.drag_handle : Icons.drag_indicator,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
      btn(
        icon: Icons.edit,
        tip: 'ペン（${_pen.label}）',
        selected: isPen,
        onTap: () {
          if (isPen) {
            setState(() => _penTrayOpen = !_penTrayOpen);
          } else {
            if (_pen == PenType.highlighter) _pen = PenType.ball;
            selectTool(Tool.pen);
          }
        },
        onLongPress: _penSettingsSheet,
      ),
      btn(
        icon: Icons.border_color_outlined,
        tip: '蛍光ペン',
        selected: isHighlighter,
        onTap: () {
          if (isHighlighter) {
            setState(() => _penTrayOpen = !_penTrayOpen);
          } else {
            _pen = PenType.highlighter;
            if (_color == penPalette.first) _color = 0xFFFFD93B;
            selectTool(Tool.pen);
          }
        },
        onLongPress: _penSettingsSheet,
      ),
      btn(
        icon: Icons.auto_fix_off,
        tip: '消しゴム',
        selected: _tool == Tool.eraser || _tool == Tool.strokeEraser,
        onTap: () => selectTool(
          _tool == Tool.strokeEraser ? Tool.strokeEraser : Tool.eraser,
        ),
        onLongPress: _smartEraserSheet,
      ),
      btn(
        icon: Icons.gesture,
        tip: '投げ縄選択',
        selected: _tool == Tool.lasso,
        onTap: () => selectTool(Tool.lasso),
      ),
      btn(
        icon: Icons.category_outlined,
        tip: '図形（長押しで種類選択）',
        selected: _tool == Tool.shape,
        onTap: () => selectTool(Tool.shape),
        onLongPress: _shapeKindSheet,
      ),
      btn(
        icon: Icons.text_fields,
        tip: 'テキスト',
        selected: _tool == Tool.text,
        onTap: () => selectTool(Tool.text),
      ),
      btn(
        icon: Icons.add_circle_outline,
        tip: '挿入・その他',
        selected: false,
        onTap: _insertMenuSheet,
      ),
      btn(
        icon: Icons.apps_outlined,
        tip: 'ツール（グラフ・周期表・ChatGPTなどをウィンドウで開く）',
        selected: false,
        onTap: _toolPickerSheet,
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(tokens.toolbarRadius),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: tokens.softShadow(context),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: vertical
          ? Column(mainAxisSize: MainAxisSize.min, children: items)
          : Row(mainAxisSize: MainAxisSize.min, children: items),
    );
  }

  /// Contextual tray under/beside the pill: pen tray while writing,
  /// shape kinds, eraser options, mask options, PDF actions, view mode.
  Widget _contextTray({required bool vertical}) {
    if (!_penTrayOpen || _displayMode == 'view') {
      if (_displayMode == 'view') {
        return _trayShell(
          vertical: vertical,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text('閲覧モード（編集不可）', style: TextStyle(fontSize: 12)),
            ),
            TextButton(
              onPressed: () => setState(() => _displayMode = 'normal'),
              child: const Text('通常に戻る'),
            ),
          ],
        );
      }
      return const SizedBox.shrink();
    }
    final children = switch (_tool) {
      Tool.pen => _penTrayItems(),
      Tool.eraser || Tool.strokeEraser => _eraserTrayItems(),
      Tool.shape => _shapeTrayItems(),
      Tool.mask => _maskTrayItems(),
      Tool.text => <Widget>[
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text('タップで文字を置けます', style: TextStyle(fontSize: 12)),
        ),
        IconButton(
          tooltip: '数式を挿入',
          icon: const Icon(Icons.functions_outlined),
          onPressed: _insertMath,
        ),
      ],
      _ => <Widget>[
        if (_page.isPdf) ...[
          TextButton.icon(
            onPressed: _pdfEditSheet,
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            label: const Text('PDF編集'),
          ),
          TextButton.icon(
            onPressed: () => _menuAction('clipProblem'),
            icon: const Icon(Icons.content_cut, size: 18),
            label: const Text('問題を切り抜く'),
          ),
        ] else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              '${(_scale * 100).round()}%',
              style: const TextStyle(fontSize: 12),
            ),
          ),
      ],
    };
    if (children.isEmpty) return const SizedBox.shrink();
    return _trayShell(vertical: vertical, children: children);
  }

  Widget _trayShell({required bool vertical, required List<Widget> children}) {
    final tokens = StudyTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final content = vertical
        ? SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          )
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(mainAxisSize: MainAxisSize.min, children: children),
          );
    return Container(
      margin: vertical
          ? const EdgeInsets.symmetric(horizontal: 6)
          : const EdgeInsets.only(top: 6),
      constraints: vertical
          ? const BoxConstraints(maxHeight: 460, maxWidth: 76)
          : BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 24),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(tokens.toolbarRadius),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: tokens.softShadow(context),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: content,
    );
  }

  List<Widget> _penTrayItems() {
    final settings = ref.read(libraryProvider)?.settings;
    return [
      for (final pen in PenType.values)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: ChoiceChip(
            label: Text(pen.label, style: const TextStyle(fontSize: 12)),
            selected: _pen == pen,
            onSelected: (_) => setState(() {
              _pen = pen;
              _tool = Tool.pen;
              if (pen == PenType.highlighter && _color == penPalette.first) {
                _color = 0xFFFFD93B;
              }
            }),
          ),
        ),
      const SizedBox(width: 6),
      const Text('太さ', style: TextStyle(fontSize: 12)),
      SizedBox(
        width: 110,
        child: Slider(
          value: _width,
          min: 0.8,
          max: 14,
          onChanged: (v) => setState(() => _width = v),
        ),
      ),
      // 5 kept colors + palette.
      for (final c in _keptColors())
        GestureDetector(
          onTap: () => setState(() {
            _color = c;
            _tool = Tool.pen;
          }),
          onLongPress: () => _swapKeptColor(c),
          child: Container(
            width: _color == c ? 30 : 25,
            height: _color == c ? 30 : 25,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: Color(c),
              shape: BoxShape.circle,
              border: Border.all(
                color: _color == c
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outlineVariant,
                width: _color == c ? 3 : 1,
              ),
            ),
          ),
        ),
      IconButton(
        tooltip: '色の一覧から選ぶ',
        icon: const Icon(Icons.palette_outlined, size: 22),
        onPressed: _colorListSheet,
      ),
      for (final preset in settings?.penPresets ?? const <PenPreset>[])
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => setState(() {
              _pen = preset.pen;
              _color = preset.colorValue;
              _width = preset.width;
              _opacity = preset.opacity;
              _tool = Tool.pen;
            }),
            onLongPress: () => _deletePenPreset(preset),
            child: Chip(
              avatar: CircleAvatar(
                backgroundColor: Color(preset.colorValue),
                radius: 8,
              ),
              label: Text(preset.name, style: const TextStyle(fontSize: 12)),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ),
      IconButton(
        tooltip: '今のペンをプリセット保存',
        icon: const Icon(Icons.bookmark_add_outlined, size: 21),
        onPressed: _savePenPreset,
      ),
      IconButton(
        tooltip: 'ペンの詳細設定',
        icon: const Icon(Icons.tune_outlined, size: 21),
        onPressed: _penSettingsSheet,
      ),
    ];
  }

  Future<void> _swapKeptColor(int current) async {
    final picked = await showColorPalette(
      context,
      title: 'お気に入りカラーを入れ替え',
      current: current,
    );
    if (picked == null) return;
    ref.read(libraryProvider.notifier).mutate((lib) {
      final kept = lib.settings.keptPenColors;
      final i = kept.indexOf(current);
      if (i >= 0) kept[i] = picked;
    });
    setState(() => _color = picked);
  }

  List<Widget> _eraserTrayItems() {
    return [
      ChoiceChip(
        label: const Text('部分消し'),
        selected: _tool == Tool.eraser,
        onSelected: (_) => setState(() => _tool = Tool.eraser),
      ),
      const SizedBox(width: 6),
      ChoiceChip(
        label: const Text('ストローク消し'),
        selected: _tool == Tool.strokeEraser,
        onSelected: (_) => setState(() => _tool = Tool.strokeEraser),
      ),
      const SizedBox(width: 6),
      const Text('大きさ', style: TextStyle(fontSize: 12)),
      SizedBox(
        width: 110,
        child: Slider(
          value: _eraserRadius,
          min: 4,
          max: 60,
          onChanged: (v) => setState(() => _eraserRadius = v),
        ),
      ),
      TextButton.icon(
        onPressed: _smartEraserSheet,
        icon: const Icon(Icons.auto_awesome_outlined, size: 18),
        label: const Text('スマート消しゴム'),
      ),
    ];
  }

  List<Widget> _shapeTrayItems() {
    return [
      for (final (kind, icon, label) in const [
        (ShapeKind.line, Icons.horizontal_rule, '直線'),
        (ShapeKind.rect, Icons.crop_square, '四角形'),
        (ShapeKind.ellipse, Icons.circle_outlined, '楕円'),
        (ShapeKind.triangle, Icons.change_history, '三角形'),
        (ShapeKind.arrow, Icons.arrow_forward, '矢印'),
        (ShapeKind.polygon, Icons.pentagon_outlined, '多角形'),
        (ShapeKind.table, Icons.table_chart_outlined, '表'),
        (ShapeKind.axes, Icons.show_chart, '座標軸'),
        (ShapeKind.graph, Icons.grid_on, 'グラフ'),
      ])
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: ChoiceChip(
            avatar: Icon(icon, size: 16),
            label: Text(label),
            selected: _shape == kind,
            onSelected: (_) => setState(() => _shape = kind),
          ),
        ),
      if (_shape == ShapeKind.polygon)
        FilledButton.tonal(
          onPressed: _polygonPoints.length >= 3 ? _finishPolygon : null,
          child: Text('多角形を閉じる (${_polygonPoints.length}点)'),
        ),
      if (_shape == ShapeKind.table) ...[
        Text('行$_tableRows 列$_tableCols', style: const TextStyle(fontSize: 12)),
        IconButton(
          tooltip: '行を増やす',
          icon: const Icon(Icons.add, size: 18),
          onPressed: () =>
              setState(() => _tableRows = (_tableRows + 1).clamp(1, 20)),
        ),
        IconButton(
          tooltip: '列を増やす',
          icon: const Icon(Icons.add_box_outlined, size: 18),
          onPressed: () =>
              setState(() => _tableCols = (_tableCols + 1).clamp(1, 12)),
        ),
        IconButton(
          tooltip: '行列を減らす',
          icon: const Icon(Icons.remove, size: 18),
          onPressed: () => setState(() {
            _tableRows = (_tableRows - 1).clamp(1, 20);
            _tableCols = (_tableCols - 1).clamp(1, 12);
          }),
        ),
      ],
    ];
  }

  List<Widget> _maskTrayItems() {
    final settings = ref.read(libraryProvider)?.settings;
    final tape = settings?.maskTapeDefault ?? false;
    return [
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Text('ドラッグで隠す範囲を指定', style: TextStyle(fontSize: 12)),
      ),
      ChoiceChip(
        label: const Text('マスキングテープ'),
        selected: tape,
        onSelected: (v) {
          ref.read(libraryProvider.notifier).mutate((lib) {
            lib.settings.maskTapeDefault = v;
          });
          setState(() {});
        },
      ),
      const SizedBox(width: 6),
      ChoiceChip(
        label: const Text('赤シート'),
        selected: _redSheet,
        onSelected: (v) => setState(() => _redSheet = v),
      ),
    ];
  }

  /// Insert / secondary actions that used to crowd the toolbar.
  Future<void> _insertMenuSheet() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '挿入・その他',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (ctx, constraints) => GridView.count(
                  crossAxisCount: constraints.maxWidth > 560 ? 7 : 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 0.95,
                  children: [
                    for (final (value, icon, label) in [
                      ('image', Icons.image_outlined, '画像'),
                      ('camera', Icons.photo_camera_outlined, 'カメラ'),
                      ('math', Icons.functions_outlined, '数式'),
                      ('object', Icons.widgets_outlined, 'オブジェクト'),
                      ('chatgpt', Icons.chat_bubble_outline, 'ChatGPT'),
                      ('mask', Icons.rectangle_outlined, '暗記マーカー'),
                      ('laser', Icons.highlight, 'レーザー'),
                      ('pan', Icons.pan_tool_outlined, '移動'),
                      (
                        'ruler',
                        Icons.straighten,
                        _rulerVisible ? '定規を隠す' : '定規を表示',
                      ),
                      ('drafting', Icons.architecture_outlined, '作図ツール'),
                      (
                        'record',
                        _recording ? Icons.stop : Icons.mic_outlined,
                        _recording ? '録音を停止' : '録音',
                      ),
                      (
                        'timer',
                        _miniRunning
                            ? Icons.stop_circle_outlined
                            : Icons.timer_outlined,
                        _miniRunning
                            ? 'タイマー ${_fmtElapsed(_miniSeconds)}'
                            : 'タイマー',
                      ),
                      (
                        'sidebar',
                        Icons.view_sidebar_outlined,
                        _sidebarOpen ? 'ページ一覧を閉じる' : 'ページ一覧',
                      ),
                      ('focus', Icons.center_focus_strong_outlined, '集中モード'),
                    ])
                      InkWell(
                        borderRadius: BorderRadius.circular(
                          StudyTokens.of(ctx).cardRadius * 0.7,
                        ),
                        onTap: () => Navigator.pop(ctx, value),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircleAvatar(
                              radius: 24,
                              backgroundColor: StudyTokens.of(ctx).seed
                                  .withValues(alpha: 0.16),
                              child: Icon(
                                icon,
                                color: Theme.of(ctx).colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              label,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'image':
        await _insertImage();
      case 'camera':
        await _insertImageFromCamera();
      case 'math':
        await _insertMath();
      case 'object':
        await _addObjectMenu();
      case 'chatgpt':
        _openChatGptWindow();
      case 'mask':
        setState(() {
          _tool = Tool.mask;
          _penTrayOpen = true;
        });
      case 'laser':
        setState(() => _tool = Tool.laser);
      case 'pan':
        setState(() => _tool = Tool.pan);
      case 'ruler':
        setState(() {
          _rulerVisible = !_rulerVisible;
          if (_rulerVisible && _rulerCenter == null) {
            _rulerCenter = Offset(_viewport.width / 2, _viewport.height / 2);
          }
        });
      case 'drafting':
        await _draftingMenuSheet();
      case 'record':
        await _toggleRecording();
      case 'timer':
        _toggleMiniTimer();
      case 'sidebar':
        setState(() => _sidebarOpen = !_sidebarOpen);
      case 'focus':
        setState(() => _displayMode = 'focus');
    }
  }

  Future<void> _draftingMenuSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (label, value, onChanged)
                  in <(String, bool, ValueChanged<bool>)>[
                    (
                      '定規',
                      _rulerVisible,
                      (v) => setState(() => _rulerVisible = v),
                    ),
                    (
                      'コンパス',
                      _compassVisible,
                      (v) => setState(() => _compassVisible = v),
                    ),
                    (
                      '分度器',
                      _protractorVisible,
                      (v) => setState(() => _protractorVisible = v),
                    ),
                    (
                      '三角定規',
                      _triangleVisible,
                      (v) => setState(() => _triangleVisible = v),
                    ),
                  ])
                SwitchListTile(
                  title: Text(label),
                  value: value,
                  onChanged: (v) {
                    onChanged(v);
                    setLocal(() {});
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ---- Drafting tools (compass / protractor / set square) ----

  Widget _draftBar(List<Widget> children) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: children),
      ),
    );
  }

  void _drawCompass({required bool arc}) {
    final center = _screenToCanvasOffset(_compass.center);
    final radius = _compassRadius / _scale;
    _addShapeStroke(
      circlePoints(center, radius, sweepDeg: arc ? _compassArcSweep : 360),
    );
    // Center pin mark so multiple circles share a visible center.
    _addSegment(center + const Offset(-7, 0), center + const Offset(7, 0));
  }

  Future<void> _compassRadiusDialog() async {
    final controller = TextEditingController(
      text: (_compassRadius / _scale / ptPerCm).toStringAsFixed(1),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('コンパスの半径'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: '半径 (cm)'),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('設定'),
          ),
        ],
      ),
    );
    final cm = double.tryParse(controller.text);
    if (ok == true && cm != null && cm > 0) {
      setState(() => _compassRadius = (cm * ptPerCm * _scale).clamp(24, 520));
    }
  }

  Widget _compassBar() {
    return _draftBar([
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12),
        child: Text('コンパス', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      Text('半径 ${formatCm(_compassRadius / _scale)}'),
      TextButton(onPressed: _compassRadiusDialog, child: const Text('半径を入力')),
      FilledButton.tonal(
        onPressed: () => _drawCompass(arc: false),
        child: const Text('円を描く'),
      ),
      const SizedBox(width: 8),
      Text('円弧 ${_compassArcSweep.round()}°'),
      SizedBox(
        width: 150,
        child: Slider(
          value: _compassArcSweep,
          min: 15,
          max: 360,
          onChanged: (v) => setState(() => _compassArcSweep = v),
        ),
      ),
      FilledButton.tonal(
        onPressed: () => _drawCompass(arc: true),
        child: const Text('円弧を描く'),
      ),
      IconButton(
        tooltip: 'コンパスを閉じる',
        icon: const Icon(Icons.close),
        onPressed: () => setState(() => _compassVisible = false),
      ),
    ]);
  }

  Widget _protractorBar() {
    return _draftBar([
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12),
        child: Text('分度器', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      Text('角度 ${_protractorTarget.round()}°'),
      SizedBox(
        width: 200,
        child: Slider(
          value: _protractorTarget,
          min: 0,
          max: 180,
          divisions: 180,
          onChanged: (v) => setState(() => _protractorTarget = v),
        ),
      ),
      FilledButton.tonal(
        onPressed: () {
          final center = _screenToCanvasOffset(_protractor.center);
          final endScreen = _protractor.pointAt(_protractorTarget, 190);
          _addSegment(center, _screenToCanvasOffset(endScreen));
          _measureLabel(
            center + const Offset(10, -26),
            '${_protractorTarget.round()}°',
          );
        },
        child: const Text('この角度で線を引く'),
      ),
      IconButton(
        tooltip: '分度器を閉じる',
        icon: const Icon(Icons.close),
        onPressed: () => setState(() => _protractorVisible = false),
      ),
    ]);
  }

  Widget _triangleBar() {
    return _draftBar([
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12),
        child: Text('三角定規', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      ChoiceChip(
        label: const Text('45°'),
        selected: !_triangle60,
        onSelected: (_) => setState(() => _triangle60 = false),
      ),
      const SizedBox(width: 6),
      ChoiceChip(
        label: const Text('30°・60°'),
        selected: _triangle60,
        onSelected: (_) => setState(() => _triangle60 = true),
      ),
      const SizedBox(width: 8),
      FilledButton.tonal(
        onPressed: () {
          final v = _triangleRuler.vertices;
          _addSegment(_screenToCanvasOffset(v[1]), _screenToCanvasOffset(v[2]));
        },
        child: const Text('斜辺に沿って線を引く'),
      ),
      const Text(' 斜辺の近くからペンで引くと吸着します'),
      IconButton(
        tooltip: '三角定規を閉じる',
        icon: const Icon(Icons.close),
        onPressed: () => setState(() => _triangleVisible = false),
      ),
    ]);
  }

  /// Insert a math object (editable TeX-like source) at page center.
  Future<void> _insertMath() async {
    final source = await showMathEditor(context);
    if (source == null || source.isEmpty || !mounted) return;
    final center = _screenToCanvasOffset(
      Offset(_viewport.width / 2, _viewport.height / 2),
    );
    _history.push(_page.strokes, texts: _page.texts);
    _page.texts.add(
      TextItem(
        x: center.dx - 60,
        y: center.dy - 14,
        text: source,
        size: 24,
        colorValue: _color,
        math: true,
      ),
    );
    _changed();
    setState(() {});
  }

  /// Constructions / measurements on the lasso-selected strokes.
  void _construction(String action) {
    final selected = _page.strokes
        .where((s) => _selected.contains(s.id))
        .toList();
    if (selected.isEmpty) return;
    final first = selected.first;
    final (a, b) = strokeSegment(first);
    final mid = midpoint(a, b);
    void snack(String msg) =>
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(msg)));
    switch (action) {
      case 'parallel':
        final (p1, p2) = parallelLine(a, b, mid + const Offset(0, 60));
        _addSegment(p1, p2);
      case 'perpendicular':
        final (p1, p2) = perpendicularLine(a, b, mid);
        _addSegment(p1, p2);
      case 'perpBisector':
        final (p1, p2) = perpendicularBisector(a, b);
        _addSegment(p1, p2);
        _addSegment(mid + const Offset(-6, -6), mid + const Offset(6, 6));
      case 'angleBisector':
        Offset vertex, pa, pb;
        final verts = strokeVertices(first);
        if (selected.length >= 2) {
          final (c, d) = strokeSegment(selected[1]);
          // Vertex = closest endpoint pair between the two segments.
          var best = double.infinity;
          vertex = a;
          pa = b;
          pb = d;
          for (final p in [a, b]) {
            for (final q in [c, d]) {
              final dist = (p - q).distance;
              if (dist < best) {
                best = dist;
                vertex = (p + q) / 2;
                pa = p == a ? b : a;
                pb = q == c ? d : c;
              }
            }
          }
        } else if (verts.length >= 3) {
          vertex = verts[1];
          pa = verts[0];
          pb = verts[2];
        } else {
          snack('角の二等分線は、2本の線か三角形を選んでください');
          return;
        }
        final (p1, p2) = angleBisector(vertex, pa, pb);
        _addSegment(p1, p2);
      case 'tangent':
        final circle = strokeCircle(first);
        if (circle == null) {
          snack('接線は円を選んでください');
          return;
        }
        final point = selected.length >= 2
            ? strokeSegment(selected[1]).$1
            : circle.center + Offset(circle.radius * 1.9, 0);
        final lines = tangentLines(circle.center, circle.radius, point);
        if (lines.isEmpty) {
          snack('点が円の内側にあるため接線が引けません');
          return;
        }
        for (final (p1, p2) in lines) {
          _addSegment(p1, p2);
        }
      case 'midpoint':
        _addSegment(mid + const Offset(-8, 0), mid + const Offset(8, 0));
        _addSegment(mid + const Offset(0, -8), mid + const Offset(0, 8));
        _measureLabel(mid + const Offset(12, -24), '中点');
      case 'distance':
        _measureLabel(
          mid + const Offset(0, -30),
          formatCm(distanceBetween(a, b)),
        );
      case 'angle':
        final verts = strokeVertices(first);
        double? deg;
        Offset at = mid;
        if (selected.length >= 2) {
          final (c, d) = strokeSegment(selected[1]);
          var best = double.infinity;
          var vertex = a;
          var pa = b;
          var pb = d;
          for (final p in [a, b]) {
            for (final q in [c, d]) {
              final dist = (p - q).distance;
              if (dist < best) {
                best = dist;
                vertex = (p + q) / 2;
                pa = p == a ? b : a;
                pb = q == c ? d : c;
              }
            }
          }
          deg = angleDegrees(vertex, pa, pb);
          at = vertex;
        } else if (verts.length >= 3) {
          deg = angleDegrees(verts[1], verts[0], verts[2]);
          at = verts[1];
        }
        if (deg == null) {
          snack('角度は、2本の線か図形を選んでください');
          return;
        }
        _measureLabel(at + const Offset(12, -28), '${deg.toStringAsFixed(1)}°');
      case 'area':
        final verts = strokeVertices(first);
        final circle = strokeCircle(first);
        if (circle != null) {
          _measureLabel(
            circle.center + const Offset(0, -30),
            '面積 ${formatCm2(circleArea(circle.radius))}',
          );
        } else if (verts.length >= 3) {
          _measureLabel(
            mid + const Offset(0, -30),
            '面積 ${formatCm2(polygonArea(verts))}',
          );
        } else {
          snack('面積は閉じた図形を選んでください');
        }
      case 'circumference':
        final circle = strokeCircle(first);
        if (circle == null) {
          snack('円を選んでください');
          return;
        }
        _measureLabel(
          circle.center + Offset(0, -circle.radius - 34),
          '円周 ${formatCm(circleCircumference(circle.radius))} / '
          '面積 ${formatCm2(circleArea(circle.radius))}',
        );
      case 'arcLength':
        final circle = strokeCircle(first);
        if (circle == null) {
          snack('円・円弧を選んでください');
          return;
        }
        final pts = first.points;
        final start = math.atan2(
          pts.first.y - circle.center.dy,
          pts.first.x - circle.center.dx,
        );
        final end = math.atan2(
          pts.last.y - circle.center.dy,
          pts.last.x - circle.center.dx,
        );
        var sweep = (end - start).abs() * 180 / math.pi;
        if (sweep > 180) sweep = 360 - sweep;
        // A nearly closed stroke is a full circle.
        if ((Offset(pts.first.x, pts.first.y) - Offset(pts.last.x, pts.last.y))
                .distance <
            circle.radius * 0.35) {
          sweep = 360;
        }
        _measureLabel(
          circle.center + Offset(0, -circle.radius - 34),
          '弧の長さ ${formatCm(arcLength(circle.radius, sweep))}'
          '（${sweep.round()}°）',
        );
    }
  }

  Widget _selectionBar() {
    return Material(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Row(
        children: [
          const SizedBox(width: 12),
          Text('${_selected.length} 本選択中（ドラッグで移動）'),
          const Spacer(),
          IconButton(
            tooltip: 'コピー',
            icon: const Icon(Icons.copy),
            onPressed: () {
              _history.push(_page.strokes, texts: _page.texts);
              final copies = _page.strokes
                  .where((s) => _selected.contains(s.id))
                  .map(
                    (s) => Stroke(
                      pen: s.pen,
                      colorValue: s.colorValue,
                      width: s.width,
                      shape: s.shape,
                      points: s.points
                          .map(
                            (p) => InkPoint(
                              p.x + 24,
                              p.y + 24,
                              pressure: p.pressure,
                            ),
                          )
                          .toList(),
                    ),
                  )
                  .toList();
              _page.strokes.addAll(copies);
              setState(() {
                _selected
                  ..clear()
                  ..addAll(copies.map((s) => s.id));
              });
              _changed();
            },
          ),
          IconButton(
            tooltip: '削除',
            icon: const Icon(Icons.delete_outline),
            onPressed: () {
              _history.push(_page.strokes, texts: _page.texts);
              _page.strokes.removeWhere((s) => _selected.contains(s.id));
              setState(_selected.clear);
              _changed();
            },
          ),
          IconButton(
            tooltip: '拡大',
            icon: const Icon(Icons.zoom_in),
            onPressed: () => _transformSelection(1.15, 0),
          ),
          IconButton(
            tooltip: '縮小',
            icon: const Icon(Icons.zoom_out),
            onPressed: () => _transformSelection(0.87, 0),
          ),
          IconButton(
            tooltip: '回転',
            icon: const Icon(Icons.rotate_right),
            onPressed: () => _transformSelection(1, math.pi / 12),
          ),
          IconButton(
            tooltip: 'コピーして貼り付け位置を選ぶ',
            icon: const Icon(Icons.content_paste),
            onPressed: () {
              _clipboard = _page.strokes
                  .where((s) => _selected.contains(s.id))
                  .toList();
              setState(() => _pastePending = true);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('貼り付けたい場所をタップしてください')),
              );
            },
          ),
          PopupMenuButton<String>(
            tooltip: '作図・測定',
            icon: const Icon(Icons.architecture_outlined),
            onSelected: _construction,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'parallel', child: Text('平行線を引く')),
              PopupMenuItem(value: 'perpendicular', child: Text('垂線を引く')),
              PopupMenuItem(value: 'perpBisector', child: Text('垂直二等分線')),
              PopupMenuItem(value: 'angleBisector', child: Text('角の二等分線')),
              PopupMenuItem(value: 'tangent', child: Text('接線を引く')),
              PopupMenuItem(value: 'midpoint', child: Text('中点に印')),
              PopupMenuItem(value: 'distance', child: Text('長さを測る')),
              PopupMenuItem(value: 'angle', child: Text('角度を測る')),
              PopupMenuItem(value: 'area', child: Text('面積を測る')),
              PopupMenuItem(value: 'circumference', child: Text('円周・面積を測る')),
              PopupMenuItem(value: 'arcLength', child: Text('円弧の長さを測る')),
            ],
          ),
          IconButton(
            tooltip: '暗記カード化',
            icon: const Icon(Icons.style_outlined),
            onPressed: () => _createCard(),
          ),
          IconButton(
            tooltip: '文字認識・美文字',
            icon: const Icon(Icons.auto_fix_high_outlined),
            onPressed: _phase4SelectionMenu,
          ),
          IconButton(
            tooltip: 'スマート操作',
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: _smartLassoMenu,
          ),
          IconButton(
            tooltip: '選択解除',
            icon: const Icon(Icons.close),
            onPressed: () => setState(_selected.clear),
          ),
        ],
      ),
    );
  }

  Widget _pageBar(Note note) {
    return Material(
      elevation: 1,
      child: SizedBox(
        height: 76,
        child: Row(
          children: [
            IconButton(
              tooltip: '前のページ',
              icon: const Icon(Icons.chevron_left),
              onPressed: _pageIndex > 0
                  ? () => setState(() {
                      _pageIndex--;
                      _fitPending = true;
                      _selected.clear();
                      _history.clear();
                    })
                  : null,
            ),
            Expanded(
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: note.pages.length,
                itemBuilder: (ctx, i) {
                  final p = note.pages[i];
                  final aspect = p.canvasWidth / p.canvasHeight;
                  return GestureDetector(
                    onTap: () => setState(() {
                      _pageIndex = i;
                      _fitPending = true;
                      _selected.clear();
                      _history.clear();
                    }),
                    onLongPress: () => _pageMenu(i),
                    child: Container(
                      width: 54 * aspect.clamp(0.5, 1.6),
                      margin: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Color(p.paperColorValue),
                        border: Border.all(
                          color: i == _pageIndex
                              ? const Color(0xFF4C7DD9)
                              : Colors.grey.shade400,
                          width: i == _pageIndex ? 2.5 : 1,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CustomPaint(painter: _ThumbPainter(p)),
                          ),
                          Positioned(
                            right: 2,
                            bottom: 1,
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.black54,
                              ),
                            ),
                          ),
                          if (p.bookmarked)
                            const Positioned(
                              left: 1,
                              top: 0,
                              child: Icon(
                                Icons.bookmark,
                                size: 13,
                                color: Color(0xFFE08A2E),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Text('${_pageIndex + 1} / ${note.pages.length}'),
            IconButton(
              tooltip: 'ページを追加',
              icon: const Icon(Icons.note_add_outlined),
              onPressed: _addPageSheet,
            ),
            IconButton(
              tooltip: '次のページ',
              icon: const Icon(Icons.chevron_right),
              onPressed: _pageIndex < note.pages.length - 1
                  ? () => setState(() {
                      _pageIndex++;
                      _fitPending = true;
                      _selected.clear();
                      _history.clear();
                    })
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pageMenu(int i) async {
    final note = _note!;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy),
              title: const Text('ページを複製'),
              onTap: () => Navigator.pop(ctx, 'dup'),
            ),
            ListTile(
              leading: const Icon(Icons.bookmark_border),
              title: const Text('しおり切替'),
              onTap: () => Navigator.pop(ctx, 'bookmark'),
            ),
            if (note.pages.length > 1)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('ページを削除'),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
          ],
        ),
      ),
    );
    if (action == 'dup') {
      final copy = note.pages[i].duplicate();
      note.pages.insert(i + 1, copy);
      if (copy.isManuscript) _msSyncIndices(_msGroup(note, copy));
    } else if (action == 'bookmark') {
      note.pages[i].bookmarked = !note.pages[i].bookmarked;
    } else if (action == 'delete') {
      final removed = note.pages.removeAt(i);
      if (removed.isManuscript && removed.manuscriptGroupId != null) {
        // Text lives on every sheet of the group, so it survives.
        final rest = [
          for (final p in note.pages)
            if (p.isManuscript &&
                p.manuscriptGroupId == removed.manuscriptGroupId)
              p,
        ];
        _msSyncIndices(rest);
      }
      _pageIndex = _pageIndex.clamp(0, note.pages.length - 1);
      _fitPending = true;
    } else {
      return;
    }
    setState(() {});
    _changed();
  }

  String _fmtElapsed(int sec) =>
      '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';

  Widget _recordingBar() {
    return Container(
      color: Colors.red.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          const Icon(Icons.fiber_manual_record, color: Colors.red, size: 18),
          const SizedBox(width: 8),
          Text(
            '録音中 ${_fmtElapsed(_recordElapsed)}',
            style: const TextStyle(
              color: Colors.red,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              '学校のルールと先生の許可を確認してください',
              style: TextStyle(fontSize: 12, color: Colors.grey),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton.icon(
            onPressed: _toggleRecording,
            icon: const Icon(Icons.stop, color: Colors.red),
            label: const Text('停止して保存', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  /// Start/stop in-editor recording. Explicit user action only; the
  /// saved recording appears in the recording tab too.
  Future<void> _toggleRecording() async {
    if (_recording) {
      final path = await _recorder.stop();
      _recordTimer?.cancel();
      setState(() => _recording = false);
      if (path == null) return;
      final started = _recordStartedAt ?? DateTime.now();
      final noteTitle = _note?.title ?? 'ノート';
      final rec = Recording(
        id: _pendingRecordingId,
        title: '$noteTitle ${fmtClock(started)}',
        path: path,
        createdAt: started,
        seconds: _recordElapsed,
      );
      _pendingRecordingId = null;
      ref.read(libraryProvider.notifier).mutate((lib) {
        lib.recordings.insert(0, rec);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('録音を保存しました（録音タブにも表示されます）')),
        );
      }
      return;
    }
    final path = await beginRecording(context, ref, _recorder);
    if (path == null || !mounted) return;
    _pendingRecordingId = newId();
    _recordStartedAt = DateTime.now();
    setState(() {
      _recording = true;
      _recordElapsed = 0;
    });
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _recordElapsed++);
    });
  }

  /// Prepared prompt for ChatGPT: note title + text boxes + PDF text.
  /// Copied to the clipboard by the ChatGPT screen; never auto-sent.
  String _chatGptPrompt() {
    final note = _note;
    final buf = StringBuffer();
    if (note != null) {
      for (final page in note.pages) {
        for (final t in page.texts) {
          if (t.text.trim().isNotEmpty) buf.writeln(t.text.trim());
        }
        final pdf = page.pdfText.trim();
        if (pdf.isNotEmpty) buf.writeln(pdf);
      }
    }
    final body = buf.toString().trim();
    final clipped = body.length > 4000 ? body.substring(0, 4000) : body;
    return '次の学習ノート「${note?.title ?? 'ノート'}」について、'
        '質問に分かりやすく答えてください。\n\n$clipped';
  }

  Future<void> _menuAction(String action) async {
    switch (action) {
      case 'margin':
        await _marginSheet();
      case 'paper':
        await _paperSheet();
      case 'paperSize':
        await _paperSizeSheet();
      case 'image':
        await _insertImage();
      case 'card':
        await _createCard();
      case 'export':
        await _exportPdf();
      case 'zoomWindow':
        setState(() {
          _zoomVisible = !_zoomVisible;
          if (_zoomVisible) {
            final c =
                (Offset(_viewport.width / 2, _viewport.height / 2) - _offset) /
                _scale;
            _zoomRect = Rect.fromCenter(center: c, width: 360, height: 140);
            _zoomLineStartX = _zoomRect.left;
          }
        });
      case 'canvasBg':
        await _canvasBgSheet();
      case 'canvasBookmark':
        await _canvasBookmarkSheet();
      case 'canvasExport':
        await _canvasExportSheet();
      case 'bookmark':
        _page.bookmarked = !_page.bookmarked;
        setState(() {});
        _changed();
      case 'pdfSearch':
        await _pdfSearch();
      case 'pdfText':
        _showPageText();
      case 'chatgpt':
        _openChatGptWindow();
      case 'imageCamera':
        await _insertImageFromCamera();
      case 'redSheetColor':
        await _pickRedSheetColor();
      case 'syncPlay':
        await _syncPlayMenu();
      case 'ruler':
        setState(() {
          _rulerVisible = !_rulerVisible;
          if (_rulerVisible && _rulerCenter == null) {
            _rulerCenter = Offset(_viewport.width / 2, _viewport.height / 2);
          }
        });
      case 'calculator':
        _openCalculatorWindow();
      case 'compass':
        setState(() => _compassVisible = !_compassVisible);
      case 'protractor':
        setState(() => _protractorVisible = !_protractorVisible);
      case 'triangleRuler':
        setState(() => _triangleVisible = !_triangleVisible);
      case 'mathEditor':
        await _insertMath();
      case 'record':
        await _toggleRecording();
      case 'displayMode':
        await _displayModeSheet();
      case 'layers':
        await _layersSheet();
      case 'smartEraser':
        await _smartEraserSheet();
      case 'smartMargin':
        await _smartMarginSheet();
      case 'partialTemplate':
        await _partialTemplateSheet();
      case 'customPaper':
        await _customPaperMaker();
      case 'problems':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ProblemScreen()),
        );
      case 'registerProblem':
        await _registerProblemFromSelection();
      case 'clipProblem':
        await _clipProblemFromPdf();
      case 'pdfEdit':
        await _pdfEditSheet();
      case 'addObject':
        await _addObjectMenu();
      case 'subjectTools':
        await _toolPickerSheet();
      case 'advancedEdit':
        await _advancedEditSheet();
      case 'beautifyPage':
        await _beautifyDialog(wholePage: true);
      case 'inkModels':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const MlKitModelsScreen()),
        );
      case 'operability':
        await _operabilitySheet();
      case 'pencilkit':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PencilKitScreen()),
        );
    }
  }

  void _showPageText() {
    final text = _page.pdfText.trim();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${_pageIndex + 1}ページ目の本文'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: SelectableText(
              text.isEmpty ? 'このページには抽出できる本文がありません。' : text,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('閉じる'),
          ),
        ],
      ),
    );
  }

  Future<void> _pdfSearch() async {
    final note = _note;
    if (note == null) return;
    final controller = TextEditingController();
    var results = <(int, String)>[];
    var searched = false;
    final jumpTo = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('PDF内検索'),
          content: SizedBox(
            width: 560,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: '検索する言葉',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => setLocal(() {
                    searched = true;
                    results = _searchPdfText(note, controller.text);
                  }),
                ),
                const SizedBox(height: 8),
                if (searched && results.isEmpty) const Text('見つかりませんでした'),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: results.length,
                    itemBuilder: (_, i) => ListTile(
                      dense: true,
                      title: Text('${results[i].$1 + 1}ページ'),
                      subtitle: Text(
                        results[i].$2,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.pop(ctx, results[i].$1),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('閉じる'),
            ),
            FilledButton(
              onPressed: () => setLocal(() {
                searched = true;
                results = _searchPdfText(note, controller.text);
              }),
              child: const Text('検索'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (jumpTo != null && mounted) {
      setState(() {
        _pageIndex = jumpTo;
        _fitPending = true;
      });
    }
  }

  List<(int, String)> _searchPdfText(Note note, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];
    final out = <(int, String)>[];
    for (var i = 0; i < note.pages.length; i++) {
      final text = note.pages[i].pdfText;
      final idx = text.toLowerCase().indexOf(q);
      if (idx < 0) continue;
      final start = (idx - 30).clamp(0, text.length);
      final end = (idx + q.length + 30).clamp(0, text.length);
      out.add((i, text.substring(start, end).replaceAll('\n', ' ')));
    }
    return out;
  }

  /// Calculator as a floating window; 「ページに貼る」 drops the
  /// result onto the page and keeps the window open.
  void _openCalculatorWindow() {
    _toolWindows.open(
      id: 'calculator',
      title: '計算機',
      icon: Icons.calculate_outlined,
      initialSize: const Size(340, 520),
      builder: (_) => Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(12),
          child: CalculatorView(onPaste: _pasteCalcResult),
        ),
      ),
    );
  }

  void _pasteCalcResult(String text) {
    if (!mounted) return;
    _history.push(_page.strokes, texts: _page.texts);
    final center = _viewport == Size.zero
        ? const Offset(80, 80)
        : (Offset(_viewport.width / 2, _viewport.height / 2) - _offset) /
              _scale;
    _page.texts.add(
      TextItem(
        x: center.dx.clamp(0, _page.canvasWidth - 60),
        y: center.dy.clamp(0, _page.canvasHeight - 40),
        text: text,
        size: 22,
        colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
      ),
    );
    setState(() {});
    _changed();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('計算結果をページに貼りました')));
  }

  /// ChatGPT as a floating window over the note (in-app WebView;
  /// Windows uses WebView2). The note text is copied for pasting.
  void _openChatGptWindow() {
    final prompt = _chatGptPrompt();
    _toolWindows.open(
      id: 'chatgpt',
      title: 'ChatGPT',
      icon: Icons.chat_bubble_outline,
      initialSize: const Size(520, 640),
      // Platform views do not follow Transform scaling reliably.
      zoomable: false,
      builder: (_) => ChatGptView(initialPrompt: prompt),
    );
    // Re-opening an existing window should refresh the copied prompt.
    if (prompt.trim().isNotEmpty) {
      Clipboard.setData(ClipboardData(text: prompt));
    }
  }

  /// The single entry point for every tool: searchable picker sheet;
  /// the chosen tool opens as a floating window on the note.
  Future<void> _toolPickerSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.82,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'ツール',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const Text(
                      '選ぶとノート上にウィンドウで開きます',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    IconButton(
                      tooltip: '閉じる',
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ToolPickerView(
                  compact: true,
                  onOpen: (e) {
                    Navigator.pop(ctx);
                    _openToolWindow(e);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Open a catalog tool as a floating window on the note.
  void _openToolWindow(ToolEntry e) {
    ref
        .read(libraryProvider.notifier)
        .mutate((l) => l.settings.touchRecentTool(e.id));
    switch (e.action) {
      case 'calculator':
        _openCalculatorWindow();
        return;
      case 'chatgpt':
        _openChatGptWindow();
        return;
      case 'spell':
        showTextToolsDialog(context, initialText: '');
        return;
    }
    // Specialist tools that can insert their result into the note.
    final kind = _specialistKindFor(e.id);
    if (kind != null) {
      _openSpecialistTool(kind);
      return;
    }
    final Widget? screen = switch (e.action) {
      'math-drill' => const MathDrillScreen(),
      'ocr-cards' => const OcrCardsScreen(),
      'ink-models' => const MlKitModelsScreen(),
      _ => e.action == null ? null : buildSubjectTool(e.action!),
    };
    if (screen != null) {
      _toolWindows.open(
        id: e.id,
        title: e.name,
        icon: e.icon,
        builder: (_) => screen,
      );
      return;
    }
    if (e.tabIndex != null) {
      final tabScreen = switch (e.tabIndex) {
        1 => const FlashcardsScreen(),
        2 => const TimerScreen(),
        3 => const AlarmScreen(),
        4 => const RecordingScreen(),
        5 => const ExamScreen(),
        6 => const AnalyticsScreen(),
        7 => const ProblemScreen(),
        8 => const WorkbookScreen(),
        _ => null,
      };
      if (tabScreen != null) {
        _toolWindows.open(
          id: e.id,
          title: e.name,
          icon: e.icon,
          builder: (_) => tabScreen,
        );
        return;
      }
    }
    if (e.hint != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.hint!)));
    }
  }

  /// Catalog id → specialist DynamicObject kind (insertable tools).
  String? _specialistKindFor(String id) => switch (id) {
    'function-graph' => 'graph',
    'stats-graph' => 'stats',
    'periodic' => 'periodic',
    'sheet' => 'sheet',
    'physics' => 'force',
    'motion-graph' => 'motion',
    'physics-formula' => 'physics',
    'circuit' => 'circuit',
    'wave' => 'wave',
    'punnett' => 'punnett',
    'food-chain' => 'foodchain',
    'strata' => 'strata',
    'solar-system' => 'solar',
    'moon-phase' => 'moon',
    'timeline' => 'timeline',
    'relation' => 'relation',
    'prefecture-map' => 'map',
    'music-staff' => 'music',
    'chord' => 'chord',
    'vertical-text' => 'vertical',
    'ruby-text' => 'ruby',
    'flowchart' => 'flowchart',
    'mindmap' => 'mindmap',
    'truth-table' => 'truthtable',
    'population-pyramid' => 'pyramid',
    'supply-demand' => 'supplydemand',
    _ => null,
  };

  Future<void> _marginSheet() async {
    final page = _page;
    var l = page.marginLeft, r = page.marginRight;
    var t = page.marginTop, b = page.marginBottom;
    var paper = page.marginPaper;
    var applyAll = false;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          Widget slider(String label, double v, ValueChanged<double> on) => Row(
            children: [
              SizedBox(width: 64, child: Text(label)),
              Expanded(
                child: Slider(
                  value: v,
                  min: 0,
                  max: 700,
                  divisions: 70,
                  onChanged: on,
                ),
              ),
              SizedBox(width: 52, child: Text('${v.round()}pt')),
            ],
          );
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '教材の余白（書き込みスペース）',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '元のPDFは変更せず、ページのキャンバス自体を広げます。余白にも手書き・テキスト・画像を置けます。',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.tonal(
                        onPressed: () => setLocal(() => r = 420),
                        child: const Text('右に広く追加'),
                      ),
                      FilledButton.tonal(
                        onPressed: () => setLocal(() => r = 260),
                        child: const Text('右に少し追加'),
                      ),
                      FilledButton.tonal(
                        onPressed: () => setLocal(() {
                          l = r = t = b = 0;
                        }),
                        child: const Text('余白をなくす'),
                      ),
                    ],
                  ),
                  slider('右余白', r, (v) => setLocal(() => r = v)),
                  slider('左余白', l, (v) => setLocal(() => l = v)),
                  slider('上余白', t, (v) => setLocal(() => t = v)),
                  slider('下余白', b, (v) => setLocal(() => b = v)),
                  Row(
                    children: [
                      const Text('余白の用紙'),
                      const SizedBox(width: 12),
                      DropdownButton<PaperTemplate>(
                        value: paper,
                        items: PaperTemplate.values
                            .map(
                              (p) => DropdownMenuItem(
                                value: p,
                                child: Text(p.label),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setLocal(() => paper = v ?? paper),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    title: const Text('全ページに適用'),
                    value: applyAll,
                    onChanged: (v) => setLocal(() => applyAll = v),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('キャンセル'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('適用'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (ok != true) return;
    final targets = applyAll ? _note!.pages : [page];
    for (final p in targets) {
      // Shift existing ink so it stays glued to the material when the
      // left/top margin changes.
      final dx = l - p.marginLeft;
      final dy = t - p.marginTop;
      if (dx != 0 || dy != 0) {
        for (var i = 0; i < p.strokes.length; i++) {
          final s = p.strokes[i];
          p.strokes[i] = Stroke(
            id: s.id,
            pen: s.pen,
            colorValue: s.colorValue,
            width: s.width,
            shape: s.shape,
            points: s.points
                .map(
                  (pt) => InkPoint(
                    pt.x + dx,
                    pt.y + dy,
                    pressure: pt.pressure,
                    tilt: pt.tilt,
                    t: pt.t,
                  ),
                )
                .toList(),
          );
        }
        for (final tx in p.texts) {
          tx.x += dx;
          tx.y += dy;
        }
        for (final im in p.images) {
          im.x += dx;
          im.y += dy;
        }
      }
      p
        ..marginLeft = l
        ..marginRight = r
        ..marginTop = t
        ..marginBottom = b
        ..marginPaper = paper;
    }
    setState(() => _fitPending = true);
    _changed();
  }

  /// Enlarge the writable canvas. Existing ink/text/images stay put;
  /// the page only ever grows (never clips content). For PDF pages the
  /// right/bottom margins grow instead.
  Future<void> _paperSizeSheet() async {
    const sizes = <(String, double, double)>[
      ('A4', 595, 842),
      ('A4大きめ', 720, 1018),
      ('A3', 842, 1191),
      ('特大（A2）', 1191, 1684),
      ('横長', 1191, 842),
      ('縦長', 842, 1684),
      ('正方形・大', 1100, 1100),
    ];
    var applyAll = false;
    final picked = await showModalBottomSheet<(double, double)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '紙のサイズ（書ける範囲を広げる）',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '現在: ${_page.canvasWidth.round()} × '
                    '${_page.canvasHeight.round()}（書いた内容はそのまま残ります）',
                    style: const TextStyle(color: Colors.grey),
                  ),
                ),
              ),
              SwitchListTile(
                title: const Text('全ページに適用'),
                value: applyAll,
                onChanged: (v) => setLocal(() => applyAll = v),
              ),
              for (final (label, w, h) in sizes)
                ListTile(
                  leading: const Icon(Icons.crop_free),
                  title: Text(label),
                  subtitle: Text('${w.round()} × ${h.round()}'),
                  onTap: () => Navigator.pop(ctx, (w, h)),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final (tw, th) = picked;
    for (final pg in applyAll ? _note!.pages : [_page]) {
      if (pg.isPdf) {
        pg.marginRight += math.max(0, tw - pg.canvasWidth);
        pg.marginBottom += math.max(0, th - pg.canvasHeight);
      } else {
        // Keep at least the existing content bounds so nothing is cut off.
        var needW = tw, needH = th;
        for (final st in pg.strokes) {
          needW = math.max(needW, st.bounds.right + 40);
          needH = math.max(needH, st.bounds.bottom + 40);
        }
        for (final t in pg.texts) {
          needW = math.max(needW, t.x + 240);
          needH = math.max(needH, t.y + t.size * 2);
        }
        for (final im in pg.images) {
          needW = math.max(needW, im.x + im.width + 20);
          needH = math.max(needH, im.y + im.height + 20);
        }
        pg.width = math.max(pg.width, needW);
        pg.height = math.max(pg.height, needH);
      }
    }
    setState(() => _fitPending = true);
    _changed();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '紙を ${_page.canvasWidth.round()} × ${_page.canvasHeight.round()} に広げました',
        ),
      ),
    );
  }

  /// Copied paper settings (用紙設定のコピー/貼り付け), session-wide.
  static PaperSettings? _copiedPaper;

  /// Full paper settings: subject-folded picker with search/favorites/
  /// recents, spacing, line width, inset, colors, apply scope
  /// (this page / range / all), size+orientation with keep-or-fit,
  /// copy/paste, save as custom paper, set as note default.
  Future<void> _paperSheet() async {
    final note = _note!;
    final page = _page;
    var settings = PaperSettings.fromPage(page);
    // Scope: 0=this page, 1=range, 2=all pages.
    var scope = 0;
    var rangeFrom = _pageIndex + 1;
    var rangeTo = _pageIndex + 1;
    var fitContent = false;
    var sizeChanged = false;

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.92,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '用紙設定',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  if (page.isPdf)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'PDFページでは余白部分の用紙が変わります（教材はそのまま）',
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: 12),
                  PaperPicker(
                    selected: settings.paper,
                    paperColorValue: settings.paperColorValue,
                    lineColorValue: settings.lineColorValue,
                    spacing: settings.spacing,
                    onPick: (pick) => setLocal(() {
                      settings = pick.toSettings(settings);
                    }),
                  ),
                  const SizedBox(height: 12),
                  const Text('罫線の間隔'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (label, value) in spacingPresets)
                        ChoiceChip(
                          label: Text('$label ${value.round()}'),
                          selected: settings.spacing == value,
                          onSelected: (_) =>
                              setLocal(() => settings.spacing = value),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      const SizedBox(width: 76, child: Text('細かく調整')),
                      Expanded(
                        child: Slider(
                          value: settings.spacing.clamp(14, 80),
                          min: 14,
                          max: 80,
                          onChanged: (v) =>
                              setLocal(() => settings.spacing = v),
                        ),
                      ),
                      Text('${settings.spacing.round()}'),
                    ],
                  ),
                  Row(
                    children: [
                      const SizedBox(width: 76, child: Text('罫線の太さ')),
                      Expanded(
                        child: Slider(
                          value: settings.lineWidth.clamp(0.4, 3),
                          min: 0.4,
                          max: 3,
                          onChanged: (v) =>
                              setLocal(() => settings.lineWidth = v),
                        ),
                      ),
                      Text(settings.lineWidth.toStringAsFixed(1)),
                    ],
                  ),
                  Row(
                    children: [
                      const SizedBox(width: 76, child: Text('用紙の余白')),
                      Expanded(
                        child: Slider(
                          value: settings.inset.clamp(0, 90),
                          min: 0,
                          max: 90,
                          onChanged: (v) => setLocal(() => settings.inset = v),
                        ),
                      ),
                      Text('${settings.inset.round()}'),
                    ],
                  ),
                  Row(
                    children: [
                      const Text('用紙の色'),
                      const SizedBox(width: 12),
                      for (final c in const [
                        0xFFFFFFFF,
                        0xFFFFF8E7,
                        0xFFF2F7EE,
                        0xFFEFF4FB,
                        0xFFFFF0F5,
                        0xFF2A2D34,
                      ])
                        GestureDetector(
                          onTap: () =>
                              setLocal(() => settings.paperColorValue = c),
                          child: Container(
                            width: 30,
                            height: 30,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: Color(c),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: settings.paperColorValue == c
                                    ? const Color(0xFF4C7DD9)
                                    : Colors.grey.shade400,
                                width: settings.paperColorValue == c ? 3 : 1,
                              ),
                            ),
                          ),
                        ),
                      IconButton(
                        tooltip: '自由な色',
                        icon: const Icon(Icons.palette_outlined),
                        onPressed: () async {
                          final picked = await showColorPalette(
                            ctx,
                            title: '用紙の色',
                            current: settings.paperColorValue,
                          );
                          if (picked != null) {
                            setLocal(() => settings.paperColorValue = picked);
                          }
                        },
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Text('罫線の色'),
                      const SizedBox(width: 12),
                      for (final c in const [
                        0xFFB9C8E8,
                        0xFF9DB8DD,
                        0xFFB8D8B8,
                        0xFFF0C8C8,
                        0xFFD8C9A3,
                        0xFF555555,
                      ])
                        GestureDetector(
                          onTap: () =>
                              setLocal(() => settings.lineColorValue = c),
                          child: Container(
                            width: 30,
                            height: 30,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: Color(c),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: settings.lineColorValue == c
                                    ? const Color(0xFF4C7DD9)
                                    : Colors.grey.shade400,
                                width: settings.lineColorValue == c ? 3 : 1,
                              ),
                            ),
                          ),
                        ),
                      IconButton(
                        tooltip: '自由な色',
                        icon: const Icon(Icons.palette_outlined),
                        onPressed: () async {
                          final picked = await showColorPalette(
                            ctx,
                            title: '罫線の色',
                            current: settings.lineColorValue,
                          );
                          if (picked != null) {
                            setLocal(() => settings.lineColorValue = picked);
                          }
                        },
                      ),
                    ],
                  ),
                  if (!page.isPdf) ...[
                    const SizedBox(height: 8),
                    const Text('用紙サイズ・向き'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (label, w, h) in const [
                          ('A5', 420.0, 595.0),
                          ('B5', 516.0, 729.0),
                          ('A4', 595.0, 842.0),
                          ('A4大きめ', 720.0, 1018.0),
                          ('A3', 842.0, 1191.0),
                          ('特大', 1191.0, 1684.0),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected:
                                settings.width == w && settings.height == h,
                            onSelected: (_) => setLocal(() {
                              settings.width = w;
                              settings.height = h;
                              sizeChanged = w != page.width || h != page.height;
                            }),
                          ),
                        ActionChip(
                          avatar: const Icon(Icons.swap_horiz, size: 16),
                          label: const Text('縦横を入れ替え'),
                          onPressed: () => setLocal(() {
                            final tmp = settings.width;
                            settings.width = settings.height;
                            settings.height = tmp;
                            sizeChanged = true;
                          }),
                        ),
                      ],
                    ),
                    if (sizeChanged)
                      RadioGroup<bool>(
                        groupValue: fitContent,
                        onChanged: (v) =>
                            setLocal(() => fitContent = v ?? false),
                        child: const Column(
                          children: [
                            RadioListTile<bool>(
                              value: false,
                              title: Text('書いた内容の配置を保持する'),
                              dense: true,
                            ),
                            RadioListTile<bool>(
                              value: true,
                              title: Text('ページに合わせて拡大・縮小する'),
                              dense: true,
                            ),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 8),
                  const Text('適用範囲'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('このページ'),
                        selected: scope == 0,
                        onSelected: (_) => setLocal(() => scope = 0),
                      ),
                      ChoiceChip(
                        label: const Text('範囲を指定'),
                        selected: scope == 1,
                        onSelected: (_) => setLocal(() => scope = 1),
                      ),
                      ChoiceChip(
                        label: const Text('全ページ'),
                        selected: scope == 2,
                        onSelected: (_) => setLocal(() => scope = 2),
                      ),
                    ],
                  ),
                  if (scope == 1)
                    Row(
                      children: [
                        const Text('ページ '),
                        SizedBox(
                          width: 64,
                          child: TextFormField(
                            initialValue: '$rangeFrom',
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(isDense: true),
                            onChanged: (v) =>
                                rangeFrom = int.tryParse(v) ?? rangeFrom,
                          ),
                        ),
                        const Text(' 〜 '),
                        SizedBox(
                          width: 64,
                          child: TextFormField(
                            initialValue: '$rangeTo',
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(isDense: true),
                            onChanged: (v) =>
                                rangeTo = int.tryParse(v) ?? rangeTo,
                          ),
                        ),
                        Text(' / 全${note.pages.length}ページ'),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        icon: const Icon(Icons.copy_outlined, size: 18),
                        label: const Text('設定をコピー'),
                        onPressed: () {
                          _copiedPaper = settings.copy();
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('用紙設定をコピーしました')),
                          );
                        },
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.paste_outlined, size: 18),
                        label: const Text('設定を貼り付け'),
                        onPressed: _copiedPaper == null
                            ? null
                            : () => setLocal(
                                () => settings = _copiedPaper!.copy(),
                              ),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                        label: const Text('カスタム用紙として保存'),
                        onPressed: () => _saveCustomPaper(ctx, settings),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.note_alt_outlined, size: 18),
                        label: const Text('このノートのデフォルトにする'),
                        onPressed: () {
                          note.defaultPaperSettings = settings.copy();
                          _changed();
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('新規ページのデフォルト用紙にしました')),
                          );
                        },
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('キャンセル'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('適用'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final targets = switch (scope) {
      2 => note.pages,
      1 => [
        for (
          var i = math.max(1, math.min(rangeFrom, rangeTo));
          i <= math.min(note.pages.length, math.max(rangeFrom, rangeTo));
          i++
        )
          note.pages[i - 1],
      ],
      _ => [page],
    };
    for (final p in targets) {
      settings.applyTo(p, fitContent: fitContent);
    }
    if (settings.paper == PaperTemplate.manuscript && targets.length > 1) {
      // Bulk-converted sheets become one flowing composition; keep the
      // first non-empty text so nothing is lost.
      final groupId = targets.first.manuscriptGroupId ?? newId();
      final text = targets
          .map((p) => p.manuscriptText)
          .firstWhere((t) => t.isNotEmpty, orElse: () => '');
      for (final p in targets) {
        if (!p.isManuscript) continue;
        p.manuscriptGroupId = groupId;
        p.manuscriptText = text;
      }
      _msSyncIndices(_msGroup(note, targets.first));
    }
    ref
        .read(libraryProvider.notifier)
        .mutate((l) => l.settings.touchRecentPaper(settings.paper));
    setState(() => _fitPending = true);
    _changed();
  }

  Future<void> _saveCustomPaper(
    BuildContext ctx,
    PaperSettings settings,
  ) async {
    final controller = TextEditingController(
      text: '${settings.paper.label}（カスタム）',
    );
    final name = await showDialog<String>(
      context: ctx,
      builder: (dctx) => AlertDialog(
        title: const Text('カスタム用紙として保存'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: '名前'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dctx, controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    ref
        .read(libraryProvider.notifier)
        .mutate(
          (l) => l.settings.savedPapers.add(
            SavedPaper(name: name, settings: settings.copy()),
          ),
        );
    if (ctx.mounted) {
      ScaffoldMessenger.of(ctx)
          .showSnackBar(SnackBar(content: Text('「$name」を保存しました')));
    }
  }

  /// Add a page: same as previous / note default / pick from list.
  Future<void> _addPageSheet() async {
    final note = _note!;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.content_copy_outlined),
              title: const Text('前のページと同じ用紙'),
              onTap: () => Navigator.pop(ctx, 'same'),
            ),
            ListTile(
              leading: const Icon(Icons.note_alt_outlined),
              title: const Text('ノートのデフォルト用紙'),
              subtitle: Text(
                note.defaultPaperSettings?.paper.label ?? '未設定（前のページと同じ）',
              ),
              onTap: () => Navigator.pop(ctx, 'default'),
            ),
            ListTile(
              leading: const Icon(Icons.grid_view_outlined),
              title: const Text('用紙を選んで追加'),
              onTap: () => Navigator.pop(ctx, 'pick'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    PaperSettings? picked;
    if (action == 'pick') {
      picked = await _pickPaperForNewPage();
      if (picked == null || !mounted) return;
    }
    final cur = _page;
    final settings =
        picked ??
        (action == 'default' && note.defaultPaperSettings != null
            ? note.defaultPaperSettings!.copy()
            : PaperSettings.fromPage(cur));
    final newPage = settings.newPage();
    if (action == 'same' && cur.isManuscript && newPage.isManuscript) {
      // Extend the same composition: inherit group, text and settings.
      _msEnsureGroup(cur);
      newPage.manuscriptGroupId = cur.manuscriptGroupId;
      newPage.manuscriptText = cur.manuscriptText;
      newPage.manuscriptSettings = cur.manuscript.copy();
    }
    note.pages.insert(_pageIndex + 1, newPage);
    if (newPage.isManuscript) {
      _msEnsureGroup(newPage);
      _msSyncIndices(_msGroup(note, newPage));
    }
    ref
        .read(libraryProvider.notifier)
        .mutate((l) => l.settings.touchRecentPaper(settings.paper));
    setState(() {
      _pageIndex++;
      _fitPending = true;
      _selected.clear();
      _history.clear();
    });
    _changed();
  }

  Future<PaperSettings?> _pickPaperForNewPage() async {
    var settings = PaperSettings.fromPage(_page);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.9,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '新しいページの用紙',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  PaperPicker(
                    selected: settings.paper,
                    paperColorValue: settings.paperColorValue,
                    lineColorValue: settings.lineColorValue,
                    spacing: settings.spacing,
                    onPick: (pick) =>
                        setLocal(() => settings = pick.toSettings(settings)),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('キャンセル'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('この用紙で追加'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return ok == true ? settings : null;
  }

  Future<void> _insertImage() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final path = files.first.path;
    if (path == null) return;
    await _insertImageFile(path);
  }

  Future<void> _insertImageFromCamera() async {
    final shot = await ImagePicker().pickImage(source: ImageSource.camera);
    if (shot == null) return;
    await _insertImageFile(shot.path);
  }

  /// Insert an image file (picker / camera / drag & drop) on the page.
  Future<void> _insertImageFile(String path) async {
    final storage = ref.read(storageProvider);
    final stored = await storage.importFile(path, 'images');
    final page = _page;
    page.images.add(
      ImageItem(
        path: stored,
        x: page.canvasWidth * 0.25,
        y: page.canvasHeight * 0.25,
        width: page.canvasWidth * 0.4,
        height: page.canvasWidth * 0.3,
      ),
    );
    setState(() => _tool = Tool.pan);
    _changed();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('画像を挿入しました。移動ツールでドラッグ、長押しで調整できます')),
      );
    }
  }

  Future<void> _imageMenu(ImageItem img) async {
    var w = img.width;
    var opacity = img.opacity;
    var rotation = img.rotation;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '画像の調整',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Row(
                  children: [
                    const SizedBox(width: 64, child: Text('大きさ')),
                    Expanded(
                      child: Slider(
                        value: w,
                        min: 60,
                        max: 900,
                        onChanged: (v) => setLocal(() {
                          img.height *= v / img.width;
                          img.width = v;
                          w = v;
                        }),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(width: 64, child: Text('透明度')),
                    Expanded(
                      child: Slider(
                        value: opacity,
                        min: 0.15,
                        max: 1,
                        onChanged: (v) => setLocal(() {
                          opacity = v;
                          img.opacity = v;
                        }),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(width: 64, child: Text('回転')),
                    Expanded(
                      child: Slider(
                        value: rotation,
                        min: -math.pi,
                        max: math.pi,
                        onChanged: (v) => setLocal(() {
                          rotation = v;
                          img.rotation = v;
                        }),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(width: 64, child: Text('切り抜き')),
                    Expanded(
                      child: Slider(
                        value: img.cropLeft,
                        min: 0,
                        max: 0.45,
                        onChanged: (v) => setLocal(() {
                          img.cropLeft = v;
                          img.cropRight = v;
                        }),
                      ),
                    ),
                    const Text('左右'),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(width: 64),
                    Expanded(
                      child: Slider(
                        value: img.cropTop,
                        min: 0,
                        max: 0.45,
                        onChanged: (v) => setLocal(() {
                          img.cropTop = v;
                          img.cropBottom = v;
                        }),
                      ),
                    ),
                    const Text('上下'),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(width: 64, child: Text('明るさ')),
                    Expanded(
                      child: Slider(
                        value: img.brightness,
                        min: -0.6,
                        max: 0.6,
                        onChanged: (v) => setLocal(() => img.brightness = v),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(width: 64, child: Text('コントラスト')),
                    Expanded(
                      child: Slider(
                        value: img.contrast,
                        min: 0.4,
                        max: 2,
                        onChanged: (v) => setLocal(() => img.contrast = v),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    FilterChip(
                      label: const Text('白黒'),
                      selected: img.grayscale,
                      onSelected: (v) => setLocal(() => img.grayscale = v),
                    ),
                    FilterChip(
                      label: const Text('色反転'),
                      selected: img.invert,
                      onSelected: (v) => setLocal(() => img.invert = v),
                    ),
                    FilterChip(
                      label: const Text('背景透明化'),
                      selected: img.transparentBg,
                      onSelected: (v) => setLocal(() => img.transparentBg = v),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, 'delete'),
                      child: const Text('削除'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, 'ok'),
                      child: const Text('完了'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (action == 'delete') _page.images.remove(img);
    setState(() {});
    _changed();
  }

  Future<void> _createCard() async {
    final note = _note!;
    final front = TextEditingController();
    final back = TextEditingController(
      text: _page.texts.map((t) => t.text).join('\n'),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('暗記カードを作成'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: front,
              autofocus: true,
              decoration: const InputDecoration(labelText: '表面（問題）'),
            ),
            TextField(
              controller: back,
              maxLines: 3,
              decoration: const InputDecoration(labelText: '裏面（答え）'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('追加'),
          ),
        ],
      ),
    );
    if (ok == true && front.text.trim().isNotEmpty) {
      ref.read(libraryProvider.notifier).mutate((lib) {
        lib.cards.add(
          Flashcard(
            front: front.text.trim(),
            back: back.text.trim(),
            subject: note.subject,
            deck: note.title,
          ),
        );
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('暗記カードに追加しました')));
      }
    }
  }

  Future<void> _exportPdf() async {
    final note = _note!;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('PDFを作成中…'),
          ],
        ),
      ),
    );
    try {
      final file = await PdfService.exportNote(note, ref.read(storageProvider));
      if (mounted) Navigator.pop(context);
      await PdfService.shareFile(file, note.title);
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('書き出しに失敗しました: $e')));
      }
    }
  }

  // ---- Lasso transform ----
  void _transformSelection(double scale, double angle) {
    final sel = _page.strokes.where((s) => _selected.contains(s.id)).toList();
    if (sel.isEmpty) return;
    var l = double.infinity, t = double.infinity;
    var r = -double.infinity, b = -double.infinity;
    for (final s in sel) {
      final bd = s.bounds;
      l = math.min(l, bd.left);
      t = math.min(t, bd.top);
      r = math.max(r, bd.right);
      b = math.max(b, bd.bottom);
    }
    final cx = (l + r) / 2, cy = (t + b) / 2;
    final cosA = math.cos(angle), sinA = math.sin(angle);
    _history.push(_page.strokes, texts: _page.texts);
    for (var i = 0; i < _page.strokes.length; i++) {
      final s = _page.strokes[i];
      if (!_selected.contains(s.id)) continue;
      _page.strokes[i] = Stroke(
        id: s.id,
        pen: s.pen,
        colorValue: s.colorValue,
        width: s.width * scale,
        shape: s.shape,
        recordingId: s.recordingId,
        recordingOffsetMs: s.recordingOffsetMs,
        points: s.points.map((pt) {
          final dx = (pt.x - cx) * scale, dy = (pt.y - cy) * scale;
          return InkPoint(
            cx + dx * cosA - dy * sinA,
            cy + dx * sinA + dy * cosA,
            pressure: pt.pressure,
            tilt: pt.tilt,
            t: pt.t,
          );
        }).toList(),
      );
    }
    _changed();
    setState(() {});
  }

  // ---- Mini study timer ----
  void _toggleMiniTimer() {
    if (_miniRunning) {
      _miniTimer?.cancel();
      final seconds = _miniSeconds;
      final started = _miniStartedAt ?? DateTime.now();
      setState(() {
        _miniRunning = false;
        _miniSeconds = 0;
      });
      if (seconds >= 5) {
        ref.read(libraryProvider.notifier).mutate((lib) {
          lib.sessions.add(
            StudySession(
              subject: _note?.subject ?? 'その他',
              startedAt: started,
              seconds: seconds,
            ),
          );
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('学習時間 ${_fmtElapsed(seconds)} を記録しました')),
        );
      }
      return;
    }
    _miniStartedAt = DateTime.now();
    setState(() {
      _miniRunning = true;
      _miniSeconds = 0;
    });
    _miniTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _miniSeconds++);
    });
  }

  // ---- Pen presets ----
  Future<void> _savePenPreset() async {
    final controller = TextEditingController(
      text: '${_pen.label} ${_width.toStringAsFixed(1)}',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ペンプリセットを保存'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: '名前'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (ok != true || controller.text.trim().isEmpty) return;
    ref.read(libraryProvider.notifier).mutate((lib) {
      lib.settings.penPresets.add(
        PenPreset(
          name: controller.text.trim(),
          pen: _pen,
          colorValue: _color,
          width: _width,
          opacity: _opacity,
        ),
      );
    });
    setState(() {});
  }

  Future<void> _deletePenPreset(PenPreset preset) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('「${preset.name}」を削除しますか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('削除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    ref.read(libraryProvider.notifier).mutate((lib) {
      lib.settings.penPresets.removeWhere((p) => p.id == preset.id);
    });
    setState(() {});
  }

  // ---- Red sheet hide color ----
  Future<void> _pickRedSheetColor() async {
    final settings = ref.read(libraryProvider)?.settings;
    if (settings == null) return;
    final picked = await showColorPalette(
      context,
      title: 'シートで隠す色',
      current: settings.redSheetColor,
    );
    if (picked == null) return;
    ref.read(libraryProvider.notifier).mutate((lib) {
      lib.settings.redSheetColor = picked;
    });
    setState(() {
      _redSheet = true;
      _revealed.clear();
    });
  }

  // ---- Recording-synced playback ----
  Future<void> _syncPlayMenu() async {
    final lib = ref.read(libraryProvider);
    final ids = <String>{
      for (final p in _note?.pages ?? const <NotePage>[])
        for (final s in p.strokes)
          if (s.recordingId != null) s.recordingId!,
    };
    final recs = (lib?.recordings ?? const <Recording>[])
        .where((r) => ids.contains(r.id))
        .toList();
    if (recs.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('このノートで録音しながら書いた記録がありません')));
      return;
    }
    final rec = await showModalBottomSheet<Recording>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('録音と同期再生'),
              subtitle: Text('再生に合わせて、書いた線が順に光ります'),
            ),
            for (final r in recs)
              ListTile(
                leading: const Icon(Icons.play_circle_outline),
                title: Text(r.title),
                subtitle: Text('${_fmtElapsed(r.seconds)}'),
                onTap: () => Navigator.pop(ctx, r),
              ),
          ],
        ),
      ),
    );
    if (rec != null) await _playSynced(rec.id, 0);
  }

  Future<void> _playSynced(String recordingId, int startMs) async {
    final lib = ref.read(libraryProvider);
    Recording? rec;
    for (final r in lib?.recordings ?? const <Recording>[]) {
      if (r.id == recordingId) rec = r;
    }
    if (rec == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('録音が見つかりません')));
      return;
    }
    await _syncSub?.cancel();
    _syncRecordingId = recordingId;
    _syncSub = _syncPlayer.onPositionChanged.listen((pos) {
      if (!mounted) return;
      final ms = pos.inMilliseconds;
      final hit = <String>{};
      for (final s in _page.strokes) {
        if (s.recordingId == _syncRecordingId &&
            s.recordingOffsetMs != null &&
            s.recordingOffsetMs! <= ms &&
            ms - s.recordingOffsetMs! < 4000) {
          hit.add(s.id);
        }
      }
      if (hit.length != _syncHighlighted.length ||
          !hit.containsAll(_syncHighlighted)) {
        _syncHighlighted
          ..clear()
          ..addAll(hit);
        _tick.value++;
      }
    });
    await _syncPlayer.play(DeviceFileSource(rec.path));
    if (startMs > 0) {
      await _syncPlayer.seek(Duration(milliseconds: startMs));
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('同期再生中: ${rec.title}'),
          action: SnackBarAction(
            label: '停止',
            onPressed: () {
              _syncRecordingId = null;
              _syncPlayer.stop();
              _syncHighlighted.clear();
              _tick.value++;
            },
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _toolWindows.dispose();
    widget.syncIn?.removeListener(_applySyncIn);
    _textLongPressTimer?.cancel();
    _recordTimer?.cancel();
    _miniTimer?.cancel();
    _syncSub?.cancel();
    _syncPlayerInstance?.dispose();
    _recorder.dispose();
    _hover.dispose();
    _msController.dispose();
    _msFocus.dispose();
    _tick.dispose();
    _liveTick.dispose();
    _notifier.saveNow();
    super.dispose();
  }
}

class _ThumbPainter extends CustomPainter {
  _ThumbPainter(this.page)
    : _signature =
          '${page.strokes.length}|${page.strokes.isEmpty ? '' : page.strokes.last.id}|'
          '${page.texts.length}|${page.paper}|${page.paperColorValue}|'
          '${page.manuscriptText.length}|${page.images.length}';
  final NotePage page;
  final String _signature;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(
      size.width / page.canvasWidth,
      size.height / page.canvasHeight,
    );
    // Actual paper background so thumbnails show the template.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, page.canvasWidth, page.canvasHeight),
      Paint()..color = Color(page.paperColorValue),
    );
    if (page.isPdf) {
      if (page.marginRight > 0) {
        paintPaper(
          canvas,
          Rect.fromLTWH(
            page.marginLeft + (page.pdfWidth ?? page.width),
            0,
            page.marginRight,
            page.canvasHeight,
          ),
          page.marginPaper,
          Color(page.lineColorValue),
          page.spacing,
          lineWidth: page.lineWidth,
        );
      }
      canvas.drawRect(
        Rect.fromLTWH(
          page.marginLeft,
          page.marginTop,
          page.pdfWidth ?? page.width,
          page.pdfHeight ?? page.height,
        ),
        Paint()..color = const Color(0xFFE3E7F0),
      );
    } else if (page.templateImagePath == null && page.templatePdfPath == null) {
      paintPaper(
        canvas,
        Rect.fromLTWH(0, 0, page.canvasWidth, page.canvasHeight),
        page.paper,
        Color(page.lineColorValue),
        page.spacing,
        lineWidth: page.lineWidth,
        inset: page.paperInset,
        manuscript: page.isManuscript ? page.manuscript : null,
      );
      if (page.isManuscript && page.manuscriptText.isNotEmpty) {
        paintManuscriptText(
          canvas,
          Size(page.canvasWidth, page.canvasHeight),
          page,
        );
      }
    }
    for (final s in page.strokes) {
      paintStroke(canvas, s);
    }
    for (final t in page.texts) {
      final tp = TextPainter(
        text: TextSpan(text: displayText(t), style: textItemStyle(t)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: page.canvasWidth - t.x);
      tp.paint(canvas, Offset(t.x, t.y));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThumbPainter old) =>
      !identical(page, old.page) || _signature != old._signature;
}

/// Wave preview for pen type cards. Drawn with the real stroke painter
/// (varying pressure and speed) so each pen's character is visible:
/// fountain/brush swell, pencil grains, highlighter bands, etc.
class _WavePainter extends CustomPainter {
  _WavePainter(this.color, this.pen);
  final Color color;
  final PenType pen;

  @override
  void paint(Canvas canvas, Size size) {
    final points = <InkPoint>[];
    for (var i = 0; i <= 60; i++) {
      final t = i / 60;
      points.add(
        InkPoint(
          8 + (size.width - 16) * t,
          size.height / 2 + math.sin(t * 6.28) * size.height * 0.26,
          // Pressure swells in the middle, light at both ends.
          pressure: 0.15 + 0.85 * math.sin(t * math.pi),
          t: i * 16,
        ),
      );
    }
    paintStroke(
      canvas,
      Stroke(
        pen: pen,
        colorValue:
            pen == PenType.highlighter && color == const Color(0xFF1A1A2E)
            ? 0xFFFFD93B
            : color.toARGB32(),
        width: pen == PenType.highlighter ? 3.2 : 3.4,
        points: points,
      ),
    );
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.color != color || old.pen != pen;
}

/// Magnified painter for the zoom writing window.
class _ZoomPainter extends CustomPainter {
  _ZoomPainter(this.page, this.rect, this.liveStroke);
  final NotePage page;
  final Rect rect;
  final Stroke? liveStroke;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / rect.width, size.height / rect.height);
    canvas.translate(-rect.left, -rect.top);
    PagePainter(
      page: page,
      liveStroke: liveStroke,
      visibleRect: rect,
    ).paint(canvas, Size(page.canvasWidth, page.canvasHeight));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ZoomPainter old) => true;
}

/// Minimap for the infinite canvas: content bounds + viewport frame.
class _MinimapPainter extends CustomPainter {
  _MinimapPainter(this.page, this.bounds, this.view, this.color);
  final NotePage page;
  final Rect bounds;
  final Rect view;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    Offset map(Offset o) => Offset(
      (o.dx - bounds.left) / bounds.width * size.width,
      (o.dy - bounds.top) / bounds.height * size.height,
    );
    final dot = Paint()..color = color.withValues(alpha: 0.55);
    for (final st in page.strokes) {
      final b = st.bounds;
      canvas.drawRect(
        Rect.fromPoints(
          map(Offset(b.left, b.top)),
          map(Offset(b.right, b.bottom)),
        ),
        dot,
      );
    }
    canvas.drawRect(
      Rect.fromPoints(map(view.topLeft), map(view.bottomRight)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(_MinimapPainter old) => true;
}

import 'dart:async';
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

import '../ink/ink_engine.dart';
import '../ink/viewport_transform.dart';
import '../models/models.dart';
import '../services/library_provider.dart';
import '../services/pdf_service.dart';
import '../services/pencilkit.dart';
import 'calculator.dart';
import 'chatgpt_screen.dart';
import 'color_palette.dart';
import 'paper_painter.dart';
import 'recording_actions.dart';
import 'ruler.dart';
import 'pencilkit_screen.dart';
import 'text_fonts.dart';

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
  const EditorScreen({super.key, required this.noteId});
  final String noteId;

  /// Session-wide open-note tabs (note ids, in open order).
  static final List<String> openTabs = [];
  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  late final LibraryNotifier _notifier;

  @override
  void initState() {
    super.initState();
    _notifier = ref.read(libraryProvider.notifier);
    if (!EditorScreen.openTabs.contains(widget.noteId)) {
      EditorScreen.openTabs.add(widget.noteId);
    }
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
  String? _rulerDragMode; // 'move' | 'rotate' | 'close'
  bool _rulerSnapped = false;

  Note? get _note => ref.read(libraryProvider.notifier).noteById(widget.noteId);
  NotePage get _page =>
      _note!.pages[_pageIndex.clamp(0, _note!.pages.length - 1)];

  void _changed() {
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
    final p = screenToCanvas(local, _offset, _scale);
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
    // Ruler handles consume the pointer before any tool logic.
    if (_rulerVisible && _viewport != Size.zero) {
      final g = _ruler;
      String? mode;
      if ((e.localPosition - g.closeHandle).distance < 26) {
        mode = 'close';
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
    final length = math.min(_viewport.width * 0.82, 680.0);
    return RulerGeometry(
      center: _rulerCenter ?? Offset(_viewport.width / 2, _viewport.height / 2),
      angle: _rulerAngle,
      length: length < 220 ? 220 : length,
    );
  }

  /// Snap a canvas point onto the ruler edge (screen-space projection).
  InkPoint _snapToRuler(InkPoint cp, PointerEvent e) {
    final screen = _offset + Offset(cp.x, cp.y) * _scale;
    final snapped = _ruler.projectOntoEdge(screen);
    final canvas = (snapped - _offset) / _scale;
    return InkPoint(canvas.dx, canvas.dy, pressure: cp.pressure, tilt: cp.tilt);
  }

  void _applyEraser(InkPoint cp) {
    final r = _eraserRadius / _scale;
    final result = _tool == Tool.eraser
        ? erasePartial(_page.strokes, cp, r)
        : eraseStrokes(_page.strokes, cp, r);
    _page.strokes
      ..clear()
      ..addAll(result);
    // Text boxes are erased whole when the eraser touches them, unless
    // protected via the long-press menu (erasable == false). The history
    // snapshot taken at eraser-down includes texts, so undo restores them.
    _page.texts.removeWhere(
      (t) => t.erasable && _textRect(t).inflate(r).contains(Offset(cp.x, cp.y)),
    );
    _page.masks.removeWhere(
      (m) => Rect.fromLTWH(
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

    if (_rulerDragMode != null && e.pointer == _activePointer) {
      setState(() {
        if (_rulerDragMode == 'move') {
          _rulerCenter = e.localPosition;
        } else if (_rulerDragMode == 'rotate') {
          final c = _ruler.center;
          _rulerAngle = math.atan2(
            e.localPosition.dy - c.dy,
            e.localPosition.dx - c.dx,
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
      final point = _rulerSnapped ? _snapToRuler(cp, e) : cp;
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
    if (_rulerDragMode != null) {
      _rulerDragMode = null;
      return;
    }
    if (_longPressFired) {
      _longPressFired = false;
      return;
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
        var pts = _tool == Tool.shape
            ? _livePoints!
            : smoothPoints(thinPoints(_livePoints!));
        var isShape = _tool == Tool.shape;
        final settings = ref.read(libraryProvider)?.settings ?? AppSettings();
        if (_tool == Tool.pen &&
            _pen != PenType.highlighter &&
            settings.shapeSnapEnabled) {
          final recognized = recognizeShape(_livePoints!);
          if (recognized != null) {
            pts = recognized;
            isShape = true;
          }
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
          _page.strokes.add(
            Stroke(
              pen: _pen,
              colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
              width: _width,
              points: pts,
              shape: isShape,
              recordingId: _recording ? _pendingRecordingId : null,
              recordingOffsetMs: _recording ? _recordElapsed * 1000 : null,
            ),
          );
        }
        _changed();
      }
      _liveStroke = null;
      _livePoints = null;
      _shapeStart = null;
      _rulerSnapped = false;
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
    final page = _page;
    final wide = MediaQuery.sizeOf(context).width >= 600;

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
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
                onPressed: _history.canUndo
                    ? () {
                        if (_applyUndo(page)) setState(() {});
                      }
                    : null,
              ),
              IconButton(
                tooltip: 'やり直す',
                icon: const Icon(Icons.redo),
                onPressed: _history.canRedo
                    ? () {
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
                    child: Text('ChatGPTを開く（ノート内容をコピー）'),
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
                  const PopupMenuItem(value: 'calculator', child: Text('計算機')),
                  PopupMenuItem(
                    value: 'record',
                    child: Text(_recording ? '録音を停止して保存' : '録音を開始'),
                  ),
                  if (PencilKit.isIOSPlatform)
                    const PopupMenuItem(
                      value: 'pencilkit',
                      child: Text('PencilKitキャンバスを開く'),
                    ),
                  const PopupMenuItem(
                    value: 'bookmark',
                    child: Text('このページにしおり'),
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
            child: Column(
              children: [
                if (EditorScreen.openTabs.length > 1) _tabBar(),
                _toolbar(wide),
                if (_recording) _recordingBar(),
                if (_selected.isNotEmpty) _selectionBar(),
                Expanded(
                  child: Row(
                    children: [
                      if (_sidebarOpen) _sidebar(note),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (ctx, constraints) {
                            _viewport = constraints.biggest;
                            if (_fitPending) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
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
                                              e.localPosition - before * _scale;
                                        });
                                      }
                                    },
                                    child: Stack(
                                      children: [
                                        Positioned(
                                          left: _offset.dx,
                                          top: _offset.dy,
                                          width: page.canvasWidth * _scale,
                                          height: page.canvasHeight * _scale,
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
                                                                    alpha: 0.22,
                                                                  ),
                                                              blurRadius:
                                                                  28 / _scale,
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
                                                          child: _pageSurface(
                                                            page,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    for (final img
                                                        in page.images)
                                                      Positioned(
                                                        left: img.x,
                                                        top: img.y,
                                                        width: img.width,
                                                        height: img.height,
                                                        child: GestureDetector(
                                                          onPanUpdate:
                                                              _tool == Tool.pan
                                                              ? (d) {
                                                                  img.x += d
                                                                      .delta
                                                                      .dx;
                                                                  img.y += d
                                                                      .delta
                                                                      .dy;
                                                                  _tick.value++;
                                                                }
                                                              : null,
                                                          onPanEnd: (_) =>
                                                              _changed(),
                                                          onLongPress: () =>
                                                              _imageMenu(img),
                                                          child: Opacity(
                                                            opacity:
                                                                img.opacity,
                                                            child: Transform.rotate(
                                                              angle:
                                                                  img.rotation,
                                                              child: ClipRect(
                                                                child: Align(
                                                                  alignment: Alignment(
                                                                    -1 +
                                                                        2 *
                                                                            img.cropLeft /
                                                                            (1 - img.cropLeft - img.cropRight).clamp(
                                                                              0.05,
                                                                              1,
                                                                            ),
                                                                    -1 +
                                                                        2 *
                                                                            img.cropTop /
                                                                            (1 - img.cropTop - img.cropBottom).clamp(
                                                                              0.05,
                                                                              1,
                                                                            ),
                                                                  ),
                                                                  widthFactor:
                                                                      (1 -
                                                                              img.cropLeft -
                                                                              img.cropRight)
                                                                          .clamp(
                                                                            0.05,
                                                                            1,
                                                                          ),
                                                                  heightFactor:
                                                                      (1 -
                                                                              img.cropTop -
                                                                              img.cropBottom)
                                                                          .clamp(
                                                                            0.05,
                                                                            1,
                                                                          ),
                                                                  child: Image.file(
                                                                    File(
                                                                      img.path,
                                                                    ),
                                                                    fit: BoxFit
                                                                        .cover,
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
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
                                          height: page.canvasHeight * _scale,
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
                                                    valueListenable: _liveTick,
                                                    builder: (ctx, _, _) =>
                                                        CustomPaint(
                                                          painter:
                                                              LiveInkPainter(
                                                                liveStroke:
                                                                    _liveStroke,
                                                                lassoPolygon:
                                                                    _lasso,
                                                              ),
                                                          size: Size.infinite,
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
                                                        _tool == Tool.shape ||
                                                        _tool == Tool.laser ||
                                                        _tool == Tool.eraser ||
                                                        _tool ==
                                                            Tool.strokeEraser);
                                                if (!showCircle) {
                                                  return const SizedBox.expand();
                                                }
                                                // While ruler-snapped the line is
                                                // drawn on the ruler edge, so the
                                                // circle sits there too.
                                                final center = _rulerSnapped
                                                    ? _ruler.projectOntoEdge(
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
                                                      left: center.dx - d / 2,
                                                      top: center.dy - d / 2,
                                                      child: Container(
                                                        width: d,
                                                        height: d,
                                                        decoration: BoxDecoration(
                                                          shape:
                                                              BoxShape.circle,
                                                          border: Border.all(
                                                            color: const Color(
                                                              0xFF4C7DD9,
                                                            ),
                                                            width: 1.5,
                                                          ),
                                                        ),
                                                        child: Center(
                                                          child: Container(
                                                            width: 2,
                                                            height: 2,
                                                            decoration:
                                                                const BoxDecoration(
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
                _pageBar(note),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pageSurface(NotePage page) {
    return ValueListenableBuilder<int>(
      valueListenable: _tick,
      builder: (ctx, _, _) {
        final hideColor =
            ref.read(libraryProvider)?.settings.redSheetColor ?? 0xFFE05252;
        // Static layer only: the live stroke is painted by
        // LiveInkPainter above, so drawing never repaints this surface.
        PagePainter make({ui.Image? pdf, ui.Image? tpl}) => PagePainter(
          page: page,
          pdfImage: pdf,
          templateImage: tpl,
          selectedStrokeIds: _selected,
          redSheet: _redSheet,
          revealedIds: _revealed,
          hideColorValue: hideColor,
          highlightedStrokeIds: _syncHighlighted,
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
        return RepaintBoundary(
          child: CustomPaint(painter: make(), size: Size.infinite),
        );
      },
    );
  }

  final Map<String, Future<ui.Image?>> _imageCache = {};
  Future<ui.Image?> _decodeImageFile(String path) {
    return _imageCache.putIfAbsent(path, () async {
      try {
        final bytes = await File(path).readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes);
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

  Widget _toolbar(bool wide) {
    Widget toolBtn(
      Tool t,
      IconData icon,
      String tip, {
      VoidCallback? onLongPress,
    }) {
      final selected = _tool == t;
      final scheme = Theme.of(context).colorScheme;
      return Tooltip(
        message: tip,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => setState(() => _tool = t),
          onLongPress: onLongPress,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 42,
            height: 42,
            margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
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
                        color: scheme.primary.withValues(alpha: 0.4),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              icon,
              size: 21,
              color: selected ? Colors.white : scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            toolBtn(Tool.pen, Icons.edit, 'ペン'),
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: _penSettingsSheet,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_pen.label, style: const TextStyle(fontSize: 13)),
                    const Icon(Icons.arrow_drop_down, size: 18),
                  ],
                ),
              ),
            ),
            toolBtn(Tool.eraser, Icons.auto_fix_off, '部分消しゴム'),
            toolBtn(Tool.strokeEraser, Icons.layers_clear, 'ストローク消しゴム'),
            toolBtn(Tool.lasso, Icons.gesture, '投げ縄選択'),
            toolBtn(
              Tool.shape,
              Icons.category_outlined,
              '図形（長押しで種類選択）',
              onLongPress: _shapeKindSheet,
            ),
            if (_tool == Tool.shape)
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
            if (_tool == Tool.shape && _shape == ShapeKind.polygon)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FilledButton.tonal(
                  onPressed: _polygonPoints.length >= 3 ? _finishPolygon : null,
                  child: Text('多角形を閉じる (${_polygonPoints.length}点)'),
                ),
              ),
            if (_tool == Tool.shape && _shape == ShapeKind.table) ...[
              Text(
                '行$_tableRows 列$_tableCols',
                style: const TextStyle(fontSize: 12),
              ),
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
            toolBtn(Tool.text, Icons.text_fields, 'テキスト'),
            toolBtn(Tool.mask, Icons.rectangle_outlined, '暗記マーカー（隠す範囲）'),
            toolBtn(Tool.laser, Icons.highlight, 'レーザーポインター'),
            toolBtn(Tool.pan, Icons.pan_tool_outlined, '移動'),
            Tooltip(
              message: _rulerVisible ? '定規を隠す' : '定規を表示',
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() {
                  _rulerVisible = !_rulerVisible;
                  if (_rulerVisible && _rulerCenter == null) {
                    _rulerCenter = Offset(
                      _viewport.width / 2,
                      _viewport.height / 2,
                    );
                  }
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 42,
                  height: 42,
                  margin: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _rulerVisible
                        ? Theme.of(context).colorScheme.primaryContainer
                        : null,
                  ),
                  child: Icon(
                    Icons.straighten,
                    size: 21,
                    color: _rulerVisible
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            Tooltip(
              message: '計算機',
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _openCalculator,
                child: Container(
                  width: 42,
                  height: 42,
                  margin: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 6,
                  ),
                  child: Icon(
                    Icons.calculate_outlined,
                    size: 21,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            Tooltip(
              message: _recording ? '録音を停止して保存' : '録音を開始',
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _toggleRecording,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 42,
                  height: 42,
                  margin: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _recording ? Colors.red : null,
                  ),
                  child: Icon(
                    _recording ? Icons.stop : Icons.mic_outlined,
                    size: 21,
                    color: _recording
                        ? Colors.white
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            Tooltip(
              message: _sidebarOpen ? 'ページ一覧を閉じる' : 'ページ一覧を開く',
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() => _sidebarOpen = !_sidebarOpen),
                child: Container(
                  width: 42,
                  height: 42,
                  margin: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 6,
                  ),
                  child: Icon(
                    Icons.view_sidebar_outlined,
                    size: 21,
                    color: _sidebarOpen
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            Tooltip(
              message: _miniRunning ? 'タイマーを止めて記録' : '学習タイマー開始',
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _toggleMiniTimer,
                child: Container(
                  height: 42,
                  margin: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 6,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: _miniRunning
                        ? Theme.of(context).colorScheme.primaryContainer
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _miniRunning
                            ? Icons.stop_circle_outlined
                            : Icons.timer_outlined,
                        size: 20,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      if (_miniSeconds > 0 || _miniRunning)
                        Text(
                          ' ${_fmtElapsed(_miniSeconds)}',
                          style: const TextStyle(fontSize: 13),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            for (final preset
                in ref.read(libraryProvider)?.settings.penPresets ??
                    const <PenPreset>[])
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
                    label: Text(
                      preset.name,
                      style: const TextStyle(fontSize: 12),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            Tooltip(
              message: '今のペンをプリセット保存',
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _savePenPreset,
                child: Container(
                  width: 42,
                  height: 42,
                  margin: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 6,
                  ),
                  child: Icon(
                    Icons.bookmark_add_outlined,
                    size: 21,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            const VerticalDivider(width: 16),
            for (final c in _keptColors())
              GestureDetector(
                onTap: () => setState(() {
                  _color = c;
                  if (_tool == Tool.eraser || _tool == Tool.strokeEraser) {
                    _tool = Tool.pen;
                  }
                }),
                child: Container(
                  width: _color == c ? 28 : 24,
                  height: _color == c ? 28 : 24,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _color == c
                          ? const Color(0xFF4C7DD9)
                          : Colors.grey.shade400,
                      width: _color == c ? 3 : 1,
                    ),
                  ),
                ),
              ),
            Tooltip(
              message: '色の一覧から選ぶ',
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _colorListSheet,
                child: Container(
                  width: 28,
                  height: 28,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.grey.shade500),
                  ),
                  child: const Icon(Icons.add, size: 18),
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Text('太さ', style: TextStyle(fontSize: 12)),
            SizedBox(
              width: 110,
              child: Slider(
                value: _tool == Tool.eraser || _tool == Tool.strokeEraser
                    ? _eraserRadius
                    : _width,
                min: 0.8,
                max: _tool == Tool.eraser || _tool == Tool.strokeEraser
                    ? 60
                    : 14,
                onChanged: (v) => setState(() {
                  if (_tool == Tool.eraser || _tool == Tool.strokeEraser) {
                    _eraserRadius = v;
                  } else {
                    _width = v;
                  }
                }),
              ),
            ),
            Text(
              '${(_scale * 100).round()}%',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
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
          IconButton(
            tooltip: '暗記カード化',
            icon: const Icon(Icons.style_outlined),
            onPressed: () => _createCard(),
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
              onPressed: () {
                final cur = _page;
                note.pages.insert(
                  _pageIndex + 1,
                  NotePage(
                    width: cur.width,
                    height: cur.height,
                    paper: cur.isPdf ? cur.marginPaper : cur.paper,
                    paperColorValue: cur.paperColorValue,
                    lineColorValue: cur.lineColorValue,
                    spacing: cur.spacing,
                  ),
                );
                setState(() {
                  _pageIndex++;
                  _fitPending = true;
                });
                _changed();
              },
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
      note.pages.insert(i + 1, note.pages[i].duplicate());
    } else if (action == 'bookmark') {
      note.pages[i].bookmarked = !note.pages[i].bookmarked;
    } else if (action == 'delete') {
      note.pages.removeAt(i);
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
      case 'bookmark':
        _page.bookmarked = !_page.bookmarked;
        setState(() {});
        _changed();
      case 'pdfSearch':
        await _pdfSearch();
      case 'pdfText':
        _showPageText();
      case 'chatgpt':
        await openChatGpt(context, prompt: _chatGptPrompt());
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
        await _openCalculator();
      case 'record':
        await _toggleRecording();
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

  Future<void> _openCalculator() async {
    final text = await showCalculatorDialog(context);
    if (text == null || !mounted) return;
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
    _changed();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('計算結果をページに貼りました')));
  }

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

  Future<void> _paperSheet() async {
    final page = _page;
    var paper = page.isPdf ? page.marginPaper : page.paper;
    var spacing = page.spacing;
    var paperColor = page.paperColorValue;
    var applyAll = false;
    CustomTemplate? template;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '用紙設定',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in PaperTemplate.values)
                      ChoiceChip(
                        label: Text(p.label),
                        selected: paper == p && template == null,
                        onSelected: (_) => setLocal(() {
                          paper = p;
                          template = null;
                        }),
                      ),
                    for (final t
                        in ref.read(libraryProvider)?.templates ??
                            const <CustomTemplate>[])
                      ChoiceChip(
                        avatar: Icon(
                          t.isPdf ? Icons.picture_as_pdf : Icons.image,
                          size: 16,
                        ),
                        label: Text(t.name),
                        selected: template?.id == t.id,
                        onSelected: (_) => setLocal(() => template = t),
                      ),
                  ],
                ),
                if ((ref.read(libraryProvider)?.templates ?? const []).isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      '独自テンプレートは設定画面から画像/PDFを登録できます',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('罫線の間隔（横罫線・方眼・ドット共通）'),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (label, value) in spacingPresets)
                      ChoiceChip(
                        label: Text('$label ${value.round()}'),
                        selected: spacing == value,
                        onSelected: (_) => setLocal(() => spacing = value),
                      ),
                  ],
                ),
                Row(
                  children: [
                    const Text('細かく調整'),
                    Expanded(
                      child: Slider(
                        value: spacing.clamp(14, 80),
                        min: 14,
                        max: 80,
                        onChanged: (v) => setLocal(() => spacing = v),
                      ),
                    ),
                    Text('${spacing.round()}'),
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
                      0xFF2A2D34,
                    ])
                      GestureDetector(
                        onTap: () => setLocal(() => paperColor = c),
                        child: Container(
                          width: 30,
                          height: 30,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: paperColor == c
                                  ? const Color(0xFF4C7DD9)
                                  : Colors.grey.shade400,
                              width: paperColor == c ? 3 : 1,
                            ),
                          ),
                        ),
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
        ),
      ),
    );
    if (ok != true) return;
    for (final p in applyAll ? _note!.pages : [page]) {
      if (p.isPdf) {
        p.marginPaper = paper;
      } else {
        p.paper = paper;
        final tpl = template;
        p.templateImagePath = tpl != null && !tpl.isPdf ? tpl.path : null;
        p.templatePdfPath = tpl != null && tpl.isPdf ? tpl.path : null;
      }
      p
        ..spacing = spacing
        ..paperColorValue = paperColor;
    }
    setState(() {});
    _changed();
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
    _textLongPressTimer?.cancel();
    _recordTimer?.cancel();
    _miniTimer?.cancel();
    _syncSub?.cancel();
    _syncPlayerInstance?.dispose();
    _recorder.dispose();
    _hover.dispose();
    _tick.dispose();
    _liveTick.dispose();
    _notifier.saveNow();
    super.dispose();
  }
}

class _ThumbPainter extends CustomPainter {
  _ThumbPainter(this.page);
  final NotePage page;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(
      size.width / page.canvasWidth,
      size.height / page.canvasHeight,
    );
    if (page.isPdf) {
      canvas.drawRect(
        Rect.fromLTWH(
          page.marginLeft,
          page.marginTop,
          page.pdfWidth ?? page.width,
          page.pdfHeight ?? page.height,
        ),
        Paint()..color = const Color(0xFFE3E7F0),
      );
    }
    for (final s in page.strokes) {
      paintStroke(canvas, s);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThumbPainter old) => true;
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

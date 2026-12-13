import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ink/ink_engine.dart';
import '../models/models.dart';
import '../services/ai_service.dart';
import '../services/library_provider.dart';
import '../services/pdf_service.dart';
import '../services/pencilkit.dart';
import 'paper_painter.dart';
import 'pencilkit_screen.dart';

enum Tool { pen, eraser, strokeEraser, lasso, shape, text, pan, laser }

enum ShapeKind { line, rect, ellipse, arrow, triangle }

const penPalette = <int>[
  0xFF1A1A2E,
  0xFF4C7DD9,
  0xFFE05252,
  0xFF2FA36B,
  0xFFE08A2E,
  0xFF7A5FD0,
  0xFF2E8FB8,
  0xFFD94C8A,
  0xFF8A5A2B,
  0xFF5A6B8A,
  0xFFFFD93B,
  0xFFFFFFFF,
];

class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key, required this.noteId});
  final String noteId;
  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  late final LibraryNotifier _notifier;

  @override
  void initState() {
    super.initState();
    _notifier = ref.read(libraryProvider.notifier);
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
  Offset? _hover;
  bool _movingSelection = false;
  InkPoint? _lastMovePoint;
  bool _erasing = false;

  Note? get _note => ref.read(libraryProvider.notifier).noteById(widget.noteId);
  NotePage get _page =>
      _note!.pages[_pageIndex.clamp(0, _note!.pages.length - 1)];

  void _changed() {
    _note!.updatedAt = DateTime.now();
    ref.read(libraryProvider.notifier).mutate((_) {});
    _tick.value++;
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

  InkPoint _toCanvas(Offset local, PointerEvent e) {
    final p = (local - _offset) / _scale;
    var pressure = 0.5;
    if (e.pressureMax > e.pressureMin) {
      pressure =
          ((e.pressure - e.pressureMin) / (e.pressureMax - e.pressureMin))
              .clamp(0.0, 1.0);
    }
    return InkPoint(p.dx, p.dy, pressure: pressure, tilt: e.tilt);
  }

  bool _isStylus(PointerDeviceKind k) =>
      k == PointerDeviceKind.stylus || k == PointerDeviceKind.invertedStylus;

  void _onDown(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    _kinds[e.pointer] = e.kind;
    final settings = ref.read(libraryProvider)?.settings ?? AppSettings();
    if (_isStylus(e.kind)) _lastStylus = DateTime.now();

    // Two-finger pinch zoom.
    if (_pointers.length == 2) {
      final pts = _pointers.values.toList();
      _pinchStartDist = (pts[0] - pts[1]).distance;
      _pinchStartScale = _scale;
      _pinchStartMid = (pts[0] + pts[1]) / 2;
      _pinchStartOffset = _offset;
      _livePoints = null;
      _liveStroke = null;
      _tick.value++;
      return;
    }
    if (_pointers.length > 2) return;

    final finger = e.kind == PointerDeviceKind.touch;
    // Palm rejection: ignore touch right after stylus contact.
    if (finger &&
        settings.palmRejection &&
        DateTime.now().difference(_lastStylus).inMilliseconds < 600) {
      return;
    }
    if (finger && !settings.fingerDraws && _tool != Tool.text) {
      _lastPanLocal = e.localPosition;
      return;
    }
    if (_tool == Tool.pan) {
      _lastPanLocal = e.localPosition;
      return;
    }

    final cp = _toCanvas(e.localPosition, e);
    if (_redSheet) {
      // Tap a hidden red stroke/text to reveal it.
      for (final s in _page.strokes) {
        if (PagePainter.isReddish(s.colorValue) &&
            s.distanceToPoint(cp) < 24 / _scale + 10) {
          setState(() => _revealed.add(s.id));
          return;
        }
      }
      for (final t in _page.texts) {
        if (PagePainter.isReddish(t.colorValue) &&
            (cp.x - t.x).abs() < 120 &&
            (cp.y - t.y).abs() < 40) {
          setState(() => _revealed.add(t.id));
          return;
        }
      }
      return;
    }

    switch (_tool) {
      case Tool.pen:
      case Tool.laser:
        _livePoints = [cp];
        _liveStroke = Stroke(
          pen: _pen,
          colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
          width: _width,
          points: _livePoints!,
        );
      case Tool.eraser:
      case Tool.strokeEraser:
        _history.push(_page.strokes);
        _erasing = true;
        _applyEraser(cp);
      case Tool.lasso:
        // Dragging inside an existing selection moves it.
        if (_selected.isNotEmpty && _insideSelection(cp)) {
          _history.push(_page.strokes);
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
        );
      case Tool.text:
        _tapText(cp);
      case Tool.pan:
        break;
    }
    _tick.value++;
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

  void _applyEraser(InkPoint cp) {
    final r = _eraserRadius / _scale;
    final result = _tool == Tool.eraser
        ? erasePartial(_page.strokes, cp, r)
        : eraseStrokes(_page.strokes, cp, r);
    _page.strokes
      ..clear()
      ..addAll(result);
    _tick.value++;
  }

  void _onMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    if (_isStylus(e.kind)) _lastStylus = DateTime.now();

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

    if (_lastPanLocal != null) {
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
      _lasso!.add(cp);
      _tick.value++;
      return;
    }
    if (_tool == Tool.shape && _shapeStart != null) {
      _livePoints = _shapePoints(_shapeStart!, Offset(cp.x, cp.y));
      _liveStroke = Stroke(
        pen: _pen,
        colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
        width: _width,
        points: _livePoints!,
      );
      _tick.value++;
      return;
    }
    if (_livePoints != null) {
      final last = _livePoints!.last;
      if (cp.distanceTo(last) >= 0.4 / _scale) {
        _livePoints!.add(cp);
        _tick.value++;
      }
    }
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
    _lastPanLocal = null;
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
      return;
    }
    if (_liveStroke != null && _livePoints != null) {
      if (_tool != Tool.laser && _livePoints!.isNotEmpty) {
        _history.push(_page.strokes);
        var pts = _tool == Tool.shape
            ? _livePoints!
            : smoothPoints(thinPoints(_livePoints!));
        final settings = ref.read(libraryProvider)?.settings ?? AppSettings();
        if (_tool == Tool.pen &&
            _pen != PenType.highlighter &&
            settings.shapeSnapEnabled) {
          pts = recognizeShape(_livePoints!) ?? pts;
        }
        _page.strokes.add(
          Stroke(
            pen: _pen,
            colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
            width: _width,
            points: pts,
          ),
        );
        _changed();
      }
      _liveStroke = null;
      _livePoints = null;
      _shapeStart = null;
      _tick.value++;
    }
  }

  Future<void> _tapText(InkPoint cp) async {
    TextItem? existing;
    for (final t in _page.texts) {
      if ((cp.x - t.x).abs() < 160 &&
          cp.y >= t.y - 6 &&
          cp.y <= t.y + t.size + 14) {
        existing = t;
        break;
      }
    }
    final controller = TextEditingController(text: existing?.text ?? '');
    var size = existing?.size ?? 20.0;
    var bold = existing?.bold ?? false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? 'テキストを追加' : 'テキストを編集'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                maxLines: 4,
                decoration: const InputDecoration(hintText: 'テキストを入力'),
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
              SwitchListTile(
                title: const Text('太字'),
                value: bold,
                onChanged: (v) => setLocal(() => bold = v),
              ),
            ],
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () {
                  _page.texts.remove(existing);
                  _changed();
                  Navigator.pop(ctx, false);
                },
                child: const Text('削除'),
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
        ),
      ),
    );
    if (ok == true && controller.text.trim().isNotEmpty) {
      if (existing != null) {
        existing
          ..text = controller.text
          ..size = size
          ..bold = bold;
      } else {
        _page.texts.add(
          TextItem(
            x: cp.x,
            y: cp.y,
            text: controller.text,
            size: size,
            colorValue: Color(_color).withValues(alpha: _opacity).toARGB32(),
            bold: bold,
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
          final prev = HardwareKeyboard.instance.isShiftPressed
              ? _history.redo(page.strokes)
              : _history.undo(page.strokes);
          if (prev != null) {
            page.strokes
              ..clear()
              ..addAll(prev);
            _changed();
            setState(() {});
          }
          return KeyEventResult.handled;
        }
        if (ctrl && key == LogicalKeyboardKey.keyY) {
          final next = _history.redo(page.strokes);
          if (next != null) {
            page.strokes
              ..clear()
              ..addAll(next);
            _changed();
            setState(() {});
          }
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
                      final prev = _history.undo(page.strokes);
                      if (prev != null) {
                        page.strokes
                          ..clear()
                          ..addAll(prev);
                        _changed();
                        setState(() {});
                      }
                    }
                  : null,
            ),
            IconButton(
              tooltip: 'やり直す',
              icon: const Icon(Icons.redo),
              onPressed: _history.canRedo
                  ? () {
                      final next = _history.redo(page.strokes);
                      if (next != null) {
                        page.strokes
                          ..clear()
                          ..addAll(next);
                        _changed();
                        setState(() {});
                      }
                    }
                  : null,
            ),
            IconButton(
              tooltip: _redSheet ? '赤シートを外す' : '赤シート',
              icon: Icon(Icons.rectangle, color: _redSheet ? Colors.red : null),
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
                const PopupMenuItem(value: 'image', child: Text('画像を挿入')),
                const PopupMenuItem(value: 'card', child: Text('暗記カードを作成')),
                const PopupMenuItem(
                  value: 'export',
                  child: Text('PDFに書き出し・共有'),
                ),
                const PopupMenuItem(value: 'pdfSearch', child: Text('PDF内検索')),
                const PopupMenuItem(
                  value: 'pdfText',
                  child: Text('このページの本文を表示'),
                ),
                const PopupMenuItem(value: 'aiSummary', child: Text('AIで要約')),
                const PopupMenuItem(value: 'aiQuiz', child: Text('AIで問題生成')),
                const PopupMenuItem(
                  value: 'ocr',
                  child: Text('画像から文字起こし（OCR）'),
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
        body: Column(
          children: [
            _toolbar(wide),
            if (_selected.isNotEmpty) _selectionBar(),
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
                              Theme.of(context).brightness == Brightness.dark
                              ? const [Color(0xFF1C1E24), Color(0xFF14161C)]
                              : [
                                  Theme.of(context).colorScheme.primaryContainer
                                      .withValues(alpha: 0.55),
                                  Theme.of(context).scaffoldBackgroundColor,
                                  Theme.of(context)
                                      .colorScheme
                                      .tertiaryContainer
                                      .withValues(alpha: 0.45),
                                ],
                        ),
                      ),
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: _onDown,
                        onPointerMove: _onMove,
                        onPointerUp: _onUp,
                        onPointerCancel: _onUp,
                        onPointerHover: (e) =>
                            setState(() => _hover = e.localPosition),
                        onPointerSignal: (e) {
                          if (e is PointerScrollEvent) {
                            final factor = e.scrollDelta.dy < 0 ? 1.1 : 0.9;
                            setState(() {
                              final before =
                                  (e.localPosition - _offset) / _scale;
                              _scale = (_scale * factor).clamp(0.1, 6.0);
                              _offset = e.localPosition - before * _scale;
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
                                child: SizedBox(
                                  width: page.canvasWidth,
                                  height: page.canvasHeight,
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              10 / _scale,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black.withValues(
                                                  alpha: 0.22,
                                                ),
                                                blurRadius: 28 / _scale,
                                                offset: Offset(0, 8 / _scale),
                                              ),
                                            ],
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              10 / _scale,
                                            ),
                                            child: _pageSurface(page),
                                          ),
                                        ),
                                      ),
                                      for (final img in page.images)
                                        Positioned(
                                          left: img.x,
                                          top: img.y,
                                          width: img.width,
                                          height: img.height,
                                          child: GestureDetector(
                                            onPanUpdate: _tool == Tool.pan
                                                ? (d) {
                                                    img.x += d.delta.dx;
                                                    img.y += d.delta.dy;
                                                    _tick.value++;
                                                  }
                                                : null,
                                            onPanEnd: (_) => _changed(),
                                            onLongPress: () => _imageMenu(img),
                                            child: Opacity(
                                              opacity: img.opacity,
                                              child: Transform.rotate(
                                                angle: img.rotation,
                                                child: Image.file(
                                                  File(img.path),
                                                  fit: BoxFit.cover,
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
                            if (_hover != null)
                              Positioned(
                                left: _hover!.dx - 3,
                                top: _hover!.dy - 3,
                                child: IgnorePointer(
                                  child: Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: const Color(0xFF4C7DD9),
                                      ),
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
                                  label: const Text('赤シート中：赤文字をタップで表示'),
                                  deleteIcon: const Icon(
                                    Icons.refresh,
                                    size: 16,
                                  ),
                                  onDeleted: () => setState(_revealed.clear),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            _pageBar(note),
          ],
        ),
      ),
    );
  }

  Widget _pageSurface(NotePage page) {
    return ValueListenableBuilder<int>(
      valueListenable: _tick,
      builder: (ctx, _, _) {
        final painter = PagePainter(
          page: page,
          liveStroke: _liveStroke,
          lassoPolygon: _lasso,
          selectedStrokeIds: _selected,
          redSheet: _redSheet,
          revealedIds: _revealed,
        );
        if (!page.isPdf) {
          return CustomPaint(painter: painter, size: Size.infinite);
        }
        return FutureBuilder<ui.Image?>(
          future: PdfService.renderPage(
            page.pdfPath!,
            page.pdfPageIndex ?? 0,
            1600,
          ),
          builder: (ctx, snap) {
            return CustomPaint(
              painter: PagePainter(
                page: page,
                pdfImage: snap.data,
                liveStroke: _liveStroke,
                lassoPolygon: _lasso,
                selectedStrokeIds: _selected,
                redSheet: _redSheet,
                revealedIds: _revealed,
              ),
              size: Size.infinite,
            );
          },
        );
      },
    );
  }

  /// Pen settings panel like CollaNote/Goodnotes: pen cards with wave
  /// preview, color grid, width and opacity sliders.
  Future<void> _penSettingsSheet() async {
    const colors = [
      0xFF000000,
      0xFF37474F,
      0xFF8A93A6,
      0xFFD32F2F,
      0xFFF44336,
      0xFFFF7043,
      0xFFF2A93B,
      0xFFFFCA28,
      0xFFFFD93B,
      0xFF9CCC65,
      0xFF3FA46A,
      0xFF26A6A0,
      0xFF2E9BE6,
      0xFF1565C0,
      0xFF5C6BC0,
      0xFF7B61C9,
      0xFFAB47BC,
      0xFFEC407A,
      0xFFEF7AA0,
      0xFF8D6E63,
      0xFF6D4C41,
      0xFFFFFFFF,
      0xFFF5F0E6,
      0xFFFFF3E0,
    ];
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
            child: Padding(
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
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final c in colors)
                        InkWell(
                          onTap: () => apply(() => _color = c),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Color(c),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.black12),
                            ),
                            child: _color == c
                                ? Icon(
                                    Icons.check,
                                    size: 18,
                                    color: Color(c).computeLuminance() > 0.6
                                        ? Colors.black
                                        : Colors.white,
                                  )
                                : null,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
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

  Widget _toolbar(bool wide) {
    Widget toolBtn(Tool t, IconData icon, String tip) {
      final selected = _tool == t;
      final scheme = Theme.of(context).colorScheme;
      return Tooltip(
        message: tip,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => setState(() => _tool = t),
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
            toolBtn(Tool.shape, Icons.category_outlined, '図形'),
            if (_tool == Tool.shape)
              PopupMenuButton<ShapeKind>(
                initialValue: _shape,
                onSelected: (s) => setState(() => _shape = s),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: ShapeKind.line, child: Text('直線')),
                  PopupMenuItem(value: ShapeKind.rect, child: Text('四角形')),
                  PopupMenuItem(value: ShapeKind.ellipse, child: Text('楕円')),
                  PopupMenuItem(value: ShapeKind.triangle, child: Text('三角形')),
                  PopupMenuItem(value: ShapeKind.arrow, child: Text('矢印')),
                ],
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(Icons.arrow_drop_down),
                ),
              ),
            toolBtn(Tool.text, Icons.text_fields, 'テキスト'),
            toolBtn(Tool.laser, Icons.highlight, 'レーザーポインター'),
            toolBtn(Tool.pan, Icons.pan_tool_outlined, '移動'),
            const VerticalDivider(width: 16),
            for (final c in penPalette.take(wide ? 12 : 8))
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
              _history.push(_page.strokes);
              final copies = _page.strokes
                  .where((s) => _selected.contains(s.id))
                  .map(
                    (s) => Stroke(
                      pen: s.pen,
                      colorValue: s.colorValue,
                      width: s.width,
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
              _history.push(_page.strokes);
              _page.strokes.removeWhere((s) => _selected.contains(s.id));
              setState(_selected.clear);
              _changed();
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

  Future<void> _menuAction(String action) async {
    switch (action) {
      case 'margin':
        await _marginSheet();
      case 'paper':
        await _paperSheet();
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
      case 'aiSummary':
        await _aiAssist('summary');
      case 'aiQuiz':
        await _aiAssist('quiz');
      case 'ocr':
        await _ocrImage();
      case 'pencilkit':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PencilKitScreen()),
        );
    }
  }

  /// OCR / handwriting recognition: pick an image, send it to the AI
  /// vision model (with consent), and add the result as a text box.
  Future<void> _ocrImage() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty || files.first.path == null) return;
    final image = File(files.first.path!);
    final settings = ref.read(libraryProvider)?.settings ?? AppSettings();
    if (!mounted) return;
    final consent = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('画像をAIに送信しますか？'),
        content: const Text(
          '画像の文字（印刷文字・手書き文字のどちらも）を読み取って、'
          'このページにテキストとして追加します。設定したAIサービスへ画像が送信されます。'
          '読み取り結果は間違うことがあるので、追加後に確認してください。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('送信する'),
          ),
        ],
      ),
    );
    if (consent != true || !mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('文字を読み取り中...'),
          ],
        ),
      ),
    );
    try {
      final text = await AiService.askImage(
        settings,
        image,
        'この画像に書かれている文字をすべて読み取って、テキストだけを出力してください。'
        '印刷文字でも手書き文字でも読み取ってください。説明文やコードブロックは不要です。'
        '改行や段落はできるだけ元の形に合わせてください。読み取れない部分は推測せず省略してください。',
      );
      if (!mounted) return;
      Navigator.pop(context);
      if (text.trim().isEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('文字を読み取れませんでした')));
        return;
      }
      final page = _page;
      page.texts.add(
        TextItem(
          x: page.marginLeft + 40,
          y: page.marginTop + 40,
          text: text.trim(),
          size: 18,
          colorValue: 0xFF1A1A2E,
        ),
      );
      setState(() {});
      _changed();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('読み取った文字をページに追加しました')));
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'.replaceAll('Bad state: ', ''))),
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

  /// AI help on the note's text. Always asks for consent before sending.
  Future<void> _aiAssist(String mode) async {
    final note = _note;
    if (note == null) return;
    final settings = ref.read(libraryProvider)?.settings ?? AppSettings();
    final text = note.pages
        .expand((p) => p.texts)
        .map((t) => t.text)
        .join('\n')
        .trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('テキストがありません。テキストボックスで内容を書いてから使ってください')),
      );
      return;
    }
    final consent = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('AIに送信しますか？'),
        content: Text(
          'このノートのテキスト（${text.length}文字）を、設定したAIサービスへ送信します。'
          'AIの回答は間違うことがあります。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('送信する'),
          ),
        ],
      ),
    );
    if (consent != true || !mounted) return;
    final prompt = mode == 'summary'
        ? '次の学習ノートを、テスト前に見直せる形で要約してください。重要な用語は太字にしてください。\n\n$text'
        : '次の学習ノートの内容から、理解度を確認する問題を5問作ってください。最後に解答も付けてください。\n\n$text';
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('AIが考え中...'),
          ],
        ),
      ),
    );
    try {
      final answer = await AiService.ask(settings, prompt);
      if (!mounted) return;
      Navigator.pop(context);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(mode == 'summary' ? 'AI要約' : 'AI生成問題'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(child: SelectableText(answer)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('閉じる'),
            ),
            FilledButton(
              onPressed: () {
                _notifier.mutate((_) {
                  final page = NotePage(paper: PaperTemplate.lined);
                  page.texts.add(
                    TextItem(
                      x: 48,
                      y: 48,
                      text: answer,
                      size: 18,
                      colorValue: 0xFF1A1A2E,
                    ),
                  );
                  note.pages.add(page);
                });
                Navigator.pop(ctx);
                setState(() {
                  _pageIndex = note.pages.length - 1;
                  _fitPending = true;
                });
              },
              child: const Text('ノートに追加'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'.replaceAll('Bad state: ', ''))),
      );
    }
  }

  /// Signature feature: expand the page canvas with writable margins.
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

  Future<void> _paperSheet() async {
    final page = _page;
    var paper = page.isPdf ? page.marginPaper : page.paper;
    var spacing = page.spacing;
    var paperColor = page.paperColorValue;
    var applyAll = false;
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
                        selected: paper == p,
                        onSelected: (_) => setLocal(() => paper = p),
                      ),
                  ],
                ),
                Row(
                  children: [
                    const Text('罫線間隔'),
                    Expanded(
                      child: Slider(
                        value: spacing,
                        min: 16,
                        max: 64,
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

  @override
  void dispose() {
    _tick.dispose();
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

/// Wave preview for pen type cards.
class _WavePainter extends CustomPainter {
  _WavePainter(this.color, this.pen);
  final Color color;
  final PenType pen;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = pen == PenType.highlighter
          ? color.withValues(alpha: 0.45)
          : color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = switch (pen) {
        PenType.ball => 3,
        PenType.fountain => 4,
        PenType.pencil => 2,
        PenType.mechanical => 1.6,
        PenType.brush => 6,
        PenType.highlighter => 10,
      };
    final path = Path();
    for (var i = 0; i <= 40; i++) {
      final t = i / 40;
      final x = 8 + (size.width - 16) * t;
      final y = size.height / 2 + math.sin(t * 6.28) * size.height * 0.28;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.color != color || old.pen != pen;
}

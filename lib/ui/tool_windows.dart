import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Floating tool windows shown on top of the note editor, so tools
/// (graph, periodic table, ChatGPT…) can be used while writing.
///
/// - Drag the title bar to move, drag the right / bottom edge or the
///   bottom-right corner to resize.
/// - Minimise keeps the tool alive (state preserved) as a chip at the
///   bottom-left; tap the chip to restore.
/// - Several windows can be open at once; tapping one brings it to
///   the front.
/// - The title bar has content zoom (－ / % / ＋, tap % to reset) so
///   small windows stay readable and big ones can show more.
/// - Each window has its own [Navigator], so screens pushed inside a
///   tool (quiz, detail…) stay inside the window.
/// - Outside the windows the note stays fully writable.
class ToolWindowController extends ChangeNotifier {
  final List<ToolWindowEntry> _windows = [];
  List<ToolWindowEntry> get windows => List.unmodifiable(_windows);

  bool isOpen(String id) => _windows.any((w) => w.id == id);

  /// Open [id], or bring it to the front (un-minimising) if already open.
  void open({
    required String id,
    required String title,
    required IconData icon,
    required WidgetBuilder builder,
    Size initialSize = const Size(520, 560),
    bool zoomable = true,
  }) {
    final existing = _windows.where((w) => w.id == id).firstOrNull;
    if (existing != null) {
      existing.minimized = false;
      bringToFront(id);
      return;
    }
    _windows.add(
      ToolWindowEntry(
        id: id,
        title: title,
        icon: icon,
        builder: builder,
        size: initialSize,
        zoomable: zoomable,
        cascade: _windows.length,
      ),
    );
    notifyListeners();
  }

  void close(String id) {
    _windows.removeWhere((w) => w.id == id);
    notifyListeners();
  }

  void bringToFront(String id) {
    final i = _windows.indexWhere((w) => w.id == id);
    if (i < 0 || i == _windows.length - 1) {
      notifyListeners();
      return;
    }
    _windows.add(_windows.removeAt(i));
    notifyListeners();
  }

  void setMinimized(String id, bool minimized) {
    for (final w in _windows) {
      if (w.id == id) w.minimized = minimized;
    }
    if (!minimized) bringToFront(id);
    notifyListeners();
  }

  /// Rebuild after an entry's geometry changed.
  void poke() => notifyListeners();
}

class ToolWindowEntry {
  ToolWindowEntry({
    required this.id,
    required this.title,
    required this.icon,
    required this.builder,
    required this.size,
    required this.zoomable,
    required this.cascade,
  });

  final String id;
  final String title;
  final IconData icon;
  final WidgetBuilder builder;
  final bool zoomable;
  final int cascade;

  Offset? position; // null until first layout (cascade placement)
  Size size;
  bool minimized = false;
  bool maximized = false;
  Rect? _restoreRect;
  double zoom = 1;
  final navigatorKey = GlobalKey<NavigatorState>();
}

/// Overlay layer: place as the last child of the editor [Stack].
class ToolWindowLayer extends StatelessWidget {
  const ToolWindowLayer({super.key, required this.controller});

  final ToolWindowController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final windows = controller.windows;
        if (windows.isEmpty) return const SizedBox.shrink();
        return LayoutBuilder(
          builder: (context, constraints) {
            final area = constraints.biggest;
            final minimized = windows.where((w) => w.minimized).toList();
            return Stack(
              children: [
                for (final w in windows)
                  _ToolWindow(
                    key: ValueKey('tool-window-${w.id}'),
                    entry: w,
                    controller: controller,
                    area: area,
                  ),
                if (minimized.isNotEmpty)
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final w in minimized)
                          ActionChip(
                            avatar: Icon(w.icon, size: 17),
                            label: Text(w.title),
                            tooltip: '元に戻す',
                            onPressed: () =>
                                controller.setMinimized(w.id, false),
                          ),
                      ],
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ToolWindow extends StatelessWidget {
  const _ToolWindow({
    super.key,
    required this.entry,
    required this.controller,
    required this.area,
  });

  final ToolWindowEntry entry;
  final ToolWindowController controller;
  final Size area;

  static const _minSize = Size(280, 230);
  static const _titleHeight = 42.0;

  Rect get _rect {
    if (entry.maximized) return Offset.zero & area;
    final w = entry.size.width
        .clamp(_minSize.width, math.max(area.width, _minSize.width))
        .toDouble();
    final h = entry.size.height
        .clamp(_minSize.height, math.max(area.height, _minSize.height))
        .toDouble();
    entry.position ??= Offset(
      math.min(28.0 + entry.cascade * 34, math.max(0.0, area.width - w - 12)),
      math.min(18.0 + entry.cascade * 30, math.max(0.0, area.height - h - 12)),
    );
    final left = entry.position!.dx
        .clamp(0.0, math.max(0.0, area.width - 90))
        .toDouble();
    final top = entry.position!.dy
        .clamp(0.0, math.max(0.0, area.height - _titleHeight))
        .toDouble();
    return Rect.fromLTWH(left, top, w, h);
  }

  void _move(Offset delta) {
    if (entry.maximized) return;
    entry.position = (_rect.topLeft + delta);
    controller.poke();
  }

  void _resize(Offset delta, {required bool width, required bool height}) {
    if (entry.maximized) return;
    final r = _rect;
    entry.size = Size(
      width ? (r.width + delta.dx).clamp(_minSize.width, area.width) : r.width,
      height
          ? (r.height + delta.dy).clamp(_minSize.height, area.height)
          : r.height,
    );
    controller.poke();
  }

  void _toggleMaximize() {
    if (entry.maximized) {
      final r = entry._restoreRect;
      if (r != null) {
        entry.position = r.topLeft;
        entry.size = r.size;
      }
      entry.maximized = false;
    } else {
      entry._restoreRect = _rect;
      entry.maximized = true;
    }
    controller.poke();
  }

  void _setZoom(double zoom) {
    entry.zoom = zoom.clamp(0.5, 2.0).toDouble();
    controller.poke();
  }

  @override
  Widget build(BuildContext context) {
    final rect = _rect;
    final scheme = Theme.of(context).colorScheme;
    final contentHeight = rect.height - _titleHeight;
    final zoom = entry.zoomable ? entry.zoom : 1.0;
    return Positioned.fromRect(
      rect: rect,
      child: Offstage(
        offstage: entry.minimized,
        // Minimized windows keep state but stop ticker-driven work
        // (animations, metronome/solar timers, repaints).
        child: TickerMode(
          enabled: !entry.minimized,
          child: Listener(
          onPointerDown: (_) => controller.bringToFront(entry.id),
          child: Material(
            elevation: 14,
            borderRadius: BorderRadius.circular(entry.maximized ? 0 : 16),
            clipBehavior: Clip.antiAlias,
            color: scheme.surface,
            child: Stack(
              children: [
                Column(
                  children: [
                    _titleBar(context, scheme),
                    SizedBox(
                      height: contentHeight,
                      width: rect.width,
                      child: ClipRect(
                        child: Transform.scale(
                          scale: zoom,
                          alignment: Alignment.topLeft,
                          child: OverflowBox(
                            alignment: Alignment.topLeft,
                            minWidth: rect.width / zoom,
                            maxWidth: rect.width / zoom,
                            minHeight: contentHeight / zoom,
                            maxHeight: contentHeight / zoom,
                            child: SizedBox(
                              width: rect.width / zoom,
                              height: contentHeight / zoom,
                              // Tools lay out against the window size,
                              // not the whole screen.
                              child: MediaQuery(
                                data: MediaQuery.of(context).copyWith(
                                  size: Size(
                                    rect.width / zoom,
                                    contentHeight / zoom,
                                  ),
                                  padding: EdgeInsets.zero,
                                  viewPadding: EdgeInsets.zero,
                                ),
                                child: Navigator(
                                  key: entry.navigatorKey,
                                  onGenerateRoute: (settings) =>
                                      MaterialPageRoute<void>(
                                        settings: settings,
                                        builder: entry.builder,
                                      ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (!entry.maximized) ...[
                  // Right edge
                  Positioned(
                    right: 0,
                    top: _titleHeight,
                    bottom: 18,
                    width: 10,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeLeftRight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanUpdate: (d) =>
                            _resize(d.delta, width: true, height: false),
                      ),
                    ),
                  ),
                  // Bottom edge
                  Positioned(
                    left: 0,
                    right: 18,
                    bottom: 0,
                    height: 10,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeUpDown,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanUpdate: (d) =>
                            _resize(d.delta, width: false, height: true),
                      ),
                    ),
                  ),
                  // Bottom-right corner
                  Positioned(
                    right: 0,
                    bottom: 0,
                    width: 26,
                    height: 26,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeUpLeftDownRight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanUpdate: (d) =>
                            _resize(d.delta, width: true, height: true),
                        child: Align(
                          alignment: Alignment.bottomRight,
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Icon(
                              Icons.drag_handle,
                              size: 15,
                              color: scheme.onSurfaceVariant.withValues(
                                alpha: 0.65,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }

  Widget _titleBar(BuildContext context, ColorScheme scheme) {
    Widget btn(IconData icon, String tip, VoidCallback? onPressed) =>
        IconButton(
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          icon: Icon(icon),
          onPressed: onPressed,
        );
    return Container(
      height: _titleHeight,
      padding: const EdgeInsets.only(left: 12, right: 2),
      color: scheme.primaryContainer.withValues(alpha: 0.65),
      child: Row(
        children: [
          // Drag / double-tap only on the title area, so the buttons
          // next to it respond immediately.
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) => _move(d.delta),
              onDoubleTap: _toggleMaximize,
              child: Row(
                children: [
                  Icon(entry.icon, size: 18, color: scheme.primary),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      entry.title,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (entry.zoomable) ...[
            btn(
              Icons.zoom_out,
              '中身を縮小',
              entry.zoom <= 0.51 ? null : () => _setZoom(entry.zoom / 1.2),
            ),
            InkWell(
              onTap: () => _setZoom(1),
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  '${(entry.zoom * 100).round()}%',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
            btn(
              Icons.zoom_in,
              '中身を拡大',
              entry.zoom >= 1.99 ? null : () => _setZoom(entry.zoom * 1.2),
            ),
          ],
          btn(
            Icons.minimize,
            '最小化（下のチップから戻せます）',
            () => controller.setMinimized(entry.id, true),
          ),
          btn(
            entry.maximized ? Icons.fullscreen_exit : Icons.fullscreen,
            entry.maximized ? '元の大きさに戻す' : '最大化',
            _toggleMaximize,
          ),
          btn(Icons.close, '閉じる', () => controller.close(entry.id)),
        ],
      ),
    );
  }
}

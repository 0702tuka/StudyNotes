import 'package:flutter/material.dart';

/// Pinch / pan / button zoom wrapper for drawing canvases inside tools
/// (graphs, periodic table, diagrams…).
///
/// - Two-finger pinch zooms, one-finger drag pans **only while zoomed
///   in**, so at 100% the surrounding page can still scroll and taps
///   reach the canvas (map colouring, staff note input…).
/// - Floating ＋ / − / reset buttons work with a mouse too (Windows),
///   where pinch is unavailable.
class ZoomableCanvas extends StatefulWidget {
  const ZoomableCanvas({
    super.key,
    required this.child,
    this.minScale = 0.5,
    this.maxScale = 4,
    this.constrained = true,
    this.showButtons = true,
    this.panAlways = false,
  });

  final Widget child;
  final double minScale;
  final double maxScale;

  /// False for content larger than the viewport (e.g. periodic table).
  final bool constrained;
  final bool showButtons;

  /// Pan even at 100% (content larger than the viewport).
  final bool panAlways;

  @override
  State<ZoomableCanvas> createState() => _ZoomableCanvasState();
}

class _ZoomableCanvasState extends State<ZoomableCanvas> {
  final _controller = TransformationController();
  double _scale = 1;
  Size _viewport = Size.zero;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTransform);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTransform);
    _controller.dispose();
    super.dispose();
  }

  void _onTransform() {
    final s = _controller.value.getMaxScaleOnAxis();
    if ((s - _scale).abs() > 0.001 && mounted) {
      setState(() => _scale = s);
    }
  }

  void _zoomBy(double factor) {
    final target = (_scale * factor)
        .clamp(widget.minScale, widget.maxScale)
        .toDouble();
    if (target == _scale) return;
    final center = Offset(_viewport.width / 2, _viewport.height / 2);
    // Keep the point under the viewport centre fixed while scaling.
    final sceneCenter = _controller.toScene(center);
    final m = Matrix4.identity()
      ..translateByDouble(
        center.dx - sceneCenter.dx * target,
        center.dy - sceneCenter.dy * target,
        0,
        1,
      )
      ..scaleByDouble(target, target, target, 1);
    _controller.value = m;
  }

  void _reset() => _controller.value = Matrix4.identity();

  @override
  Widget build(BuildContext context) {
    final zoomed = _scale > 1.01 || _scale < 0.99;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Inside a ListView the height can be unbounded; fall back to
        // a fixed height instead of crashing the Stack.
        if (!constraints.maxHeight.isFinite || !constraints.maxWidth.isFinite) {
          return SizedBox(
            height: constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : 300,
            width: constraints.maxWidth.isFinite ? constraints.maxWidth : 300,
            child: ZoomableCanvas(
              minScale: widget.minScale,
              maxScale: widget.maxScale,
              constrained: widget.constrained,
              showButtons: widget.showButtons,
              panAlways: widget.panAlways,
              child: widget.child,
            ),
          );
        }
        _viewport = constraints.biggest;
        return Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                transformationController: _controller,
                minScale: widget.minScale,
                maxScale: widget.maxScale,
                constrained: widget.constrained,
                // At 100% let drags scroll the page / reach the canvas;
                // once zoomed, drag pans the canvas.
                panEnabled: zoomed || widget.panAlways,
                boundaryMargin: const EdgeInsets.all(120),
                child: widget.child,
              ),
            ),
            if (widget.showButtons)
              Positioned(
                right: 6,
                bottom: 6,
                child: Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(999),
                  color: Theme.of(context).colorScheme.surface
                      .withValues(alpha: 0.92),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: '縮小',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.zoom_out, size: 19),
                        onPressed: _scale <= widget.minScale + 0.001
                            ? null
                            : () => _zoomBy(1 / 1.3),
                      ),
                      InkWell(
                        onTap: _reset,
                        borderRadius: BorderRadius.circular(999),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Text(
                            '${(_scale * 100).round()}%',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '拡大',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.zoom_in, size: 19),
                        onPressed: _scale >= widget.maxScale - 0.001
                            ? null
                            : () => _zoomBy(1.3),
                      ),
                      IconButton(
                        tooltip: '元の大きさに戻す',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.center_focus_strong, size: 19),
                        onPressed: zoomed ? _reset : null,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

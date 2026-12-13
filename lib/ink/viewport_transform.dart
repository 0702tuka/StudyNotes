import 'dart:ui';

import '../models/models.dart';
import 'ink_engine.dart';

/// Canvas <-> screen coordinate conversion for the editor viewport.
///
/// Screen point = offset + canvas point * scale. The hover circle is
/// positioned with these same functions (its center is the raw pointer
/// position), so the circle, the pointer and the painted line all agree
/// at any zoom/pan.
Offset canvasToScreen(Offset canvas, Offset offset, double scale) =>
    offset + canvas * scale;

Offset screenToCanvas(Offset screen, Offset offset, double scale) =>
    (screen - offset) / scale;

/// On-screen diameter (logical pixels) of the pen-tip circle: the actual
/// painted stroke width in canvas units, scaled to the screen.
double penCircleDiameter({
  required PenType pen,
  required double width,
  required double pressure,
  required double scale,
}) => strokeWidthFor(pen, width, pressure) * scale;

/// On-screen diameter of the eraser circle. The eraser radius is defined
/// in screen pixels (canvas radius = eraserRadius / scale), so the
/// circle is simply twice that, independent of zoom.
double eraserCircleDiameter(double eraserRadius) => eraserRadius * 2;

import 'dart:math' as math;

import 'models.dart';

/// Smart-margin / partial-expansion operations on a page. All of them
/// move existing objects instead of deleting anything; PDF pages only
/// grow their margins (the material itself is never modified).

void _shiftStroke(Stroke s, double dx, double dy) {
  for (var i = 0; i < s.points.length; i++) {
    final p = s.points[i];
    s.points[i] = InkPoint(
      p.x + dx,
      p.y + dy,
      pressure: p.pressure,
      tilt: p.tilt,
      t: p.t,
    );
  }
}

/// Move every object whose anchor is at/after [at] along one axis.
/// [axis] is 'x' or 'y'; [amount] may be negative (remove space) but
/// objects are never moved before [at] when shrinking.
void shiftObjectsAfter(NotePage page, String axis, double at, double amount) {
  bool after(double v) => amount >= 0 ? v >= at : v >= at + amount.abs();
  for (final s in page.strokes) {
    final b = s.bounds;
    final anchor = axis == 'x' ? b.left : b.top;
    if (after(anchor)) {
      _shiftStroke(s, axis == 'x' ? amount : 0, axis == 'y' ? amount : 0);
    }
  }
  for (final t in page.texts) {
    if (after(axis == 'x' ? t.x : t.y)) {
      if (axis == 'x') {
        t.x += amount;
      } else {
        t.y += amount;
      }
    }
  }
  for (final im in page.images) {
    if (after(axis == 'x' ? im.x : im.y)) {
      if (axis == 'x') {
        im.x += amount;
      } else {
        im.y += amount;
      }
    }
  }
  for (final m in page.masks) {
    if (after(axis == 'x' ? m.x : m.y)) {
      if (axis == 'x') {
        m.x += amount;
      } else {
        m.y += amount;
      }
    }
  }
  for (final t in page.partialTemplates) {
    if (after(axis == 'x' ? t.x : t.y)) {
      if (axis == 'x') {
        t.x += amount;
      } else {
        t.y += amount;
      }
    }
  }
}

/// Insert blank space. direction: 'top'|'bottom'|'left'|'right' grows
/// that edge; 'row' inserts a horizontal band at [at] (行間挿入);
/// 'column' inserts a vertical band at [at]. Page grows accordingly.
void insertSpace(
  NotePage page, {
  required String direction,
  required double amount,
  double at = 0,
}) {
  if (amount == 0) return;
  if (page.isPdf) {
    switch (direction) {
      case 'left':
        page.marginLeft += amount;
        shiftObjectsAfter(page, 'x', 0, amount);
      case 'right':
        page.marginRight += amount;
      case 'top':
        page.marginTop += amount;
        shiftObjectsAfter(page, 'y', 0, amount);
      case 'bottom':
        page.marginBottom += amount;
      case 'row':
        shiftObjectsAfter(page, 'y', at, amount);
        page.marginBottom += amount;
      case 'column':
        shiftObjectsAfter(page, 'x', at, amount);
        page.marginRight += amount;
    }
    return;
  }
  switch (direction) {
    case 'left':
      shiftObjectsAfter(page, 'x', 0, amount);
      page.width += amount;
    case 'right':
      page.width += amount;
    case 'top':
      shiftObjectsAfter(page, 'y', 0, amount);
      page.height += amount;
    case 'bottom':
      page.height += amount;
    case 'row':
      shiftObjectsAfter(page, 'y', at, amount);
      page.height += amount;
    case 'column':
      shiftObjectsAfter(page, 'x', at, amount);
      page.width += amount;
  }
}

/// Remove a blank band (inverse of row/column insert). Objects after
/// the band move back; nothing is deleted.
void removeSpace(
  NotePage page, {
  required String axis,
  required double at,
  required double amount,
}) {
  if (amount <= 0) return;
  shiftObjectsAfter(page, axis, at, -amount);
  if (page.isPdf) {
    if (axis == 'y') {
      page.marginBottom = math.max(0, page.marginBottom - amount);
    } else {
      page.marginRight = math.max(0, page.marginRight - amount);
    }
  } else if (axis == 'y') {
    page.height = math.max(200, page.height - amount);
  } else {
    page.width = math.max(200, page.width - amount);
  }
}

/// Partial infinite canvas: stretch only the region [x,y,w,h] by
/// [dx]/[dy]. Objects to the right of the region (within its vertical
/// span) move right; objects below it (within its horizontal span)
/// move down; the page grows. The stretched region is recorded.
ExpansionZone expandZone(
  NotePage page, {
  required double x,
  required double y,
  required double width,
  required double height,
  double dx = 0,
  double dy = 0,
}) {
  bool inY(double top, double bottom) => bottom > y && top < y + height;
  bool inX(double left, double right) => right > x && left < x + width;
  for (final s in page.strokes) {
    final b = s.bounds;
    var mx = 0.0, my = 0.0;
    if (dx != 0 && b.left >= x + width && inY(b.top, b.bottom)) mx = dx;
    if (dy != 0 && b.top >= y + height && inX(b.left, b.right)) my = dy;
    if (mx != 0 || my != 0) _shiftStroke(s, mx, my);
  }
  void move(double ox, double oy, void Function(double, double) apply) {
    var mx = 0.0, my = 0.0;
    if (dx != 0 && ox >= x + width && inY(oy, oy + 10)) mx = dx;
    if (dy != 0 && oy >= y + height && inX(ox, ox + 10)) my = dy;
    if (mx != 0 || my != 0) apply(mx, my);
  }

  for (final t in page.texts) {
    move(t.x, t.y, (mx, my) {
      t.x += mx;
      t.y += my;
    });
  }
  for (final im in page.images) {
    move(im.x, im.y, (mx, my) {
      im.x += mx;
      im.y += my;
    });
  }
  for (final m in page.masks) {
    move(m.x, m.y, (mx, my) {
      m.x += mx;
      m.y += my;
    });
  }
  if (!page.isPdf) {
    page.width += dx;
    page.height += dy;
  } else {
    page.marginRight += dx;
    page.marginBottom += dy;
  }
  final zone = ExpansionZone(
    x: x,
    y: y,
    width: width + dx,
    height: height + dy,
  );
  page.expansionZones.add(zone);
  return zone;
}

/// Smart-eraser filter: which strokes the eraser may touch.
class EraserFilter {
  const EraserFilter({
    this.mode = 'all', // all|highlighter|color|pen|handwriting|shape|layer
    this.colorValue,
    this.pen,
    this.layerId,
  });
  final String mode;
  final int? colorValue;
  final PenType? pen;
  final String? layerId;

  bool allowsStroke(NotePage page, Stroke s) {
    if (s.locked) return false;
    if (page.layerLocked(page.layerIdForStroke(s))) return false;
    return switch (mode) {
      'highlighter' => s.pen == PenType.highlighter,
      'color' => colorValue != null && _sameColor(s.colorValue, colorValue!),
      'pen' => pen != null && s.pen == pen,
      'handwriting' => !s.shape,
      'shape' => s.shape,
      'layer' => layerId != null && page.layerIdForStroke(s) == layerId,
      _ => true,
    };
  }

  bool allowsText(NotePage page, TextItem t) {
    if (!t.erasable || t.locked) return false;
    if (page.layerLocked(page.layerIdForText(t))) return false;
    return switch (mode) {
      'all' || 'handwriting' => true,
      'color' => colorValue != null && _sameColor(t.colorValue, colorValue!),
      'layer' => layerId != null && page.layerIdForText(t) == layerId,
      _ => false,
    };
  }

  bool allowsMask(NotePage page, MaskRect m) {
    if (m.locked) return false;
    if (page.layerLocked(page.layerIdForMask(m))) return false;
    return mode == 'all' ||
        (mode == 'layer' &&
            layerId != null &&
            page.layerIdForMask(m) == layerId);
  }

  static bool _sameColor(int a, int b) => (a & 0x00FFFFFF) == (b & 0x00FFFFFF);
}

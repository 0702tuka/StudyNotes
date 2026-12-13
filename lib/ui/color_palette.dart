import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A family of related colors, ordered dark → light.
class ColorGroup {
  const ColorGroup(this.name, this.colors);
  final String name;
  final List<int> colors;
}

List<int> _shades(double hue, {double sat = 0.78}) => [
  for (final light in [0.20, 0.33, 0.47, 0.62, 0.78, 0.90])
    HSLColor.fromAHSL(
      1,
      hue,
      light > 0.8 ? sat * 0.75 : sat,
      light,
    ).toColor().toARGB32(),
];

/// Common colors grouped by family, each group dark → light
/// (e.g. dark red → red → light red → pale pink).
List<ColorGroup> groupedColors() => [
  const ColorGroup('グレー', [
    0xFF000000,
    0xFF212121,
    0xFF424242,
    0xFF616161,
    0xFF9E9E9E,
    0xFFBDBDBD,
    0xFFE0E0E0,
    0xFFFFFFFF,
  ]),
  ColorGroup('赤', _shades(0, sat: 0.82)),
  ColorGroup('オレンジ', _shades(28, sat: 0.9)),
  ColorGroup('黄', _shades(52, sat: 0.95)),
  ColorGroup('緑', _shades(130, sat: 0.62)),
  ColorGroup('青緑', _shades(174, sat: 0.72)),
  ColorGroup('青', _shades(212, sat: 0.8)),
  ColorGroup('紫', _shades(265, sat: 0.62)),
  ColorGroup('ピンク', _shades(332, sat: 0.8)),
  const ColorGroup('茶', [
    0xFF3E2723,
    0xFF5D4037,
    0xFF795548,
    0xFFA1887F,
    0xFFBCAAA4,
    0xFFD7CCC8,
    0xFFEFEBE9,
  ]),
];

/// All grouped colors flattened (group order, dark → light inside).
List<int> allGroupedColors() => [for (final g in groupedColors()) ...g.colors];

/// '#RRGGBB' for an ARGB color value.
String colorToHex(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// Parses '#RRGGBB', 'RRGGBB', '#RGB' or '#AARRGGBB'. Null when invalid.
int? parseHexColor(String input) {
  var s = input.trim().replaceFirst('#', '');
  if (s.length == 3) {
    s = s.split('').map((c) => '$c$c').join();
  }
  if (s.length == 6) s = 'FF$s';
  if (s.length != 8) return null;
  return int.tryParse(s, radix: 16);
}

/// HSV (hue 0-360, saturation/value 0-1) → opaque ARGB.
int hsvToArgb(double hue, double saturation, double value) => HSVColor.fromAHSV(
  1,
  hue % 360,
  saturation.clamp(0, 1),
  value.clamp(0, 1),
).toColor().toARGB32();

/// ARGB → (hue, saturation, value).
(double, double, double) argbToHsv(int argb) {
  final hsv = HSVColor.fromColor(Color(argb));
  return (hsv.hue, hsv.saturation, hsv.value);
}

/// Shared color dialog: HSV picker (saturation/value plane + hue bar +
/// hex input) and a grouped swatch list (dark → light per family).
Future<int?> showColorPalette(
  BuildContext context, {
  required String title,
  required int current,
}) {
  return showDialog<int>(
    context: context,
    builder: (ctx) => _ColorPaletteDialog(title: title, current: current),
  );
}

class _ColorPaletteDialog extends StatefulWidget {
  const _ColorPaletteDialog({required this.title, required this.current});
  final String title;
  final int current;

  @override
  State<_ColorPaletteDialog> createState() => _ColorPaletteDialogState();
}

class _ColorPaletteDialogState extends State<_ColorPaletteDialog> {
  late double _hue;
  late double _sat;
  late double _val;
  bool _picker = true;
  late final TextEditingController _hex;

  int get _argb => hsvToArgb(_hue, _sat, _val);

  @override
  void initState() {
    super.initState();
    final hsv = argbToHsv(widget.current);
    _hue = hsv.$1;
    _sat = hsv.$2;
    _val = hsv.$3;
    _hex = TextEditingController(text: colorToHex(widget.current));
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _setHsv(double h, double s, double v) {
    setState(() {
      _hue = h % 360;
      _sat = s.clamp(0, 1);
      _val = v.clamp(0, 1);
      _hex.text = colorToHex(_argb);
    });
  }

  void _setColor(int argb) {
    final (h, s, v) = argbToHsv(argb);
    // Keep hue when the color is gray/black/white so the plane stays put.
    _setHsv(s == 0 ? _hue : h, s, v);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
      title: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Color(_argb),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: Color(_argb).withValues(alpha: 0.55),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  colorToHex(_argb),
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  children: [
                    for (final (value, label) in const [
                      (true, '自由に作る'),
                      (false, '色一覧'),
                    ])
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setState(() => _picker = value),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: _picker == value
                                  ? scheme.surface
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: _picker == value
                                  ? const [
                                      BoxShadow(
                                        color: Colors.black12,
                                        blurRadius: 8,
                                        offset: Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _picker == value
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                switchInCurve: Curves.easeOut,
                child: KeyedSubtree(
                  key: ValueKey(_picker),
                  child: _picker ? _buildPicker() : _buildSwatches(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _argb),
          child: const Text('この色にする'),
        ),
      ],
    );
  }

  Widget _buildPicker() {
    final hueColor = HSVColor.fromAHSV(1, _hue, 1, 1).toColor();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Saturation (x) × value (y) plane.
        LayoutBuilder(
          builder: (ctx, constraints) {
            final w = constraints.maxWidth;
            const h = 220.0;
            void update(Offset p) => _setHsv(_hue, p.dx / w, 1 - p.dy / h);
            return GestureDetector(
              onPanDown: (d) => update(d.localPosition),
              onPanUpdate: (d) => update(d.localPosition),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 16,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    width: w,
                    height: h,
                    child: Stack(
                      children: [
                        Positioned.fill(child: ColoredBox(color: hueColor)),
                        const Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Colors.white, Colors.transparent],
                              ),
                            ),
                          ),
                        ),
                        const Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Colors.black],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: _sat * w - 13,
                          top: (1 - _val) * h - 13,
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: Color(_argb),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: const [
                                BoxShadow(color: Colors.black38, blurRadius: 4),
                              ],
                            ),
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
        const SizedBox(height: 16),
        // Hue bar.
        LayoutBuilder(
          builder: (ctx, constraints) {
            final w = constraints.maxWidth;
            void update(Offset p) =>
                _setHsv((p.dx / w).clamp(0, 1) * 360, _sat, _val);
            return GestureDetector(
              onPanDown: (d) => update(d.localPosition),
              onPanUpdate: (d) => update(d.localPosition),
              child: SizedBox(
                width: w,
                height: 28,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFFFF0000),
                              Color(0xFFFFFF00),
                              Color(0xFF00FF00),
                              Color(0xFF00FFFF),
                              Color(0xFF0000FF),
                              Color(0xFFFF00FF),
                              Color(0xFFFF0000),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: _hue / 360 * w - 13,
                      top: 1,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: hueColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: const [
                            BoxShadow(color: Colors.black38, blurRadius: 4),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(_argb).withValues(alpha: 0.75), Color(_argb)],
                ),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: Color(_argb).withValues(alpha: 0.5),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _hex,
                decoration: InputDecoration(
                  labelText: '16進数',
                  hintText: '#FF0000',
                  filled: true,
                  fillColor: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: 0.6),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  isDense: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[#0-9a-fA-F]')),
                  LengthLimitingTextInputFormatter(9),
                ],
                onChanged: (text) {
                  final parsed = parseHexColor(text);
                  if (parsed != null) {
                    final (h, s, v) = argbToHsv(parsed);
                    setState(() {
                      _hue = s == 0 ? _hue : h;
                      _sat = s;
                      _val = v;
                    });
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSwatches() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final group in groupedColors()) ...[
          Text(
            group.name,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in group.colors)
                InkWell(
                  onTap: () => _setColor(c),
                  borderRadius: BorderRadius.circular(999),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutBack,
                    width: c == _argb ? 42 : 36,
                    height: c == _argb ? 42 : 36,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: c == _argb ? Colors.white : Colors.black12,
                        width: c == _argb ? 3 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Color(c)
                              .withValues(alpha: c == _argb ? 0.65 : 0.25),
                          blurRadius: c == _argb ? 12 : 5,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: c == _argb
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
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}

/// Grouped color rows (family label + dark→light circles) for sheets.
/// [trailing] optionally decorates a circle (e.g. kept-star / check).
Widget groupedColorRows({
  required void Function(int color) onTap,
  void Function(int color)? onLongPress,
  Widget? Function(int color)? trailing,
  int? selected,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final group in groupedColors()) ...[
        Text(
          group.name,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final c in group.colors)
              InkWell(
                onTap: () => onTap(c),
                onLongPress: onLongPress == null ? null : () => onLongPress(c),
                borderRadius: BorderRadius.circular(999),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutBack,
                  width: selected == c ? 44 : 38,
                  height: selected == c ? 44 : 38,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected == c ? Colors.white : Colors.black12,
                      width: selected == c ? 3 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Color(c)
                            .withValues(alpha: selected == c ? 0.65 : 0.25),
                        blurRadius: selected == c ? 12 : 5,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: trailing?.call(c),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
      ],
    ],
  );
}

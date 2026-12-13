import 'package:flutter/material.dart';

/// Shared color palette dialog: swatch grid + RGB sliders for free colors.
Future<int?> showColorPalette(
  BuildContext context, {
  required String title,
  required int current,
}) {
  const palette = [
    0xFF4C7DD9,
    0xFFE85D75,
    0xFFF2A93B,
    0xFF3FA46A,
    0xFF7B61C9,
    0xFF2E9BE6,
    0xFFEF7AA0,
    0xFF8A93A6,
    0xFF26A6A0,
    0xFFD32F2F,
    0xFF5C6BC0,
    0xFF9CCC65,
    0xFFFFCA28,
    0xFF8D6E63,
    0xFF455A64,
    0xFFAB47BC,
    0xFFEC407A,
    0xFF66BB6A,
    0xFF42A5F5,
    0xFF78909C,
    0xFFFFFFFF,
    0xFFF5F0E6,
    0xFFFFF3E0,
    0xFFE8F5E9,
    0xFFE3F2FD,
    0xFFFCE4EC,
    0xFFF3E5F5,
    0xFF212121,
    0xFF37474F,
    0xFF1A1A2E,
  ];
  var r = (current >> 16) & 0xFF;
  var g = (current >> 8) & 0xFF;
  var b = current & 0xFF;
  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final c in palette)
                    InkWell(
                      onTap: () => Navigator.pop(ctx, c),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.black12),
                        ),
                        child: c == current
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
              Container(
                height: 36,
                decoration: BoxDecoration(
                  color: Color.fromARGB(255, r, g, b),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.black12),
                ),
              ),
              for (final (label, value, set) in [
                ('赤', r, (int v) => r = v),
                ('緑', g, (int v) => g = v),
                ('青', b, (int v) => b = v),
              ])
                Row(
                  children: [
                    SizedBox(width: 28, child: Text(label)),
                    Expanded(
                      child: Slider(
                        value: value.toDouble(),
                        min: 0,
                        max: 255,
                        onChanged: (v) => setLocal(() => set(v.round())),
                      ),
                    ),
                    SizedBox(width: 36, child: Text('$value')),
                  ],
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, Color.fromARGB(255, r, g, b).toARGB32()),
            child: const Text('この色にする'),
          ),
        ],
      ),
    ),
  );
}

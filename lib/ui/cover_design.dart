import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import 'color_palette.dart';
import 'theme.dart';

/// Cover design presets for notebooks (Goodnotes/CollaNote style).
const coverStyles = <(String, String)>[
  ('pop', 'ポップ'),
  ('solid', 'ソリッド'),
  ('gradient', 'グラデーション'),
  ('dots', 'ドット'),
  ('stripes', 'ストライプ'),
  ('check', 'チェック'),
  ('gingham', 'ギンガム'),
  ('tape', 'マステ'),
];

/// Built-in cover stickers, drawn as vectors (no emoji, no assets).
const coverStickers = <(String, String)>[
  ('star', '星'),
  ('heart', 'ハート'),
  ('sticky', '付箋'),
  ('tape', 'マスキングテープ'),
  ('speech', '吹き出し'),
  ('check', 'チェック'),
  ('arrow', '矢印'),
  ('flower', '花'),
];

/// Draws a notebook cover. Fills its parent; caller provides size/clipping.
/// [text], [sticker], [imagePath] and [tapeColor] come from the cover
/// maker; [customStamps] resolves 'custom:<id>' handwriting stickers.
class CoverDesign extends StatelessWidget {
  const CoverDesign({
    super.key,
    required this.style,
    required this.colorValue,
    this.text = '',
    this.sticker,
    this.imagePath,
    this.tapeColor,
    this.customStamps = const [],
  });

  final String style;
  final int colorValue;
  final String text;
  final String? sticker;
  final String? imagePath;
  final int? tapeColor;
  final List<CustomStamp> customStamps;

  factory CoverDesign.forNote(
    Note note, {
    List<CustomStamp> stamps = const [],
  }) {
    return CoverDesign(
      style: note.coverStyle,
      colorValue: note.colorValue,
      text: note.coverText,
      sticker: note.coverSticker,
      imagePath: note.coverImagePath,
      tapeColor: note.coverTapeColor,
      customStamps: stamps,
    );
  }

  @override
  Widget build(BuildContext context) {
    final base = Color(colorValue);
    final hasPhoto = imagePath != null && File(imagePath!).existsSync();
    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasPhoto)
          Image.file(File(imagePath!), fit: BoxFit.cover)
        else
          CustomPaint(painter: _CoverPainter(style, base), size: Size.infinite),
        if (hasPhoto)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, base.withValues(alpha: 0.45)],
              ),
            ),
          ),
        if (tapeColor != null)
          Positioned(
            top: 10,
            left: 0,
            right: 0,
            child: Center(child: MaskingTape(color: Color(tapeColor!))),
          ),
        if (sticker != null)
          Positioned(
            right: 10,
            bottom: 10,
            child: CoverSticker(
              sticker: sticker!,
              color: base,
              customStamps: customStamps,
            ),
          ),
        if (text.isNotEmpty)
          Positioned(
            left: 12,
            right: 56,
            bottom: 10,
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                shadows: [Shadow(color: Colors.black38, blurRadius: 4)],
              ),
            ),
          ),
      ],
    );
  }
}

/// A translucent masking-tape strip with torn edges and a stripe pattern.
/// Also used as the visual for tape-style memorization masks.
class MaskingTape extends StatelessWidget {
  const MaskingTape({
    super.key,
    required this.color,
    this.width = 92,
    this.height = 24,
    this.angle = -0.04,
  });

  final Color color;
  final double width;
  final double height;
  final double angle;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: CustomPaint(
        size: Size(width, height),
        painter: MaskingTapePainter(color),
      ),
    );
  }
}

class MaskingTapePainter extends CustomPainter {
  MaskingTapePainter(this.color, {this.alpha = 0.75});

  final Color color;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    paintTape(canvas, Offset.zero & size, color, alpha: alpha);
  }

  /// Paints tape inside [rect] (shared with the page painter for masks).
  static void paintTape(
    Canvas canvas,
    Rect rect,
    Color color, {
    double alpha = 0.75,
  }) {
    final path = Path();
    const tooth = 5.0;
    path.moveTo(rect.left, rect.top);
    // Torn left/right edges.
    for (var y = rect.top; y < rect.bottom; y += tooth) {
      path.lineTo(rect.left + ((y ~/ tooth).isEven ? 2.5 : 0), y);
    }
    path.lineTo(rect.left, rect.bottom);
    path.lineTo(rect.right, rect.bottom);
    for (var y = rect.bottom; y > rect.top; y -= tooth) {
      path.lineTo(rect.right - ((y ~/ tooth).isEven ? 2.5 : 0), y);
    }
    path.close();
    canvas.save();
    canvas.clipPath(path);
    canvas.drawRect(rect, Paint()..color = color.withValues(alpha: alpha));
    final stripe = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 5;
    for (var x = rect.left - rect.height; x < rect.right; x += 18) {
      canvas.drawLine(
        Offset(x, rect.bottom),
        Offset(x + rect.height, rect.top),
        stripe,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(MaskingTapePainter old) =>
      old.color != color || old.alpha != alpha;
}

/// One cover sticker, vector-drawn. 'custom:<stampId>' renders the
/// user's handwriting stamp strokes scaled into the box.
class CoverSticker extends StatelessWidget {
  const CoverSticker({
    super.key,
    required this.sticker,
    required this.color,
    this.size = 44,
    this.customStamps = const [],
  });

  final String sticker;
  final Color color;
  final double size;
  final List<CustomStamp> customStamps;

  @override
  Widget build(BuildContext context) {
    if (sticker.startsWith('custom:')) {
      final id = sticker.substring('custom:'.length);
      final stamp = customStamps.where((s) => s.id == id).firstOrNull;
      if (stamp != null) {
        return Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: CustomPaint(painter: _StampStickerPainter(stamp)),
        );
      }
    }
    if (sticker == 'tape') {
      return MaskingTape(color: color, width: size * 1.6, height: size * 0.45);
    }
    return CustomPaint(
      size: Size.square(size),
      painter: _StickerPainter(sticker, color),
    );
  }
}

class _StampStickerPainter extends CustomPainter {
  _StampStickerPainter(this.stamp);
  final CustomStamp stamp;

  @override
  void paint(Canvas canvas, Size size) {
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final s in stamp.strokes) {
      for (final p in s.points) {
        minX = math.min(minX, p.x);
        minY = math.min(minY, p.y);
        maxX = math.max(maxX, p.x);
        maxY = math.max(maxY, p.y);
      }
    }
    if (!minX.isFinite || maxX <= minX || maxY <= minY) return;
    final scale = math.min(
      (size.width - 12) / (maxX - minX),
      (size.height - 12) / (maxY - minY),
    );
    canvas.translate(
      (size.width - (maxX - minX) * scale) / 2 - minX * scale,
      (size.height - (maxY - minY) * scale) / 2 - minY * scale,
    );
    canvas.scale(scale);
    for (final s in stamp.strokes) {
      final paint = Paint()
        ..color = Color(s.colorValue)
        ..strokeWidth = math.max(s.width, 1.6 / scale)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final path = Path();
      for (var i = 0; i < s.points.length; i++) {
        final p = s.points[i];
        if (i == 0) {
          path.moveTo(p.x, p.y);
        } else {
          path.lineTo(p.x, p.y);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_StampStickerPainter old) => old.stamp != stamp;
}

class _StickerPainter extends CustomPainter {
  _StickerPainter(this.kind, this.color);
  final String kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final fill = Paint()..color = Colors.white;
    final accent = Paint()..color = color;
    // White halo disc behind most stickers so they pop on any cover.
    if (kind != 'sticky') {
      canvas.drawCircle(Offset(w / 2, h / 2), w * 0.48, fill);
    }
    switch (kind) {
      case 'heart':
        final path = Path()
          ..moveTo(w * 0.5, h * 0.78)
          ..cubicTo(w * 0.1, h * 0.5, w * 0.22, h * 0.18, w * 0.5, h * 0.36)
          ..cubicTo(w * 0.78, h * 0.18, w * 0.9, h * 0.5, w * 0.5, h * 0.78)
          ..close();
        canvas.drawPath(path, Paint()..color = const Color(0xFFF26D8D));
      case 'sticky':
        canvas.save();
        canvas.translate(w / 2, h / 2);
        canvas.rotate(-0.08);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: w * 0.8,
              height: h * 0.8,
            ),
            const Radius.circular(4),
          ),
          Paint()..color = const Color(0xFFFFE58A),
        );
        final line = Paint()
          ..color = Colors.black26
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(-w * 0.26, -h * 0.12),
          Offset(w * 0.26, -h * 0.12),
          line,
        );
        canvas.drawLine(
          Offset(-w * 0.26, h * 0.08),
          Offset(w * 0.12, h * 0.08),
          line,
        );
        canvas.restore();
      case 'speech':
        final bubble = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.16, h * 0.2, w * 0.68, h * 0.48),
          Radius.circular(w * 0.16),
        );
        canvas.drawRRect(bubble, accent);
        final tail = Path()
          ..moveTo(w * 0.34, h * 0.66)
          ..lineTo(w * 0.3, h * 0.86)
          ..lineTo(w * 0.52, h * 0.66)
          ..close();
        canvas.drawPath(tail, accent);
        for (var i = 0; i < 3; i++) {
          canvas.drawCircle(
            Offset(w * (0.34 + i * 0.16), h * 0.44),
            w * 0.045,
            fill,
          );
        }
      case 'check':
        final path = Path()
          ..moveTo(w * 0.26, h * 0.54)
          ..lineTo(w * 0.44, h * 0.72)
          ..lineTo(w * 0.76, h * 0.3);
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFF2FA36B)
            ..strokeWidth = w * 0.11
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      case 'arrow':
        final path = Path()
          ..moveTo(w * 0.22, h * 0.5)
          ..lineTo(w * 0.66, h * 0.5);
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..strokeWidth = w * 0.11
            ..strokeCap = StrokeCap.round,
        );
        final head = Path()
          ..moveTo(w * 0.56, h * 0.28)
          ..lineTo(w * 0.8, h * 0.5)
          ..lineTo(w * 0.56, h * 0.72)
          ..close();
        canvas.drawPath(head, accent);
      case 'flower':
        for (var i = 0; i < 5; i++) {
          final a = i * math.pi * 2 / 5 - math.pi / 2;
          canvas.drawCircle(
            Offset(
              w / 2 + math.cos(a) * w * 0.2,
              h / 2 + math.sin(a) * h * 0.2,
            ),
            w * 0.17,
            Paint()..color = const Color(0xFFF49AC1),
          );
        }
        canvas.drawCircle(
          Offset(w / 2, h / 2),
          w * 0.13,
          Paint()..color = const Color(0xFFF2C94C),
        );
      default: // star
        final path = Path();
        for (var i = 0; i < 10; i++) {
          final r = i.isEven ? w * 0.36 : w * 0.16;
          final a = i * math.pi / 5 - math.pi / 2;
          final x = w / 2 + math.cos(a) * r;
          final y = h / 2 + math.sin(a) * r;
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        path.close();
        canvas.drawPath(path, Paint()..color = const Color(0xFFF2C94C));
    }
  }

  @override
  bool shouldRepaint(_StickerPainter old) =>
      old.kind != kind || old.color != color;
}

class _CoverPainter extends CustomPainter {
  _CoverPainter(this.style, this.base);
  final String style;
  final Color base;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final light = Color.lerp(base, Colors.white, 0.35)!;
    final dark = Color.lerp(base, Colors.black, 0.22)!;
    switch (style) {
      case 'solid':
        canvas.drawRect(rect, Paint()..color = base);
        canvas.drawRect(
          Rect.fromLTWH(size.width * 0.88, 0, size.width * 0.035, size.height),
          Paint()..color = dark,
        );
      case 'gradient':
        canvas.drawRect(
          rect,
          Paint()
            ..shader = LinearGradient(
              colors: [light, base, dark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(rect),
        );
      case 'dots':
        canvas.drawRect(rect, Paint()..color = light);
        final dot = Paint()..color = Colors.white.withValues(alpha: 0.75);
        const step = 22.0;
        var row = 0;
        for (var y = step / 2; y < size.height; y += step, row++) {
          for (
            var x = step / 2 + (row.isOdd ? step / 2 : 0);
            x < size.width;
            x += step
          ) {
            canvas.drawCircle(Offset(x, y), 3.2, dot);
          }
        }
        canvas.drawRect(
          Rect.fromLTWH(0, 0, size.width * 0.07, size.height),
          Paint()..color = base,
        );
      case 'stripes':
        canvas.drawRect(rect, Paint()..color = base);
        final stripe = Paint()..color = Colors.white.withValues(alpha: 0.35);
        const w = 14.0;
        for (var x = -size.height; x < size.width; x += w * 2) {
          final path = Path()
            ..moveTo(x, size.height)
            ..lineTo(x + size.height, 0)
            ..lineTo(x + size.height + w, 0)
            ..lineTo(x + w, size.height)
            ..close();
          canvas.drawPath(path, stripe);
        }
      case 'check':
        canvas.drawRect(rect, Paint()..color = light);
        final line = Paint()
          ..color = base.withValues(alpha: 0.45)
          ..strokeWidth = 7;
        const step = 30.0;
        for (var x = step; x < size.width; x += step) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
        }
        for (var y = step; y < size.height; y += step) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
        }
      case 'gingham':
        canvas.drawRect(rect, Paint()..color = Colors.white);
        final band = Paint()..color = base.withValues(alpha: 0.35);
        const step = 36.0;
        for (var x = 0.0; x < size.width; x += step * 2) {
          canvas.drawRect(Rect.fromLTWH(x, 0, step, size.height), band);
        }
        for (var y = 0.0; y < size.height; y += step * 2) {
          canvas.drawRect(Rect.fromLTWH(0, y, size.width, step), band);
        }
        canvas.drawRect(
          Rect.fromLTWH(0, 0, size.width * 0.07, size.height),
          Paint()..color = base,
        );
      case 'tape':
        canvas.drawRect(rect, Paint()..color = light);
        // Two diagonal masking-tape strips across the cover.
        canvas.save();
        canvas.translate(size.width / 2, size.height / 2);
        canvas.rotate(-0.32);
        MaskingTapePainter.paintTape(
          canvas,
          Rect.fromCenter(
            center: Offset(0, -size.height * 0.22),
            width: size.width * 1.4,
            height: 30,
          ),
          base,
          alpha: 0.8,
        );
        MaskingTapePainter.paintTape(
          canvas,
          Rect.fromCenter(
            center: Offset(0, size.height * 0.24),
            width: size.width * 1.4,
            height: 30,
          ),
          Color.lerp(base, Colors.white, 0.45)!,
          alpha: 0.85,
        );
        canvas.restore();
      default: // pop: solid + darker band
        canvas.drawRect(rect, Paint()..color = base);
        canvas.drawRect(
          Rect.fromLTWH(size.width * 0.86, 0, size.width * 0.06, size.height),
          Paint()..color = dark,
        );
        canvas.drawRect(
          Rect.fromLTWH(0, size.height * 0.78, size.width, size.height * 0.06),
          Paint()..color = Colors.white.withValues(alpha: 0.35),
        );
    }
  }

  @override
  bool shouldRepaint(_CoverPainter old) =>
      old.style != style || old.base != base;
}

/// Cover maker sheet for an existing note: color, pattern, text,
/// sticker, photo, masking tape, subject auto-cover and theme-linked
/// color. Saves through the library notifier.
Future<void> showCoverMaker(
  BuildContext context,
  WidgetRef ref,
  Note note,
) async {
  var style = note.coverStyle;
  var color = note.colorValue;
  var sticker = note.coverSticker;
  var tape = note.coverTapeColor;
  var imagePath = note.coverImagePath;
  final textController = TextEditingController(text: note.coverText);
  final stamps = ref.read(libraryProvider)?.settings.customStamps ?? const [];
  final theme = resolveTheme(ref.read(libraryProvider)?.settings);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        Widget label(String t) => Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Text(
            t,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
        );
        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              8,
              20,
              20 + MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Text(
                      '表紙メーカー',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () {
                        ref.read(libraryProvider.notifier).mutate((_) {
                          note.coverStyle = style;
                          note.colorValue = color;
                          note.coverText = textController.text.trim();
                          note.coverSticker = sticker;
                          note.coverTapeColor = tape;
                          note.coverImagePath = imagePath;
                          note.updatedAt = DateTime.now();
                        });
                        Navigator.pop(ctx);
                      },
                      child: const Text('保存'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(
                    StudyTokens.of(ctx).cardRadius,
                  ),
                  child: SizedBox(
                    height: 150,
                    width: double.infinity,
                    child: CoverDesign(
                      style: style,
                      colorValue: color,
                      text: textController.text,
                      sticker: sticker,
                      imagePath: imagePath,
                      tapeColor: tape,
                      customStamps: stamps,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => setLocal(() {
                        // Subject auto-cover: subject color + pop pattern.
                        color = subjectColor(note.subject).toARGB32();
                        style = 'pop';
                        imagePath = null;
                      }),
                      icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                      label: const Text('教科で自動'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => setLocal(() {
                        color = theme.accent.toARGB32();
                        style = 'gradient';
                        imagePath = null;
                      }),
                      icon: const Icon(Icons.palette_outlined, size: 18),
                      label: const Text('テーマカラー'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final files = await FilePicker.pickFiles(
                          type: FileType.image,
                        );
                        if (files.isEmpty || files.first.path == null) return;
                        final dest = await ref
                            .read(storageProvider)
                            .importFile(files.first.path!, 'covers');
                        setLocal(() => imagePath = dest);
                      },
                      icon: const Icon(Icons.photo_outlined, size: 18),
                      label: const Text('写真'),
                    ),
                    if (imagePath != null)
                      OutlinedButton.icon(
                        onPressed: () => setLocal(() => imagePath = null),
                        icon: const Icon(Icons.hide_image_outlined, size: 18),
                        label: const Text('写真を外す'),
                      ),
                  ],
                ),
                label('柄'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (id, name) in coverStyles)
                      ChoiceChip(
                        label: Text(name),
                        selected: style == id && imagePath == null,
                        onSelected: (_) => setLocal(() {
                          style = id;
                          imagePath = null;
                        }),
                      ),
                  ],
                ),
                label('色'),
                Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () async {
                        final picked = await showColorPalette(
                          ctx,
                          title: '表紙の色',
                          current: color,
                        );
                        if (picked != null) setLocal(() => color = picked);
                      },
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Color(color),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(ctx).colorScheme.outlineVariant,
                          ),
                        ),
                        child: const Icon(
                          Icons.colorize_outlined,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    for (final c in const [
                      0xFFF49AC1,
                      0xFF62B6E8,
                      0xFF8BC48A,
                      0xFFB39DDB,
                      0xFFFF9E7D,
                      0xFFF2C94C,
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setLocal(() => color = c),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Color(c),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                label('表紙の文字'),
                TextField(
                  controller: textController,
                  decoration: const InputDecoration(
                    hintText: '例：期末テスト対策、Unit 3',
                  ),
                  onChanged: (_) => setLocal(() {}),
                ),
                label('ステッカー'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('なし'),
                      selected: sticker == null,
                      onSelected: (_) => setLocal(() => sticker = null),
                    ),
                    for (final (id, name) in coverStickers)
                      ChoiceChip(
                        avatar: CoverSticker(
                          sticker: id,
                          color: Color(color),
                          size: 20,
                        ),
                        label: Text(name),
                        selected: sticker == id,
                        onSelected: (_) => setLocal(() => sticker = id),
                      ),
                    for (final stamp in stamps)
                      ChoiceChip(
                        avatar: CoverSticker(
                          sticker: 'custom:${stamp.id}',
                          color: Color(color),
                          size: 20,
                          customStamps: stamps,
                        ),
                        label: Text(stamp.name),
                        selected: sticker == 'custom:${stamp.id}',
                        onSelected: (_) =>
                            setLocal(() => sticker = 'custom:${stamp.id}'),
                      ),
                  ],
                ),
                if (stamps.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      '手書きスタンプを登録すると、ここでステッカーにできます',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                label('マスキングテープ'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('なし'),
                      selected: tape == null,
                      onSelected: (_) => setLocal(() => tape = null),
                    ),
                    for (final c in const [
                      0xFFF49AC1,
                      0xFF62B6E8,
                      0xFFF2C94C,
                      0xFF8BC48A,
                      0xFFB39DDB,
                    ])
                      ChoiceChip(
                        avatar: MaskingTape(
                          color: Color(c),
                          width: 34,
                          height: 14,
                        ),
                        label: const Text(''),
                        selected: tape == c,
                        onSelected: (_) => setLocal(() => tape = c),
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

import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/ui/math_text.dart';
import 'package:studynote/ui/paper_painter.dart';
import 'package:studynote/ui/text_fonts.dart';

void main() {
  group('math formatting', () {
    test('fraction, sqrt, powers, subscripts, greek', () {
      expect(formatMath(r'\frac{a}{b}'), '(a)⁄(b)');
      expect(formatMath(r'x^2 + y_{n+1}'), 'x² + yₙ₊₁');
      expect(formatMath(r'\sqrt{b^2-4ac}'), '√(b²-4ac)');
      expect(formatMath(r'\pi r^2'), 'π r²');
      expect(formatMath(r'a \times b \leq c'), 'a × b ≤ c');
    });
  });

  group('red sheet hide color', () {
    test('red hides red, blue hides blue only', () {
      expect(PagePainter.isHiddenColor(0xFFE05252, 0xFFE05252), isTrue);
      expect(PagePainter.isHiddenColor(0xFFD32F2F, 0xFFE05252), isTrue);
      expect(PagePainter.isHiddenColor(0xFF4C7DD9, 0xFFE05252), isFalse);
      expect(PagePainter.isHiddenColor(0xFF4C7DD9, 0xFF1565C0), isTrue);
      expect(PagePainter.isHiddenColor(0xFF1A1A2E, 0xFFE05252), isFalse);
    });
  });

  group('text display', () {
    test('bullets and math', () {
      final t = TextItem(x: 0, y: 0, text: 'a\nb', bullet: 'number');
      expect(displayText(t), '1. a\n2. b');
      final m = TextItem(x: 0, y: 0, text: r'x^2', math: true);
      expect(displayText(m), 'x²');
    });
  });

  group('model JSON round trips (new fields)', () {
    test('stroke recording link, text style, image crop, mask, template', () {
      final page = NotePage(
        templateImagePath: '/tmp/tpl.png',
        strokes: [
          Stroke(
            pen: PenType.ball,
            colorValue: 0xFF000000,
            width: 2,
            points: const [InkPoint(1, 2)],
            recordingId: 'rec1',
            recordingOffsetMs: 3500,
          ),
        ],
        texts: [
          TextItem(
            x: 1,
            y: 2,
            text: 'hi',
            italic: true,
            underline: true,
            align: 'center',
            bullet: 'check',
            math: true,
          ),
        ],
        images: [
          ImageItem(
            path: '/tmp/a.png',
            x: 0,
            y: 0,
            width: 10,
            height: 10,
            cropLeft: 0.1,
            cropTop: 0.2,
          ),
        ],
        masks: [MaskRect(x: 5, y: 6, width: 70, height: 30)],
      );
      final back = NotePage.fromJson(page.toJson());
      expect(back.templateImagePath, '/tmp/tpl.png');
      expect(back.strokes.single.recordingId, 'rec1');
      expect(back.strokes.single.recordingOffsetMs, 3500);
      expect(back.texts.single.italic, isTrue);
      expect(back.texts.single.align, 'center');
      expect(back.texts.single.bullet, 'check');
      expect(back.images.single.cropLeft, 0.1);
      expect(back.masks.single.width, 70);
    });

    test('old JSON defaults', () {
      final page = NotePage.fromJson({'id': 'p1'});
      expect(page.masks, isEmpty);
      expect(page.templateImagePath, isNull);
      final lib = Library.fromJson({});
      expect(lib.templates, isEmpty);
      expect(lib.settings.penPresets, isEmpty);
      expect(lib.settings.redSheetColor, 0xFFE05252);
    });

    test('library templates and pen presets round trip', () {
      final lib = Library(
        templates: [
          CustomTemplate(name: '方眼PDF', path: '/tmp/a.pdf', isPdf: true),
        ],
      );
      lib.settings.penPresets.add(
        PenPreset(
          name: '赤ペン',
          pen: PenType.ball,
          colorValue: 0xFFE05252,
          width: 3,
          opacity: 0.8,
        ),
      );
      final back = Library.fromJson(lib.toJson());
      expect(back.templates.single.isPdf, isTrue);
      expect(back.settings.penPresets.single.name, '赤ペン');
      expect(back.settings.penPresets.single.opacity, 0.8);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/ui/color_palette.dart';

void main() {
  group('hex', () {
    test('colorToHex', () {
      expect(colorToHex(0xFFFF0000), '#FF0000');
      expect(colorToHex(0xFF020101), '#020101');
      expect(colorToHex(0xFFABCDEF), '#ABCDEF');
    });
    test('parseHexColor', () {
      expect(parseHexColor('#FF0000'), 0xFFFF0000);
      expect(parseHexColor('00ff00'), 0xFF00FF00);
      expect(parseHexColor('#F00'), 0xFFFF0000);
      expect(parseHexColor('#80FF0000'), 0x80FF0000);
      expect(parseHexColor('#GGGGGG'), isNull);
      expect(parseHexColor('#12345'), isNull);
      expect(parseHexColor(''), isNull);
    });
    test('round trip', () {
      for (final c in allGroupedColors()) {
        expect(parseHexColor(colorToHex(c)), c);
      }
    });
  });

  group('hsv', () {
    test('primary colors', () {
      expect(hsvToArgb(0, 1, 1), 0xFFFF0000);
      expect(hsvToArgb(120, 1, 1), 0xFF00FF00);
      expect(hsvToArgb(240, 1, 1), 0xFF0000FF);
      expect(hsvToArgb(0, 0, 1), 0xFFFFFFFF);
      expect(hsvToArgb(0, 0, 0), 0xFF000000);
    });
    test('round trip', () {
      for (final c in [0xFFE85D75, 0xFF2E9BE6, 0xFF3FA46A, 0xFFF2A93B]) {
        final (h, s, v) = argbToHsv(c);
        final back = hsvToArgb(h, s, v);
        for (final shift in [16, 8, 0]) {
          expect(
            ((back >> shift) & 0xFF) - ((c >> shift) & 0xFF),
            inInclusiveRange(-1, 1),
          );
        }
      }
    });
    test('clamps and wraps hue', () {
      expect(hsvToArgb(360, 1, 1), hsvToArgb(0, 1, 1));
      expect(hsvToArgb(0, 2, 2), 0xFFFF0000);
    });
  });

  group('grouped colors', () {
    test('families exist and shades go dark to light', () {
      final groups = groupedColors();
      expect(groups.length, greaterThanOrEqualTo(9));
      expect(allGroupedColors().length, greaterThanOrEqualTo(48));
      for (final g in groups) {
        final lums = g.colors
            .map(
              (c) =>
                  (0.2126 * ((c >> 16) & 0xFF) +
                  0.7152 * ((c >> 8) & 0xFF) +
                  0.0722 * (c & 0xFF)),
            )
            .toList();
        for (var i = 1; i < lums.length; i++) {
          expect(
            lums[i],
            greaterThan(lums[i - 1]),
            reason: '${g.name} shade $i should be lighter',
          );
        }
      }
    });
  });
}

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/ink/ink_engine.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/holidays.dart';
import 'package:studynote/ui/ruler.dart';

void main() {
  group('Japanese holidays', () {
    test('fixed and Happy Monday holidays', () {
      expect(holidayName(DateTime(2026, 1, 1)), '元日');
      expect(holidayName(DateTime(2026, 1, 12)), '成人の日'); // 2nd Mon
      expect(holidayName(DateTime(2026, 2, 11)), '建国記念の日');
      expect(holidayName(DateTime(2026, 2, 23)), '天皇誕生日');
      expect(holidayName(DateTime(2026, 7, 20)), '海の日'); // 3rd Mon
      expect(holidayName(DateTime(2026, 8, 11)), '山の日');
      expect(holidayName(DateTime(2026, 10, 12)), 'スポーツの日');
      expect(holidayName(DateTime(2026, 11, 23)), '勤労感謝の日');
    });

    test('equinox approximations', () {
      expect(holidayName(DateTime(2026, 3, 20)), '春分の日');
      expect(holidayName(DateTime(2026, 9, 23)), '秋分の日');
      expect(holidayName(DateTime(2025, 3, 20)), '春分の日');
      expect(holidayName(DateTime(2024, 9, 22)), '秋分の日');
      expect(holidayName(DateTime(2030, 3, 20)), '春分の日');
    });

    test('substitute and citizens holidays', () {
      // 2026: 憲法記念日 5/3 is Sunday; 5/4, 5/5 are holidays -> 5/6.
      expect(holidayName(DateTime(2026, 5, 6)), '振替休日');
      // 2026: 敬老の日 9/21, 秋分の日 9/23 -> 9/22 is 国民の休日.
      expect(holidayName(DateTime(2026, 9, 21)), '敬老の日');
      expect(holidayName(DateTime(2026, 9, 22)), '国民の休日');
      // 2025 Golden Week substitute.
      expect(holidayName(DateTime(2025, 5, 6)), '振替休日');
    });

    test('ordinary days are not holidays, years differ', () {
      expect(holidayName(DateTime(2026, 6, 15)), isNull);
      expect(holidayName(DateTime(2019, 2, 23)), isNull); // no emperor day
      expect(holidayName(DateTime(2018, 12, 23)), '天皇誕生日');
      expect(japaneseHolidays(2026).length, greaterThanOrEqualTo(16));
    });
  });

  group('AlarmItem', () {
    test('nextFire respects weekdays and enabled', () {
      // 2026-12-14 is a Monday.
      final monday = DateTime(2026, 12, 14, 6, 0);
      final daily = AlarmItem(hour: 7, minute: 0);
      expect(daily.nextFire(monday), DateTime(2026, 12, 14, 7, 0));
      expect(
        daily.nextFire(DateTime(2026, 12, 14, 7, 0)),
        DateTime(2026, 12, 15, 7, 0),
      );
      final sundayOnly = AlarmItem(hour: 7, minute: 0, weekdays: [7]);
      expect(sundayOnly.nextFire(monday), DateTime(2026, 12, 20, 7, 0));
      expect(AlarmItem(enabled: false).nextFire(monday), isNull);
      expect(AlarmItem(weekdays: [1, 2, 3, 4, 5]).weekdaysLabel, '平日');
      expect(AlarmItem().weekdaysLabel, '毎日');
    });

    test('JSON round trip and old library compatibility', () {
      final lib = Library(
        alarms: [
          AlarmItem(label: '塾', hour: 16, minute: 30, weekdays: [2, 4]),
        ],
        dayLabels: [DayLabel(date: DateTime(2026, 12, 25), text: '提出日')],
      );
      final restored = Library.fromJson(lib.toJson());
      expect(restored.alarms.single.label, '塾');
      expect(restored.alarms.single.weekdays, [2, 4]);
      expect(restored.dayLabels.single.text, '提出日');
      expect(restored.dayLabels.single.date, DateTime(2026, 12, 25));

      final old = Library.fromJson({'version': 1, 'notes': []});
      expect(old.alarms, isEmpty);
      expect(old.dayLabels, isEmpty);
    });
  });

  group('Ruler body blocks drawing', () {
    const g = RulerGeometry(center: Offset(300, 200), angle: 0, length: 400);
    test('containsPoint inside/outside', () {
      expect(g.containsPoint(const Offset(300, 200)), isTrue);
      expect(g.containsPoint(const Offset(300, 228)), isTrue);
      expect(g.containsPoint(const Offset(300, 160)), isFalse);
      expect(g.containsPoint(const Offset(50, 200)), isFalse);
    });

    test('snap zone near top edge vs deep body', () {
      // Top edge is y=172; just below it is still the snap zone.
      expect(g.distanceToEdge(const Offset(300, 180)), lessThan(14));
      // Center of the body is far from the edge -> drawing blocked.
      expect(g.distanceToEdge(const Offset(300, 200)), greaterThan(14));
    });

    test('rotated ruler', () {
      const r = RulerGeometry(
        center: Offset(300, 200),
        angle: 1.5708,
        length: 400,
      );
      expect(r.containsPoint(const Offset(300, 350)), isTrue);
      expect(r.containsPoint(const Offset(450, 200)), isFalse);
    });
  });

  group('Pen character', () {
    test('width contrast differs by pen', () {
      // Fountain/brush swell much more with pressure than ball/mechanical.
      final fountainRatio =
          strokeWidthFor(PenType.fountain, 3, 1) /
          strokeWidthFor(PenType.fountain, 3, 0.1);
      expect(fountainRatio, greaterThan(3));
      final brushRatio =
          strokeWidthFor(PenType.brush, 3, 1) /
          strokeWidthFor(PenType.brush, 3, 0.1);
      expect(brushRatio, greaterThan(4));
      expect(
        strokeWidthFor(PenType.ball, 3, 0.1),
        strokeWidthFor(PenType.ball, 3, 1),
      );
      // Mechanical is finer than ball; highlighter much wider.
      expect(
        strokeWidthFor(PenType.mechanical, 3, 0.5),
        lessThan(strokeWidthFor(PenType.ball, 3, 0.5) * 0.7),
      );
      expect(
        strokeWidthFor(PenType.highlighter, 3, 0.5),
        greaterThan(strokeWidthFor(PenType.ball, 3, 0.5) * 4),
      );
      expect(PenType.highlighter.opacity, lessThan(0.5));
      expect(PenType.pencil.opacity, lessThan(PenType.ball.opacity));
    });
  });
}

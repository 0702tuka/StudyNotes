@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/ink/ink_engine.dart';
import 'package:studynote/models/models.dart';

import 'dart:math' as math;

import 'package:studynote/services/pin_lock.dart';
import 'package:studynote/services/storage.dart';
import 'package:studynote/ui/calculator.dart';
import 'package:studynote/services/alarm_service.dart';
import 'package:studynote/ui/exam_screen.dart';
import 'package:studynote/ui/ruler.dart';
import 'package:flutter/material.dart' show Offset;

void main() {
  group('models', () {
    test('library JSON round-trip preserves notes, margins and ink', () {
      final page = NotePage(
        pdfPath: '/tmp/material.pdf',
        pdfPageIndex: 2,
        pdfWidth: 595,
        pdfHeight: 842,
        marginRight: 420,
        marginTop: 40,
        strokes: [
          Stroke(
            pen: PenType.fountain,
            colorValue: 0xFFE05252,
            width: 3,
            points: const [
              InkPoint(700, 100, pressure: 0.2),
              InkPoint(760, 140, pressure: 0.9),
            ],
          ),
        ],
        texts: [TextItem(x: 650, y: 60, text: '解説')],
      );
      final lib = Library(
        notes: [
          Note(title: '数学プリント', subject: '数学', pages: [page]),
        ],
      );
      final restored = Library.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(lib.toJson())) as Map),
      );
      final p = restored.notes.single.pages.single;
      expect(p.canvasWidth, 595 + 420);
      expect(p.canvasHeight, 842 + 40);
      expect(p.strokes.single.points.last.pressure, 0.9);
      expect(p.texts.single.text, '解説');
      expect(restored.notes.single.title, '数学プリント');
    });

    test('duplicate note gets fresh ids', () {
      final note = Note(title: 'A');
      final copy = note.duplicate();
      expect(copy.id, isNot(note.id));
      expect(copy.pages.single.id, isNot(note.pages.single.id));
      expect(copy.title, contains('コピー'));
    });

    test('flashcard Leitner scheduling', () {
      final card = Flashcard(front: 'q', back: 'a');
      card.grade(true);
      expect(card.box, 1);
      expect(card.dueAt.isAfter(DateTime.now()), isTrue);
      card.grade(false);
      expect(card.box, 0);
      expect(card.isDue, isTrue);
      expect(card.accuracy, 0.5);
    });
  });

  group('ink engine', () {
    final stroke = Stroke(
      pen: PenType.ball,
      colorValue: 0xFF000000,
      width: 2,
      points: [for (var i = 0; i <= 10; i++) InkPoint(i * 10.0, 0)],
    );

    test('partial eraser splits a stroke', () {
      final result = erasePartial([stroke], const InkPoint(50, 0), 12);
      expect(result.length, 2);
      for (final s in result) {
        for (final p in s.points) {
          expect(p.distanceTo(const InkPoint(50, 0)), greaterThan(12));
        }
      }
    });

    test('stroke eraser removes touched strokes only', () {
      final far = Stroke(
        pen: PenType.ball,
        colorValue: 0,
        width: 2,
        points: const [InkPoint(0, 500), InkPoint(100, 500)],
      );
      final result = eraseStrokes([stroke, far], const InkPoint(50, 0), 10);
      expect(result, [far]);
    });

    test('smoothing keeps endpoints and adds points', () {
      final pts = [
        const InkPoint(0, 0),
        const InkPoint(10, 12),
        const InkPoint(20, 0),
        const InkPoint(30, 12),
      ];
      final smoothed = smoothPoints(pts);
      expect(smoothed.first.x, 0);
      expect(smoothed.last.x, 30);
      expect(smoothed.length, greaterThan(pts.length));
    });

    test('pressure changes fountain pen width', () {
      final s = Stroke(
        pen: PenType.fountain,
        colorValue: 0,
        width: 4,
        points: const [],
      );
      final light = strokeWidthAt(s, const InkPoint(0, 0, pressure: 0.05));
      final firm = strokeWidthAt(s, const InkPoint(0, 0, pressure: 1));
      expect(firm, greaterThan(light * 2));
    });

    test('lasso selects strokes inside polygon', () {
      final polygon = [
        const InkPoint(-10, -10),
        const InkPoint(120, -10),
        const InkPoint(120, 10),
        const InkPoint(-10, 10),
      ];
      expect(strokesInPolygon([stroke], polygon).length, 1);
      final moved = [
        const InkPoint(200, 200),
        const InkPoint(300, 200),
        const InkPoint(300, 300),
        const InkPoint(200, 300),
      ];
      expect(strokesInPolygon([stroke], moved), isEmpty);
    });

    test('undo/redo history', () {
      final h = StrokeHistory();
      h.push([]);
      h.push([stroke]);
      expect(h.undo([stroke, stroke]), [stroke]);
      expect(h.undo([stroke]), isEmpty);
      expect(h.redo([]), [stroke]);
    });
  });

  group('storage', () {
    test('atomic save and load round-trip with backup', () async {
      final tmp = await Directory.systemTemp.createTemp('studynote_test');
      addTearDown(() => tmp.delete(recursive: true));
      final storage = Storage(rootOverride: tmp);
      final lib = Library(notes: [Note(title: '保存テスト')]);
      await storage.save(lib);
      lib.notes.single.title = '更新後';
      await storage.save(lib);
      final loaded = await storage.load();
      expect(loaded.notes.single.title, '更新後');
      final bak = File('${tmp.path}/studynote/library.json.bak');
      expect(await bak.exists(), isTrue);
    });
  });

  test('Exam countdown and task JSON round-trip', () {
    final exam = Exam(
      title: '期末テスト',
      date: DateTime.now().add(const Duration(days: 10)),
      subject: '数学',
    );
    expect(exam.daysLeft, 10);
    final lib = Library(
      exams: [exam],
      tasks: [StudyTask(title: 'ワーク p.40', examId: exam.id, done: true)],
    );
    final restored = Library.fromJson(lib.toJson());
    expect(restored.exams.single.title, '期末テスト');
    expect(restored.tasks.single.done, isTrue);
    expect(restored.tasks.single.examId, exam.id);
  });

  group('shape recognition', () {
    List<InkPoint> jitter(List<InkPoint> pts) => [
      for (var i = 0; i < pts.length; i++)
        InkPoint(pts[i].x + (i.isEven ? 1.2 : -1.2), pts[i].y + (i % 3 - 1)),
    ];

    test('straight line snaps to endpoints', () {
      final pts = jitter([
        for (var i = 0; i <= 20; i++) InkPoint(i * 10.0, i * 2.0),
      ]);
      final shape = recognizeShape(pts);
      expect(shape, isNotNull);
      expect(shape!.length, 2);
    });

    test('rectangle snaps to corners', () {
      final pts = <InkPoint>[];
      for (var x = 0.0; x <= 200; x += 10) pts.add(InkPoint(x, 0));
      for (var y = 10.0; y <= 120; y += 10) pts.add(InkPoint(200, y));
      for (var x = 190.0; x >= 0; x -= 10) pts.add(InkPoint(x, 120));
      for (var y = 110.0; y >= 0; y -= 10) pts.add(InkPoint(0, y));
      final shape = recognizeShape(jitter(pts));
      expect(shape, isNotNull);
      expect(shape!.length, 5);
    });

    test('ellipse snaps to a closed curve', () {
      final pts = [
        for (var i = 0; i <= 40; i++)
          InkPoint(
            100 + 90 * math.cos(i / 40 * 2 * math.pi),
            80 + 60 * math.sin(i / 40 * 2 * math.pi),
          ),
      ];
      final shape = recognizeShape(jitter(pts));
      expect(shape, isNotNull);
      expect(shape!.length, 49);
    });

    test('handwriting-like stroke is left alone', () {
      // Small squiggle like a kana character.
      final pts = [
        for (var i = 0; i <= 30; i++)
          InkPoint(i * 1.2, 15 + 12 * math.sin(i / 3)),
      ];
      expect(recognizeShape(pts), isNull);
      // Open curve, not closed.
      final arc = [
        for (var i = 0; i <= 30; i++)
          InkPoint(
            100 + 90 * math.cos(i / 30 * math.pi),
            80 + 60 * math.sin(i / 30 * math.pi),
          ),
      ];
      expect(recognizeShape(arc), isNull);
    });
  });

  group('pin lock', () {
    test('sha256 matches the known vector for "abc"', () {
      final digest = sha256('abc'.codeUnits);
      final hex = digest.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      expect(
        hex,
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('hashPin stores no plaintext and verifies', () {
      final stored = hashPin('1234');
      expect(stored.contains('1234'), isFalse);
      expect(verifyPin('1234', stored), isTrue);
      expect(verifyPin('9999', stored), isFalse);
      expect(verifyPin('1234', ''), isFalse);
    });
  });

  test('new fields round-trip and old JSON gets defaults', () {
    final lib = Library(
      notes: [
        Note(
          title: '秘密',
          locked: true,
          pages: [NotePage(pdfText: '本文テキスト')],
        ),
      ],
      folders: [Folder(name: '鍵付き', locked: true)],
      cards: [
        Flashcard(
          front: 'q',
          back: 'a',
          imagePath: '/x/img.png',
          audioPath: '/x/a.m4a',
        ),
      ],
      settings: AppSettings(
        lockEnabled: true,
        lockPinHash: hashPin('4321'),
        shapeSnapEnabled: false,
        pencilKitEnabled: true,
      ),
    );
    final restored = Library.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(lib.toJson())) as Map),
    );
    expect(restored.notes.single.locked, isTrue);
    expect(restored.notes.single.pages.single.pdfText, '本文テキスト');
    expect(restored.folders.single.locked, isTrue);
    expect(restored.cards.single.imagePath, '/x/img.png');
    expect(restored.cards.single.audioPath, '/x/a.m4a');
    expect(restored.settings.lockEnabled, isTrue);
    expect(verifyPin('4321', restored.settings.lockPinHash), isTrue);
    expect(restored.settings.shapeSnapEnabled, isFalse);
    expect(restored.settings.pencilKitEnabled, isTrue);

    // Old-format JSON without the new keys.
    final old = Library.fromJson({
      'notes': [
        {
          'title': '旧ノート',
          'pages': [{}],
        },
      ],
      'folders': [
        {'name': '旧フォルダ'},
      ],
      'cards': [
        {'front': 'q', 'back': 'a'},
      ],
      'settings': <String, dynamic>{},
    });
    expect(old.notes.single.locked, isFalse);
    expect(old.notes.single.pages.single.pdfText, '');
    expect(old.folders.single.locked, isFalse);
    expect(old.cards.single.imagePath, isNull);
    expect(old.settings.lockEnabled, isFalse);
    expect(old.settings.lockPinHash, '');
    expect(old.settings.shapeSnapEnabled, isTrue);
    expect(old.settings.pencilKitEnabled, isFalse);
  });

  group('calculator', () {
    test('arithmetic, parentheses, percent', () {
      expect(evaluateExpression('1+2*3'), 7);
      expect(evaluateExpression('(1+2)*3'), 9);
      expect(evaluateExpression('10÷4'), 2.5);
      expect(evaluateExpression('-3+5'), 2);
      expect(evaluateExpression('200*10%'), 20);
      expect(evaluateExpression('1.5×2'), 3);
      expect(formatCalcResult(0.1 + 0.2), '0.3');
      expect(formatCalcResult(3.0), '3');
    });
    test('bad input throws', () {
      expect(() => evaluateExpression('1/0'), throwsFormatException);
      expect(() => evaluateExpression('(1+2'), throwsFormatException);
      expect(() => evaluateExpression(''), throwsFormatException);
      expect(() => evaluateExpression('1+'), throwsFormatException);
    });
  });

  test('TextItem erasable/font JSON round-trip and old defaults', () {
    final t = TextItem(
      x: 1,
      y: 2,
      text: '字',
      erasable: false,
      fontFamily: 'mincho',
    );
    final restored = TextItem.fromJson(t.toJson());
    expect(restored.erasable, isFalse);
    expect(restored.fontFamily, 'mincho');
    final old = TextItem.fromJson({'x': 0, 'y': 0, 'text': '旧'});
    expect(old.erasable, isTrue);
    expect(old.fontFamily, isNull);
  });

  test('history restores texts (eraser undo)', () {
    final h = StrokeHistory();
    final text = TextItem(x: 0, y: 0, text: '消えた');
    h.push([], texts: [text]);
    final strokes = h.undo([], currentTexts: []);
    expect(strokes, isEmpty);
    expect(h.restoredTexts!.single.text, '消えた');
    h.redo([], currentTexts: h.restoredTexts);
    expect(h.restoredTexts, isEmpty);
  });

  test('ruler edge projection snaps onto the line', () {
    const g = RulerGeometry(center: Offset(200, 100), angle: 0, length: 300);
    // Top edge is y = 100 - 28 = 72.
    expect(g.distanceToEdge(const Offset(200, 80)), closeTo(8, 0.001));
    final snapped = g.projectOntoEdge(const Offset(240, 90));
    expect(snapped.dy, closeTo(72, 0.001));
    expect(snapped.dx, closeTo(240, 0.001));
    // Beyond the end clamps to the segment.
    expect(g.projectOntoEdge(const Offset(999, 72)).dx, closeTo(350, 0.001));
  });

  test('calendar grid is 6 Sunday-first weeks covering the month', () {
    final days = calendarGridDays(2026, 12);
    expect(days.length, 42);
    expect(days.first.weekday, DateTime.sunday);
    expect(days.where((d) => d.month == 12).length, 31);
    expect(sameDay(DateTime(2026, 12, 14, 23), DateTime(2026, 12, 14)), isTrue);
    // Feb 2027 starts on Monday -> grid starts Jan 31 (Sunday).
    final feb = calendarGridDays(2027, 2);
    expect(feb.first, DateTime(2027, 1, 31));
    expect(feb.where((d) => d.month == 2).length, 28);
  });

  test('next alarm time rolls to tomorrow after the set time', () {
    expect(
      nextAlarmTime(DateTime(2026, 12, 14, 6, 30), 7, 0),
      DateTime(2026, 12, 14, 7, 0),
    );
    expect(
      nextAlarmTime(DateTime(2026, 12, 14, 7, 0), 7, 0),
      DateTime(2026, 12, 15, 7, 0),
    );
    expect(
      nextAlarmTime(DateTime(2026, 12, 14, 23, 0), 7, 30),
      DateTime(2026, 12, 15, 7, 30),
    );
    expect(alarmRemainingLabel(DateTime(2026, 12, 14, 6, 30), 7, 0), 'あと 30分');
    expect(alarmSounds.length, greaterThanOrEqualTo(10));
    expect(alarmSoundById('nope').id, alarmSounds.first.id);
  });

  test('kept colors, alarm settings and task date round-trip', () {
    final settings = AppSettings(
      keptPenColors: [1, 2, 3, 4, 5],
      alarmEnabled: true,
      alarmHour: 6,
      alarmMinute: 45,
      alarmSoundId: 'bell',
    );
    final restored = AppSettings.fromJson(settings.toJson());
    expect(restored.keptPenColors, [1, 2, 3, 4, 5]);
    expect(restored.alarmEnabled, isTrue);
    expect(restored.alarmHour, 6);
    expect(restored.alarmMinute, 45);
    expect(restored.alarmSoundId, 'bell');
    // Old JSON without the new fields gets defaults.
    final old = AppSettings.fromJson({});
    expect(old.keptPenColors, defaultKeptPenColors);
    expect(old.alarmEnabled, isFalse);
    expect(old.alarmSoundId, 'chime');

    final task = StudyTask(title: 'ワーク', date: DateTime(2026, 12, 20));
    expect(StudyTask.fromJson(task.toJson()).date, DateTime(2026, 12, 20));
    expect(StudyTask.fromJson({'title': 'x'}).date, isNull);
  });

  test('weekly event dates cover chosen weekdays within the range', () {
    // 2026-12-14 is a Monday.
    final mondays = weeklyEventDates(
      weekdays: {DateTime.monday},
      start: DateTime(2026, 12, 14),
      end: DateTime(2027, 1, 11),
    );
    expect(mondays, [
      DateTime(2026, 12, 14),
      DateTime(2026, 12, 21),
      DateTime(2026, 12, 28),
      DateTime(2027, 1, 4),
      DateTime(2027, 1, 11),
    ]);
    // Multiple weekdays, range starting mid-week, inclusive both ends.
    final tueThu = weeklyEventDates(
      weekdays: {DateTime.tuesday, DateTime.thursday},
      start: DateTime(2026, 12, 16), // Wednesday
      end: DateTime(2026, 12, 24), // Thursday
    );
    expect(tueThu, [
      DateTime(2026, 12, 17),
      DateTime(2026, 12, 22),
      DateTime(2026, 12, 24),
    ]);
    // Time parts are ignored; single matching day works.
    expect(
      weeklyEventDates(
        weekdays: {DateTime.sunday},
        start: DateTime(2026, 12, 13, 23, 59),
        end: DateTime(2026, 12, 13, 0, 1),
      ),
      [DateTime(2026, 12, 13)],
    );
    // No weekday / inverted range / no match -> empty.
    expect(
      weeklyEventDates(
        weekdays: {},
        start: DateTime(2026, 12, 14),
        end: DateTime(2026, 12, 31),
      ),
      isEmpty,
    );
    expect(
      weeklyEventDates(
        weekdays: {DateTime.monday},
        start: DateTime(2026, 12, 21),
        end: DateTime(2026, 12, 14),
      ),
      isEmpty,
    );
    expect(
      weeklyEventDates(
        weekdays: {DateTime.friday},
        start: DateTime(2026, 12, 14),
        end: DateTime(2026, 12, 17),
      ),
      isEmpty,
    );
  });

  test('schedule event JSON round-trip and old library compatibility', () {
    final event = ScheduleEvent(
      title: '塾・数学',
      date: DateTime(2026, 12, 14),
      startMinutes: 16 * 60 + 30,
      subject: '数学',
      colorValue: 0xFF4C7DD9,
      memo: 'テキスト持参',
      repeatGroupId: 'group1',
    );
    final restored = ScheduleEvent.fromJson(event.toJson());
    expect(restored.title, '塾・数学');
    expect(restored.date, DateTime(2026, 12, 14));
    expect(restored.startMinutes, 990);
    expect(restored.timeLabel, '16:30');
    expect(restored.subject, '数学');
    expect(restored.colorValue, 0xFF4C7DD9);
    expect(restored.memo, 'テキスト持参');
    expect(restored.repeatGroupId, 'group1');
    // All-day event omits optional fields.
    final allDay = ScheduleEvent(title: '部活', date: DateTime(2026, 12, 15));
    expect(allDay.timeLabel, '終日');
    expect(allDay.toJson().containsKey('startMinutes'), isFalse);
    expect(ScheduleEvent.fromJson(allDay.toJson()).repeatGroupId, isNull);
    // Library saved before events existed loads with an empty list.
    expect(Library.fromJson({'version': 1}).events, isEmpty);
    final lib = Library(events: [event]);
    expect(Library.fromJson(lib.toJson()).events.single.id, event.id);
  });
}

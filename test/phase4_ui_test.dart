import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:studynote/ink/beautify.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/image_warp.dart';
import 'package:studynote/services/library_provider.dart';
import 'package:studynote/services/mlkit_service.dart';
import 'package:studynote/services/ocr_card_parser.dart';
import 'package:studynote/services/storage.dart';
import 'package:studynote/ui/editor_screen.dart' show alignTextToRuling;
import 'package:studynote/ui/math_drill_screen.dart';
import 'package:studynote/ui/mlkit_models_screen.dart';
import 'package:studynote/ui/ocr_cards_screen.dart';
import 'package:studynote/ui/text_tools_dialog.dart';

class _Seeded extends LibraryNotifier {
  _Seeded(this._lib);
  final Library _lib;
  @override
  Library? build() => _lib;
}

Stroke _stroke(double x, double y, double w, double h) => Stroke(
  pen: PenType.ball,
  colorValue: 0xFF000000,
  width: 2,
  points: [InkPoint(x, y), InkPoint(x + w, y + h)],
);

void main() {
  group('ML Kit platform guard', () {
    test('desktop test host is unsupported and never touches plugin', () async {
      // The test host is not Android/iOS, mirroring Windows behaviour.
      expect(MlKit.isSupported, isFalse);
      await expectLater(
        MlKit.recognizeHandwriting([
          _stroke(0, 0, 10, 10),
        ], language: InkLanguage.japanese),
        throwsA(isA<MlKitUnavailable>()),
      );
      await expectLater(
        MlKit.ocrImageFile('/nonexistent.png'),
        throwsA(isA<MlKitUnavailable>()),
      );
      await expectLater(
        MlKit.downloadInkModel('ja'),
        throwsA(isA<MlKitUnavailable>()),
      );
      await expectLater(
        MlKit.isInkModelDownloaded('en-US'),
        throwsA(isA<MlKitUnavailable>()),
      );
    });

    test('language models are ja and en-US (digits share en-US)', () {
      expect(InkLanguage.japanese.modelTag, 'ja');
      expect(InkLanguage.english.modelTag, 'en-US');
      expect(InkLanguage.digits.modelTag, 'en-US');
      expect(InkLanguage.models.map((m) => m.$1), ['ja', 'en-US']);
    });

    test('OCR element joining and red detection', () {
      expect(MlKit.joinNeedsSpace('apple', 'banana'), isTrue);
      expect(MlKit.joinNeedsSpace('りんご', 'バナナ'), isFalse);
      expect(MlKit.joinNeedsSpace('apple', 'りんご'), isFalse);

      final image = img.Image(width: 60, height: 30);
      img.fill(image, color: img.ColorRgb8(255, 255, 255));
      // Red ink block on the left, black ink on the right.
      img.fillRect(
        image,
        x1: 2,
        y1: 5,
        x2: 20,
        y2: 24,
        color: img.ColorRgb8(220, 30, 30),
      );
      img.fillRect(
        image,
        x1: 35,
        y1: 5,
        x2: 55,
        y2: 24,
        color: img.ColorRgb8(20, 20, 20),
      );
      expect(
        MlKit.elementLooksRed(image, const Rect.fromLTWH(0, 0, 28, 30)),
        isTrue,
      );
      expect(
        MlKit.elementLooksRed(image, const Rect.fromLTWH(32, 0, 28, 30)),
        isFalse,
      );
    });
  });

  group('image warp and detection', () {
    test('perspective warp of a trapezoid yields a rectangle', () {
      final src = img.Image(width: 200, height: 200);
      img.fill(src, color: img.ColorRgb8(255, 255, 255));
      img.fillRect(
        src,
        x1: 60,
        y1: 60,
        x2: 140,
        y2: 140,
        color: img.ColorRgb8(0, 0, 0),
      );
      final bytes = Uint8List.fromList(img.encodePng(src));
      final warped = ImageWarp.perspectiveCorrect(bytes, const [
        (x: 40.0, y: 20.0),
        (x: 180.0, y: 40.0),
        (x: 160.0, y: 180.0),
        (x: 20.0, y: 160.0),
      ]);
      expect(warped, isNotNull);
      final decoded = img.decodeImage(warped!);
      expect(decoded, isNotNull);
      // Output size follows the longer edges (~141 x ~141).
      expect(decoded!.width, inInclusiveRange(130, 155));
      expect(decoded.height, inInclusiveRange(130, 155));
      // Centre of the sheet is the black square.
      final centre = decoded.getPixel(decoded.width ~/ 2, decoded.height ~/ 2);
      expect(centre.r, lessThan(80));
    });

    test('degenerate input returns null instead of crashing', () {
      expect(
        ImageWarp.perspectiveCorrect(Uint8List.fromList([1, 2, 3]), const [
          (x: 0.0, y: 0.0),
          (x: 1.0, y: 0.0),
          (x: 1.0, y: 1.0),
          (x: 0.0, y: 1.0),
        ]),
        isNull,
      );
    });

    test('corner detection finds a light sheet on a dark desk', () {
      final src = img.Image(width: 300, height: 300);
      img.fill(src, color: img.ColorRgb8(40, 40, 40));
      img.fillRect(
        src,
        x1: 50,
        y1: 40,
        x2: 250,
        y2: 260,
        color: img.ColorRgb8(245, 245, 245),
      );
      final corners = ImageWarp.detectCornersInImage(src);
      expect(corners, isNotNull);
      expect(corners![0].x, closeTo(50, 6));
      expect(corners[0].y, closeTo(40, 6));
      expect(corners[2].x, closeTo(250, 6));
      expect(corners[2].y, closeTo(260, 6));
    });

    test('answer box detection finds a ruled rectangle', () {
      final src = img.Image(width: 300, height: 200);
      img.fill(src, color: img.ColorRgb8(255, 255, 255));
      img.drawRect(
        src,
        x1: 40,
        y1: 30,
        x2: 260,
        y2: 120,
        color: img.ColorRgb8(0, 0, 0),
        thickness: 2,
      );
      final boxes = ImageWarp.detectAnswerBoxesInImage(src);
      expect(boxes.length, 1);
      expect(boxes.first.left, closeTo(40, 4));
      expect(boxes.first.top, closeTo(30, 4));
      expect(boxes.first.right, closeTo(260, 4));
      expect(boxes.first.bottom, closeTo(120, 4));
    });

    test('question numbers from OCR lines', () {
      OcrBoxLine line(String text, double top) => OcrBoxLine(
        line: OcrLine(text),
        left: 0,
        top: top,
        right: 100,
        bottom: top + 20,
      );
      final found = ImageWarp.detectQuestionNumbers([
        line('1. 次の問いに答えなさい', 0),
        line('ただの文章', 30),
        line('問2 計算しなさい', 60),
        line('(3) 図を見て答えなさい', 90),
      ]);
      expect(found.map((f) => f.number), [1, 2, 3]);
    });
  });

  group('phase4 model compatibility', () {
    test('old TextItem JSON loads; new fields round-trip', () {
      final old = TextItem.fromJson({'x': 1, 'y': 2, 'text': 'hi'});
      expect(old.letterSpacing, 0);
      expect(old.lineHeight, isNull);
      final item = TextItem(
        x: 0,
        y: 0,
        text: 'abc',
        letterSpacing: 1.5,
        lineHeight: 1.8,
      );
      final restored = TextItem.fromJson(item.toJson());
      expect(restored.letterSpacing, 1.5);
      expect(restored.lineHeight, 1.8);
      // Defaults stay out of JSON (old readers unaffected).
      expect(
        TextItem(x: 0, y: 0, text: 'a').toJson().containsKey('ls'),
        isFalse,
      );
    });

    test('old AppSettings JSON gets beautify defaults; round-trip', () {
      final old = AppSettings.fromJson({});
      expect(old.beautifyStrength, 0.7);
      expect(old.beautifyTargetHeight, isNull);
      expect(old.inkLanguageTag, 'ja');
      final s = AppSettings(
        beautifyStrength: 0.4,
        beautifyTargetHeight: 32,
        beautifySpacing: 1.3,
        beautifyLinePitch: 1.6,
        inkLanguageTag: 'digits',
      );
      final restored = AppSettings.fromJson(s.toJson());
      expect(restored.beautifyStrength, 0.4);
      expect(restored.beautifyTargetHeight, 32);
      expect(restored.beautifySpacing, 1.3);
      expect(restored.beautifyLinePitch, 1.6);
      expect(restored.inkLanguageTag, 'digits');
    });

    test('alignTextToRuling snaps baseline and line height', () {
      final item = TextItem(x: 10, y: 37, text: 'hello', size: 20);
      alignTextToRuling(item, 32);
      // Baseline 57 -> snapped to 64, so y becomes 44.
      expect(item.y, 44);
      expect(item.lineHeight, closeTo(1.6, 0.001));
      expect(item.letterSpacing, greaterThan(0));
    });

    test('beautify linePitchFactor spreads lines', () {
      List<Stroke> twoLines() => [
        _stroke(0, 0, 18, 20),
        _stroke(30, 1, 18, 19),
        _stroke(0, 40, 18, 20),
        _stroke(30, 41, 18, 19),
      ];
      double secondLineTop(List<Stroke> strokes) =>
          strokes.map((s) => s.bounds.top).reduce((a, b) => a > b ? a : b);
      final normal = HandwritingBeautifier.beautify(twoLines());
      final spread = HandwritingBeautifier.beautify(
        twoLines(),
        options: const BeautifyOptions(linePitchFactor: 1.8),
      );
      expect(secondLineTop(spread), greaterThan(secondLineTop(normal) + 10));
    });
  });

  group('phase4 screens', () {
    late Directory tmp;
    late Storage storage;
    late Library lib;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('studynote_p4');
      storage = Storage(rootOverride: tmp);
      lib = Library(
        notes: [Note(title: '数学', subject: '数学')],
      );
    });
    tearDown(() async => tmp.delete(recursive: true));

    Widget app(Widget home) => ProviderScope(
      overrides: [
        storageProvider.overrideWithValue(storage),
        libraryProvider.overrideWith(() => _Seeded(lib)),
      ],
      child: MaterialApp(home: home),
    );

    testWidgets('model screen explains desktop limitation', (tester) async {
      await tester.pumpWidget(app(const MlKitModelsScreen()));
      await tester.pump();
      expect(find.text('この端末では使えません'), findsOneWidget);
      expect(find.textContaining('テキスト貼り付け'), findsWidgets);
    });

    testWidgets('OCR cards: paste, parse, preview, register', (tester) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(const OcrCardsScreen()));
      await tester.pump();
      expect(find.text('この端末ではOCRは使えません'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField).first,
        'apple りんご\nbanana バナナ\nただの行',
      );
      await tester.tap(find.text('貼り付けテキストを解析'));
      await tester.pump();
      expect(find.textContaining('候補 2件'), findsOneWidget);
      expect(find.text('apple'), findsOneWidget);
      // Subject/deck then register.
      await tester.ensureVisible(find.textContaining('一括登録'));
      await tester.pump();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(fields.evaluate().length - 2), '英語');
      await tester.enterText(fields.at(fields.evaluate().length - 1), '単語1');
      await tester.tap(find.textContaining('一括登録'));
      await tester.pump();
      expect(lib.cards.length, 2);
      expect(lib.cards.first.subject, '英語');
      expect(lib.cards.first.deck, '単語1');
      expect(lib.cardUnits.single.name, '単語1');
      await tester.pump(const Duration(milliseconds: 700));
    });

    testWidgets('math drill: generate, grade, register problems/cards', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(const MathDrillScreen()));
      await tester.pump();
      await tester.tap(find.text('出題する'));
      await tester.pump();
      expect(find.textContaining('問1.'), findsOneWidget);
      // Grade with empty answers: nothing graded, no crash.
      await tester.ensureVisible(find.text('採点する'));
      await tester.tap(find.text('採点する'));
      await tester.pump();
      // Register into problem exercise and flashcards.
      await tester.ensureVisible(find.text('問題演習に追加'));
      await tester.tap(find.text('問題演習に追加'));
      await tester.pump();
      expect(lib.problems.length, 5);
      expect(lib.problems.first.subject, '数学');
      expect(lib.problems.first.modelAnswer, isNotEmpty);
      await tester.ensureVisible(find.text('暗記カード化'));
      await tester.tap(find.text('暗記カード化'));
      await tester.pump();
      expect(lib.cards.length, 5);
      await tester.pump(const Duration(milliseconds: 700));
    });

    testWidgets('text tools dialog: spell fix and romaji conversion', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      String? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    result = await showTextToolsDialog(
                      ctx,
                      initialText: 'applle gakkou',
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('apple'), findsOneWidget);
      await tester.tap(find.text('apple'));
      await tester.pump();
      await tester.tap(find.text('ローマ字→ひらがな'));
      await tester.pump();
      await tester.tap(find.text('このテキストを使う'));
      await tester.pumpAndSettle();
      // 'apple' has no romaji syllable conversion for the whole word
      // beyond pass-through letters; がっこう must be converted.
      expect(result, contains('がっこう'));
    });
  });
}

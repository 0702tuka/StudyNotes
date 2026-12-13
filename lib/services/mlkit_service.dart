import 'dart:io';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_digital_ink_recognition/google_mlkit_digital_ink_recognition.dart'
    as ink;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart'
    as ocr;
import 'package:image/image.dart' as img;

import '../models/models.dart';
import 'ocr_card_parser.dart';

/// On-device ML Kit bridge (handwriting + OCR). Free, offline after the
/// language model download, no paid API.
///
/// ML Kit only exists on Android / iOS. Every entry point checks
/// [MlKit.isSupported] first and throws [MlKitUnavailable] elsewhere
/// (Windows / macOS / Linux / web) instead of touching the plugin
/// channels, so desktop builds never crash and the UI can show
/// 「この端末では使えません」 plus a fallback.
class MlKit {
  MlKit._();

  /// Test hook: force supported / unsupported without a real device.
  @visibleForTesting
  static bool? debugSupportedOverride;

  static bool get isSupported =>
      debugSupportedOverride ??
      (!kIsWeb && (Platform.isAndroid || Platform.isIOS));

  static bool get isIos => !kIsWeb && Platform.isIOS;

  static const unsupportedMessage =
      'この端末では使えません（手書き認識・OCRはAndroid / iPhone / iPadのみ対応です）';

  static void _guard() {
    if (!isSupported) throw const MlKitUnavailable();
  }

  // ---- digital ink model management ----

  static ink.DigitalInkRecognizerModelManager get _models =>
      ink.DigitalInkRecognizerModelManager();

  static Future<bool> isInkModelDownloaded(String tag) async {
    _guard();
    return _models.isModelDownloaded(tag);
  }

  /// Download a language model. [wifiOnly] is enforced on Android only.
  static Future<bool> downloadInkModel(
    String tag, {
    bool wifiOnly = false,
  }) async {
    _guard();
    return _models.downloadModel(tag, isWifiRequired: wifiOnly);
  }

  static Future<bool> deleteInkModel(String tag) async {
    _guard();
    return _models.deleteModel(tag);
  }

  // ---- handwriting recognition ----

  /// Recognize app [strokes] (page coordinates) in [language].
  /// Throws [MlKitModelMissing] when the model is not downloaded yet so
  /// the caller can offer the download instead of failing silently.
  static Future<List<InkCandidate>> recognizeHandwriting(
    List<Stroke> strokes, {
    required InkLanguage language,
  }) async {
    _guard();
    final usable = strokes.where((s) => s.points.isNotEmpty).toList();
    if (usable.isEmpty) return const [];
    if (!await _models.isModelDownloaded(language.modelTag)) {
      throw MlKitModelMissing(language);
    }
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final s in usable) {
      final b = s.bounds;
      if (b.left < minX) minX = b.left;
      if (b.top < minY) minY = b.top;
      if (b.right > maxX) maxX = b.right;
      if (b.bottom > maxY) maxY = b.bottom;
    }
    final mlInk = ink.Ink();
    var clock = 0;
    for (final s in usable) {
      final stroke = ink.Stroke();
      for (var i = 0; i < s.points.length; i++) {
        final p = s.points[i];
        // Real timestamps when recorded; otherwise synthesise a steady
        // 16ms cadence (ML Kit uses timing to segment characters).
        final t = p.t > 0 ? clock + p.t : clock + i * 16;
        stroke.points.add(ink.StrokePoint(x: p.x - minX, y: p.y - minY, t: t));
      }
      clock +=
          (s.points.last.t > 0 ? s.points.last.t : s.points.length * 16) + 120;
      mlInk.strokes.add(stroke);
    }
    final recognizer = ink.DigitalInkRecognizer(
      languageCode: language.modelTag,
    );
    try {
      final candidates = await recognizer.recognize(
        mlInk,
        context: ink.DigitalInkRecognitionContext(
          writingArea: ink.WritingArea(
            width: (maxX - minX).clamp(1, double.infinity),
            height: (maxY - minY).clamp(1, double.infinity),
          ),
        ),
      );
      return [
        for (final c in candidates)
          if (c.text.trim().isNotEmpty) InkCandidate(c.text, c.score),
      ];
    } finally {
      await recognizer.close();
    }
  }

  // ---- OCR ----

  /// OCR an image file. Japanese script on Android (bundled via the
  /// `text-recognition-japanese` Gradle dependency); the current iOS
  /// plugin only ships Latin and silently falls back, which the UI
  /// warns about via [ocrJapaneseSupported].
  static bool get ocrJapaneseSupported => isSupported && !isIos;

  static Future<List<OcrBoxLine>> ocrImageFile(
    String path, {
    bool japanese = true,
  }) async {
    _guard();
    final recognizer = ocr.TextRecognizer(
      script: japanese
          ? ocr.TextRecognitionScript.japanese
          : ocr.TextRecognitionScript.latin,
    );
    try {
      final result = await recognizer.processImage(
        ocr.InputImage.fromFilePath(path),
      );
      // Red-ink detection: ML Kit reports no colour, so sample the
      // source pixels inside each element box. This powers the
      // red-sheet card mode from real photos.
      img.Image? decoded;
      try {
        decoded = img.decodeImage(await File(path).readAsBytes());
      } catch (_) {
        decoded = null;
      }
      final lines = <OcrBoxLine>[];
      for (final block in result.blocks) {
        for (final line in block.lines) {
          if (line.text.trim().isEmpty) continue;
          final segments = <OcrSegment>[];
          String? prev;
          for (final element in line.elements) {
            final prefix = (prev != null && joinNeedsSpace(prev, element.text))
                ? ' '
                : '';
            segments.add(
              OcrSegment(
                '$prefix${element.text}',
                isRed:
                    decoded != null &&
                    elementLooksRed(decoded, element.boundingBox),
              ),
            );
            prev = element.text;
          }
          final box = line.boundingBox;
          lines.add(
            OcrBoxLine(
              line: segments.isEmpty
                  ? OcrLine(line.text, confidence: line.confidence)
                  : OcrLine.fromSegments(segments, confidence: line.confidence),
              left: box.left,
              top: box.top,
              right: box.right,
              bottom: box.bottom,
            ),
          );
        }
      }
      lines.sort((a, b) {
        final dy = a.top.compareTo(b.top);
        return dy != 0 ? dy : a.left.compareTo(b.left);
      });
      return lines;
    } finally {
      await recognizer.close();
    }
  }

  /// Whether a space belongs between two OCR elements (Latin words yes,
  /// Japanese runs no).
  static bool joinNeedsSpace(String prev, String next) {
    if (prev.isEmpty || next.isEmpty) return false;
    bool asciiWord(String c) => RegExp(r'[A-Za-z0-9]').hasMatch(c);
    return asciiWord(prev[prev.length - 1]) && asciiWord(next[0]);
  }

  /// True when red ink dominates the dark pixels inside [box] of
  /// [image]. Sampling step keeps big photos cheap.
  static bool elementLooksRed(img.Image image, Rect box) {
    final left = box.left.toInt().clamp(0, image.width - 1);
    final top = box.top.toInt().clamp(0, image.height - 1);
    final right = box.right.toInt().clamp(left + 1, image.width);
    final bottom = box.bottom.toInt().clamp(top + 1, image.height);
    final stepX = ((right - left) / 40).ceil().clamp(1, 1000);
    final stepY = ((bottom - top) / 40).ceil().clamp(1, 1000);
    var red = 0, dark = 0;
    for (var y = top; y < bottom; y += stepY) {
      for (var x = left; x < right; x += stepX) {
        final p = image.getPixel(x, y);
        final r = p.r.toInt(), g = p.g.toInt(), b = p.b.toInt();
        if (r > 110 && r > g * 1.55 && r > b * 1.55) {
          red++;
        } else if (r < 110 && g < 110 && b < 110) {
          dark++;
        }
      }
    }
    return red >= 3 && red > dark;
  }
}

/// Handwriting recognition languages. ML Kit digital-ink models are
/// per-language downloads; digits/symbols are covered by the English
/// model (there is no separate digits model).
enum InkLanguage {
  japanese('ja', '日本語'),
  english('en-US', '英語'),
  digits('en-US', '数字・記号（英語モデル）');

  const InkLanguage(this.modelTag, this.label);
  final String modelTag;
  final String label;

  /// Distinct downloadable models, for the model manager UI.
  static const models = <(String, String)>[
    ('ja', '日本語（ja）'),
    ('en-US', '英語・数字（en-US）'),
  ];
}

class InkCandidate {
  const InkCandidate(this.text, this.score);
  final String text;

  /// Lower is more likely (only some models populate it).
  final double score;
}

/// One OCR line with its box in image pixels.
class OcrBoxLine {
  const OcrBoxLine({
    required this.line,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });
  final OcrLine line;
  final double left, top, right, bottom;
  String get text => line.text;
}

class MlKitUnavailable implements Exception {
  const MlKitUnavailable();
  @override
  String toString() => MlKit.unsupportedMessage;
}

class MlKitModelMissing implements Exception {
  const MlKitModelMissing(this.language);
  final InkLanguage language;
  @override
  String toString() => '${language.label}の認識モデルがまだダウンロードされていません';
}

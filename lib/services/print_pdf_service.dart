import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Turns photos of printed handouts into an A4 PDF (one image per page).
class PrintPdfService {
  /// Apply optional monochrome / contrast correction to image bytes.
  /// Returns JPEG bytes; undecodable input is returned unchanged.
  static Uint8List processImage(
    Uint8List bytes, {
    bool monochrome = false,
    bool contrast = false,
  }) {
    if (!monochrome && !contrast) return bytes;
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;
    var out = decoded;
    if (contrast) {
      out = img.adjustColor(out, contrast: 1.35, brightness: 1.05);
    }
    if (monochrome) {
      out = img.grayscale(out);
      // Push light grays (paper) to white and dark grays (ink) to black.
      out = img.adjustColor(out, contrast: 1.6);
    }
    return Uint8List.fromList(img.encodeJpg(out, quality: 88));
  }

  /// Build an A4 PDF with each image fitted inside the page (small margin).
  static Future<Uint8List> buildPdf(
    List<File> images, {
    bool monochrome = false,
    bool contrast = false,
  }) async {
    if (images.isEmpty) throw StateError('画像が選択されていません');
    final doc = pw.Document();
    for (final file in images) {
      final bytes = processImage(
        await file.readAsBytes(),
        monochrome: monochrome,
        contrast: contrast,
      );
      final image = pw.MemoryImage(bytes);
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (_) =>
              pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
        ),
      );
    }
    return doc.save();
  }
}

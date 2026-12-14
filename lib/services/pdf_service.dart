import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pdf/pdf.dart' hide PdfDocument;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart' hide PdfPoint;
import 'package:share_plus/share_plus.dart';

import '../ink/ink_engine.dart';
import '../models/models.dart';
import 'storage.dart';

/// PDF import/render/export.
///
/// Import copies the original PDF into app storage untouched and creates one
/// [NotePage] per PDF page with a writable right margin already added —
/// StudyNotes's signature layout. Rendering is cached per page; export draws
/// the material, margins, paper ruling, ink, text and images into a new PDF.
class PdfService {
  static final Map<String, ui.Image> _cache = {};
  static final Map<String, PdfDocument> _docs = {};

  static Future<PdfDocument> _open(String path) async {
    final cached = _docs[path];
    if (cached != null) return cached;
    final doc = await PdfDocument.openFile(path);
    _docs[path] = doc;
    return doc;
  }

  /// Render one PDF page to an image of about [targetWidth] pixels wide.
  static Future<ui.Image?> renderPage(
    String path,
    int pageIndex,
    int targetWidth,
  ) async {
    final key = '$path#$pageIndex@$targetWidth';
    final hit = _cache.remove(key);
    if (hit != null) {
      _cache[key] = hit; // LRU touch
      return hit;
    }
    try {
      final doc = await _open(path);
      if (pageIndex < 0 || pageIndex >= doc.pages.length) return null;
      final page = doc.pages[pageIndex];
      final scale = targetWidth / page.width;
      final rendered = await page.render(
        width: targetWidth,
        height: (page.height * scale).round(),
      );
      if (rendered == null) return null;
      final image = await rendered.createImage();
      rendered.dispose();
      _cache[key] = image;
      // Bound memory by decoded bytes (~96MB) and count, evicting the
      // least recently used pages first.
      var bytes = 0;
      for (final im in _cache.values) {
        bytes += im.width * im.height * 4;
      }
      while (_cache.length > 1 &&
          (_cache.length > 24 || bytes > 96 * 1024 * 1024)) {
        final firstKey = _cache.keys.first;
        final evicted = _cache.remove(firstKey);
        if (evicted != null) {
          bytes -= evicted.width * evicted.height * 4;
          evicted.dispose();
        }
      }
      return image;
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> _renderPng(
    String path,
    int pageIndex,
    int targetWidth,
  ) async {
    final image = await renderPage(path, pageIndex, targetWidth);
    if (image == null) return null;
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  /// Import a PDF as a note. Pages start with a 360pt right margin so the
  /// student can write calculations/explanations beside the material.
  static Future<Note> importPdf(
    Storage storage,
    String sourcePath,
    String fileName, {
    String? folderId,
    double defaultRightMargin = 360,
  }) async {
    final stored = await storage.importFile(sourcePath, 'pdfs');
    final doc = await _open(stored);
    if (doc.pages.isEmpty) {
      throw StateError('ページのないPDFです');
    }
    final pages = <NotePage>[];
    for (var i = 0; i < doc.pages.length; i++) {
      var text = '';
      try {
        text = (await doc.pages[i].loadText())?.fullText ?? '';
      } catch (_) {
        text = '';
      }
      pages.add(
        NotePage(
          pdfPath: stored,
          pdfPageIndex: i,
          pdfWidth: doc.pages[i].width,
          pdfHeight: doc.pages[i].height,
          width: doc.pages[i].width,
          height: doc.pages[i].height,
          marginRight: defaultRightMargin,
          marginPaper: PaperTemplate.lined,
          pdfText: text,
        ),
      );
    }
    final title = fileName.replaceAll(
      RegExp(r'\.pdf$', caseSensitive: false),
      '',
    );
    return Note(
      title: title.isEmpty ? 'PDF教材' : title,
      subject: 'その他',
      colorValue: 0xFFE05252,
      folderId: folderId,
      pages: pages,
      sourcePdfName: fileName,
    );
  }

  /// Extract embedded text lines from a PDF (all pages). Scanned-image
  /// PDFs have no embedded text and yield an empty list — the caller
  /// should then offer OCR (mobile) or paste instead.
  static Future<List<String>> extractTextLines(String path) async {
    final doc = await _open(path);
    final lines = <String>[];
    for (final page in doc.pages) {
      try {
        final text = (await page.loadText())?.fullText ?? '';
        lines.addAll(
          text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty),
        );
      } catch (_) {
        // Page without a text layer: skip, others may still have text.
      }
    }
    return lines;
  }

  /// Export the whole note (material + margins + ink) as a PDF file.
  static Future<File> exportNote(Note note, Storage storage) async {
    final doc = pw.Document(title: note.title);
    for (final page in note.pages) {
      final format = PdfPageFormat(page.canvasWidth, page.canvasHeight);
      Uint8List? pdfPng;
      if (page.isPdf) {
        pdfPng = await _renderPng(page.pdfPath!, page.pdfPageIndex ?? 0, 1600);
      }
      final imageWidgets = <pw.Widget>[];
      for (final img in page.images) {
        final f = File(img.path);
        if (await f.exists()) {
          imageWidgets.add(
            pw.Positioned(
              left: img.x,
              top: img.y,
              child: pw.Opacity(
                opacity: img.opacity,
                child: pw.Image(
                  pw.MemoryImage(await f.readAsBytes()),
                  width: img.width,
                  height: img.height,
                  fit: pw.BoxFit.cover,
                ),
              ),
            ),
          );
        }
      }
      doc.addPage(
        pw.Page(
          pageFormat: format,
          margin: pw.EdgeInsets.zero,
          build: (ctx) => pw.Stack(
            children: [
              pw.Positioned.fill(
                child: pw.CustomPaint(
                  size: PdfPoint(page.canvasWidth, page.canvasHeight),
                  painter: (canvas, size) => _paintPageBackground(canvas, page),
                ),
              ),
              if (pdfPng != null)
                pw.Positioned(
                  left: page.marginLeft,
                  top: page.marginTop,
                  child: pw.Image(
                    pw.MemoryImage(pdfPng),
                    width: page.pdfWidth ?? page.width,
                    height: page.pdfHeight ?? page.height,
                    fit: pw.BoxFit.fill,
                  ),
                ),
              ...imageWidgets,
              pw.Positioned.fill(
                child: pw.CustomPaint(
                  size: PdfPoint(page.canvasWidth, page.canvasHeight),
                  painter: (canvas, size) => _paintInk(canvas, page),
                ),
              ),
              if (page.isManuscript && page.manuscriptText.isNotEmpty)
                ..._manuscriptGlyphWidgets(page),
              for (final o in page.objects)
                pw.Positioned(
                  left: o.x,
                  top: o.y,
                  child: pw.Container(
                    width: o.width,
                    padding: const pw.EdgeInsets.all(6),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(),
                      color: PdfColor.fromInt(0xFFFFF8E1),
                    ),
                    child: pw.Text(
                      dynamicObjectPlainText(o),
                      style: const pw.TextStyle(fontSize: 13),
                    ),
                  ),
                ),
              for (final t in page.texts)
                pw.Positioned(
                  left: t.x,
                  top: t.y,
                  child: pw.Text(
                    t.text,
                    style: pw.TextStyle(
                      fontSize: t.size,
                      fontWeight: t.bold
                          ? pw.FontWeight.bold
                          : pw.FontWeight.normal,
                      color: PdfColor.fromInt(t.colorValue),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    final file = await storage.exportFile('${note.title}.pdf');
    await file.writeAsBytes(await doc.save(), flush: true);
    return file;
  }

  /// Manuscript composition glyphs as positioned text (one per cell).
  static List<pw.Widget> _manuscriptGlyphWidgets(NotePage page) {
    final settings = page.manuscript;
    final layout = layoutManuscript(page.manuscriptText, settings);
    final sheet = page.manuscriptPageIndex;
    if (sheet < 0 || sheet >= layout.pages.length) return const [];
    final geo = ManuscriptGeometry.fit(
      page.canvasWidth,
      page.canvasHeight,
      settings,
      inset: page.paperInset,
    );
    final cell = geo.cell;
    return [
      for (final p in layout.pages[sheet])
        if (p.text.isNotEmpty)
          pw.Positioned(
            left: geo.cellRect(p.line, p.index).$1 + cell * 0.09,
            top: geo.cellRect(p.line, p.index).$2 + cell * 0.09,
            child: pw.Text(p.text, style: pw.TextStyle(fontSize: cell * 0.82)),
          ),
    ];
  }

  static void _paintPageBackground(PdfGraphics canvas, NotePage page) {
    canvas
      ..setFillColor(PdfColor.fromInt(page.paperColorValue))
      ..drawRect(0, 0, page.canvasWidth, page.canvasHeight)
      ..fillPath();
    // Margin / paper ruling (horizontal lines; matches on-screen templates
    // closely enough for print).
    final paper = page.isPdf ? page.marginPaper : page.paper;
    if (paper == PaperTemplate.blank) return;
    if (page.isManuscript) {
      final ms = page.manuscript;
      final geo = ManuscriptGeometry.fit(
        page.canvasWidth,
        page.canvasHeight,
        ms,
        inset: page.paperInset,
      );
      canvas
        ..setStrokeColor(PdfColor.fromInt(page.lineColorValue))
        ..setLineWidth(0.7);
      for (var line = 0; line < geo.lines; line++) {
        final cells = ms.cellsInLine(line);
        for (var i = 0; i < cells; i++) {
          final (x, y, cell) = geo.cellRect(line, i);
          canvas
            ..drawRect(x, page.canvasHeight - y - cell, cell, cell)
            ..strokePath();
        }
      }
      return;
    }
    canvas
      ..setStrokeColor(PdfColor.fromInt(page.lineColorValue))
      ..setLineWidth(0.7);
    final s = page.spacing <= 0 ? 32.0 : page.spacing;
    final x0 = page.isPdf
        ? (page.marginLeft + (page.pdfWidth ?? page.width))
        : 0.0;
    final x1 = page.canvasWidth;
    if (x1 - x0 < 8 && page.isPdf) return;
    for (var y = s; y < page.canvasHeight; y += s) {
      canvas
        ..moveTo(x0, page.canvasHeight - y)
        ..lineTo(x1, page.canvasHeight - y)
        ..strokePath();
    }
    if (paper == PaperTemplate.grid || paper == PaperTemplate.manuscript) {
      for (var x = x0 + s; x < x1; x += s) {
        canvas
          ..moveTo(x, 0)
          ..lineTo(x, page.canvasHeight)
          ..strokePath();
      }
    }
  }

  static void _paintInk(PdfGraphics canvas, NotePage page) {
    final ordered = [
      ...page.strokes.where((s) => s.pen == PenType.highlighter),
      ...page.strokes.where((s) => s.pen != PenType.highlighter),
    ];
    for (final s in ordered) {
      if (s.points.length < 2) continue;
      final color = PdfColor.fromInt(s.colorValue);
      canvas
        ..setStrokeColor(
          PdfColor(color.red, color.green, color.blue, s.pen.opacity),
        )
        ..setLineCap(PdfLineCap.round)
        ..setLineJoin(PdfLineJoin.round);
      for (var i = 0; i < s.points.length - 1; i++) {
        final a = s.points[i], b = s.points[i + 1];
        canvas
          ..setLineWidth((strokeWidthAt(s, a) + strokeWidthAt(s, b)) / 2)
          ..moveTo(a.x, page.canvasHeight - a.y)
          ..lineTo(b.x, page.canvasHeight - b.y)
          ..strokePath();
      }
    }
  }

  static Future<void> shareFile(File file, String title) async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], subject: title),
    );
  }
}

/// Plain-text rendering of a dynamic object for PDF export.
String dynamicObjectPlainText(DynamicObject o) {
  final d = o.data;
  final lines = <String>[o.title];
  switch (o.kind) {
    case 'table':
      final rows = (d['rows'] as List?) ?? [];
      for (final r in rows) {
        lines.add((r as List).join(' | '));
      }
    case 'checklist':
      final items = (d['items'] as List?) ?? [];
      final done = ((d['done'] as List?) ?? []).map((e) => e == true).toList();
      for (var i = 0; i < items.length; i++) {
        lines.add('${i < done.length && done[i] ? '☑' : '☐'} ${items[i]}');
      }
    case 'problem':
      lines.add('${d['question'] ?? ''}');
      if (d['showAnswer'] == true) lines.add('答え: ${d['answer'] ?? ''}');
      if (d['showHint'] == true) lines.add('ヒント: ${d['hint'] ?? ''}');
      if (d['showExplanation'] == true) {
        lines.add('解説: ${d['explanation'] ?? ''}');
      }
    default:
      final body = (d['body'] ?? d['text'] ?? d['url'] ?? '').toString();
      if (body.isNotEmpty) lines.add(body);
  }
  return lines.join('\n');
}

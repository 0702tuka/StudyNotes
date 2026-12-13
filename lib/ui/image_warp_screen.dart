import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/image_warp.dart';
import '../services/library_provider.dart';
import '../services/mlkit_service.dart';

/// Trapezoid (perspective) correction for print photos: drag the
/// four corners (or auto-detect), warp to a rectangle, save into app
/// storage and return the saved path. Also runs the best-effort
/// question-number (OCR) / answer-box detection on the result and
/// states its accuracy limits.
class ImageWarpScreen extends ConsumerStatefulWidget {
  const ImageWarpScreen({super.key, required this.imagePath});
  final String imagePath;
  @override
  ConsumerState<ImageWarpScreen> createState() => _ImageWarpScreenState();
}

class _ImageWarpScreenState extends ConsumerState<ImageWarpScreen> {
  Uint8List? _bytes;
  int _imageWidth = 0;
  int _imageHeight = 0;

  /// Corners TL/TR/BR/BL, normalised 0..1.
  List<Offset> _corners = const [
    Offset(0.05, 0.05),
    Offset(0.95, 0.05),
    Offset(0.95, 0.95),
    Offset(0.05, 0.95),
  ];
  Uint8List? _corrected;
  String? _savedPath;
  bool _busy = false;
  String? _analysis;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await File(widget.imagePath).readAsBytes();
      final image = await decodeImageFromList(bytes);
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _imageWidth = image.width;
        _imageHeight = image.height;
      });
      _autoDetect();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('画像を開けませんでした: $e')));
      }
    }
  }

  void _autoDetect() {
    final bytes = _bytes;
    if (bytes == null || _imageWidth == 0) return;
    final found = ImageWarp.detectCorners(bytes);
    if (found == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('四隅を自動検出できませんでした。手でドラッグして合わせてください')),
      );
      return;
    }
    setState(() {
      _corners = [
        for (final c in found) Offset(c.x / _imageWidth, c.y / _imageHeight),
      ];
      _corrected = null;
    });
  }

  Future<void> _apply() async {
    final bytes = _bytes;
    if (bytes == null) return;
    setState(() => _busy = true);
    try {
      final corners = [
        for (final c in _corners)
          (x: c.dx * _imageWidth, y: c.dy * _imageHeight),
      ];
      final corrected = ImageWarp.perspectiveCorrect(bytes, corners);
      if (corrected == null) {
        throw StateError('補正できませんでした。四隅の位置を確認してください');
      }
      final path = await ref
          .read(storageProvider)
          .importBytes(corrected, 'prints', 'jpg');
      setState(() {
        _corrected = corrected;
        _savedPath = path;
        _analysis = null;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _analyze() async {
    final corrected = _corrected;
    final path = _savedPath;
    if (corrected == null || path == null) return;
    setState(() => _busy = true);
    try {
      final boxes = ImageWarp.detectAnswerBoxes(corrected);
      final buffer = StringBuffer()
        ..writeln('解答欄らしい矩形: ${boxes.length}件')
        ..writeln('（罫線で囲まれた四角の簡易検出です。手書きの枠や斜めの枠は見つからないことがあります）');
      if (MlKit.isSupported) {
        final lines = await MlKit.ocrImageFile(path);
        final numbers = ImageWarp.detectQuestionNumbers(lines);
        buffer
          ..writeln('OCR行数: ${lines.length}行')
          ..writeln(
            numbers.isEmpty
                ? '問題番号は検出されませんでした'
                : '問題番号: ${numbers.map((n) => n.number).join(', ')}',
          );
      } else {
        buffer.writeln(
          '問題番号の検出にはOCRが必要なため、この端末では使えません（Android / iPhone / iPadのみ）',
        );
      }
      setState(() => _analysis = buffer.toString().trim());
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('検出に失敗しました: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('台形補正')),
      body: _bytes == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'プリントの四隅に丸をドラッグして合わせ、「補正する」を押してください。'
                  '自動検出は明るい紙と暗い背景の組み合わせで効きます。',
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (ctx, constraints) {
                    final width = constraints.maxWidth;
                    final height = _imageWidth == 0
                        ? width
                        : width * _imageHeight / _imageWidth;
                    return SizedBox(
                      width: width,
                      height: height,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Image.memory(_bytes!, fit: BoxFit.fill),
                          ),
                          Positioned.fill(
                            child: CustomPaint(painter: _QuadPainter(_corners)),
                          ),
                          for (var i = 0; i < 4; i++)
                            Positioned(
                              left: _corners[i].dx * width - 16,
                              top: _corners[i].dy * height - 16,
                              child: GestureDetector(
                                onPanUpdate: (details) {
                                  setState(() {
                                    final next = List<Offset>.of(_corners);
                                    next[i] = Offset(
                                      (next[i].dx + details.delta.dx / width)
                                          .clamp(0.0, 1.0),
                                      (next[i].dy + details.delta.dy / height)
                                          .clamp(0.0, 1.0),
                                    );
                                    _corners = next;
                                    _corrected = null;
                                  });
                                },
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: Colors.red.withValues(alpha: 0.75),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '${i + 1}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _autoDetect,
                      icon: const Icon(Icons.auto_fix_high_outlined),
                      label: const Text('四隅を自動検出'),
                    ),
                    FilledButton.icon(
                      onPressed: _busy ? null : _apply,
                      icon: const Icon(Icons.crop_outlined),
                      label: const Text('補正する'),
                    ),
                    if (_corrected != null)
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _analyze,
                        icon: const Icon(Icons.search_outlined),
                        label: const Text('問題番号・解答欄を検出'),
                      ),
                  ],
                ),
                if (_busy) const LinearProgressIndicator(),
                if (_corrected != null) ...[
                  const SizedBox(height: 16),
                  const Text(
                    '補正結果（保存済み）',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Image.memory(_corrected!),
                ],
                if (_analysis != null) ...[
                  const SizedBox(height: 12),
                  Text(_analysis!),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _savedPath == null
                      ? null
                      : () => Navigator.pop(context, _savedPath),
                  child: const Text('この補正画像を使う'),
                ),
              ],
            ),
    );
  }
}

class _QuadPainter extends CustomPainter {
  _QuadPainter(this.corners);
  final List<Offset> corners;
  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      for (final c in corners) Offset(c.dx * size.width, c.dy * size.height),
    ];
    final path = Path()..moveTo(points[0].dx, points[0].dy);
    for (var i = 1; i < 4; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.red.withValues(alpha: 0.12)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.red
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_QuadPainter old) => old.corners != corners;
}

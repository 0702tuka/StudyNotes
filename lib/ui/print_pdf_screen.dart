import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../services/library_provider.dart';
import '../services/pdf_service.dart';
import '../services/print_pdf_service.dart';
import 'editor_screen.dart';
import 'image_warp_screen.dart';

/// Photograph / pick printed handouts, order the pages, and turn them
/// into an A4 PDF that can be shared or imported as a margin note.
class PrintPdfScreen extends ConsumerStatefulWidget {
  const PrintPdfScreen({super.key, this.folderId, this.onCreated});
  final String? folderId;
  final void Function(String noteId)? onCreated;

  @override
  ConsumerState<PrintPdfScreen> createState() => _PrintPdfScreenState();
}

class _PrintPdfScreenState extends ConsumerState<PrintPdfScreen> {
  final List<File> _images = [];
  final _title = TextEditingController(text: 'プリント');
  bool _monochrome = false;
  bool _contrast = true;
  bool _busy = false;

  bool get _canUseCamera => Platform.isAndroid || Platform.isIOS;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickFromGallery() async {
    try {
      if (_canUseCamera) {
        final picked = await ImagePicker().pickMultiImage();
        if (picked.isEmpty) return;
        setState(() => _images.addAll(picked.map((x) => File(x.path))));
      } else {
        final files = await FilePicker.pickFiles(type: FileType.image);
        final paths = files.map((f) => f.path).whereType<String>().toList();
        if (paths.isEmpty) return;
        setState(() => _images.addAll(paths.map(File.new)));
      }
    } catch (e) {
      _showError('画像を選べませんでした: $e');
    }
  }

  Future<void> _takePhoto() async {
    try {
      final shot = await ImagePicker().pickImage(source: ImageSource.camera);
      if (shot == null) return;
      setState(() => _images.add(File(shot.path)));
    } catch (e) {
      _showError('カメラを使えませんでした: $e');
    }
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  String get _fileName {
    final t = _title.text.trim().isEmpty ? 'プリント' : _title.text.trim();
    return '$t.pdf';
  }

  Future<File?> _generate() async {
    setState(() => _busy = true);
    try {
      final bytes = await PrintPdfService.buildPdf(
        _images,
        monochrome: _monochrome,
        contrast: _contrast,
      );
      final file = await ref.read(storageProvider).exportFile(_fileName);
      await file.writeAsBytes(bytes);
      return file;
    } catch (e) {
      _showError('PDFを作れませんでした: $e');
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sharePdf() async {
    final file = await _generate();
    if (file == null) return;
    await PdfService.shareFile(file, _fileName);
  }

  Future<void> _importAsNote() async {
    final file = await _generate();
    if (file == null || !mounted) return;
    try {
      final note = await PdfService.importPdf(
        ref.read(storageProvider),
        file.path,
        _fileName,
        folderId: widget.folderId,
      );
      ref
          .read(libraryProvider.notifier)
          .mutate((lib) => lib.notes.insert(0, note));
      if (!mounted) return;
      if (widget.onCreated != null) {
        Navigator.pop(context);
        widget.onCreated!(note.id);
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => EditorScreen(noteId: note.id)),
        );
      }
    } catch (e) {
      _showError('ノートとして取り込めませんでした: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('プリントをPDF化')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              controller: _title,
              decoration: const InputDecoration(
                labelText: 'タイトル',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          SwitchListTile(
            title: const Text('白黒化'),
            subtitle: const Text('紙の色を飛ばして文字を見やすくします'),
            value: _monochrome,
            onChanged: (v) => setState(() => _monochrome = v),
          ),
          SwitchListTile(
            title: const Text('コントラスト補正'),
            subtitle: const Text('薄い文字や影を補正します'),
            value: _contrast,
            onChanged: (v) => setState(() => _contrast = v),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : _pickFromGallery,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('画像を選ぶ'),
                ),
                if (_canUseCamera) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _takePhoto,
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('撮影する'),
                  ),
                ],
                const Spacer(),
                Text('${_images.length} ページ'),
              ],
            ),
          ),
          Expanded(
            child: _images.isEmpty
                ? const Center(
                    child: Text(
                      'プリントの画像を選ぶか撮影してください\n複数選ぶと選んだ順にページになります',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _images.length,
                    onReorderItem: (oldIndex, newIndex) {
                      setState(() {
                        final item = _images.removeAt(oldIndex);
                        _images.insert(newIndex, item);
                      });
                    },
                    itemBuilder: (ctx, i) => Card(
                      key: ValueKey(_images[i].path + i.toString()),
                      child: ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(
                            _images[i],
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.broken_image_outlined),
                          ),
                        ),
                        title: Text('${i + 1}ページ目'),
                        subtitle: Text(
                          _images[i].path.split(Platform.pathSeparator).last,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: '台形補正',
                              icon: const Icon(Icons.crop_outlined),
                              onPressed: () async {
                                final corrected = await Navigator.push<String>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ImageWarpScreen(
                                      imagePath: _images[i].path,
                                    ),
                                  ),
                                );
                                if (corrected != null && mounted) {
                                  setState(() => _images[i] = File(corrected));
                                }
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () =>
                                  setState(() => _images.removeAt(i)),
                            ),
                            const Icon(Icons.drag_handle),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy || _images.isEmpty ? null : _sharePdf,
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('PDFを保存・共有'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy || _images.isEmpty
                          ? null
                          : _importAsNote,
                      icon: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.note_add_outlined),
                      label: const Text('余白ノートとして取り込む'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import 'color_palette.dart';
import 'cover_design.dart';
import 'editor_screen.dart';
import 'paper_painter.dart';

/// Full-screen new-note creation (Goodnotes/CollaNote style):
/// cover + paper previews, cover designs, paper templates by category.
class NewNoteScreen extends ConsumerStatefulWidget {
  const NewNoteScreen({super.key, this.folderId});
  final String? folderId;

  @override
  ConsumerState<NewNoteScreen> createState() => _NewNoteScreenState();
}

class _PaperChoice {
  const _PaperChoice(this.paper, this.paperColor, this.lineColor, this.label);
  final PaperTemplate paper;
  final int paperColor;
  final int lineColor;
  final String label;
}

const _white = 0xFFFFFFFF;
const _cream = 0xFFFFF8E7;
const _black = 0xFF212121;
const _lineLight = 0xFFB9C8E8;
const _lineCream = 0xFFD8C9A3;
const _lineDark = 0xFF555555;

const _categories = <String, List<_PaperChoice>>{
  'ベーシック': [
    _PaperChoice(PaperTemplate.blank, _white, _lineLight, '無地'),
    _PaperChoice(PaperTemplate.lined, _white, _lineLight, '横罫線'),
    _PaperChoice(PaperTemplate.grid, _white, _lineLight, '方眼'),
    _PaperChoice(PaperTemplate.dots, _white, _lineLight, 'ドット'),
  ],
  '視力保護': [
    _PaperChoice(PaperTemplate.blank, _cream, _lineCream, '無地'),
    _PaperChoice(PaperTemplate.lined, _cream, _lineCream, '横罫線'),
    _PaperChoice(PaperTemplate.grid, _cream, _lineCream, '方眼'),
    _PaperChoice(PaperTemplate.dots, _cream, _lineCream, 'ドット'),
  ],
  '黒': [
    _PaperChoice(PaperTemplate.blank, _black, _lineDark, '無地'),
    _PaperChoice(PaperTemplate.lined, _black, _lineDark, '横罫線'),
    _PaperChoice(PaperTemplate.grid, _black, _lineDark, '方眼'),
    _PaperChoice(PaperTemplate.dots, _black, _lineDark, 'ドット'),
  ],
  '学習': [
    _PaperChoice(PaperTemplate.cornell, _white, _lineLight, 'コーネル式'),
    _PaperChoice(PaperTemplate.manuscript, _white, _lineLight, '原稿用紙'),
    _PaperChoice(PaperTemplate.english, _white, _lineLight, '英語罫線'),
    _PaperChoice(PaperTemplate.staff, _white, _lineLight, '五線譜'),
    _PaperChoice(PaperTemplate.coordinate, _white, _lineLight, '座標用紙'),
    _PaperChoice(PaperTemplate.flashcard, _white, _lineLight, '単語帳'),
    _PaperChoice(PaperTemplate.planner, _white, _lineLight, '学習計画表'),
  ],
};

const _sizes = <String, (double, double)>{
  'A5': (420, 595),
  'B5': (516, 729),
  'A4': (595, 842),
  'A4大きめ': (720, 1018),
  'A3': (842, 1191),
  '特大': (1191, 1684),
  'レター': (612, 792),
};

class _NewNoteScreenState extends ConsumerState<NewNoteScreen> {
  final _title = TextEditingController(text: '新しいノート');
  String? _folderId;
  String _coverStyle = 'pop';
  int _coverColor = 0xFF2E9BE6;
  _PaperChoice _paperChoice = _categories['ベーシック']![1];

  /// Selected user-registered template; null means built-in ruled paper.
  CustomTemplate? _customTemplate;
  String _sizeName = 'A4大きめ';
  double _spacing = 32;
  bool _landscape = false;
  bool _initialized = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _create() {
    final lib = ref.read(libraryProvider);
    if (lib == null) return;
    final folder = lib.folders.where((f) => f.id == _folderId).firstOrNull;
    // Re-resolve against the library so a template deleted in the meantime
    // is not applied to the new note.
    final template = _customTemplate == null
        ? null
        : lib.templates.where((t) => t.id == _customTemplate!.id).firstOrNull;
    final (w, h) = _sizes[_sizeName]!;
    final note = Note(
      title: _title.text.trim().isEmpty ? '新しいノート' : _title.text.trim(),
      subject: folder?.name ?? 'その他',
      colorValue: _coverColor,
      coverStyle: _coverStyle,
      folderId: _folderId,
      pages: [
        NotePage(
          width: _landscape ? h : w,
          height: _landscape ? w : h,
          paper: _paperChoice.paper,
          paperColorValue: _paperChoice.paperColor,
          lineColorValue: _paperChoice.lineColor,
          spacing: _spacing,
          templateImagePath: template != null && !template.isPdf
              ? template.path
              : null,
          templatePdfPath: template != null && template.isPdf
              ? template.path
              : null,
        ),
      ],
    );
    ref.read(libraryProvider.notifier).mutate((l) => l.notes.insert(0, note));
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => EditorScreen(noteId: note.id)),
    );
  }

  Widget _paperPreview(_PaperChoice c, {double width = 120}) {
    final aspect = _landscape ? 1.3 : 0.72;
    return Container(
      width: width,
      height: width / aspect,
      decoration: BoxDecoration(
        color: Color(c.paperColor),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.black12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: CustomPaint(
          painter: _MiniPaperPainter(c, _spacing),
          size: Size.infinite,
        ),
      ),
    );
  }

  /// Preview of a user-registered template: the image itself, or an
  /// icon + name for a PDF (whose first page becomes the background).
  Widget _customTemplatePreview(CustomTemplate t, {double width = 120}) {
    final aspect = _landscape ? 1.3 : 0.72;
    return Container(
      width: width,
      height: width / aspect,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.black12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: t.isPdf
            ? Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.picture_as_pdf_outlined,
                      size: 36,
                      color: Colors.black54,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      t.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              )
            : Image.file(
                File(t.path),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.broken_image_outlined,
                        size: 36,
                        color: Colors.black54,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        t.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_initialized) {
      _initialized = true;
      _folderId = widget.folderId;
      final folder = lib.folders.where((f) => f.id == _folderId).firstOrNull;
      if (folder != null) _coverColor = folder.colorValue;
      final def = lib.settings.defaultPaper;
      for (final list in _categories.values) {
        for (final c in list) {
          if (c.paper == def && c.paperColor == _white) _paperChoice = c;
        }
      }
    }
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'キャンセル',
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('新規ノート'),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _create,
              icon: const Icon(Icons.check),
              label: const Text('作成'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          // Title + folder
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  TextField(
                    controller: _title,
                    decoration: const InputDecoration(
                      labelText: '名前',
                      border: InputBorder.none,
                    ),
                  ),
                  const Divider(height: 1),
                  DropdownButtonFormField<String?>(
                    initialValue: _folderId,
                    decoration: const InputDecoration(
                      labelText: 'フォルダ',
                      border: InputBorder.none,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('フォルダなし'),
                      ),
                      for (final f in lib.folders)
                        DropdownMenuItem<String?>(
                          value: f.id,
                          child: Text(
                            '${f.parentId == null ? '' : '└ '}${f.name}',
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _folderId = v),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          // Cover + paper previews
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    const Text('表紙', style: TextStyle(color: Colors.grey)),
                    const SizedBox(height: 8),
                    Container(
                      width: 137,
                      height: 190,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: CoverDesign(
                          style: _coverStyle,
                          colorValue: _coverColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      coverStyles.firstWhere((s) => s.$1 == _coverStyle).$2,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  children: [
                    const Text('用紙', style: TextStyle(color: Colors.grey)),
                    const SizedBox(height: 8),
                    if (_customTemplate != null)
                      _customTemplatePreview(_customTemplate!, width: 137)
                    else
                      _paperPreview(_paperChoice, width: 137),
                    const SizedBox(height: 6),
                    Text(
                      _customTemplate?.name ?? _paperChoice.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          // Size + orientation
          const Text(
            'サイズ',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final name in _sizes.keys)
                ChoiceChip(
                  label: Text(name),
                  selected: _sizeName == name,
                  onSelected: (_) => setState(() => _sizeName = name),
                ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('縦向き')),
                  ButtonSegment(value: true, label: Text('横向き')),
                ],
                selected: {_landscape},
                onSelectionChanged: (s) => setState(() => _landscape = s.first),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            '罫線の間隔',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, value) in spacingPresets)
                ChoiceChip(
                  label: Text('$label ${value.round()}'),
                  selected: _spacing == value,
                  onSelected: (_) => setState(() => _spacing = value),
                ),
            ],
          ),
          const SizedBox(height: 24),
          // Cover designs
          Row(
            children: [
              const Text(
                '表紙デザイン',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              TextButton.icon(
                icon: CircleAvatar(
                  backgroundColor: Color(_coverColor),
                  radius: 10,
                ),
                label: const Text('色を変更'),
                onPressed: () async {
                  final picked = await showColorPalette(
                    context,
                    title: '表紙の色',
                    current: _coverColor,
                  );
                  if (picked != null) setState(() => _coverColor = picked);
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 150,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final (id, label) in coverStyles)
                  Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _coverStyle = id),
                      child: Column(
                        children: [
                          Container(
                            width: 84,
                            height: 112,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: _coverStyle == id
                                    ? scheme.primary
                                    : Colors.black12,
                                width: _coverStyle == id ? 3 : 1,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  CoverDesign(
                                    style: id,
                                    colorValue: _coverColor,
                                  ),
                                  if (_coverStyle == id)
                                    const Align(
                                      alignment: Alignment.bottomCenter,
                                      child: Padding(
                                        padding: EdgeInsets.only(bottom: 6),
                                        child: CircleAvatar(
                                          radius: 12,
                                          backgroundColor: Colors.white,
                                          child: Icon(
                                            Icons.check,
                                            size: 16,
                                            color: Colors.black87,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(label),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Paper templates by category
          for (final entry in _categories.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 10),
              child: Text(
                entry.key,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            SizedBox(
              height: 168,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final c in entry.value)
                    Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() {
                          _paperChoice = c;
                          _customTemplate = null;
                        }),
                        child: Column(
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color:
                                      _customTemplate == null &&
                                          identical(_paperChoice, c)
                                      ? scheme.primary
                                      : Colors.transparent,
                                  width: 3,
                                ),
                              ),
                              child: Stack(
                                children: [
                                  _paperPreview(c, width: 96),
                                  if (_customTemplate == null &&
                                      identical(_paperChoice, c))
                                    const Positioned(
                                      bottom: 6,
                                      left: 0,
                                      right: 0,
                                      child: CircleAvatar(
                                        radius: 12,
                                        child: Icon(Icons.check, size: 16),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(c.label),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          // User-registered templates (settings > 独自テンプレート)
          const Padding(
            padding: EdgeInsets.only(top: 18, bottom: 10),
            child: Text(
              '独自テンプレート',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          if (lib.templates.isEmpty)
            const Text(
              '設定画面の「独自テンプレート」から画像やPDFを登録すると、ここで用紙として選べます。',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            )
          else
            SizedBox(
              height: 168,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final t in lib.templates)
                    Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() {
                          // Tap again to go back to built-in paper.
                          _customTemplate = _customTemplate?.id == t.id
                              ? null
                              : t;
                        }),
                        child: Column(
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _customTemplate?.id == t.id
                                      ? scheme.primary
                                      : Colors.transparent,
                                  width: 3,
                                ),
                              ),
                              child: Stack(
                                children: [
                                  _customTemplatePreview(t, width: 96),
                                  if (_customTemplate?.id == t.id)
                                    const Positioned(
                                      bottom: 6,
                                      left: 0,
                                      right: 0,
                                      child: CircleAvatar(
                                        radius: 12,
                                        child: Icon(Icons.check, size: 16),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              width: 100,
                              child: Text(
                                t.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Mini paper ruling preview reusing the real paper painter.
class _MiniPaperPainter extends CustomPainter {
  _MiniPaperPainter(this.choice, this.spacing);
  final _PaperChoice choice;
  final double spacing;

  @override
  void paint(Canvas canvas, Size size) {
    paintPaper(
      canvas,
      Offset.zero & size,
      choice.paper,
      Color(choice.lineColor),
      spacing * 0.45,
    );
  }

  @override
  bool shouldRepaint(_MiniPaperPainter old) =>
      old.choice != choice || old.spacing != spacing;
}

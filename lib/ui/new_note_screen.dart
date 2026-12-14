import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import 'color_palette.dart';
import 'cover_design.dart';
import 'editor_screen.dart';
import 'paper_painter.dart';
import 'paper_picker.dart';
import 'theme.dart';

/// Full-screen new-note creation (Goodnotes/CollaNote style):
/// cover + paper previews, cover designs, paper templates by category.
class NewNoteScreen extends ConsumerStatefulWidget {
  const NewNoteScreen({super.key, this.folderId, this.onCreated});
  final String? folderId;
  final void Function(String noteId)? onCreated;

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
  final _coverText = TextEditingController();
  String? _coverSticker;
  String? _coverImagePath;
  int? _coverTapeColor;
  bool _coverTouched = false;
  _PaperChoice _paperChoice = const _PaperChoice(
    PaperTemplate.lined,
    _white,
    _lineLight,
    '横罫線',
  );
  SavedPaper? _savedPaper;

  /// Selected user-registered template; null means built-in ruled paper.
  CustomTemplate? _customTemplate;
  String _sizeName = 'A4大きめ';
  double _spacing = 32;
  bool _landscape = false;
  bool _infinite = false;
  bool _initialized = false;

  @override
  void dispose() {
    _title.dispose();
    _coverText.dispose();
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
    final savedSettings = _savedPaper?.settings;
    final note = Note(
      kind: _infinite ? 'infinite' : 'page',
      title: _title.text.trim().isEmpty ? '新しいノート' : _title.text.trim(),
      subject: folder?.name ?? 'その他',
      colorValue: _coverColor,
      coverStyle: _coverStyle,
      coverText: _coverText.text.trim(),
      coverSticker: _coverSticker,
      coverImagePath: _coverImagePath,
      coverTapeColor: _coverTapeColor,
      folderId: _folderId,
      pages: [
        NotePage(
          width: _infinite ? 6000 : (_landscape ? h : w),
          height: _infinite ? 6000 : (_landscape ? w : h),
          paper: _paperChoice.paper,
          paperColorValue: _paperChoice.paperColor,
          lineColorValue: _paperChoice.lineColor,
          spacing: savedSettings?.spacing ?? _spacing,
          lineWidth: savedSettings?.lineWidth ?? 1,
          paperInset: savedSettings?.inset ?? 0,
          templateImagePath: template != null && !template.isPdf
              ? template.path
              : null,
          templatePdfPath: template != null && template.isPdf
              ? template.path
              : null,
          manuscriptSettings: _paperChoice.paper == PaperTemplate.manuscript
              ? (savedSettings?.manuscript?.copy() ?? ManuscriptSettings())
              : null,
          manuscriptGroupId: _paperChoice.paper == PaperTemplate.manuscript
              ? newId()
              : null,
        ),
      ],
    );
    note.defaultPaperSettings = PaperSettings(
      paper: _paperChoice.paper,
      paperColorValue: _paperChoice.paperColor,
      lineColorValue: _paperChoice.lineColor,
      spacing: savedSettings?.spacing ?? _spacing,
      lineWidth: savedSettings?.lineWidth ?? 1,
      inset: savedSettings?.inset ?? 0,
      width: _landscape ? h : w,
      height: _landscape ? w : h,
      templateImagePath: template != null && !template.isPdf
          ? template.path
          : null,
      templatePdfPath: template != null && template.isPdf
          ? template.path
          : null,
      manuscript: _paperChoice.paper == PaperTemplate.manuscript
          ? (savedSettings?.manuscript?.copy() ?? ManuscriptSettings())
          : null,
    );
    ref.read(libraryProvider.notifier).mutate((l) {
      l.notes.insert(0, note);
      l.settings.touchRecentPaper(_paperChoice.paper);
    });
    if (widget.onCreated != null) {
      Navigator.pop(context);
      widget.onCreated!(note.id);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => EditorScreen(noteId: note.id)),
      );
    }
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
      _paperChoice = _PaperChoice(def, _white, _lineLight, def.label);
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
                    onChanged: (v) => setState(() {
                      _folderId = v;
                      if (!_coverTouched) {
                        final folder = lib.folders
                            .where((f) => f.id == v)
                            .firstOrNull;
                        _coverColor = folder != null
                            ? folder.colorValue
                            : subjectColor('その他').toARGB32();
                      }
                    }),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const SizedBox(height: 14),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.menu_book_outlined),
                label: Text('ページ型ノート'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.all_inclusive),
                label: Text('無限キャンバス'),
              ),
            ],
            selected: {_infinite},
            onSelectionChanged: (v) => setState(() => _infinite = v.first),
          ),
          if (_infinite)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '上下左右に自由に書けます。背景は方眼・ドット等から選べます。',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
              ),
            ),
          // Cover + paper previews
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    Text('表紙', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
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
                          text: _coverText.text,
                          sticker: _coverSticker,
                          imagePath: _coverImagePath,
                          tapeColor: _coverTapeColor,
                          customStamps: lib.settings.customStamps,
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
                    Text('用紙', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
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
                  if (picked != null) {
                    setState(() {
                      _coverColor = picked;
                      _coverTouched = true;
                    });
                  }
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
                      onTap: () => setState(() {
                        _coverStyle = id;
                        _coverTouched = true;
                        _coverImagePath = null;
                      }),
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
          // Cover maker extras: text / sticker / tape / photo / auto.
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  final folder = lib.folders
                      .where((f) => f.id == _folderId)
                      .firstOrNull;
                  _coverColor = folder != null
                      ? folder.colorValue
                      : subjectColor('その他').toARGB32();
                  _coverStyle = 'pop';
                  _coverImagePath = null;
                }),
                icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                label: const Text('教科で自動'),
              ),
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  _coverColor = resolveTheme(lib.settings).accent.toARGB32();
                  _coverStyle = 'gradient';
                  _coverImagePath = null;
                  _coverTouched = true;
                }),
                icon: const Icon(Icons.palette_outlined, size: 18),
                label: const Text('テーマカラー'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final files = await FilePicker.pickFiles(
                    type: FileType.image,
                  );
                  if (files.isEmpty || files.first.path == null) return;
                  final dest = await ref
                      .read(storageProvider)
                      .importFile(files.first.path!, 'covers');
                  setState(() {
                    _coverImagePath = dest;
                    _coverTouched = true;
                  });
                },
                icon: const Icon(Icons.photo_outlined, size: 18),
                label: const Text('写真を表紙に'),
              ),
              if (_coverImagePath != null)
                OutlinedButton.icon(
                  onPressed: () => setState(() => _coverImagePath = null),
                  icon: const Icon(Icons.hide_image_outlined, size: 18),
                  label: const Text('写真を外す'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _coverText,
            decoration: const InputDecoration(
              labelText: '表紙の文字',
              hintText: '例：期末テスト対策、Unit 3',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          const Text(
            'ステッカー',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('なし'),
                selected: _coverSticker == null,
                onSelected: (_) => setState(() => _coverSticker = null),
              ),
              for (final (id, name) in coverStickers)
                ChoiceChip(
                  avatar: CoverSticker(
                    sticker: id,
                    color: Color(_coverColor),
                    size: 20,
                  ),
                  label: Text(name),
                  selected: _coverSticker == id,
                  onSelected: (_) => setState(() => _coverSticker = id),
                ),
              for (final stamp in lib.settings.customStamps)
                ChoiceChip(
                  avatar: CoverSticker(
                    sticker: 'custom:${stamp.id}',
                    color: Color(_coverColor),
                    size: 20,
                    customStamps: lib.settings.customStamps,
                  ),
                  label: Text(stamp.name),
                  selected: _coverSticker == 'custom:${stamp.id}',
                  onSelected: (_) =>
                      setState(() => _coverSticker = 'custom:${stamp.id}'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'マスキングテープ',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('なし'),
                selected: _coverTapeColor == null,
                onSelected: (_) => setState(() => _coverTapeColor = null),
              ),
              for (final c in const [
                0xFFF49AC1,
                0xFF62B6E8,
                0xFFF2C94C,
                0xFF8BC48A,
                0xFFB39DDB,
              ])
                ChoiceChip(
                  avatar: MaskingTape(color: Color(c), width: 34, height: 14),
                  label: const Text(''),
                  selected: _coverTapeColor == c,
                  onSelected: (_) => setState(() => _coverTapeColor = c),
                ),
            ],
          ),
          // Paper color variants
          const SizedBox(height: 18),
          const Text(
            '用紙の色',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final (label, pc, lc) in const [
                ('白', _white, _lineLight),
                ('視力保護', _cream, _lineCream),
                ('黒', _black, _lineDark),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _paperChoice.paperColor == pc,
                  onSelected: (_) => setState(
                    () => _paperChoice = _PaperChoice(
                      _paperChoice.paper,
                      pc,
                      lc,
                      _paperChoice.label,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            '用紙テンプレート（教科別）',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          PaperPicker(
            selected: _paperChoice.paper,
            paperColorValue: _paperChoice.paperColor,
            lineColorValue: _paperChoice.lineColor,
            spacing: _spacing,
            onPick: (pick) => setState(() {
              _savedPaper = pick.saved;
              _customTemplate = pick.custom;
              if (pick.saved != null) {
                final st = pick.saved!.settings;
                _paperChoice = _PaperChoice(
                  st.paper,
                  st.paperColorValue,
                  st.lineColorValue,
                  pick.saved!.name,
                );
                _spacing = st.spacing;
              } else if (pick.custom != null) {
                _paperChoice = _PaperChoice(
                  _paperChoice.paper,
                  _paperChoice.paperColor,
                  _paperChoice.lineColor,
                  pick.custom!.name,
                );
              } else {
                _paperChoice = _PaperChoice(
                  pick.template,
                  _paperChoice.paperColor,
                  _paperChoice.lineColor,
                  pick.template.label,
                );
              }
            }),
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

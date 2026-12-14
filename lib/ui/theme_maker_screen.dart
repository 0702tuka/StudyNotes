import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import '../services/theme_colors.dart';
import 'color_palette.dart';
import 'cover_design.dart';
import 'theme.dart';

/// テーマを作る: build a personal dress-up theme from a base color
/// (picker / HEX / photo), mood, brightness, gradient strength,
/// background pattern and corner style, with a live preview.
class ThemeMakerScreen extends ConsumerStatefulWidget {
  const ThemeMakerScreen({super.key, this.existing});

  /// Null = create a new theme.
  final CustomTheme? existing;

  @override
  ConsumerState<ThemeMakerScreen> createState() => _ThemeMakerScreenState();
}

class _ThemeMakerScreenState extends ConsumerState<ThemeMakerScreen> {
  late final CustomTheme _draft;
  late final TextEditingController _name;
  late final TextEditingController _hex;
  List<int> _photoColors = const [];
  int _previewTab = 0; // 0 home / 1 note / 2 card

  @override
  void initState() {
    super.initState();
    _draft = widget.existing?.copy() ?? CustomTheme();
    _name = TextEditingController(text: _draft.name);
    _hex = TextEditingController(text: hexOfColor(_draft.seedColor));
  }

  @override
  void dispose() {
    _name.dispose();
    _hex.dispose();
    super.dispose();
  }

  StudyTheme get _theme => StudyTheme.fromCustom(_draft);

  void _setSeed(int argb) {
    setState(() {
      _draft.seedColor = argb;
      _hex.text = hexOfColor(argb);
    });
  }

  Future<void> _pickFromPhoto() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty || files.first.path == null) return;
    final bytes = await File(files.first.path!).readAsBytes();
    final colors = extractThemeColors(bytes);
    if (!mounted) return;
    if (colors.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('写真から色を取り出せませんでした')));
      return;
    }
    setState(() => _photoColors = colors);
    _setSeed(colors.first);
  }

  Future<void> _pickBgImage() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty || files.first.path == null) return;
    final dest = await ref
        .read(storageProvider)
        .importFile(files.first.path!, 'backgrounds');
    if (mounted) setState(() => _draft.bgImagePath = dest);
  }

  void _save({bool apply = true}) {
    _draft.name = _name.text.trim().isEmpty ? 'マイテーマ' : _name.text.trim();
    final notifier = ref.read(libraryProvider.notifier);
    notifier.mutate((lib) {
      final s = lib.settings;
      final i = s.customThemes.indexWhere((t) => t.id == _draft.id);
      if (i >= 0) {
        s.customThemes[i] = _draft.copy();
      } else {
        s.customThemes.add(_draft.copy());
      }
      if (apply) s.themeId = 'custom:${_draft.id}';
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('「${_draft.name}」を保存しました')));
    Navigator.pop(context);
  }

  Future<void> _export() async {
    _draft.name = _name.text.trim().isEmpty ? 'マイテーマ' : _name.text.trim();
    final json = const JsonEncoder.withIndent('  ').convert(_draft.toJson());
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('テーマJSONをコピーしました')));
    await SharePlus.instance.share(
      ShareParams(text: json, subject: 'StudyNotes テーマ「${_draft.name}」'),
    );
  }

  Future<void> _import() async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('テーマJSONを読み込む'),
        content: TextField(
          controller: controller,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: '書き出したJSONを貼り付け',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('読み込む'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final decoded = jsonDecode(controller.text);
      final imported = CustomTheme.fromJson(
        Map<String, dynamic>.from(decoded as Map),
      );
      // Imported themes always get a fresh id so nothing is overwritten.
      final fresh = imported.copy(id: newId());
      setState(() {
        _draft
          ..name = fresh.name
          ..seedColor = fresh.seedColor
          ..mood = fresh.mood
          ..brightnessPref = fresh.brightnessPref
          ..gradientStrength = fresh.gradientStrength
          ..bgPattern = fresh.bgPattern
          ..bgImagePath = fresh.bgImagePath
          ..cornerStyle = fresh.cornerStyle;
        _name.text = fresh.name;
        _hex.text = hexOfColor(fresh.seedColor);
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('JSONを読み込めませんでした')));
      }
    }
  }

  Widget _section(String title, Widget child) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _chips(
    List<(String, String)> options,
    String value,
    ValueChanged<String> onPick,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (id, label) in options)
          ChoiceChip(
            label: Text(label),
            selected: value == id,
            onSelected: (_) => setState(() => onPick(id)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'テーマを作る' : 'テーマを編集'),
        actions: [
          IconButton(
            tooltip: 'JSONを読み込む',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: _import,
          ),
          IconButton(
            tooltip: 'JSONを書き出す',
            icon: const Icon(Icons.file_upload_outlined),
            onPressed: _export,
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: () => _save(),
              child: const Text('保存して使う'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          _preview(),
          _section(
            '名前',
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                hintText: '例：推しカラー、放課後ソーダ',
                prefixIcon: Icon(Icons.label_outline),
              ),
            ),
          ),
          _section(
            'ベースカラー',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final c in const [
                      0xFFF49AC1,
                      0xFF62B6E8,
                      0xFF8BC48A,
                      0xFFB39DDB,
                      0xFFFF9E7D,
                      0xFFF2C94C,
                      0xFF5FB8A6,
                      0xFF4A5FA5,
                      0xFFC8A87E,
                      0xFF6B7280,
                    ])
                      _swatch(c),
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () async {
                        final picked = await showColorPalette(
                          context,
                          title: 'ベースカラー',
                          current: _draft.seedColor,
                        );
                        if (picked != null) _setSeed(picked);
                      },
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: const Icon(Icons.colorize_outlined, size: 20),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    SizedBox(
                      width: 150,
                      child: TextField(
                        controller: _hex,
                        decoration: const InputDecoration(
                          labelText: 'HEX',
                          hintText: '#F49AC1',
                        ),
                        onSubmitted: (v) {
                          final parsed = parseThemeHex(v);
                          if (parsed != null) _setSeed(parsed);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: _pickFromPhoto,
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('写真から色を取る'),
                    ),
                  ],
                ),
                if (_photoColors.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('写真の色', style: TextStyle(fontSize: 12)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    children: [for (final c in _photoColors) _swatch(c)],
                  ),
                ],
              ],
            ),
          ),
          _section(
            '雰囲気',
            _chips(themeMoods, _draft.mood, (v) => _draft.mood = v),
          ),
          _section(
            '明るさ',
            _chips(
              const [('light', 'ライト'), ('dark', 'ダーク'), ('auto', '自動')],
              _draft.brightnessPref,
              (v) => _draft.brightnessPref = v,
            ),
          ),
          _section(
            'グラデーションの強さ',
            Row(
              children: [
                const Text('弱い', style: TextStyle(fontSize: 12)),
                Expanded(
                  child: Slider(
                    value: _draft.gradientStrength,
                    onChanged: (v) =>
                        setState(() => _draft.gradientStrength = v),
                  ),
                ),
                const Text('強い', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
          _section(
            '背景',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _chips(
                  bgPatterns,
                  _draft.bgPattern,
                  (v) => _draft.bgPattern = v,
                ),
                if (_draft.bgPattern == 'image') ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _pickBgImage,
                    icon: const Icon(Icons.image_outlined),
                    label: Text(
                      _draft.bgImagePath == null ? '背景画像を選ぶ' : '背景画像を変更',
                    ),
                  ),
                ],
              ],
            ),
          ),
          _section(
            '角丸',
            _chips(
              cornerStyles,
              _draft.cornerStyle,
              (v) => _draft.cornerStyle = v,
            ),
          ),
          const SizedBox(height: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _save(apply: false),
                    child: const Text('保存だけする'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _save(),
                    child: const Text('保存して使う'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _swatch(int argb) {
    final selected = _draft.seedColor == argb;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => _setSeed(argb),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Color(argb),
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? Colors.black54 : Colors.transparent,
            width: 3,
          ),
        ),
        child: selected
            ? const Icon(Icons.check, color: Colors.white, size: 20)
            : null,
      ),
    );
  }

  /// Live preview rendered with the draft theme: home / note / card.
  Widget _preview() {
    final dark = _draft.brightnessPref == 'dark';
    final previewTheme = buildStudyTheme(_theme, dark: dark);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('ホーム')),
              ButtonSegment(value: 1, label: Text('ノート')),
              ButtonSegment(value: 2, label: Text('暗記カード')),
            ],
            selected: {_previewTab},
            onSelectionChanged: (s) => setState(() => _previewTab = s.first),
          ),
          const SizedBox(height: 12),
          Theme(
            data: previewTheme,
            child: Builder(
              builder: (ctx) {
                final tokens = StudyTokens.of(ctx);
                return Container(
                  height: 262,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(tokens.cardRadius),
                    border: Border.all(
                      color: Theme.of(ctx).colorScheme.outlineVariant,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: DeskBackground(
                    theme: _theme,
                    imagePath: _draft.bgPattern == 'image'
                        ? _draft.bgImagePath
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: switch (_previewTab) {
                        1 => _previewNote(ctx),
                        2 => _previewCard(ctx),
                        _ => _previewHome(ctx),
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _previewHome(BuildContext ctx) {
    final tokens = StudyTokens.of(ctx);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            gradient: tokens.linearGradient,
            borderRadius: BorderRadius.circular(tokens.cardRadius),
          ),
          child: const Row(
            children: [
              Expanded(
                child: Text(
                  'おはよう！今日もがんばろう',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
              Icon(Icons.auto_stories),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final (subject, title) in const [
              ('数学', '二次関数まとめ'),
              ('英語', '英単語 Unit 3'),
            ]) ...[
              Expanded(
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 52,
                        width: double.infinity,
                        child: CoverDesign(
                          style: 'pop',
                          colorValue: subjectColor(subject).toARGB32(),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SubjectChip(subject: subject, compact: true),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
          ],
        ),
        const Spacer(),
        FilledButton.icon(
          onPressed: () {},
          icon: const Icon(Icons.add),
          label: const Text('新規'),
        ),
      ],
    );
  }

  Widget _previewNote(BuildContext ctx) {
    final tokens = StudyTokens.of(ctx);
    final scheme = Theme.of(ctx).colorScheme;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Theme.of(ctx).cardTheme.color,
            borderRadius: BorderRadius.circular(tokens.toolbarRadius),
            boxShadow: tokens.softShadow(ctx),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              for (final (icon, selected) in const [
                (Icons.edit, true),
                (Icons.border_color_outlined, false),
                (Icons.auto_fix_off, false),
                (Icons.gesture, false),
                (Icons.category_outlined, false),
                (Icons.text_fields, false),
                (Icons.add_circle_outline, false),
                (Icons.apps_outlined, false),
              ])
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: selected
                        ? LinearGradient(
                            colors: [scheme.primary, scheme.tertiary],
                          )
                        : null,
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: selected ? Colors.white : scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: tokens.softShadow(ctx),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '二次関数',
                  style: TextStyle(
                    color: Color(0xFF22222E),
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'y = a(x - p)² + q\n頂点は (p, q)',
                  style: TextStyle(color: Color(0xFF22222E), height: 1.6),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _previewCard(BuildContext ctx) {
    final tokens = StudyTokens.of(ctx);
    return Column(
      children: [
        Expanded(
          child: Card(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SubjectChip(subject: '英語'),
                  const SizedBox(height: 14),
                  const Text(
                    'achieve',
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'タップで答え',
                    style: TextStyle(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final label in const ['もう一度', '難しい', 'できた', '簡単']) ...[
              Expanded(
                child: OutlinedButton(
                  onPressed: () {},
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tokens.pillRadius),
                    ),
                  ),
                  child: Text(label, style: const TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ],
    );
  }
}

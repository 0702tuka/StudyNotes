import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import 'paper_painter.dart';

/// Result of picking a paper: either a built-in template, a user-saved
/// custom paper, or a registered image/PDF template.
class PaperPick {
  PaperPick.template(this.template) : saved = null, custom = null;
  PaperPick.saved(this.saved) : template = saved!.settings.paper, custom = null;
  PaperPick.custom(this.custom) : template = PaperTemplate.blank, saved = null;

  final PaperTemplate template;
  final SavedPaper? saved;
  final CustomTemplate? custom;

  /// Settings to apply, based on [base] colors/size when only the
  /// template was picked.
  PaperSettings toSettings(PaperSettings base) {
    if (saved != null) return saved!.settings.copy();
    final s = base.copy()..paper = template;
    if (custom != null) {
      s.templateImagePath = custom!.isPdf ? null : custom!.path;
      s.templatePdfPath = custom!.isPdf ? custom!.path : null;
    } else {
      s.templateImagePath = null;
      s.templatePdfPath = null;
    }
    return s;
  }
}

/// Subject-folded paper picker with search, favorites, recents, saved
/// custom papers and registered image/PDF templates. Used by the
/// new-note screen and the editor paper settings.
class PaperPicker extends ConsumerStatefulWidget {
  const PaperPicker({
    super.key,
    required this.selected,
    required this.onPick,
    this.paperColorValue = 0xFFFFFFFF,
    this.lineColorValue = 0xFFB9C8E8,
    this.spacing = 32,
  });

  final PaperTemplate selected;
  final ValueChanged<PaperPick> onPick;
  final int paperColorValue;
  final int lineColorValue;
  final double spacing;

  @override
  ConsumerState<PaperPicker> createState() => _PaperPickerState();
}

class _PaperPickerState extends ConsumerState<PaperPicker> {
  String _query = '';

  bool _matches(String label, String category) =>
      _query.isEmpty || label.contains(_query) || category.contains(_query);

  Widget _card(PaperTemplate t, Library lib) {
    final fav = lib.settings.favoritePapers.contains(t.name);
    final selected = widget.selected == t;
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => widget.onPick(PaperPick.template(t)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 112,
            decoration: BoxDecoration(
              color: Color(widget.paperColorValue),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected ? scheme.primary : Colors.black12,
                width: selected ? 3 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.10),
                  blurRadius: 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: CustomPaint(
                      painter: _PaperPreviewPainter(
                        t,
                        Color(widget.lineColorValue),
                        widget.spacing * 0.45,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: IconButton(
                    iconSize: 18,
                    visualDensity: VisualDensity.compact,
                    tooltip: fav ? 'お気に入りから外す' : 'お気に入り',
                    icon: Icon(
                      fav ? Icons.star : Icons.star_border,
                      color: fav ? Colors.amber.shade700 : Colors.black38,
                    ),
                    onPressed: () =>
                        ref.read(libraryProvider.notifier).mutate((l) {
                          if (fav) {
                            l.settings.favoritePapers.remove(t.name);
                          } else {
                            l.settings.favoritePapers.add(t.name);
                          }
                        }),
                  ),
                ),
                if (selected)
                  const Positioned(
                    bottom: 4,
                    left: 0,
                    right: 0,
                    child: CircleAvatar(
                      radius: 11,
                      child: Icon(Icons.check, size: 15),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: 92,
            child: Text(
              t.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(List<Widget> cards) => SizedBox(
    height: 152,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      itemCount: cards.length,
      separatorBuilder: (_, _) => const SizedBox(width: 10),
      itemBuilder: (_, i) => cards[i],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) return const SizedBox.shrink();
    final favorites = [
      for (final name in lib.settings.favoritePapers)
        PaperTemplate.fromName(name),
    ].where((t) => _matches(t.label, t.category)).toList();
    final recents = [
      for (final name in lib.settings.recentPapers)
        PaperTemplate.fromName(name),
    ].where((t) => _matches(t.label, t.category)).toList();
    final saved = lib.settings.savedPapers
        .where((p) => _matches(p.name, 'カスタム用紙'))
        .toList();
    final customs = lib.templates
        .where((t) => _matches(t.name, '独自テンプレート'))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: '用紙を検索（例：五線譜、年表、数学）',
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(999)),
            ),
          ),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: 8),
        if (favorites.isNotEmpty) ...[
          const _SectionTitle('お気に入り'),
          _row([for (final t in favorites) _card(t, lib)]),
        ],
        if (recents.isNotEmpty) ...[
          const _SectionTitle('最近使用した用紙'),
          _row([for (final t in recents) _card(t, lib)]),
        ],
        for (final category in PaperTemplate.categories)
          if (PaperTemplate.inCategory(category)
              .any((t) => _matches(t.label, category)))
            ExpansionTile(
              key: ValueKey('paper-$category-$_query'),
              title: Text(
                category,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              initiallyExpanded: _query.isNotEmpty || category == '共通',
              childrenPadding: const EdgeInsets.only(bottom: 8),
              children: [
                _row([
                  for (final t in PaperTemplate.inCategory(category))
                    if (_matches(t.label, category)) _card(t, lib),
                ]),
              ],
            ),
        if (saved.isNotEmpty)
          ExpansionTile(
            title: const Text(
              'カスタム用紙',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            initiallyExpanded: _query.isNotEmpty,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            children: [
              _row([
                for (final p in saved)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => widget.onPick(PaperPick.saved(p)),
                    onLongPress: () => _savedMenu(p),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 84,
                          height: 112,
                          decoration: BoxDecoration(
                            color: Color(p.settings.paperColorValue),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.black12),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: CustomPaint(
                              painter: _PaperPreviewPainter(
                                p.settings.paper,
                                Color(p.settings.lineColorValue),
                                p.settings.spacing * 0.45,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          width: 92,
                          child: Text(
                            p.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
              ]),
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '長押しで名前変更・削除',
                    style: TextStyle(color: Colors.grey, fontSize: 11),
                  ),
                ),
              ),
            ],
          ),
        ExpansionTile(
          title: const Text(
            '独自テンプレート（画像・PDF）',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          initiallyExpanded: _query.isNotEmpty,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          children: [
            if (customs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '設定画面の「独自テンプレート」から画像やPDFを登録すると、ここで用紙として選べます。',
                    style: TextStyle(color: Colors.grey, fontSize: 12.5),
                  ),
                ),
              )
            else
              _row([
                for (final t in customs)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => widget.onPick(PaperPick.custom(t)),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 84,
                          height: 112,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.black12),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: t.isPdf
                                ? const Center(
                                    child: Icon(
                                      Icons.picture_as_pdf_outlined,
                                      size: 34,
                                      color: Colors.black54,
                                    ),
                                  )
                                : Image.file(
                                    File(t.path),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const Center(
                                      child: Icon(Icons.broken_image_outlined),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          width: 92,
                          child: Text(
                            t.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
              ]),
          ],
        ),
      ],
    );
  }

  Future<void> _savedMenu(SavedPaper paper) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('名前を変更'),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('削除'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'delete') {
      ref
          .read(libraryProvider.notifier)
          .mutate(
            (l) => l.settings.savedPapers.removeWhere((p) => p.id == paper.id),
          );
    } else if (action == 'rename') {
      final controller = TextEditingController(text: paper.name);
      final name = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('カスタム用紙の名前'),
          content: TextField(controller: controller, autofocus: true),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('保存'),
            ),
          ],
        ),
      );
      if (name != null && name.isNotEmpty) {
        ref.read(libraryProvider.notifier).mutate((l) {
          for (final p in l.settings.savedPapers) {
            if (p.id == paper.id) p.name = name;
          }
        });
      }
    }
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 6, left: 4),
    child: Text(
      text,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    ),
  );
}

class _PaperPreviewPainter extends CustomPainter {
  _PaperPreviewPainter(this.paper, this.lineColor, this.spacing);
  final PaperTemplate paper;
  final Color lineColor;
  final double spacing;

  @override
  void paint(Canvas canvas, Size size) {
    paintPaper(canvas, Offset.zero & size, paper, lineColor, spacing);
  }

  @override
  bool shouldRepaint(_PaperPreviewPainter old) =>
      old.paper != paper ||
      old.lineColor != lineColor ||
      old.spacing != spacing;
}

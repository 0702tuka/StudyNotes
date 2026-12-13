import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';
import '../services/card_csv.dart';
import '../services/library_provider.dart';
import 'chatgpt_screen.dart';
import 'ocr_cards_screen.dart';
import 'tts_screen.dart';

class FlashcardsScreen extends ConsumerStatefulWidget {
  const FlashcardsScreen({super.key});
  @override
  ConsumerState<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends ConsumerState<FlashcardsScreen> {
  String? _subject;
  String? _deck;
  bool _onlyDue = false;

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) return const Center(child: CircularProgressIndicator());
    final subjects = <String>{
      ...lib.cardSubjects,
      ...lib.cards.map((c) => c.subject),
      ...lib.cardUnits.map((u) => u.subject),
    }.toList()..sort();
    final units = _subject == null
        ? <String>[]
        : (<String>{
            ...lib.cards.where((c) => c.subject == _subject).map((c) => c.deck),
            ...lib.cardUnits
                .where((u) => u.subject == _subject)
                .map((u) => u.name),
          }.toList()..sort());
    var cards =
        lib.cards
            .where(
              (c) =>
                  (_subject == null || c.subject == _subject) &&
                  (_deck == null || c.deck == _deck) &&
                  (!_onlyDue || c.isDue),
            )
            .toList()
          ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    final dueCount = lib.cards.where((c) => c.isDue).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('暗記カード'),
        actions: [
          IconButton(
            tooltip: 'カードをCSVでエクスポート',
            icon: const Icon(Icons.download_outlined),
            onPressed: () => _exportCsv(cards),
          ),
          IconButton(
            tooltip: 'ChatGPTを開く（プリント→CSVの質問文をコピー）',
            icon: const Icon(Icons.chat_bubble_outline),
            onPressed: () => openChatGpt(context, prompt: chatGptCsvPrompt),
          ),
          IconButton(
            tooltip: 'CSVを貼り付けて取り込む',
            icon: const Icon(Icons.content_paste_outlined),
            onPressed: _pasteCsv,
          ),
          IconButton(
            tooltip: 'CSVを取り込む（表面,裏面）',
            icon: const Icon(Icons.upload_file_outlined),
            onPressed: _importCsv,
          ),
          IconButton(
            tooltip: 'OCR・テキストからカード作成',
            icon: const Icon(Icons.document_scanner_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => OcrCardsScreen(
                  initialSubject: _subject,
                  initialDeck: _deck,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'カードを追加',
            icon: const Icon(Icons.add),
            onPressed: () => _editCard(null),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                Chip(
                  avatar: const Icon(Icons.schedule, size: 16),
                  label: Text('今日の復習 $dueCount 枚'),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('復習期限のみ'),
                  selected: _onlyDue,
                  onSelected: (v) => setState(() => _onlyDue = v),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: cards.isEmpty
                      ? null
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => _StudySession(cards: cards),
                          ),
                        ),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('学習開始'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: () => setState(() {
                    _subject = null;
                    _deck = null;
                  }),
                  icon: const Icon(Icons.folder_outlined, size: 18),
                  label: const Text('教科'),
                ),
                if (_subject != null) ...[
                  const Icon(Icons.chevron_right, size: 18),
                  TextButton(
                    onPressed: () => setState(() => _deck = null),
                    child: Text(_subject!),
                  ),
                ],
                if (_deck != null) ...[
                  const Icon(Icons.chevron_right, size: 18),
                  Text(
                    _deck!,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
                const Spacer(),
                if (_subject == null)
                  TextButton.icon(
                    onPressed: _createSubject,
                    icon: const Icon(Icons.create_new_folder_outlined),
                    label: const Text('教科フォルダを作る'),
                  ),
                if (_subject != null && _deck == null)
                  TextButton.icon(
                    onPressed: _createUnit,
                    icon: const Icon(Icons.create_new_folder_outlined),
                    label: const Text('単元フォルダを作る'),
                  ),
              ],
            ),
          ),
          if (_subject == null)
            Expanded(child: _subjectFolders(lib, subjects))
          else if (_deck == null)
            Expanded(child: _unitFolders(lib, units))
          else
            Expanded(
              child: cards.isEmpty
                  ? const Center(
                      child: Text(
                        'カードがありません\n右上の＋やCSV取り込み、ノートからの作成で追加できます',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      itemCount: cards.length,
                      itemBuilder: (ctx, i) {
                        final c = cards[i];
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Color(
                              subjectColors[c.subject] ?? 0xFF8A93A6,
                            ),
                            child: Text(
                              '${c.box + 1}',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                          title: Text(
                            c.front,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${c.back} ・ ${c.subject} / ${c.deck} ・ '
                            '正解率 ${(c.accuracy * 100).round()}% ・ '
                            '${c.isDue ? '復習期限' : '次回 ${c.dueAt.month}/${c.dueAt.day}'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: '読み上げ',
                                icon: const Icon(Icons.volume_up_outlined),
                                onPressed: () => _speakCard(c.front),
                              ),
                              PopupMenuButton<String>(
                                onSelected: (a) {
                                  if (a == 'edit') _editCard(c);
                                  if (a == 'delete') {
                                    ref
                                        .read(libraryProvider.notifier)
                                        .mutate((lib) => lib.cards.remove(c));
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text('編集'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('削除'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          onTap: () => _editCard(c),
                        );
                      },
                    ),
            ),
        ],
      ),
    );
  }

  Future<void> _speakCard(String text) async {
    final ok = await speakEnglish(text);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('この端末では英語の音声合成が利用できません')));
    }
  }

  Widget _folderCard({
    required String name,
    required int count,
    required int due,
    required Color color,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.folder, color: color, size: 40),
              const SizedBox(height: 8),
              Text(
                name,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                '$count 枚${due > 0 ? ' ・ 復習 $due 枚' : ''}',
                style: const TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _subjectFolders(Library lib, List<String> subjects) {
    if (subjects.isEmpty) {
      return const Center(
        child: Text(
          '教科フォルダがありません\n「教科フォルダを作る」から追加できます',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisExtent: 150,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: subjects.length,
      itemBuilder: (_, i) {
        final subj = subjects[i];
        final cs = lib.cards.where((c) => c.subject == subj).toList();
        return _folderCard(
          name: subj,
          count: cs.length,
          due: cs.where((c) => c.isDue).length,
          color: Color(subjectColors[subj] ?? 0xFF8A93A6),
          onTap: () => setState(() {
            _subject = subj;
            _deck = null;
          }),
          onLongPress: () => _subjectMenu(subj),
        );
      },
    );
  }

  Widget _unitFolders(Library lib, List<String> units) {
    if (units.isEmpty) {
      return const Center(
        child: Text(
          '単元フォルダがありません\n「単元フォルダを作る」から追加できます',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisExtent: 150,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: units.length,
      itemBuilder: (_, i) {
        final unit = units[i];
        final cs = lib.cards
            .where((c) => c.subject == _subject && c.deck == unit)
            .toList();
        return _folderCard(
          name: unit,
          count: cs.length,
          due: cs.where((c) => c.isDue).length,
          color: Color(subjectColors[_subject] ?? 0xFF8A93A6),
          onTap: () => setState(() => _deck = unit),
          onLongPress: () => _unitMenu(unit),
        );
      },
    );
  }

  Future<void> _createSubject() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('教科フォルダを作る'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: '教科名'),
              ),
              const SizedBox(height: 12),
              const Text(
                'おすすめの教科名',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final subj in subjectColors.keys)
                    ActionChip(
                      label: Text(subj),
                      onPressed: () => setLocal(() => ctrl.text = subj),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('作る'),
            ),
          ],
        ),
      ),
    );
    final name = ctrl.text.trim();
    if (ok != true || name.isEmpty) return;
    ref.read(libraryProvider.notifier).mutate((lib) {
      if (!lib.cardSubjects.contains(name)) lib.cardSubjects.add(name);
    });
    setState(() {
      _subject = name;
      _deck = null;
    });
  }

  Future<void> _subjectMenu(String subj) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('教科名を変更'),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('教科フォルダを削除（単元・カードも削除）'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'rename') {
      final ctrl = TextEditingController(text: subj);
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('教科名を変更'),
          content: TextField(controller: ctrl, autofocus: true),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('変更'),
            ),
          ],
        ),
      );
      final name = ctrl.text.trim();
      if (ok == true && name.isNotEmpty) {
        ref.read(libraryProvider.notifier).mutate((lib) {
          for (final c in lib.cards) {
            if (c.subject == subj) c.subject = name;
          }
          for (final u in lib.cardUnits) {
            if (u.subject == subj) u.subject = name;
          }
          final i = lib.cardSubjects.indexOf(subj);
          if (i >= 0) lib.cardSubjects[i] = name;
        });
      }
    } else if (action == 'delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('「$subj」を削除しますか？'),
          content: const Text('中の単元フォルダとカードも一緒に削除されます。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('削除する'),
            ),
          ],
        ),
      );
      if (ok == true) {
        ref.read(libraryProvider.notifier).mutate((lib) {
          lib.cards.removeWhere((c) => c.subject == subj);
          lib.cardUnits.removeWhere((u) => u.subject == subj);
          lib.cardSubjects.remove(subj);
        });
      }
    }
  }

  Future<void> _createUnit() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$_subject の単元フォルダ'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '単元名',
            hintText: '例: 二次関数、江戸時代',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('作る'),
          ),
        ],
      ),
    );
    final name = ctrl.text.trim();
    if (ok != true || name.isEmpty || _subject == null) return;
    ref.read(libraryProvider.notifier).mutate((lib) {
      if (!lib.cardUnits.any((u) => u.subject == _subject && u.name == name)) {
        lib.cardUnits.add(CardUnit(subject: _subject!, name: name));
      }
    });
    setState(() => _deck = name);
  }

  Future<void> _unitMenu(String unit) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('単元名を変更'),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('単元フォルダを削除（カードも削除）'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'rename') {
      final ctrl = TextEditingController(text: unit);
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('単元名を変更'),
          content: TextField(controller: ctrl, autofocus: true),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('変更'),
            ),
          ],
        ),
      );
      final name = ctrl.text.trim();
      if (ok == true && name.isNotEmpty) {
        ref.read(libraryProvider.notifier).mutate((lib) {
          for (final c in lib.cards) {
            if (c.subject == _subject && c.deck == unit) c.deck = name;
          }
          for (final u in lib.cardUnits) {
            if (u.subject == _subject && u.name == unit) u.name = name;
          }
        });
      }
    } else if (action == 'delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('「$unit」を削除しますか？'),
          content: const Text('中のカードも一緒に削除されます。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('削除する'),
            ),
          ],
        ),
      );
      if (ok == true) {
        ref.read(libraryProvider.notifier).mutate((lib) {
          lib.cards.removeWhere((c) => c.subject == _subject && c.deck == unit);
          lib.cardUnits.removeWhere(
            (u) => u.subject == _subject && u.name == unit,
          );
        });
      }
    }
  }

  Future<void> _editCard(Flashcard? card) async {
    final front = TextEditingController(text: card?.front ?? '');
    final back = TextEditingController(text: card?.back ?? '');
    final deck = TextEditingController(text: card?.deck ?? _deck ?? 'デフォルト');
    var subject = card?.subject ?? _subject ?? 'その他';
    var kind = card?.kind ?? 'flip';
    final choices = TextEditingController(
      text: (card?.choices ?? []).join(', '),
    );
    var imagePath = card?.imagePath;
    var audioPath = card?.audioPath;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(card == null ? 'カードを追加' : 'カードを編集'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: front,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: '表面（問題）'),
                ),
                TextField(
                  controller: back,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: '裏面（答え）'),
                ),
                TextField(
                  controller: deck,
                  decoration: const InputDecoration(labelText: '単元'),
                ),
                DropdownButtonFormField<String>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: '出題形式'),
                  items: const [
                    DropdownMenuItem(value: 'flip', child: Text('めくる')),
                    DropdownMenuItem(value: 'choice', child: Text('選択問題')),
                    DropdownMenuItem(value: 'fill', child: Text('穴埋め（入力）')),
                  ],
                  onChanged: (v) => setLocal(() => kind = v ?? kind),
                ),
                if (kind == 'choice')
                  TextField(
                    controller: choices,
                    decoration: const InputDecoration(
                      labelText: '不正解の選択肢（カンマ区切り）',
                      hintText: '例: りんご, みかん, ぶどう',
                    ),
                  ),
                DropdownButtonFormField<String>(
                  initialValue: subjectColors.containsKey(subject)
                      ? subject
                      : 'その他',
                  decoration: const InputDecoration(labelText: '教科'),
                  items: subjectColors.keys
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) => setLocal(() => subject = v ?? subject),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        imagePath == null ? '画像: なし' : '画像: 添付済み',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final files = await FilePicker.pickFiles(
                          type: FileType.image,
                        );
                        if (files.isEmpty || files.first.path == null) return;
                        final stored = await ref
                            .read(storageProvider)
                            .importFile(files.first.path!, 'card_images');
                        setLocal(() => imagePath = stored);
                      },
                      child: const Text('画像を選ぶ'),
                    ),
                    if (imagePath != null)
                      IconButton(
                        tooltip: '画像を削除',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => setLocal(() => imagePath = null),
                      ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        audioPath == null ? '音声: なし' : '音声: 添付済み',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final files = await FilePicker.pickFiles(
                          type: FileType.audio,
                        );
                        if (files.isEmpty || files.first.path == null) return;
                        final stored = await ref
                            .read(storageProvider)
                            .importFile(files.first.path!, 'card_audio');
                        setLocal(() => audioPath = stored);
                      },
                      child: const Text('音声を選ぶ'),
                    ),
                    if (audioPath != null)
                      IconButton(
                        tooltip: '音声を削除',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => setLocal(() => audioPath = null),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || front.text.trim().isEmpty) return;
    ref.read(libraryProvider.notifier).mutate((lib) {
      if (card == null) {
        lib.cards.add(
          Flashcard(
            front: front.text.trim(),
            back: back.text.trim(),
            deck: deck.text.trim().isEmpty ? 'デフォルト' : deck.text.trim(),
            subject: subject,
            kind: kind,
            choices: choices.text
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList(),
            imagePath: imagePath,
            audioPath: audioPath,
          ),
        );
      } else {
        card
          ..front = front.text.trim()
          ..back = back.text.trim()
          ..deck = deck.text.trim().isEmpty ? 'デフォルト' : deck.text.trim()
          ..subject = subject
          ..kind = kind
          ..choices = choices.text
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList()
          ..imagePath = imagePath
          ..audioPath = audioPath;
      }
    });
  }

  /// Export cards as CSV (表,裏,教科,単元,形式) and share/save via share_plus.
  /// [visible] is the currently filtered list; the user can also pick all cards.
  Future<void> _exportCsv(List<Flashcard> visible) async {
    final lib = ref.read(libraryProvider);
    if (lib == null) return;
    if (lib.cards.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('エクスポートするカードがありません')));
      return;
    }
    final filterLabel = [
      _subject ?? '全教科',
      ?_deck,
      if (_onlyDue) '復習期限のみ',
    ].join(' / ');
    final scope = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('CSVエクスポート'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.filter_list_outlined),
              title: const Text('表示中のカード'),
              subtitle: Text('$filterLabel ・ ${visible.length} 枚'),
              enabled: visible.isNotEmpty,
              onTap: () => Navigator.pop(ctx, 'visible'),
            ),
            ListTile(
              leading: const Icon(Icons.style_outlined),
              title: const Text('全カード'),
              subtitle: Text('${lib.cards.length} 枚'),
              onTap: () => Navigator.pop(ctx, 'all'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('キャンセル'),
          ),
        ],
      ),
    );
    if (scope == null || !mounted) return;
    final target = scope == 'all'
        ? (List<Flashcard>.of(lib.cards)..sort((a, b) {
            final bySubject = a.subject.compareTo(b.subject);
            if (bySubject != 0) return bySubject;
            final byDeck = a.deck.compareTo(b.deck);
            return byDeck != 0 ? byDeck : a.front.compareTo(b.front);
          }))
        : visible;
    if (target.isEmpty) return;
    final nameParts = scope == 'all'
        ? ['暗記カード', '全件']
        : [
            '暗記カード',
            ?_subject,
            ?_deck,
            if (_subject == null && _deck == null) '絞り込み',
          ];
    try {
      final file = await ref
          .read(storageProvider)
          .exportFile('${nameParts.join('_')}.csv');
      // BOM付きUTF-8 so Excel opens Japanese text without mojibake.
      await file.writeAsBytes([
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode(_cardsToCsv(target)),
      ], flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv')],
          subject: 'StudyNotes 暗記カードCSV',
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${target.length} 枚のカードをCSVでエクスポートしました')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('CSVのエクスポートに失敗しました: $e')));
      }
    }
  }

  static String _cardsToCsv(List<Flashcard> cards) {
    // Escape all 5 columns (表,裏,教科,単元,形式).
    String esc(String v) => '"${v.replaceAll('"', '""')}"';
    String kindLabel(String kind) => switch (kind) {
      'flip' => 'めくる',
      'choice' => '選択問題',
      'fill' => '穴埋め（入力）',
      _ => kind,
    };
    final lines = [
      '表,裏,教科,単元,形式',
      for (final c in cards)
        [
          c.front,
          c.back,
          c.subject,
          c.deck,
          kindLabel(c.kind),
        ].map(esc).join(','),
    ];
    return '${lines.join('\r\n')}\r\n';
  }

  Future<void> _importCsv() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'tsv', 'txt'],
    );
    if (files.isEmpty || files.first.path == null) return;
    final text = await File(files.first.path!)
        .readAsString(encoding: utf8)
        .catchError((_) => '');
    if (text.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ファイルを読み込めませんでした（UTF-8のCSVが必要です）')),
        );
      }
      return;
    }
    final deckName = files.first.name.replaceAll(
      RegExp(r'\.(csv|tsv|txt)$'),
      '',
    );
    await _previewAndImport(parseCardRows(text), deckName: deckName);
  }

  /// Paste CSV/TSV text (e.g. copied from ChatGPT) and import cards
  /// after a preview. One card per line: 表,裏 (tab also works).
  Future<void> _pasteCsv() async {
    final textCtrl = TextEditingController();
    final deckCtrl = TextEditingController(text: _deck ?? '貼り付け');
    final subjectCtrl = TextEditingController(text: _subject ?? 'その他');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final rows = parseCardRows(textCtrl.text);
          return AlertDialog(
            title: const Text('CSVを貼り付けて取り込む'),
            content: SizedBox(
              width: 560,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '1行に1枚、「表,裏」の形で貼り付けてください。'
                    'ChatGPTの出力（コードブロックや表形式）もそのまま貼れます。',
                    style: TextStyle(fontSize: 12.5, color: Colors.grey),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: textCtrl,
                    maxLines: 8,
                    autofocus: true,
                    onChanged: (_) => setLocal(() {}),
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: 'apple,りんご\nbanana,バナナ',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: subjectCtrl,
                          decoration: const InputDecoration(labelText: '教科'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: deckCtrl,
                          decoration: const InputDecoration(
                            labelText: '単元（デッキ）',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    rows.isEmpty ? '取り込める行がまだありません' : '${rows.length} 枚を取り込めます',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (rows.isNotEmpty)
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: rows.length > 20 ? 20 : rows.length,
                        itemBuilder: (_, i) => ListTile(
                          dense: true,
                          title: Text(rows[i][0]),
                          subtitle: Text(rows[i][1]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('キャンセル'),
              ),
              FilledButton(
                onPressed: rows.isEmpty ? null : () => Navigator.pop(ctx, true),
                child: Text('${rows.length} 枚を取り込む'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true || !mounted) return;
    _addRows(
      parseCardRows(textCtrl.text),
      subject: subjectCtrl.text.trim().isEmpty
          ? 'その他'
          : subjectCtrl.text.trim(),
      deck: deckCtrl.text.trim().isEmpty ? '貼り付け' : deckCtrl.text.trim(),
    );
  }

  /// Preview parsed rows, then add them as cards on confirmation.
  Future<void> _previewAndImport(
    List<List<String>> rows, {
    required String deckName,
  }) async {
    if (rows.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('取り込める行がありませんでした（表,裏 の形が必要です）')),
        );
      }
      return;
    }
    final deckCtrl = TextEditingController(text: deckName);
    final subjectCtrl = TextEditingController(text: _subject ?? 'その他');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${rows.length} 枚を取り込みますか？'),
        content: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: subjectCtrl,
                      decoration: const InputDecoration(labelText: '教科'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: deckCtrl,
                      decoration: const InputDecoration(labelText: '単元（デッキ）'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: rows.length > 20 ? 20 : rows.length,
                  itemBuilder: (_, i) => ListTile(
                    dense: true,
                    title: Text(rows[i][0]),
                    subtitle: Text(rows[i][1]),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('取り込む'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _addRows(
      rows,
      subject: subjectCtrl.text.trim().isEmpty
          ? 'その他'
          : subjectCtrl.text.trim(),
      deck: deckCtrl.text.trim().isEmpty ? deckName : deckCtrl.text.trim(),
    );
  }

  void _addRows(
    List<List<String>> rows, {
    required String subject,
    required String deck,
  }) {
    var added = 0;
    ref.read(libraryProvider.notifier).mutate((lib) {
      for (final r in rows) {
        lib.cards.add(
          Flashcard(
            front: r[0],
            back: r[1],
            // Extra columns from this app's own export win over the
            // dialog values when present.
            subject: r.length > 2 && r[2].isNotEmpty ? r[2] : subject,
            deck: r.length > 3 && r[3].isNotEmpty ? r[3] : deck,
          ),
        );
        added++;
      }
    });
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$added 枚のカードを取り込みました')));
    }
  }
}

class _StudySession extends ConsumerStatefulWidget {
  const _StudySession({required this.cards});
  final List<Flashcard> cards;
  @override
  ConsumerState<_StudySession> createState() => _StudySessionState();
}

class _StudySessionState extends ConsumerState<_StudySession> {
  late final List<Flashcard> _queue;
  int _index = 0;
  bool _showBack = false;
  int _correct = 0;
  int _wrong = 0;
  bool _shuffle = false;
  final _fillCtrl = TextEditingController();
  final _player = AudioPlayer();

  List<String> _options(Flashcard card) {
    final opts = [card.back, ...card.choices];
    // Deterministic shuffle per card so rebuilds don't reorder.
    opts.sort(
      (a, b) => (a.hashCode ^ card.id.hashCode).compareTo(
        b.hashCode ^ card.id.hashCode,
      ),
    );
    return opts;
  }

  @override
  void dispose() {
    _player.dispose();
    _fillCtrl.dispose();
    super.dispose();
  }

  void _answer(String value) {
    final card = _queue[_index];
    final correct = value.trim() == card.back.trim();
    _fillCtrl.clear();
    if (correct) {
      _grade(true);
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('不正解。正解は「${card.back}」')));
      _grade(false);
    }
  }

  @override
  void initState() {
    super.initState();
    // Weak cards (low accuracy / low box) come first.
    _queue = List.of(widget.cards)
      ..sort((a, b) {
        final byBox = a.box.compareTo(b.box);
        return byBox != 0 ? byBox : a.accuracy.compareTo(b.accuracy);
      });
  }

  String _intervalLabel(Flashcard card, FsrsRating rating) {
    final days = card.previewIntervals()[rating]!.inDays;
    return days == 0 ? '今日' : '$days日後';
  }

  void _grade(bool correct) =>
      _gradeRating(correct ? FsrsRating.good : FsrsRating.again);

  void _gradeRating(FsrsRating rating) {
    final correct = rating != FsrsRating.again;
    final card = _queue[_index];
    ref.read(libraryProvider.notifier).mutate((_) => card.gradeRating(rating));
    setState(() {
      if (correct) {
        _correct++;
      } else {
        _wrong++;
        _queue.add(card); // retry later in this session
      }
      _index++;
      _showBack = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _index >= _queue.length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('暗記カード学習'),
        actions: [
          IconButton(
            tooltip: 'シャッフル',
            icon: Icon(
              Icons.shuffle,
              color: _shuffle ? Theme.of(context).colorScheme.primary : null,
            ),
            onPressed: () => setState(() {
              _shuffle = !_shuffle;
              if (_shuffle) {
                final rest = _queue.sublist(_index)..shuffle(math.Random());
                _queue.replaceRange(_index, _queue.length, rest);
              }
            }),
          ),
        ],
      ),
      body: done
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.emoji_events_outlined, size: 64),
                  const SizedBox(height: 12),
                  Text(
                    '学習完了！ 正解 $_correct / 不正解 $_wrong',
                    style: const TextStyle(fontSize: 18),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('戻る'),
                  ),
                ],
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  LinearProgressIndicator(
                    value: _queue.isEmpty ? 1 : _index / _queue.length,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${_index + 1} / ${_queue.length} ・ '
                    '${_queue[_index].subject} / ${_queue[_index].deck}',
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _showBack = !_showBack),
                      child: Card(
                        elevation: 3,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _showBack
                                      ? _queue[_index].back
                                      : _queue[_index].front,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (_queue[_index].imagePath != null) ...[
                                  const SizedBox(height: 16),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxHeight: 220,
                                    ),
                                    child: Image.file(
                                      File(_queue[_index].imagePath!),
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) => const Text(
                                        '画像を読み込めませんでした',
                                        style: TextStyle(color: Colors.grey),
                                      ),
                                    ),
                                  ),
                                ],
                                if (_queue[_index].audioPath != null) ...[
                                  const SizedBox(height: 12),
                                  FilledButton.tonalIcon(
                                    onPressed: () => _player.play(
                                      DeviceFileSource(
                                        _queue[_index].audioPath!,
                                      ),
                                    ),
                                    icon: const Icon(Icons.play_arrow),
                                    label: const Text('音声を再生'),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    final messenger = ScaffoldMessenger.of(
                                      context,
                                    );
                                    final ok = await speakEnglish(
                                      _showBack
                                          ? _queue[_index].back
                                          : _queue[_index].front,
                                    );
                                    if (!ok && mounted) {
                                      messenger.showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'この端末では英語の音声合成が利用できません',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                  icon: const Icon(Icons.volume_up_outlined),
                                  label: const Text('読み上げ'),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _showBack ? 'タップで表面へ' : 'タップで答えを表示',
                                  style: const TextStyle(color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (!_showBack && _queue[_index].kind == 'choice')
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final opt in _options(_queue[_index]))
                          FilledButton.tonal(
                            onPressed: () => _answer(opt),
                            child: Text(opt),
                          ),
                      ],
                    )
                  else if (!_showBack && _queue[_index].kind == 'fill')
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _fillCtrl,
                            decoration: const InputDecoration(
                              labelText: '答えを入力',
                              border: OutlineInputBorder(),
                            ),
                            onSubmitted: (_) => _answer(_fillCtrl.text),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton(
                          onPressed: () => _answer(_fillCtrl.text),
                          child: const Text('答える'),
                        ),
                      ],
                    )
                  else if (_showBack)
                    Row(
                      children: [
                        for (final rating in FsrsRating.values) ...[
                          if (rating != FsrsRating.again)
                            const SizedBox(width: 8),
                          Expanded(
                            child: rating == FsrsRating.good
                                ? FilledButton(
                                    onPressed: () => _gradeRating(rating),
                                    child: Text(
                                      '${rating.label}\n${_intervalLabel(_queue[_index], rating)}',
                                      textAlign: TextAlign.center,
                                    ),
                                  )
                                : OutlinedButton(
                                    onPressed: () => _gradeRating(rating),
                                    child: Text(
                                      '${rating.label}\n${_intervalLabel(_queue[_index], rating)}',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                          ),
                        ],
                      ],
                    )
                  else
                    FilledButton(
                      onPressed: () => setState(() => _showBack = true),
                      child: const Text('答えを見る'),
                    ),
                ],
              ),
            ),
    );
  }
}

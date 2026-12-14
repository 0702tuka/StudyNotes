import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/alarm_service.dart';
import '../services/library_provider.dart';
import '../services/pdf_service.dart';
import '../services/biometric.dart';
import '../services/pencilkit.dart';
import '../services/sync_service.dart';
import '../services/pin_lock.dart';
import 'lock_screen.dart';
import 'mlkit_models_screen.dart';
import 'color_palette.dart';
import 'theme.dart';
import 'theme_maker_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) return const Center(child: CircularProgressIndicator());
    final s = lib.settings;
    final notifier = ref.read(libraryProvider.notifier);
    void update(void Function() fn) => notifier.mutate((_) => fn());

    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: ListView(
        children: [
          const _Header('使い方'),
          ListTile(
            leading: const Icon(Icons.school_outlined),
            title: const Text('チュートリアルを見る'),
            subtitle: const Text('見たいときだけ開けます'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showTutorial(context),
          ),
          const _Header('着せ替えテーマ'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final t in studyThemes)
                  _ThemeSwatch(
                    theme: t,
                    selected: s.themeId == t.id,
                    onTap: () => update(() => s.themeId = t.id),
                  ),
              ],
            ),
          ),
          if (s.customThemes.isNotEmpty) ...[
            const _Header('マイテーマ'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final c in s.customThemes)
                    _ThemeSwatch(
                      theme: StudyTheme.fromCustom(c),
                      selected: s.themeId == 'custom:${c.id}',
                      onTap: () => update(() => s.themeId = 'custom:${c.id}'),
                      onLongPress: () => _customThemeMenu(context, ref, c),
                    ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text('長押しで編集・複製・削除', style: TextStyle(fontSize: 12)),
            ),
          ],
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('テーマを作る'),
            subtitle: const Text('ベースカラー・雰囲気・背景・角丸を自由に'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ThemeMakerScreen()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.brightness_6_outlined),
            title: const Text('明るさ'),
            subtitle: const Text('マイテーマ使用中はテーマ側の設定が優先されます'),
            trailing: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'light', label: Text('ライト')),
                ButtonSegment(value: 'dark', label: Text('ダーク')),
                ButtonSegment(value: 'auto', label: Text('自動')),
              ],
              selected: {s.themeModePref},
              onSelectionChanged: (v) => update(() {
                s.themeModePref = v.first;
                s.darkMode = v.first == 'dark';
              }),
            ),
          ),
          const _Header('文字・背景の色'),
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Color(s.customTextColor ?? 0xFF212121),
              radius: 14,
            ),
            title: const Text('文字の色'),
            subtitle: Text(s.customTextColor == null ? 'テーマの色' : 'カスタム'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (s.customTextColor != null)
                  IconButton(
                    tooltip: 'テーマの色に戻す',
                    icon: const Icon(Icons.restart_alt),
                    onPressed: () => update(() => s.customTextColor = null),
                  ),
                const Icon(Icons.chevron_right),
              ],
            ),
            onTap: () async {
              final picked = await showColorPalette(
                context,
                title: '文字の色',
                current: s.customTextColor ?? 0xFF212121,
              );
              if (picked != null) update(() => s.customTextColor = picked);
            },
          ),
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Color(s.customBgColor ?? 0xFFF2F9FF),
              radius: 14,
            ),
            title: const Text('背景の色'),
            subtitle: Text(s.customBgColor == null ? 'テーマの色' : 'カスタム'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (s.customBgColor != null)
                  IconButton(
                    tooltip: 'テーマの色に戻す',
                    icon: const Icon(Icons.restart_alt),
                    onPressed: () => update(() => s.customBgColor = null),
                  ),
                const Icon(Icons.chevron_right),
              ],
            ),
            onTap: () async {
              final picked = await showColorPalette(
                context,
                title: '背景の色',
                current: s.customBgColor ?? 0xFFF2F9FF,
              );
              if (picked != null) update(() => s.customBgColor = picked);
            },
          ),
          const _Header('アラーム'),
          ListTile(
            leading: const Icon(Icons.alarm),
            title: const Text('アラーム音'),
            subtitle: Text(alarmSoundById(s.alarmSoundId).name),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              var selected = s.alarmSoundId;
              await showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                builder: (ctx) => StatefulBuilder(
                  builder: (ctx, setLocal) => SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'アラーム音',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const Spacer(),
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('完了'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Flexible(
                            child: ListView(
                              shrinkWrap: true,
                              children: [
                                for (final sound in alarmSounds)
                                  ListTile(
                                    leading: Icon(
                                      selected == sound.id
                                          ? Icons.check_circle
                                          : Icons.circle_outlined,
                                    ),
                                    title: Text(sound.name),
                                    trailing: IconButton(
                                      tooltip: '試聴',
                                      icon: const Icon(Icons.play_arrow),
                                      onPressed: () => AlarmPlayer.instance
                                          .play(sound.id, loop: false),
                                    ),
                                    onTap: () {
                                      setLocal(() => selected = sound.id);
                                      update(() => s.alarmSoundId = sound.id);
                                      AlarmPlayer.instance.play(
                                        sound.id,
                                        loop: false,
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
              await AlarmPlayer.instance.stop();
            },
          ),
          const _Header('背景画像'),
          ListTile(
            leading: const Icon(Icons.image_outlined),
            title: const Text('好きな画像を背景にする'),
            subtitle: Text(s.bgImagePath == null ? '未設定' : '設定済み'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (s.bgImagePath != null)
                  IconButton(
                    tooltip: '背景を消す',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => update(() => s.bgImagePath = null),
                  ),
                const Icon(Icons.chevron_right),
              ],
            ),
            onTap: () async {
              final files = await FilePicker.pickFiles(type: FileType.image);
              if (files.isEmpty || files.first.path == null) return;
              final storage = ref.read(storageProvider);
              final dest = await storage.importFile(
                files.first.path!,
                'backgrounds',
              );
              update(() => s.bgImagePath = dest);
            },
          ),
          if (s.bgImagePath != null)
            ListTile(
              title: const Text('背景の濃さ'),
              trailing: SizedBox(
                width: 180,
                child: Slider(
                  value: s.bgOpacity.clamp(0.05, 0.9),
                  min: 0.05,
                  max: 0.9,
                  onChanged: (v) => update(() => s.bgOpacity = v),
                ),
              ),
            ),
          const _Header('表示・入力'),
          SwitchListTile(
            title: const Text('ダークモード'),
            subtitle: const Text('明るさ「自動」のときは端末の設定に従います'),
            value: s.themeModePref == 'dark',
            onChanged: (v) => update(() {
              s.darkMode = v;
              s.themeModePref = v ? 'dark' : 'light';
            }),
          ),
          SwitchListTile(
            title: const Text('暗記マーカーをマスキングテープにする'),
            subtitle: const Text('新しく貼るマーカーが半透明テープ風になります'),
            value: s.maskTapeDefault,
            onChanged: (v) => update(() => s.maskTapeDefault = v),
          ),
          SwitchListTile(
            title: const Text('指で描く'),
            subtitle: const Text('オフの場合、指はスクロール・拡大縮小、ペンで描画します'),
            value: s.fingerDraws,
            onChanged: (v) => update(() => s.fingerDraws = v),
          ),
          SwitchListTile(
            title: const Text('パームリジェクション'),
            subtitle: const Text('ペン使用直後の手のひらの接触を無視します'),
            value: s.palmRejection,
            onChanged: (v) => update(() => s.palmRejection = v),
          ),
          ListTile(
            title: const Text('新規ノートの用紙'),
            trailing: DropdownButton<PaperTemplate>(
              value: s.defaultPaper,
              items: PaperTemplate.values
                  .map(
                    (p) => DropdownMenuItem(
                      value: p,
                      child: Text('${p.category}：${p.label}'),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) update(() => s.defaultPaper = v);
              },
            ),
          ),
          const _Header('独自テンプレート'),
          ListTile(
            leading: const Icon(Icons.note_add_outlined),
            title: const Text('画像・PDFをテンプレートに登録'),
            subtitle: const Text('選んだファイルをアプリ内にコピーして保存します。新規ノート作成で用紙として選べます'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _addCustomTemplate(context, ref),
          ),
          if (lib.templates.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'まだ登録されていません。プリントや方眼用紙の画像・PDFを登録すると、新規ノートの用紙に使えます。',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
              ),
            ),
          for (final template in lib.templates)
            ListTile(
              leading: SizedBox(
                width: 40,
                height: 52,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: template.isPdf
                      ? Container(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          child: const Icon(Icons.picture_as_pdf_outlined),
                        )
                      : Image.file(
                          File(template.path),
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                child: const Icon(Icons.broken_image_outlined),
                              ),
                        ),
                ),
              ),
              title: Text(
                template.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(template.isPdf ? 'PDFテンプレート' : '画像テンプレート'),
              trailing: IconButton(
                tooltip: 'テンプレートを削除',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _deleteCustomTemplate(context, ref, template),
              ),
            ),
          const _Header('ロック'),
          SwitchListTile(
            title: const Text('アプリロック'),
            subtitle: const Text('起動時にPIN入力を求めます（初期はオフ）'),
            value: s.lockEnabled,
            onChanged: (v) async {
              if (v) {
                if (await ensurePinSet(context, ref)) {
                  update(() => s.lockEnabled = true);
                }
              } else if (await verifyPinDialog(
                context,
                ref,
                title: 'アプリロックをオフにする',
              )) {
                update(() => s.lockEnabled = false);
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.pin_outlined),
            title: const Text('PINを変更'),
            subtitle: Text(s.lockPinHash.isEmpty ? '未設定' : '設定済み'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              if (s.lockPinHash.isNotEmpty &&
                  !await verifyPinDialog(context, ref, title: '現在のPINを入力')) {
                return;
              }
              if (!context.mounted) return;
              final pin = await showSetPinDialog(context);
              if (pin != null) update(() => s.lockPinHash = hashPin(pin));
            },
          ),
          SwitchListTile(
            title: const Text('生体認証で解除'),
            subtitle: Text(
              !s.lockEnabled
                  ? 'アプリロックをオンにすると使えます'
                  : BiometricUnlock.isSupportedPlatform
                  ? 'Face ID / 指紋でも解除できます。失敗時はPIN入力に戻ります'
                  : 'この端末（Windowsなど）では使えません。PINのみです',
            ),
            value: s.biometricUnlockEnabled,
            onChanged: s.lockEnabled && BiometricUnlock.isSupportedPlatform
                ? (v) async {
                    if (v && !await BiometricUnlock.isAvailable()) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('この端末では生体認証が使えません（未登録か非対応）'),
                          ),
                        );
                      }
                      return;
                    }
                    update(() => s.biometricUnlockEnabled = v);
                  }
                : null,
          ),
          const _Header('描画'),
          SwitchListTile(
            title: const Text('図形の自動整形'),
            subtitle: const Text('直線・円・三角形・四角形・星形・放物線などの手描きを整った図形に直します'),
            value: s.shapeSnapEnabled,
            onChanged: (v) => update(() => s.shapeSnapEnabled = v),
          ),
          SwitchListTile(
            title: const Text('ペンを止めて図形に補正'),
            subtitle: const Text('描き終わりにペン先を止めると、その場で図形に直します'),
            value: s.shapeHoldSnapEnabled,
            onChanged: s.shapeSnapEnabled
                ? (v) => update(() => s.shapeHoldSnapEnabled = v)
                : null,
          ),
          SwitchListTile(
            title: const Text('図形をグリッドに吸着'),
            subtitle: const Text('補正した図形の頂点を用紙の罫線間隔に合わせます'),
            value: s.shapeGridSnapEnabled,
            onChanged: s.shapeSnapEnabled
                ? (v) => update(() => s.shapeGridSnapEnabled = v)
                : null,
          ),
          ListTile(
            title: const Text('手書き線の補正の強さ'),
            subtitle: Text(
              s.smoothingStrength <= 0.05
                  ? 'なし（そのまま）'
                  : s.smoothingStrength < 0.8
                  ? '弱い'
                  : s.smoothingStrength <= 1.4
                  ? '標準'
                  : '強い（震えをしっかり整える）',
            ),
          ),
          Slider(
            value: s.smoothingStrength,
            min: 0,
            max: 2,
            divisions: 20,
            label: s.smoothingStrength.toStringAsFixed(1),
            onChanged: (v) => update(() => s.smoothingStrength = v),
          ),
          SwitchListTile(
            title: const Text('PencilKit描画（iPad）'),
            subtitle: Text(
              PencilKit.isIOSPlatform
                  ? 'iPadでPencilKit描画を優先します'
                  : 'iOS以外では使えません',
            ),
            value: s.pencilKitEnabled,
            onChanged: PencilKit.isIOSPlatform
                ? (v) async {
                    if (v && !await PencilKit.isAvailable()) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('この端末ではPencilKitが使えません'),
                          ),
                        );
                      }
                      return;
                    }
                    update(() => s.pencilKitEnabled = v);
                  }
                : null,
          ),
          const _Header('クラウド同期（Supabase）'),
          SwitchListTile(
            title: const Text('クラウド同期を有効にする'),
            subtitle: const Text(
              '自分のSupabaseプロジェクトにライブラリ全体を保存します（初期はオフ）。'
              'URLとanonキーは端末内だけに保存されます',
            ),
            value: s.syncEnabled,
            onChanged: (v) => update(() => s.syncEnabled = v),
          ),
          ListTile(
            title: const Text('Supabase接続設定'),
            subtitle: Text(
              s.syncUrl.isEmpty ? '未設定（URLとanonキーを入力）' : s.syncUrl,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _syncConfigDialog(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.cloud_upload_outlined),
            title: const Text('今すぐアップロード'),
            subtitle: Text(
              s.lastSyncAt == null
                  ? '最終同期: まだありません'
                  : '最終同期: ${_fmtDateTime(s.lastSyncAt!)}',
            ),
            onTap: () => _syncUpload(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.cloud_download_outlined),
            title: const Text('今すぐダウンロード'),
            subtitle: const Text('クラウドのデータで現在のデータを置き換えます'),
            onTap: () => _syncDownload(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.table_chart_outlined),
            title: const Text('テーブル作成用SQL'),
            subtitle: const Text('SupabaseのSQLエディタで一度だけ実行してください'),
            trailing: const Icon(Icons.copy_outlined),
            onTap: () => _showSyncSql(context),
          ),
          const _Header('文字認識・美文字補正'),
          ListTile(
            leading: const Icon(Icons.draw_outlined),
            title: const Text('文字認識モデル（ML Kit）'),
            subtitle: const Text('手書き認識の言語モデル取得・削除。OCRはモデル不要'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MlKitModelsScreen()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.auto_fix_high_outlined),
            title: const Text('美文字補正の強さ'),
            subtitle: Text(
              '投げ縄選択→美文字補正の初期値 ${(s.beautifyStrength * 100).round()}%',
            ),
            trailing: SizedBox(
              width: 160,
              child: Slider(
                value: s.beautifyStrength,
                min: 0,
                max: 1,
                onChanged: (v) => update(() => s.beautifyStrength = v),
              ),
            ),
          ),
          ListTile(
            title: const Text('美文字補正の文字サイズ'),
            subtitle: Text(
              s.beautifyTargetHeight == null
                  ? '自動（選択範囲の中央値）'
                  : '${s.beautifyTargetHeight!.round()} pt',
            ),
            trailing: SizedBox(
              width: 160,
              child: Slider(
                value: s.beautifyTargetHeight ?? 0,
                min: 0,
                max: 80,
                divisions: 16,
                onChanged: (v) =>
                    update(() => s.beautifyTargetHeight = v == 0 ? null : v),
              ),
            ),
          ),
          ListTile(
            title: const Text('美文字補正の字間'),
            subtitle: Text('${s.beautifySpacing.toStringAsFixed(2)} 倍'),
            trailing: SizedBox(
              width: 160,
              child: Slider(
                value: s.beautifySpacing,
                min: 0.5,
                max: 2,
                onChanged: (v) => update(() => s.beautifySpacing = v),
              ),
            ),
          ),
          ListTile(
            title: const Text('美文字補正の行間'),
            subtitle: Text('${s.beautifyLinePitch.toStringAsFixed(2)} 倍'),
            trailing: SizedBox(
              width: 160,
              child: Slider(
                value: s.beautifyLinePitch,
                min: 0.7,
                max: 2,
                onChanged: (v) => update(() => s.beautifyLinePitch = v),
              ),
            ),
          ),
          const _Header('データ'),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('ライブラリを書き出す（JSON）'),
            subtitle: Text(
              'ノート ${lib.notes.length} 件 / カード ${lib.cards.length} 枚 / 学習記録 ${lib.sessions.length} 件',
            ),
            onTap: () async {
              final storage = ref.read(storageProvider);
              final file = await storage.exportFile('studynote-backup.json');
              await file.writeAsString(
                const JsonEncoder.withIndent('  ').convert(lib.toJson()),
              );
              await PdfService.shareFile(file, 'StudyNotes バックアップ');
            },
          ),
          ListTile(
            leading: const Icon(Icons.restore_outlined),
            title: const Text('バックアップから復元（JSON）'),
            subtitle: const Text('書き出したJSONで現在のデータを置き換えます'),
            onTap: () => _restoreBackup(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: const Text('週間学習目標'),
            subtitle: Text('${s.weeklyGoalMinutes} 分 / 週'),
            trailing: SizedBox(
              width: 180,
              child: Slider(
                value: s.weeklyGoalMinutes.toDouble(),
                min: 60,
                max: 1200,
                divisions: 19,
                label: '${s.weeklyGoalMinutes}分',
                onChanged: (v) => update(() => s.weeklyGoalMinutes = v.round()),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('StudyNotes について'),
            subtitle: const Text('オフラインで使える総合学習ノート。データは端末内に保存され、無断で外部送信されません。'),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Phase 1: 手書き・ノート管理・PDF余白追加・暗記カード・赤シート・学習タイマー\n'
              'ChatGPTはタブから開けます（自分のアカウントでログインして使います）',
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  /// Pick an image/PDF, ask for a display name, copy it into app storage
  /// and register it as a custom paper template.
  Future<void> _addCustomTemplate(BuildContext context, WidgetRef ref) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'],
    );
    if (files.isEmpty || files.first.path == null) return;
    final picked = files.first;
    final sourcePath = picked.path!;
    final dot = sourcePath.lastIndexOf('.');
    final ext = dot >= 0 ? sourcePath.substring(dot + 1).toLowerCase() : '';
    final isPdf = ext == 'pdf';
    final defaultName = picked.name.replaceAll(RegExp(r'\.[^.]+$'), '').trim();
    if (!context.mounted) return;
    final nameController = TextEditingController(
      text: defaultName.isEmpty ? 'テンプレート' : defaultName,
    );
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('テンプレートの名前'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isPdf ? 'PDFの1ページ目が用紙の背景になります。' : 'この画像が用紙の背景になります。',
              style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: '名前'),
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, nameController.text),
            child: const Text('登録'),
          ),
        ],
      ),
    );
    if (name == null) return;
    try {
      final dest = await ref
          .read(storageProvider)
          .importFile(sourcePath, 'templates');
      final trimmed = name.trim();
      ref.read(libraryProvider.notifier).mutate((lib) {
        lib.templates.add(
          CustomTemplate(
            name: trimmed.isEmpty
                ? (defaultName.isEmpty ? 'テンプレート' : defaultName)
                : trimmed,
            path: dest,
            isPdf: isPdf,
          ),
        );
      });
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('テンプレートを登録しました')));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ファイルを登録できませんでした。別のファイルでお試しください')),
        );
      }
    }
  }

  Future<void> _deleteCustomTemplate(
    BuildContext context,
    WidgetRef ref,
    CustomTemplate template,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('テンプレートを削除しますか？'),
        content: Text(
          '「${template.name}」の登録を削除します。作成済みのノートに使われている場合、そのノートの背景はそのまま残ります。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('削除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final lib = ref.read(libraryProvider);
    if (lib == null) return;
    // Keep the copied file while any existing note page still uses it as
    // its background; only remove the file when nothing references it.
    final inUse = lib.notes.any(
      (n) => n.pages.any(
        (p) =>
            p.templateImagePath == template.path ||
            p.templatePdfPath == template.path,
      ),
    );
    ref.read(libraryProvider.notifier).mutate((l) {
      l.templates.removeWhere((t) => t.id == template.id);
    });
    if (!inUse) {
      try {
        await File(template.path).delete();
      } catch (_) {
        // Registration is already removed; a leftover file is harmless.
      }
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('テンプレートを削除しました')));
    }
  }

  String _fmtDateTime(DateTime t) =>
      '${t.year}/${t.month}/${t.day} ${t.hour}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _syncConfigDialog(BuildContext context, WidgetRef ref) async {
    final lib = ref.read(libraryProvider)!;
    final url = TextEditingController(text: lib.settings.syncUrl);
    final key = TextEditingController(text: lib.settings.syncAnonKey);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supabase接続設定'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: url,
              decoration: const InputDecoration(
                labelText: 'プロジェクトURL',
                hintText: 'https://xxxx.supabase.co',
              ),
            ),
            TextField(
              controller: key,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'anonキー'),
            ),
            const SizedBox(height: 8),
            Text(
              '自分のSupabaseプロジェクトの値を使ってください。端末内だけに保存されます。',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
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
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (ok == true) {
      ref.read(libraryProvider.notifier).mutate((_) {
        lib.settings.syncUrl = url.text.trim();
        lib.settings.syncAnonKey = key.text.trim();
      });
    }
  }

  Future<void> _syncUpload(BuildContext context, WidgetRef ref) async {
    final lib = ref.read(libraryProvider)!;
    try {
      final at = await SyncService().upload(lib.settings, lib);
      ref.read(libraryProvider.notifier).mutate((_) {
        lib.settings.lastSyncAt = at;
      });
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('アップロードしました')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'.replaceAll('Bad state: ', ''))),
        );
      }
    }
  }

  Future<void> _syncDownload(BuildContext context, WidgetRef ref) async {
    final lib = ref.read(libraryProvider)!;
    try {
      final result = await SyncService().download(lib.settings);
      if (!context.mounted) return;
      if (result == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('クラウドにまだデータがありません。先にアップロードしてください')),
        );
        return;
      }
      final cloud = result.library;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('ダウンロードしますか？'),
          content: Text(
            '現在のデータを、クラウドのノート ${cloud.notes.length} 件 / '
            'カード ${cloud.cards.length} 枚'
            '${result.updatedAt != null ? '（${_fmtDateTime(result.updatedAt!.toLocal())} 更新）' : ''}'
            'で置き換えます。現在のデータは消えます。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('置き換える'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      // Keep this device's connection settings and lock: they are
      // device-local secrets and must not be overwritten by the cloud copy.
      final local = lib.settings;
      cloud.settings
        ..syncEnabled = local.syncEnabled
        ..syncUrl = local.syncUrl
        ..syncAnonKey = local.syncAnonKey
        ..lockEnabled = local.lockEnabled
        ..lockPinHash = local.lockPinHash
        ..biometricUnlockEnabled = local.biometricUnlockEnabled
        ..lastSyncAt = DateTime.now();
      await ref.read(libraryProvider.notifier).replaceLibrary(cloud);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('ダウンロードしました')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'.replaceAll('Bad state: ', ''))),
        );
      }
    }
  }

  void _showSyncSql(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('テーブル作成用SQL'),
        content: const SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: SelectableText(
              SyncService.setupSql,
              style: TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('閉じる'),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(
                const ClipboardData(text: SyncService.setupSql),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('SQLをコピーしました')));
              }
            },
            child: const Text('コピー'),
          ),
        ],
      ),
    );
  }

  Future<void> _restoreBackup(BuildContext context, WidgetRef ref) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (files.isEmpty || files.first.path == null) return;
    try {
      final text = await File(files.first.path!).readAsString();
      final restored = Library.fromJson(
        Map<String, dynamic>.from(jsonDecode(text) as Map),
      );
      if (!context.mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('復元しますか？'),
          content: Text(
            '現在のデータを、ノート ${restored.notes.length} 件 / カード ${restored.cards.length} 枚のバックアップで置き換えます。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('復元する'),
            ),
          ],
        ),
      );
      if (ok == true) {
        await ref.read(libraryProvider.notifier).replaceLibrary(restored);
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('復元しました')));
        }
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('バックアップファイルを読み込めませんでした')));
      }
    }
  }
}

void _showTutorial(BuildContext context) {
  const pages = [
    ('ノートを作る', '右下の「新規」からノート作成やPDF教材の取り込みができます。PDFは右側に余白が付いた状態で開きます。'),
    ('書く', 'ペンで描画、指でスクロール・拡大縮小が基本です。Windowsではマウス描画とホイールズーム、Ctrl+Zで元に戻せます。'),
    ('余白を使う', 'エディタのメニューから余白の幅や位置を変えられます。余白込みでPDFに書き出せます。'),
    ('暗記する', '暗記カードは間隔反復で復習タイミングを管理します。赤シートで答えを隠して確認もできます。'),
    (
      'カレンダー',
      '日付を選んで予定を入れられます。毎週の予定は期間を指定してまとめて登録できます。テストのカウントダウンと、やることリストの進捗もここで見られます。',
    ),
    ('着せ替え', '設定の「着せ替えテーマ」で全体の色を変えられます。'),
  ];
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('StudyNotes の使い方'),
      content: SizedBox(
        width: 420,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final (title, body) in pages)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(body),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('閉じる'),
        ),
      ],
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.bold,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

// Kept for future backup-import support.
bool isBackupFile(File f) => f.path.endsWith('.json');

/// One dress-up theme swatch (preset or custom) in Settings.
class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({
    required this.theme,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  final StudyTheme theme;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: theme.linearGradient,
                borderRadius: BorderRadius.circular(
                  StudyTokens.forTheme(theme).cardRadius,
                ),
                border: Border.all(
                  color: selected ? theme.accent : Colors.transparent,
                  width: 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: theme.accent.withValues(alpha: 0.30),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: selected
                  ? const Icon(Icons.check, color: Colors.white)
                  : null,
            ),
            const SizedBox(height: 6),
            Text(
              theme.name,
              style: const TextStyle(fontSize: 12),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _customThemeMenu(
  BuildContext context,
  WidgetRef ref,
  CustomTheme theme,
) async {
  final action = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('編集'),
            onTap: () => Navigator.pop(ctx, 'edit'),
          ),
          ListTile(
            leading: const Icon(Icons.copy_outlined),
            title: const Text('複製'),
            onTap: () => Navigator.pop(ctx, 'duplicate'),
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
  if (!context.mounted || action == null) return;
  final notifier = ref.read(libraryProvider.notifier);
  switch (action) {
    case 'edit':
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ThemeMakerScreen(existing: theme)),
      );
    case 'duplicate':
      notifier.mutate((lib) {
        lib.settings.customThemes.add(
          theme.copy(id: newId(), name: '${theme.name} のコピー'),
        );
      });
    case 'delete':
      notifier.mutate((lib) {
        lib.settings.customThemes.removeWhere((t) => t.id == theme.id);
        if (lib.settings.themeId == 'custom:${theme.id}') {
          lib.settings.themeId = 'soda';
        }
      });
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/library_provider.dart';
import 'calculator.dart';
import 'chatgpt_screen.dart';
import 'math_drill_screen.dart';
import 'mlkit_models_screen.dart';
import 'ocr_cards_screen.dart';
import 'text_tools_dialog.dart';
import 'subject_tools.dart';

/// One entry in the integrated tools catalog. [tabIndex] switches the
/// home navigation; [action] runs directly; entries with neither are
/// planned tools shown as 準備中 (not tappable, never dummy buttons).
class ToolEntry {
  const ToolEntry(
    this.id,
    this.name,
    this.description,
    this.icon, {
    this.tabIndex,
    this.action,
    this.hint,
  });

  final String id;
  final String name;
  final String description;
  final IconData icon;
  final int? tabIndex;
  final String? action;

  /// Where to find it when it lives inside the editor.
  final String? hint;

  bool get implemented => tabIndex != null || action != null || hint != null;
}

const toolCatalog = <String, List<ToolEntry>>{
  '数式': [
    ToolEntry(
      'calculator',
      '電卓',
      '四則演算・括弧・％。結果をノートに貼れます',
      Icons.calculate_outlined,
      action: 'calculator',
    ),
    ToolEntry(
      'math-editor',
      '数式エディター',
      '分数・平方根・行列などを専用キーボードとLaTeX入力で',
      Icons.functions_outlined,
      hint: 'ノートのツールバーの数式ボタンから使えます',
    ),
    ToolEntry(
      'math-calc',
      '数式計算',
      '展開・因数分解・方程式・微分積分・統計（途中式つき）',
      Icons.exposure_outlined,
      action: 'math-calc',
    ),
  ],
  'グラフ': [
    ToolEntry(
      'function-graph',
      '関数グラフ',
      '一次・二次・三角関数、陰関数、不等式、接線・交点',
      Icons.show_chart_outlined,
      action: 'function-graph',
    ),
    ToolEntry(
      'stats-graph',
      '統計グラフ',
      '棒・円・折れ線・箱ひげ図・散布図・ヒストグラム',
      Icons.bar_chart_outlined,
      action: 'stats-graph',
    ),
  ],
  '作図': [
    ToolEntry(
      'ruler',
      '定規',
      '移動・回転・縁に吸着して直線',
      Icons.straighten_outlined,
      hint: 'ノートのツールバーにある定規ボタンから使えます',
    ),
    ToolEntry(
      'compass',
      'コンパス',
      '中心と半径を指定して円・円弧',
      Icons.circle_outlined,
      hint: 'ノートの作図ツールから使えます',
    ),
    ToolEntry(
      'protractor',
      '分度器',
      '角度の測定と指定角度の描画',
      Icons.architecture_outlined,
      hint: 'ノートの作図ツールから使えます',
    ),
    ToolEntry(
      'triangle-ruler',
      '三角定規',
      '45°／30°・60°の作図と斜辺への吸着',
      Icons.change_history_outlined,
      hint: 'ノートの作図ツールから使えます',
    ),
    ToolEntry(
      'construction',
      '作図・測定',
      '平行線・垂線・二等分線・接線・面積・円周',
      Icons.architecture,
      hint: '投げ縄で図形を選ぶと「作図・測定」メニューが出ます',
    ),
  ],
  '図形': [
    ToolEntry(
      'shape-tool',
      '図形',
      '直線・四角・楕円・三角・矢印・多角形・表・座標軸',
      Icons.category_outlined,
      hint: 'ノートのツールバーにある図形ボタンから使えます',
    ),
    ToolEntry(
      'shape-snap',
      '図形の自動修正',
      '直線・円・三角形・星形・放物線などを補正。ペンを止めても補正',
      Icons.auto_fix_high_outlined,
      hint: '設定の「図形の自動整形」で切り替えできます',
    ),
  ],
  '化学': [
    ToolEntry(
      'periodic',
      '周期表',
      '全118元素の情報・比較・テスト・暗記カード登録',
      Icons.grid_view_outlined,
      action: 'periodic',
    ),
    ToolEntry(
      'mol',
      'モル計算',
      '分子量・物質量・濃度・反応式の係数・電子配置',
      Icons.science_outlined,
      action: 'mol',
    ),
  ],
  '物理': [
    ToolEntry(
      'physics',
      '力の作図',
      '矢印で力を追加し、成分分解と合力を計算',
      Icons.open_with_outlined,
      action: 'physics',
    ),
    ToolEntry(
      'motion-graph',
      '運動グラフ',
      'v-t／a-t／x-tグラフと等加速度運動の公式計算',
      Icons.trending_up_outlined,
      action: 'motion-graph',
    ),
    ToolEntry(
      'physics-formula',
      '物理公式計算',
      '力学・電気・波動の主要公式（途中式つき）',
      Icons.bolt_outlined,
      action: 'physics-formula',
    ),
    ToolEntry(
      'unit-convert',
      '単位換算',
      '長さ・質量・速さ・圧力・温度などの換算',
      Icons.swap_horiz_outlined,
      action: 'unit-convert',
    ),
    ToolEntry(
      'physics-constants',
      '物理定数一覧',
      '光速・プランク定数など主要定数',
      Icons.list_alt_outlined,
      action: 'physics-constants',
    ),
    ToolEntry(
      'circuit',
      '電気回路図',
      '素子を配置して描画、直列・並列の合成抵抗計算',
      Icons.electrical_services_outlined,
      action: 'circuit',
    ),
    ToolEntry(
      'wave',
      '波形・干渉',
      '正弦波のパラメータ描画と重ね合わせ',
      Icons.waves_outlined,
      action: 'wave',
    ),
  ],
  '生物・地学': [
    ToolEntry(
      'punnett',
      '遺伝の組み合わせ表',
      'パネットスクエアと遺伝子型比・表現型比',
      Icons.grid_on_outlined,
      action: 'punnett',
    ),
    ToolEntry(
      'food-chain',
      '食物連鎖図',
      '生物と「食べられる→食べる」の矢印を描画',
      Icons.eco_outlined,
      action: 'food-chain',
    ),
    ToolEntry(
      'strata',
      '地層図',
      '層を追加・並べ替えて地層を描画',
      Icons.layers_outlined,
      action: 'strata',
    ),
    ToolEntry(
      'solar-system',
      '太陽系モデル',
      '惑星データと公転アニメーション',
      Icons.public_outlined,
      action: 'solar-system',
    ),
    ToolEntry(
      'moon-phase',
      '月の満ち欠け',
      '日付から月齢を計算して月の形を描画',
      Icons.nightlight_outlined,
      action: 'moon-phase',
    ),
    ToolEntry(
      'weather-symbols',
      '気象記号一覧',
      '天気・前線・風向風力などの記号',
      Icons.cloud_outlined,
      action: 'weather-symbols',
    ),
  ],
  '社会': [
    ToolEntry(
      'timeline',
      '年表作成',
      '出来事を追加して年代順の年表を作成',
      Icons.timeline_outlined,
      action: 'timeline',
    ),
    ToolEntry(
      'relation',
      '人物相関図',
      '人物と関係の矢印・ラベルを描画',
      Icons.hub_outlined,
      action: 'relation',
    ),
    ToolEntry(
      'prefecture-map',
      '白地図色分け',
      '都道府県をタップして色塗り（簡易タイル地図）',
      Icons.map_outlined,
      action: 'prefecture-map',
    ),
  ],
  '音楽': [
    ToolEntry(
      'music-staff',
      '音符入力',
      '五線譜タップで音符配置・吸着・合成音再生',
      Icons.music_note_outlined,
      action: 'music-staff',
    ),
    ToolEntry(
      'chord',
      'コード表',
      '主要コードの構成音とギター指板図',
      Icons.piano_outlined,
      action: 'chord',
    ),
    ToolEntry(
      'metronome',
      'メトロノーム',
      'BPM・拍子設定、音と視覚表示、タップ測定',
      Icons.timer_outlined,
      action: 'metronome',
    ),
  ],
  '国語': [
    ToolEntry(
      'vertical-text',
      '縦書きエディター',
      '入力した文章を縦書きで表示',
      Icons.vertical_align_top_outlined,
      action: 'vertical-text',
    ),
    ToolEntry(
      'ruby-text',
      'ルビ入力',
      '漢字[読み]記法でふりがな表示',
      Icons.text_fields_outlined,
      action: 'ruby-text',
    ),
    ToolEntry(
      'kobun',
      '古文単語帳',
      '内蔵単語の検索と暗記カード登録',
      Icons.menu_book_outlined,
      action: 'kobun',
    ),
  ],
  '辞書': [
    ToolEntry(
      'kanji',
      '漢字辞書',
      '読み・画数・部首・書き順練習・テスト',
      Icons.translate_outlined,
      action: 'kanji',
    ),
    ToolEntry(
      'english-dict',
      '英単語辞書',
      '意味の検索・発音の読み上げ・暗記カード登録',
      Icons.menu_book_outlined,
      action: 'english-dict',
    ),
    ToolEntry(
      'chatgpt',
      'ChatGPT',
      '分からないことを質問',
      Icons.chat_bubble_outline,
      action: 'chatgpt',
    ),
  ],
  '文字補正': [
    ToolEntry(
      'handwriting',
      '手書き文字認識',
      '投げ縄で選んでテキスト変換（Android/iOS）。モデル管理はこちら',
      Icons.draw_outlined,
      action: 'ink-models',
    ),
    ToolEntry(
      'beautify',
      '美文字補正',
      '筆跡の傾き・大きさ・字間・行間を統一',
      Icons.auto_fix_high_outlined,
      hint: 'ノートで投げ縄選択→「文字認識・美文字」ボタン、または右上メニューの「美文字補正（ページ全体）」',
    ),
    ToolEntry(
      'spell',
      'スペルチェック・ローマ字変換',
      '英語の修正候補、ローマ字⇔ひらがな、大小文字、漢字の読み',
      Icons.spellcheck_outlined,
      action: 'spell',
    ),
    ToolEntry(
      'ocr-cards',
      'OCRから暗記カード',
      '写真・PDF・貼り付けテキストから一括作成',
      Icons.document_scanner_outlined,
      action: 'ocr-cards',
    ),
  ],
  '読み上げ': [
    ToolEntry(
      'tts',
      '英単語・英文の読み上げ',
      'OS標準の音声合成、単語リスト再生、ディクテーション',
      Icons.volume_up_outlined,
      action: 'tts',
    ),
  ],
  '暗記': [
    ToolEntry(
      'flashcards',
      '暗記カード',
      '教科・単元フォルダと間隔反復',
      Icons.style_outlined,
      tabIndex: 1,
    ),
    ToolEntry(
      'red-sheet',
      '赤シート',
      '赤文字やマーカー範囲を隠して暗記',
      Icons.rectangle_outlined,
      hint: 'ノート上部の赤シートボタンから使えます',
    ),
    ToolEntry(
      'csv-import',
      'CSV取り込み',
      '貼り付け・ファイルからカード一括登録',
      Icons.upload_file_outlined,
      tabIndex: 1,
    ),
  ],
  '問題演習': [
    ToolEntry(
      'problems',
      '問題・復習',
      '問題オブジェクト・解き直し・自動採点',
      Icons.quiz_outlined,
      tabIndex: 7,
    ),
    ToolEntry(
      'math-drill',
      '数学の類題生成',
      '学年・単元・難易度・シードを指定して演習、自動採点',
      Icons.quiz_outlined,
      action: 'math-drill',
    ),
    ToolEntry(
      'calendar',
      'テスト対策カレンダー',
      'テスト日・予定・やること管理',
      Icons.calendar_month_outlined,
      tabIndex: 5,
    ),
  ],
  '図表': [
    ToolEntry(
      'sheet',
      '表計算',
      'セル入力とSUM・AVERAGEなどの簡易式',
      Icons.table_chart_outlined,
      action: 'sheet',
    ),
    ToolEntry(
      'flowchart',
      'フローチャート',
      'ノードと矢印で流れ図を描画',
      Icons.account_tree_outlined,
      action: 'flowchart',
    ),
    ToolEntry(
      'mindmap',
      'マインドマップ',
      '中心テーマから枝を広げて整理',
      Icons.bubble_chart_outlined,
      action: 'mindmap',
    ),
    ToolEntry(
      'truth-table',
      '真理値表',
      '論理式から真理値表を生成',
      Icons.fact_check_outlined,
      action: 'truth-table',
    ),
    ToolEntry(
      'population-pyramid',
      '人口ピラミッド',
      '年齢層別データから描画',
      Icons.people_outlined,
      action: 'population-pyramid',
    ),
    ToolEntry(
      'supply-demand',
      '需要・供給曲線',
      'パラメータで描画し均衡点・余剰を計算',
      Icons.swap_horiz_outlined,
      action: 'supply-demand',
    ),
    ToolEntry(
      'table-shape',
      '表（図形）',
      '行・列を指定してノートに配置',
      Icons.table_chart_outlined,
      hint: 'ノートの図形メニューから「表」を選ぶと使えます',
    ),
    ToolEntry(
      'timeline-paper',
      '年表用紙',
      '年表・比較年表の用紙テンプレート',
      Icons.timeline_outlined,
      hint: '用紙設定で「歴史」カテゴリから選べます',
    ),
  ],
  '学習管理': [
    ToolEntry(
      'timer',
      '学習タイマー',
      'ポモドーロ・タイマー・ストップウォッチ',
      Icons.timer_outlined,
      tabIndex: 2,
    ),
    ToolEntry('alarm', 'アラーム', '時刻・曜日・音を指定', Icons.alarm_outlined, tabIndex: 3),
    ToolEntry(
      'recording',
      '録音',
      '授業の録音と手書き同期再生',
      Icons.mic_outlined,
      tabIndex: 4,
    ),
    ToolEntry(
      'analytics',
      '分析',
      '学習時間の円グラフと苦手カード',
      Icons.insights_outlined,
      tabIndex: 6,
    ),
  ],
};

/// Integrated tools tab: subject-folded categories, favorites, recents
/// and search, so the editor toolbar stays simple.
class ToolsScreen extends ConsumerStatefulWidget {
  const ToolsScreen({super.key, required this.onOpenTab});

  /// Switch the home navigation tab.
  final ValueChanged<int> onOpenTab;

  @override
  ConsumerState<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends ConsumerState<ToolsScreen> {
  String _query = '';

  ToolEntry? _byId(String id) {
    for (final list in toolCatalog.values) {
      for (final e in list) {
        if (e.id == id) return e;
      }
    }
    return null;
  }

  bool _matches(String category, ToolEntry e) =>
      _query.isEmpty ||
      e.name.contains(_query) ||
      e.description.contains(_query) ||
      category.contains(_query);

  Future<void> _open(ToolEntry e) async {
    ref
        .read(libraryProvider.notifier)
        .mutate((l) => l.settings.touchRecentTool(e.id));
    if (e.action == 'calculator') {
      await showCalculatorDialog(context);
    } else if (e.action == 'chatgpt') {
      await openChatGpt(context);
    } else if (e.action == 'math-drill') {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const MathDrillScreen()),
      );
    } else if (e.action == 'ocr-cards') {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const OcrCardsScreen()),
      );
    } else if (e.action == 'ink-models') {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const MlKitModelsScreen()),
      );
    } else if (e.action == 'spell') {
      await showTextToolsDialog(context, initialText: '');
    } else if (e.action != null && buildSubjectTool(e.action!) != null) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => buildSubjectTool(e.action!)!),
      );
    } else if (e.tabIndex != null) {
      widget.onOpenTab(e.tabIndex!);
    } else if (e.hint != null) {
      widget.onOpenTab(0);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.hint!)));
    }
  }

  Widget _tile(ToolEntry e, List<String> favorites) {
    final fav = favorites.contains(e.id);
    return ListTile(
      leading: Icon(e.icon),
      title: Text(e.name),
      subtitle: Text(e.description),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!e.implemented)
            const Chip(
              label: Text('準備中', style: TextStyle(fontSize: 11)),
              visualDensity: VisualDensity.compact,
            ),
          IconButton(
            tooltip: fav ? 'お気に入りから外す' : 'お気に入り',
            icon: Icon(
              fav ? Icons.star : Icons.star_border,
              color: fav ? Colors.amber.shade700 : null,
            ),
            onPressed: () => ref.read(libraryProvider.notifier).mutate((l) {
              if (fav) {
                l.settings.favoriteTools.remove(e.id);
              } else {
                l.settings.favoriteTools.add(e.id);
              }
            }),
          ),
        ],
      ),
      enabled: e.implemented,
      onTap: e.implemented ? () => _open(e) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final favorites = [for (final id in lib.settings.favoriteTools) _byId(id)]
        .whereType<ToolEntry>()
        .where((e) => _matches('', e))
        .toList();
    final recents = [for (final id in lib.settings.recentTools) _byId(id)]
        .whereType<ToolEntry>()
        .where((e) => _matches('', e))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('ツール')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'ツールを検索（例：周期表、電卓、暗記）',
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(999)),
              ),
            ),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          if (favorites.isNotEmpty) ...[
            const _Title('お気に入り'),
            for (final e in favorites) _tile(e, lib.settings.favoriteTools),
          ],
          if (recents.isNotEmpty) ...[
            const _Title('最近使用したツール'),
            for (final e in recents) _tile(e, lib.settings.favoriteTools),
          ],
          for (final entry in toolCatalog.entries)
            if (entry.value.any((e) => _matches(entry.key, e)))
              ExpansionTile(
                key: ValueKey('tool-${entry.key}-$_query'),
                title: Text(
                  entry.key,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                initiallyExpanded: _query.isNotEmpty,
                children: [
                  for (final e in entry.value)
                    if (_matches(entry.key, e))
                      _tile(e, lib.settings.favoriteTools),
                ],
              ),
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    ),
  );
}

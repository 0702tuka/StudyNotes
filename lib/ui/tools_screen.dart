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
      'workbook',
      '問題集',
      '中1〜高3・漢検・数検・英検を学年/級と単元から解く',
      Icons.menu_book_outlined,
      tabIndex: 8,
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

/// Category accent colours, shared by the tools tab and the editor's
/// tool picker so the same tool always looks the same.
const toolCategoryColors = <String, Color>{
  '数式': Color(0xFF4C7DD9),
  'グラフ': Color(0xFF26A6A0),
  '作図': Color(0xFF7A5FD0),
  '図形': Color(0xFFAB47BC),
  '化学': Color(0xFF2FA36B),
  '物理': Color(0xFFE08A2E),
  '生物・地学': Color(0xFF66BB6A),
  '社会': Color(0xFFD94C8A),
  '音楽': Color(0xFFEC407A),
  '国語': Color(0xFFEF7AA0),
  '辞書': Color(0xFF2E9BE6),
  '文字補正': Color(0xFF5C6BC0),
  '読み上げ': Color(0xFF26C6DA),
  '暗記': Color(0xFFFF7043),
  '問題演習': Color(0xFFE05252),
  '図表': Color(0xFF8A5A2B),
  '学習管理': Color(0xFF455A64),
};

String? toolCategoryOf(String id) {
  for (final entry in toolCatalog.entries) {
    if (entry.value.any((e) => e.id == id)) return entry.key;
  }
  return null;
}

ToolEntry? toolEntryById(String id) {
  for (final list in toolCatalog.values) {
    for (final e in list) {
      if (e.id == id) return e;
    }
  }
  return null;
}

/// Searchable tool picker shared by the tools tab and the note
/// editor (where tools open as floating windows). Favourites and
/// recents come first, then subject sections; category chips filter.
class ToolPickerView extends ConsumerStatefulWidget {
  const ToolPickerView({super.key, required this.onOpen, this.compact = false});

  final ValueChanged<ToolEntry> onOpen;

  /// True inside the editor bottom sheet (tighter padding).
  final bool compact;

  @override
  ConsumerState<ToolPickerView> createState() => _ToolPickerViewState();
}

class _ToolPickerViewState extends ConsumerState<ToolPickerView> {
  String _query = '';
  String? _category; // null = すべて

  bool _matches(String category, ToolEntry e) =>
      (_category == null || _category == category) &&
      (_query.isEmpty ||
          e.name.contains(_query) ||
          e.description.contains(_query) ||
          category.contains(_query));

  void _toggleFavorite(String id, bool fav) {
    ref.read(libraryProvider.notifier).mutate((l) {
      if (fav) {
        l.settings.favoriteTools.remove(id);
      } else {
        l.settings.favoriteTools.add(id);
      }
    });
  }

  Widget _card(ToolEntry e, List<String> favorites) {
    final category = toolCategoryOf(e.id) ?? '';
    final color = toolCategoryColors[category] ?? Colors.blueGrey;
    final fav = favorites.contains(e.id);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: e.implemented ? () => widget.onOpen(e) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: color.withValues(alpha: 0.16),
                    child: Icon(e.icon, size: 19, color: color),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: fav ? 'お気に入りから外す' : 'お気に入り',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      fav ? Icons.star : Icons.star_border,
                      size: 19,
                      color: fav ? Colors.amber.shade700 : null,
                    ),
                    onPressed: () => _toggleFavorite(e.id, fav),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                e.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Expanded(
                child: Text(
                  e.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _grid(List<ToolEntry> entries, List<String> favorites) {
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: widget.compact ? 12 : 16),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 250,
          mainAxisExtent: 128,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
        ),
        delegate: SliverChildBuilderDelegate(
          (_, i) => _card(entries[i], favorites),
          childCount: entries.length,
        ),
      ),
    );
  }

  Widget _heading(String text, {Color? color}) {
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(widget.compact ? 16 : 20, 18, 16, 8),
      sliver: SliverToBoxAdapter(
        child: Row(
          children: [
            if (color != null) ...[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
            ],
            Text(
              text,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final favorites =
        [for (final id in lib.settings.favoriteTools) toolEntryById(id)]
            .whereType<ToolEntry>()
            .where((e) => _matches(toolCategoryOf(e.id) ?? '', e))
            .toList();
    final recents =
        [for (final id in lib.settings.recentTools) toolEntryById(id)]
            .whereType<ToolEntry>()
            .where((e) => _matches(toolCategoryOf(e.id) ?? '', e))
            .toList();
    final showShortcuts = _query.isEmpty && _category == null;
    final anyMatch = toolCatalog.entries.any(
      (entry) => entry.value.any((e) => _matches(entry.key, e)),
    );

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            widget.compact ? 12 : 16,
            10,
            widget.compact ? 12 : 16,
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'ツールを検索（例：周期表、電卓、暗記）',
                isDense: true,
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(999)),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(widget.compact ? 12 : 16, 10, 12, 2),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('すべて'),
                  selected: _category == null,
                  onSelected: (_) => setState(() => _category = null),
                ),
                for (final category in toolCatalog.keys) ...[
                  const SizedBox(width: 6),
                  ChoiceChip(
                    avatar: CircleAvatar(
                      radius: 5,
                      backgroundColor:
                          toolCategoryColors[category] ?? Colors.blueGrey,
                    ),
                    label: Text(category),
                    selected: _category == category,
                    onSelected: (sel) =>
                        setState(() => _category = sel ? category : null),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (!anyMatch)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: Text('見つかりませんでした')),
          ),
        if (showShortcuts && favorites.isNotEmpty) ...[
          _heading('お気に入り'),
          _grid(favorites, lib.settings.favoriteTools),
        ],
        if (showShortcuts && recents.isNotEmpty) ...[
          _heading('最近使ったツール'),
          _grid(recents, lib.settings.favoriteTools),
        ],
        for (final entry in toolCatalog.entries)
          if (entry.value.any((e) => _matches(entry.key, e))) ...[
            _heading(entry.key, color: toolCategoryColors[entry.key]),
            _grid([
              for (final e in entry.value)
                if (_matches(entry.key, e)) e,
            ], lib.settings.favoriteTools),
          ],
        const SliverPadding(padding: EdgeInsets.only(bottom: 28)),
      ],
    );
  }
}

/// Integrated tools tab. The editor toolbar stays simple; every tool
/// is reachable here, grouped by subject with search / favourites.
class ToolsScreen extends ConsumerWidget {
  const ToolsScreen({super.key, required this.onOpenTab});

  /// Switch the home navigation tab.
  final ValueChanged<int> onOpenTab;

  Future<void> _open(BuildContext context, WidgetRef ref, ToolEntry e) async {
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
      onOpenTab(e.tabIndex!);
    } else if (e.hint != null) {
      onOpenTab(0);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.hint!)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('ツール')),
      body: ToolPickerView(onOpen: (e) => _open(context, ref, e)),
    );
  }
}

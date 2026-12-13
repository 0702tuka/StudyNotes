part of 'editor_screen.dart';

/// Page-level tools added in the expansion batch: custom paper maker,
/// partial templates, smart margins, smart eraser, layers + answer
/// attempts, display modes and partial infinite-canvas expansion.
/// Kept as an extension so editor_screen.dart stays manageable.
extension _PageTools on _EditorScreenState {
  // ---- page snapshot undo (for structural ops) ----
  void _pushPageUndo() {
    _pageUndo.add(jsonEncode(_page.toJson()));
    if (_pageUndo.length > 50) _pageUndo.removeAt(0);
    _pageRedo.clear();
  }

  void _restorePageJson(String json) {
    final note = _note;
    if (note == null) return;
    final restored = NotePage.fromJson(
      Map<String, dynamic>.from(jsonDecode(json) as Map),
    );
    note.pages[_pageIndex] = restored;
    _selected.clear();
    _changed();
    setState(() {});
  }

  bool _pageUndoApply() {
    if (_pageUndo.isEmpty) return false;
    _pageRedo.add(jsonEncode(_page.toJson()));
    _restorePageJson(_pageUndo.removeLast());
    return true;
  }

  bool _pageRedoApply() {
    if (_pageRedo.isEmpty) return false;
    _pageUndo.add(jsonEncode(_page.toJson()));
    _restorePageJson(_pageRedo.removeLast());
    return true;
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ---- display modes ----
  Future<void> _displayModeSheet() async {
    const modes = <(String, String, String)>[
      ('normal', '通常モード', 'すべて表示して自由に編集'),
      ('memorize', '暗記モード', '赤シートで隠して復習'),
      ('test', 'テストモード', '解答・解説を隠して解き直す'),
      ('explain', '解説モード', '解答・解説を優先表示'),
      ('mistake', '間違い直しモード', '解答以外を薄く表示'),
      ('view', '閲覧モード', '誤操作防止（編集不可）'),
      ('focus', '集中モード', 'ツールバーを隠す'),
    ];
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text(
                '表示モード',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
            ),
            for (final m in modes)
              ListTile(
                leading: Icon(
                  _displayMode == m.$1
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                ),
                title: Text(m.$2),
                subtitle: Text(m.$3),
                onTap: () {
                  setState(() {
                    _displayMode = m.$1;
                    _redSheet = m.$1 == 'memorize';
                    _revealed.clear();
                  });
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  Set<String> get _hiddenLayerKinds => switch (_displayMode) {
    'test' => {'answer', 'explanation'},
    _ => const {},
  };
  Set<String> get _dimLayerKinds => switch (_displayMode) {
    'explain' => {'handwriting', 'material'},
    'mistake' => {'material', 'explanation', 'image'},
    _ => const {},
  };
  bool get _editingLocked => _displayMode == 'view';

  // ---- smart eraser ----
  EraserFilter get _eraserFilter => EraserFilter(
    mode: _eraserMode,
    colorValue: _eraserColor,
    pen: _eraserPen,
    layerId: _eraserLayerId,
  );

  Future<void> _smartEraserSheet() async {
    const modes = <(String, String)>[
      ('all', 'すべて消す'),
      ('highlighter', '蛍光ペンのみ'),
      ('color', '指定した色のみ'),
      ('pen', '指定したペンのみ'),
      ('handwriting', '手書きのみ（図形は残す）'),
      ('shape', '図形のみ'),
      ('layer', '指定レイヤーのみ'),
    ];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ListTile(
                  title: Text(
                    'スマート消しゴム',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                  ),
                  subtitle: Text('ロックしたもの・用紙背景・PDFは消えません'),
                ),
                for (final m in modes)
                  RadioListTile<String>(
                    value: m.$1,
                    groupValue: _eraserMode,
                    title: Text(m.$2),
                    onChanged: (v) => setLocal(() => _eraserMode = v!),
                  ),
                if (_eraserMode == 'color')
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Color(_eraserColor ?? _color),
                    ),
                    title: const Text('消す色を選ぶ'),
                    onTap: () async {
                      final c = await showColorPalette(
                        context,
                        title: '消す色',
                        current: _eraserColor ?? _color,
                      );
                      if (c != null) setLocal(() => _eraserColor = c);
                    },
                  ),
                if (_eraserMode == 'pen')
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final pen in PenType.values)
                        ChoiceChip(
                          label: Text(pen.label),
                          selected: _eraserPen == pen,
                          onSelected: (_) => setLocal(() => _eraserPen = pen),
                        ),
                    ],
                  ),
                if (_eraserMode == 'layer')
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final l in _page.layers)
                        ChoiceChip(
                          label: Text(l.name),
                          selected: _eraserLayerId == l.id,
                          onSelected: (_) =>
                              setLocal(() => _eraserLayerId = l.id),
                        ),
                    ],
                  ),
                SwitchListTile(
                  title: const Text('使ったあと元のペンに戻る'),
                  value: _eraserAutoReturn,
                  onChanged: (v) => setLocal(() => _eraserAutoReturn = v),
                ),
                ListTile(
                  leading: const Icon(Icons.crop_free),
                  title: const Text('選択範囲を一括消去'),
                  subtitle: Text(
                    _selected.isEmpty
                        ? '投げ縄で選択してから使えます'
                        : '${_selected.length}本の線を選択中',
                  ),
                  enabled: _selected.isNotEmpty,
                  onTap: () {
                    _history.push(_page.strokes, texts: _page.texts);
                    _page.strokes.removeWhere(
                      (s) =>
                          _selected.contains(s.id) &&
                          _eraserFilter.allowsStroke(_page, s),
                    );
                    _selected.clear();
                    _changed();
                    setState(() {});
                    Navigator.pop(ctx);
                  },
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
    setState(() {});
  }

  // ---- smart margin / partial expansion ----
  Future<void> _smartMarginSheet() async {
    var amount = 160.0;
    var at = _page.canvasHeight / 2;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          void apply(String direction, {bool remove = false}) {
            _pushPageUndo();
            if (remove) {
              removeSpace(
                _page,
                axis: direction == 'row' ? 'y' : 'x',
                at: at,
                amount: amount,
              );
            } else {
              insertSpace(_page, direction: direction, amount: amount, at: at);
            }
            _changed();
            setState(() {});
            Navigator.pop(ctx);
            _snack('余白を調整しました（元に戻すで取り消せます）');
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'スマート余白・行間挿入',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                  ),
                  const Text('書いた内容は移動するだけで消えません。PDFは余白だけ広がります。'),
                  const SizedBox(height: 8),
                  Text('広げる量 ${amount.round()}'),
                  Slider(
                    value: amount,
                    min: 40,
                    max: 600,
                    onChanged: (v) => setLocal(() => amount = v),
                  ),
                  Text('挿入位置（行間・列間） ${at.round()}'),
                  Slider(
                    value: at.clamp(0, _page.canvasHeight),
                    min: 0,
                    max: _page.canvasHeight,
                    onChanged: (v) => setLocal(() => at = v),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed: () => apply('row'),
                        child: const Text('行間に空白を入れる'),
                      ),
                      FilledButton(
                        onPressed: () => apply('column'),
                        child: const Text('列間に空白を入れる'),
                      ),
                      OutlinedButton(
                        onPressed: () => apply('top'),
                        child: const Text('上に余白'),
                      ),
                      OutlinedButton(
                        onPressed: () => apply('bottom'),
                        child: const Text('下に余白（計算スペース）'),
                      ),
                      OutlinedButton(
                        onPressed: () => apply('left'),
                        child: const Text('左に余白'),
                      ),
                      OutlinedButton(
                        onPressed: () => apply('right'),
                        child: const Text('右に余白'),
                      ),
                      OutlinedButton(
                        onPressed: () => apply('row', remove: true),
                        child: const Text('行間の空白を削除'),
                      ),
                      OutlinedButton(
                        onPressed: () => apply('column', remove: true),
                        child: const Text('列間の空白を削除'),
                      ),
                    ],
                  ),
                  const Divider(),
                  const Text(
                    '部分無限キャンバス',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  const Text('ページの一部だけを広げます（右半分を右へ／下半分を下へ）。'),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: () {
                          _pushPageUndo();
                          expandZone(
                            _page,
                            x: 0,
                            y: 0,
                            width: _page.canvasWidth / 2,
                            height: _page.canvasHeight,
                            dx: amount,
                          );
                          _changed();
                          setState(() {});
                          Navigator.pop(ctx);
                        },
                        child: const Text('左半分を右へ拡張'),
                      ),
                      OutlinedButton(
                        onPressed: () {
                          _pushPageUndo();
                          expandZone(
                            _page,
                            x: 0,
                            y: 0,
                            width: _page.canvasWidth,
                            height: _page.canvasHeight / 2,
                            dy: amount,
                          );
                          _changed();
                          setState(() {});
                          Navigator.pop(ctx);
                        },
                        child: const Text('上半分を下へ拡張'),
                      ),
                      if (_page.expansionZones.isNotEmpty)
                        OutlinedButton(
                          onPressed: () {
                            _pushPageUndo();
                            _page.expansionZones.clear();
                            _changed();
                            setState(() {});
                            Navigator.pop(ctx);
                          },
                          child: const Text('拡張枠の表示を消す'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ---- partial templates ----
  Future<void> _partialTemplateSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ListTile(
                  title: Text(
                    '部分テンプレート',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                  ),
                  subtitle: Text('ページの一部にだけ用紙を置きます。上にも書けます'),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (label, paper) in [
                      ('方眼', PaperTemplate.grid),
                      ('横罫線', PaperTemplate.lined),
                      ('座標平面', PaperTemplate.coordinate),
                      ('英語罫線', PaperTemplate.english),
                      ('五線譜', PaperTemplate.staff),
                      ('原稿用紙', PaperTemplate.manuscript),
                      ('ドット', PaperTemplate.dots),
                    ])
                      ActionChip(
                        label: Text('$labelを追加'),
                        onPressed: () {
                          _pushPageUndo();
                          _page.partialTemplates.add(
                            PartialTemplate(
                              x: _page.canvasWidth * 0.15,
                              y: _page.canvasHeight * 0.2,
                              width: _page.canvasWidth * 0.6,
                              height: _page.canvasHeight * 0.4,
                              paper: paper,
                              spacing: _page.spacing,
                            ),
                          );
                          _changed();
                          setState(() {});
                          setLocal(() {});
                        },
                      ),
                  ],
                ),
                for (final t in _page.partialTemplates)
                  ListTile(
                    title: Text(t.customDesign?.name ?? t.paper.label),
                    subtitle: Text(
                      '位置 ${t.x.round()},${t.y.round()} '
                      '大きさ ${t.width.round()}×${t.height.round()}'
                      '${t.fixed ? '・固定中' : ''}',
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (a) async {
                        _pushPageUndo();
                        switch (a) {
                          case 'left':
                            t.x -= 40;
                          case 'right':
                            t.x += 40;
                          case 'up':
                            t.y -= 40;
                          case 'down':
                            t.y += 40;
                          case 'bigger':
                            t.width *= 1.2;
                            t.height *= 1.2;
                          case 'smaller':
                            t.width *= 0.85;
                            t.height *= 0.85;
                          case 'front':
                            _page.partialTemplates.remove(t);
                            _page.partialTemplates.add(t);
                          case 'fix':
                            t.fixed = !t.fixed;
                          case 'delete':
                            if (!t.fixed) _page.partialTemplates.remove(t);
                        }
                        _changed();
                        setState(() {});
                        setLocal(() {});
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'left', child: Text('左へ移動')),
                        PopupMenuItem(value: 'right', child: Text('右へ移動')),
                        PopupMenuItem(value: 'up', child: Text('上へ移動')),
                        PopupMenuItem(value: 'down', child: Text('下へ移動')),
                        PopupMenuItem(value: 'bigger', child: Text('大きく')),
                        PopupMenuItem(value: 'smaller', child: Text('小さく')),
                        PopupMenuItem(value: 'front', child: Text('前面へ')),
                        PopupMenuItem(value: 'fix', child: Text('背景に固定／解除')),
                        PopupMenuItem(value: 'delete', child: Text('削除')),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---- layers + answer attempts ----
  Future<void> _layersSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          void refresh() {
            _changed();
            setState(() {});
            setLocal(() {});
          }

          final page = _page;
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ListTile(
                    title: Text(
                      'レイヤー',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    subtitle: Text('選んだレイヤーに新しく書きます。上にあるものが手前です'),
                  ),
                  for (var i = page.layers.length - 1; i >= 0; i--)
                    _layerTile(page, i, refresh),
                  Wrap(
                    spacing: 8,
                    children: [
                      ActionChip(
                        label: const Text('レイヤーを追加'),
                        onPressed: () async {
                          final name = await _askText('レイヤー名', '新しいレイヤー');
                          if (name == null || name.isEmpty) return;
                          page.layers.add(PageLayer(name: name));
                          refresh();
                        },
                      ),
                      ActionChip(
                        label: const Text('選択中の線をこのレイヤーへ'),
                        onPressed: _selected.isEmpty
                            ? null
                            : () {
                                for (final s in page.strokes) {
                                  if (_selected.contains(s.id)) {
                                    s.layerId = _activeLayerId;
                                  }
                                }
                                refresh();
                              },
                      ),
                    ],
                  ),
                  const Divider(),
                  const ListTile(
                    title: Text(
                      '解答履歴',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text('解答レイヤーを保存して、まっさらな状態で解き直せます'),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton(
                        onPressed: () {
                          _archiveAttempt(clear: true);
                          refresh();
                        },
                        child: const Text('今の解答を保存して解き直す'),
                      ),
                      OutlinedButton(
                        onPressed: () {
                          _archiveAttempt(clear: false);
                          refresh();
                        },
                        child: const Text('保存だけする'),
                      ),
                    ],
                  ),
                  for (final a in page.answerAttempts)
                    ListTile(
                      title: Text(a.label),
                      subtitle: Text(
                        '${a.createdAt.month}/${a.createdAt.day} '
                        '${a.createdAt.hour}:${a.createdAt.minute.toString().padLeft(2, '0')}'
                        '・線${a.strokes.length}本',
                      ),
                      trailing: Wrap(
                        spacing: 4,
                        children: [
                          TextButton(
                            onPressed: () {
                              setState(
                                () => _compareAttemptId =
                                    _compareAttemptId == a.id ? null : a.id,
                              );
                              setLocal(() {});
                            },
                            child: Text(
                              _compareAttemptId == a.id ? '比較をやめる' : '重ねて比較',
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              _pushPageUndo();
                              for (final s in a.strokes) {
                                page.strokes.add(Stroke.fromJson(s.toJson()));
                              }
                              for (final t in a.texts) {
                                page.texts.add(t.copy());
                              }
                              refresh();
                            },
                            child: const Text('戻す'),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () {
                              page.answerAttempts.remove(a);
                              refresh();
                            },
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _layerTile(NotePage page, int i, void Function() refresh) {
    final layer = page.layers[i];
    return ListTile(
      leading: Radio<String?>(
        value: layer.id,
        groupValue: _activeLayerId,
        onChanged: (v) {
          setState(() => _activeLayerId = v);
          refresh();
        },
      ),
      title: Text(layer.name),
      subtitle: Slider(
        value: layer.opacity,
        min: 0.1,
        max: 1,
        onChanged: (v) {
          layer.opacity = v;
          refresh();
        },
      ),
      trailing: Wrap(
        spacing: 2,
        children: [
          IconButton(
            tooltip: '表示／非表示',
            icon: Icon(layer.visible ? Icons.visibility : Icons.visibility_off),
            onPressed: () {
              layer.visible = !layer.visible;
              refresh();
            },
          ),
          IconButton(
            tooltip: 'ロック',
            icon: Icon(layer.locked ? Icons.lock : Icons.lock_open),
            onPressed: () {
              layer.locked = !layer.locked;
              refresh();
            },
          ),
          PopupMenuButton<String>(
            onSelected: (a) async {
              switch (a) {
                case 'rename':
                  final name = await _askText('レイヤー名', layer.name);
                  if (name != null && name.isNotEmpty) layer.name = name;
                case 'up':
                  if (i < page.layers.length - 1) {
                    page.layers.removeAt(i);
                    page.layers.insert(i + 1, layer);
                  }
                case 'down':
                  if (i > 0) {
                    page.layers.removeAt(i);
                    page.layers.insert(i - 1, layer);
                  }
                case 'duplicate':
                  final copy = PageLayer(
                    name: '${layer.name} のコピー',
                    kind: layer.kind,
                  );
                  page.layers.insert(i + 1, copy);
                  for (final s
                      in page.strokes
                          .where((s) => page.layerIdForStroke(s) == layer.id)
                          .toList()) {
                    final j = s.toJson();
                    j['id'] = newId();
                    final dup = Stroke.fromJson(j);
                    dup.layerId = copy.id;
                    page.strokes.add(dup);
                  }
                case 'merge':
                  if (i > 0) {
                    final below = page.layers[i - 1];
                    for (final s in page.strokes) {
                      if (page.layerIdForStroke(s) == layer.id) {
                        s.layerId = below.id;
                      }
                    }
                    for (final t in page.texts) {
                      if (page.layerIdForText(t) == layer.id) {
                        t.layerId = below.id;
                      }
                    }
                    for (final im in page.images) {
                      if (page.layerIdForImage(im) == layer.id) {
                        im.layerId = below.id;
                      }
                    }
                    page.layers.removeAt(i);
                  }
                case 'erase':
                  _pushPageUndo();
                  page.strokes.removeWhere(
                    (s) => page.layerIdForStroke(s) == layer.id && !s.locked,
                  );
                  page.texts.removeWhere(
                    (t) => page.layerIdForText(t) == layer.id && !t.locked,
                  );
                  page.images.removeWhere(
                    (im) => page.layerIdForImage(im) == layer.id && !im.locked,
                  );
                case 'delete':
                  if (page.layers.length > 1) page.layers.removeAt(i);
              }
              refresh();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('名前を変更')),
              PopupMenuItem(value: 'up', child: Text('前面へ')),
              PopupMenuItem(value: 'down', child: Text('背面へ')),
              PopupMenuItem(value: 'duplicate', child: Text('複製')),
              PopupMenuItem(value: 'merge', child: Text('下のレイヤーと結合')),
              PopupMenuItem(value: 'erase', child: Text('このレイヤーを消去')),
              PopupMenuItem(value: 'delete', child: Text('レイヤーを削除')),
            ],
          ),
        ],
      ),
    );
  }

  void _archiveAttempt({required bool clear}) {
    final page = _page;
    final answerId = page.layerByKind('answer')?.id ?? 'answer';
    final strokes = page.strokes
        .where((s) => page.layerIdForStroke(s) == answerId)
        .toList();
    final texts = page.texts
        .where((t) => page.layerIdForText(t) == answerId)
        .toList();
    if (strokes.isEmpty && texts.isEmpty) {
      _snack('解答レイヤーにまだ何もありません。レイヤーで「解答」を選んで書いてください');
      return;
    }
    _pushPageUndo();
    page.answerAttempts.add(
      AnswerAttempt(
        label: '${page.answerAttempts.length + 1}回目の解答',
        strokes: strokes.map((s) => Stroke.fromJson(s.toJson())).toList(),
        texts: texts.map((t) => t.copy()).toList(),
      ),
    );
    if (clear) {
      page.strokes.removeWhere((s) => strokes.contains(s));
      page.texts.removeWhere((t) => texts.contains(t));
      _activeLayerId = answerId;
    }
    _changed();
    _snack('解答を保存しました');
  }

  Future<String?> _askText(String title, String initial) async {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('決定'),
          ),
        ],
      ),
    );
  }

  // ---- custom paper maker ----
  Future<void> _customPaperMaker() async {
    final settings = ref.read(libraryProvider)?.settings;
    if (settings == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: const Text(
                    'カスタム用紙メーカー',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                  ),
                  trailing: FilledButton(
                    onPressed: () async {
                      final design = await _editCustomDesign(
                        CustomPaperDesign(),
                      );
                      if (design == null) return;
                      settings.customPaperDesigns.add(design);
                      _changed();
                      setLocal(() {});
                    },
                    child: const Text('新しく作る'),
                  ),
                ),
                if (settings.customPaperDesigns.isEmpty)
                  const ListTile(title: Text('まだカスタム用紙がありません')),
                for (final design in settings.customPaperDesigns)
                  ListTile(
                    leading: SizedBox(
                      width: 44,
                      height: 60,
                      child: CustomPaint(
                        painter: _DesignPreviewPainter(design),
                      ),
                    ),
                    title: Text(design.name),
                    subtitle: Text(
                      '${design.width.round()}×${design.height.round()}',
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (a) async {
                        switch (a) {
                          case 'apply':
                            _pushPageUndo();
                            _page.customDesign = design.copy();
                            _page.width = design.width;
                            _page.height = design.height;
                            _page.paperColorValue = design.paperColorValue;
                            _changed();
                            setState(() {});
                            Navigator.pop(ctx);
                          case 'partial':
                            _pushPageUndo();
                            _page.partialTemplates.add(
                              PartialTemplate(
                                x: _page.canvasWidth * 0.15,
                                y: _page.canvasHeight * 0.2,
                                width: _page.canvasWidth * 0.6,
                                height: _page.canvasHeight * 0.4,
                                customDesign: design.copy(),
                              ),
                            );
                            _changed();
                            setState(() {});
                            Navigator.pop(ctx);
                          case 'edit':
                            final edited = await _editCustomDesign(
                              design.copy(),
                            );
                            if (edited != null) {
                              final idx = settings.customPaperDesigns.indexOf(
                                design,
                              );
                              settings.customPaperDesigns[idx] = edited;
                              _changed();
                              setLocal(() {});
                            }
                          case 'duplicate':
                            settings.customPaperDesigns.add(
                              design.copy(freshId: true)
                                ..name = '${design.name} のコピー',
                            );
                            _changed();
                            setLocal(() {});
                          case 'export':
                            await SharePlus.instance.share(
                              ShareParams(
                                text: jsonEncode(design.toJson()),
                                subject: design.name,
                              ),
                            );
                          case 'delete':
                            settings.customPaperDesigns.remove(design);
                            _changed();
                            setLocal(() {});
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'apply', child: Text('このページに使う')),
                        PopupMenuItem(
                          value: 'partial',
                          child: Text('部分テンプレートとして置く'),
                        ),
                        PopupMenuItem(value: 'edit', child: Text('編集')),
                        PopupMenuItem(value: 'duplicate', child: Text('複製')),
                        PopupMenuItem(value: 'export', child: Text('書き出し（共有）')),
                        PopupMenuItem(value: 'delete', child: Text('削除')),
                      ],
                    ),
                  ),
                ListTile(
                  leading: const Icon(Icons.file_upload_outlined),
                  title: const Text('インポート（JSONを貼り付け）'),
                  onTap: () async {
                    final text = await _askText('カスタム用紙JSON', '');
                    if (text == null || text.isEmpty) return;
                    try {
                      final design = CustomPaperDesign.fromJson(
                        Map<String, dynamic>.from(jsonDecode(text) as Map),
                      );
                      settings.customPaperDesigns.add(
                        design.copy(freshId: true),
                      );
                      _changed();
                      setLocal(() {});
                    } catch (_) {
                      _snack('読み取れませんでした');
                    }
                  },
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<CustomPaperDesign?> _editCustomDesign(CustomPaperDesign design) async {
    final nameController = TextEditingController(text: design.name);
    final headingController = TextEditingController(text: design.heading);
    const patterns = <(String, String)>[
      ('none', 'なし'),
      ('lined', '横罫線'),
      ('vertical', '縦罫線'),
      ('grid', '方眼'),
      ('dots', 'ドット'),
    ];
    return showDialog<CustomPaperDesign>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('カスタム用紙'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 220,
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: design.width / design.height,
                        child: CustomPaint(
                          painter: _DesignPreviewPainter(design),
                        ),
                      ),
                    ),
                  ),
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(labelText: '名前'),
                  ),
                  TextField(
                    controller: headingController,
                    decoration: const InputDecoration(labelText: '見出し'),
                  ),
                  const SizedBox(height: 8),
                  const Text('基本の罫線'),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final p in patterns)
                        ChoiceChip(
                          label: Text(p.$2),
                          selected: design.pattern == p.$1,
                          onSelected: (_) =>
                              setLocal(() => design.pattern = p.$1),
                        ),
                    ],
                  ),
                  const Text('重ねる罫線（組み合わせ）'),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final p in patterns)
                        ChoiceChip(
                          label: Text(p.$2),
                          selected: design.overlayPattern == p.$1,
                          onSelected: (_) =>
                              setLocal(() => design.overlayPattern = p.$1),
                        ),
                    ],
                  ),
                  Text('間隔 ${design.spacing.round()}'),
                  Slider(
                    value: design.spacing,
                    min: 12,
                    max: 80,
                    onChanged: (v) => setLocal(() => design.spacing = v),
                  ),
                  Text('重ねる罫線の間隔 ${design.overlaySpacing.round()}'),
                  Slider(
                    value: design.overlaySpacing,
                    min: 8,
                    max: 80,
                    onChanged: (v) => setLocal(() => design.overlaySpacing = v),
                  ),
                  Text('罫線の太さ ${design.lineWidth.toStringAsFixed(1)}'),
                  Slider(
                    value: design.lineWidth,
                    min: 0.4,
                    max: 3,
                    onChanged: (v) => setLocal(() => design.lineWidth = v),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      ActionChip(
                        avatar: CircleAvatar(
                          backgroundColor: Color(design.lineColorValue),
                        ),
                        label: const Text('罫線の色'),
                        onPressed: () async {
                          final c = await showColorPalette(
                            context,
                            title: '罫線の色',
                            current: design.lineColorValue,
                          );
                          if (c != null) {
                            setLocal(() => design.lineColorValue = c);
                          }
                        },
                      ),
                      ActionChip(
                        avatar: CircleAvatar(
                          backgroundColor: Color(design.paperColorValue),
                        ),
                        label: const Text('背景色'),
                        onPressed: () async {
                          final c = await showColorPalette(
                            context,
                            title: '背景色',
                            current: design.paperColorValue,
                          );
                          if (c != null) {
                            setLocal(() => design.paperColorValue = c);
                          }
                        },
                      ),
                      ActionChip(
                        label: const Text('背景画像を選ぶ'),
                        onPressed: () async {
                          final picked = await FilePicker.pickFiles(
                            type: FileType.image,
                          );
                          if (picked.isNotEmpty && picked.first.path != null) {
                            final stored = await Storage().importFile(
                              picked.first.path!,
                              'templates',
                            );
                            setLocal(() => design.backgroundImagePath = stored);
                          }
                        },
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Text('表（行×列）'),
                      IconButton(
                        icon: const Icon(Icons.remove),
                        onPressed: () => setLocal(
                          () => design.tableRows = math.max(
                            0,
                            design.tableRows - 1,
                          ),
                        ),
                      ),
                      Text('${design.tableRows}'),
                      IconButton(
                        icon: const Icon(Icons.add),
                        onPressed: () => setLocal(() => design.tableRows++),
                      ),
                      const Text('×'),
                      IconButton(
                        icon: const Icon(Icons.remove),
                        onPressed: () => setLocal(
                          () => design.tableCols = math.max(
                            0,
                            design.tableCols - 1,
                          ),
                        ),
                      ),
                      Text('${design.tableCols}'),
                      IconButton(
                        icon: const Icon(Icons.add),
                        onPressed: () => setLocal(() => design.tableCols++),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      ActionChip(
                        label: Text('記入欄を追加（${design.fields.length}個）'),
                        onPressed: () async {
                          final label = await _askText('記入欄の名前', '名前');
                          if (label == null) return;
                          setLocal(
                            () => design.fields.add(
                              PaperField(
                                label: label,
                                y: 0.05 + design.fields.length * 0.1,
                              ),
                            ),
                          );
                        },
                      ),
                      if (design.fields.isNotEmpty)
                        ActionChip(
                          label: const Text('最後の記入欄を削除'),
                          onPressed: () =>
                              setLocal(() => design.fields.removeLast()),
                        ),
                    ],
                  ),
                  Text(
                    '用紙サイズ ${design.width.round()}×${design.height.round()}',
                  ),
                  Slider(
                    value: design.width,
                    min: 400,
                    max: 1400,
                    onChanged: (v) => setLocal(() => design.width = v),
                  ),
                  Slider(
                    value: design.height,
                    min: 400,
                    max: 1800,
                    onChanged: (v) => setLocal(() => design.height = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () {
                design.name = nameController.text.trim().isEmpty
                    ? 'カスタム用紙'
                    : nameController.text.trim();
                design.heading = headingController.text;
                Navigator.pop(ctx, design);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesignPreviewPainter extends CustomPainter {
  _DesignPreviewPainter(this.design);
  final CustomPaperDesign design;
  @override
  void paint(Canvas canvas, Size size) {
    paintCustomDesign(canvas, Offset.zero & size, design);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = const Color(0xFFB9C8E8)
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_DesignPreviewPainter old) => true;
}

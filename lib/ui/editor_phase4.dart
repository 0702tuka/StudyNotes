part of 'editor_screen.dart';

/// Phase-4 editor integration: handwriting recognition (ML Kit),
/// beautiful-handwriting correction / beautiful-text placement, and
/// text correction (spell / romaji / case / English-ruled alignment)
/// on the lasso selection. Recognition is Android/iOS only; on
/// desktop every entry explains that and offers the offline
/// alternatives instead of touching the plugin.
extension _EditorPhase4 on _EditorScreenState {
  AppSettings get _settings =>
      ref.read(libraryProvider.notifier).library.settings;

  void _phase4Snack(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  ({double left, double top, double right, double bottom}) _boundsOf(
    List<Stroke> strokes,
  ) {
    var l = double.infinity, t = double.infinity;
    var r = -double.infinity, b = -double.infinity;
    for (final s in strokes) {
      final sb = s.bounds;
      l = math.min(l, sb.left);
      t = math.min(t, sb.top);
      r = math.max(r, sb.right);
      b = math.max(b, sb.bottom);
    }
    return (left: l, top: t, right: r, bottom: b);
  }

  /// Menu for the lasso selection (also reachable from the top menu
  /// for whole-page beautify).
  Future<void> _phase4SelectionMenu() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(title: Text('文字認識・美文字（${_selected.length}本選択中）')),
              ListTile(
                leading: const Icon(Icons.text_fields_outlined),
                title: const Text('文字認識してテキスト変換'),
                subtitle: Text(
                  MlKit.isSupported
                      ? '候補から選んで配置。元の筆跡を残すこともできます'
                      : 'この端末では使えません（Android / iPhone / iPadのみ）',
                ),
                onTap: () => Navigator.pop(ctx, 'recognize'),
              ),
              ListTile(
                leading: const Icon(Icons.auto_fix_high_outlined),
                title: const Text('美文字モード（認識→整ったフォントで配置）'),
                subtitle: const Text('教科書体などで字間・行間を整えて配置'),
                onTap: () => Navigator.pop(ctx, 'beautifulText'),
              ),
              ListTile(
                leading: const Icon(Icons.brush_outlined),
                title: const Text('美文字補正（筆跡を整える）'),
                subtitle: const Text('傾き・大きさ・字間・行間を自然に統一。Undoで戻せます'),
                onTap: () => Navigator.pop(ctx, 'beautify'),
              ),
              ListTile(
                leading: const Icon(Icons.spellcheck_outlined),
                title: const Text('テキスト変換・チェック'),
                subtitle: const Text('範囲内のテキストにスペル・ローマ字・大小文字・漢字読み'),
                onTap: () => Navigator.pop(ctx, 'textTools'),
              ),
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('文字認識モデルの管理'),
                onTap: () => Navigator.pop(ctx, 'models'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'recognize':
        await _recognizeSelection(beautiful: false);
      case 'beautifulText':
        await _recognizeSelection(beautiful: true);
      case 'beautify':
        await _beautifyDialog(wholePage: false);
      case 'textTools':
        await _selectionTextTools();
      case 'models':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const MlKitModelsScreen()),
        );
    }
  }

  Future<void> _recognizeSelection({required bool beautiful}) async {
    final strokes = _selectedStrokes;
    if (strokes.isEmpty) {
      _phase4Snack('投げ縄で手書きを選んでから実行してください');
      return;
    }
    if (!MlKit.isSupported) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('この端末では使えません'),
          content: const Text(
            '手書き文字認識はAndroid / iPhone / iPadのみ対応です。\n\n'
            'この端末では代わりに「美文字補正」で筆跡を整えたり、'
            'テキストツールで入力・変換したりできます。'
            'スマホ／タブレットで開けば同じノートを認識できます。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('閉じる'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                _beautifyDialog(wholePage: false);
              },
              child: const Text('美文字補正を開く'),
            ),
          ],
        ),
      );
      return;
    }

    final bounds = _boundsOf(strokes);
    var language = switch (_settings.inkLanguageTag) {
      'en-US' => InkLanguage.english,
      'digits' => InkLanguage.digits,
      _ => InkLanguage.japanese,
    };
    var keepInk = true;
    var fontKey = beautiful ? 'kyokasho' : null;
    var size = (bounds.bottom - bounds.top).clamp(14.0, 64.0);
    var letterSpacing = beautiful ? 1.0 : 0.0;
    var lineHeight = beautiful ? 1.5 : 1.2;
    final textController = TextEditingController();
    var candidates = <InkCandidate>[];
    var busy = false;
    String? error;
    var modelMissing = false;

    final placed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          Future<void> runRecognize() async {
            setLocal(() {
              busy = true;
              error = null;
              modelMissing = false;
            });
            try {
              final result = await MlKit.recognizeHandwriting(
                strokes,
                language: language,
              );
              setLocal(() {
                candidates = result;
                if (result.isNotEmpty) {
                  textController.text = result.first.text;
                } else {
                  error = '候補が得られませんでした。言語や選択範囲を確認してください。';
                }
              });
            } on MlKitModelMissing {
              setLocal(() {
                modelMissing = true;
                error = '${language.label}のモデルが未取得です。ダウンロードしてください。';
              });
            } catch (e) {
              setLocal(() => error = '認識に失敗しました: $e');
            } finally {
              setLocal(() => busy = false);
            }
          }

          Future<void> downloadModel() async {
            setLocal(() => busy = true);
            try {
              await MlKit.downloadInkModel(language.modelTag);
              await runRecognize();
            } catch (e) {
              setLocal(() {
                busy = false;
                error = 'ダウンロードに失敗しました: $e（通信環境を確認してください）';
              });
            }
          }

          return AlertDialog(
            title: Text(beautiful ? '美文字モード' : '文字認識'),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('認識言語'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final lang in InkLanguage.values)
                          ChoiceChip(
                            label: Text(lang.label),
                            selected: language == lang,
                            onSelected: (_) => setLocal(() => language = lang),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: busy ? null : runRecognize,
                      icon: busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.text_fields_outlined),
                      label: const Text('認識する'),
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(ctx).colorScheme.error,
                          ),
                        ),
                      ),
                    if (modelMissing)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : downloadModel,
                          icon: const Icon(Icons.download_outlined),
                          label: Text('${language.label}モデルをダウンロード'),
                        ),
                      ),
                    if (candidates.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text('候補（タップで選択）'),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final c in candidates)
                            ChoiceChip(
                              label: Text(c.text),
                              selected: textController.text == c.text,
                              onSelected: (_) =>
                                  setLocal(() => textController.text = c.text),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: textController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: '配置するテキスト（修正できます）',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setLocal(() {}),
                    ),
                    SwitchListTile(
                      title: const Text('元の筆跡を残す'),
                      subtitle: const Text('オフにすると筆跡をテキストに置き換えます'),
                      value: keepInk,
                      onChanged: (v) => setLocal(() => keepInk = v),
                    ),
                    const Text('フォント'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final opt in textFontOptions)
                          ChoiceChip(
                            label: Text(opt.label),
                            selected: fontKey == opt.key,
                            onSelected: (_) =>
                                setLocal(() => fontKey = opt.key),
                          ),
                      ],
                    ),
                    Row(
                      children: [
                        const Text('サイズ'),
                        Expanded(
                          child: Slider(
                            value: size,
                            min: 10,
                            max: 72,
                            onChanged: (v) => setLocal(() => size = v),
                          ),
                        ),
                        Text(size.round().toString()),
                      ],
                    ),
                    Row(
                      children: [
                        const Text('字間'),
                        Expanded(
                          child: Slider(
                            value: letterSpacing,
                            min: 0,
                            max: 8,
                            onChanged: (v) => setLocal(() => letterSpacing = v),
                          ),
                        ),
                        Text(letterSpacing.toStringAsFixed(1)),
                      ],
                    ),
                    Row(
                      children: [
                        const Text('行間'),
                        Expanded(
                          child: Slider(
                            value: lineHeight,
                            min: 1.0,
                            max: 2.2,
                            onChanged: (v) => setLocal(() => lineHeight = v),
                          ),
                        ),
                        Text(lineHeight.toStringAsFixed(2)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('キャンセル'),
              ),
              FilledButton(
                onPressed: textController.text.trim().isEmpty
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: const Text('配置する'),
              ),
            ],
          );
        },
      ),
    );
    if (placed != true || !mounted) return;
    final page = _page;
    _history.push(page.strokes, texts: page.texts);
    if (!keepInk) {
      page.strokes.removeWhere((s) => _selected.contains(s.id));
      _selected.clear(); // rebuild via _changed() below
    }
    page.texts.add(
      TextItem(
        x: bounds.left,
        y: keepInk ? bounds.bottom + 6 : bounds.top,
        text: textController.text.trim(),
        size: size,
        colorValue: strokes.first.colorValue,
        fontFamily: fontKey,
        letterSpacing: letterSpacing,
        lineHeight: lineHeight,
      ),
    );
    ref.read(libraryProvider.notifier).mutate((lib) {
      lib.settings.inkLanguageTag = switch (language) {
        InkLanguage.japanese => 'ja',
        InkLanguage.english => 'en-US',
        InkLanguage.digits => 'digits',
      };
    });
    _changed();
    _phase4Snack('テキストを配置しました（Undoで戻せます）');
  }

  /// Beautiful-handwriting correction for the selection or whole page.
  Future<void> _beautifyDialog({required bool wholePage}) async {
    final page = _page;
    final target = wholePage ? page.strokes : _selectedStrokes;
    if (target.isEmpty) {
      _phase4Snack(wholePage ? 'このページに手書きがありません' : '投げ縄で手書きを選んでから実行してください');
      return;
    }
    final s = _settings;
    var strength = s.beautifyStrength;
    var spacing = s.beautifySpacing;
    var linePitch = s.beautifyLinePitch;
    var targetHeight = s.beautifyTargetHeight ?? 0.0; // 0 = auto
    bool? vertical;
    final clusters = HandwritingBeautifier.clusterCharacters(target).length;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(wholePage ? '美文字補正（ページ全体）' : '美文字補正（選択範囲）'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '対象 ${target.length}本・約$clusters文字。'
                    '傾き・大きさ・字間・行間を自然に統一します。'
                    '元の筆跡はUndo（Ctrl+Z）で戻せます。',
                  ),
                  _phase4Slider(
                    '強さ',
                    strength,
                    0,
                    1,
                    (v) => setLocal(() => strength = v),
                    '${(strength * 100).round()}%',
                  ),
                  _phase4Slider(
                    '文字サイズ',
                    targetHeight,
                    0,
                    80,
                    (v) => setLocal(() => targetHeight = v),
                    targetHeight == 0 ? '自動' : '${targetHeight.round()}pt',
                  ),
                  _phase4Slider(
                    '字間',
                    spacing,
                    0.5,
                    2,
                    (v) => setLocal(() => spacing = v),
                    '${spacing.toStringAsFixed(2)}倍',
                  ),
                  _phase4Slider(
                    '行間',
                    linePitch,
                    0.7,
                    2,
                    (v) => setLocal(() => linePitch = v),
                    '${linePitch.toStringAsFixed(2)}倍',
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('向き: 自動'),
                        selected: vertical == null,
                        onSelected: (_) => setLocal(() => vertical = null),
                      ),
                      ChoiceChip(
                        label: const Text('横書き'),
                        selected: vertical == false,
                        onSelected: (_) => setLocal(() => vertical = false),
                      ),
                      ChoiceChip(
                        label: const Text('縦書き'),
                        selected: vertical == true,
                        onSelected: (_) => setLocal(() => vertical = true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('補正する'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final fixed = HandwritingBeautifier.beautify(
      target,
      options: BeautifyOptions(
        strength: strength,
        targetHeight: targetHeight == 0 ? null : targetHeight,
        spacingFactor: spacing,
        linePitchFactor: linePitch,
        vertical: vertical,
      ),
    );
    _history.push(page.strokes, texts: page.texts);
    final byId = {for (final f in fixed) f.id: f};
    for (var i = 0; i < page.strokes.length; i++) {
      final replacement = byId[page.strokes[i].id];
      if (replacement != null) page.strokes[i] = replacement;
    }
    ref.read(libraryProvider.notifier).mutate((lib) {
      lib.settings
        ..beautifyStrength = strength
        ..beautifySpacing = spacing
        ..beautifyLinePitch = linePitch
        ..beautifyTargetHeight = targetHeight == 0 ? null : targetHeight;
    });
    _changed();
    _phase4Snack('美文字補正を適用しました（Undoで戻せます）');
  }

  Widget _phase4Slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
    String valueLabel,
  ) => Row(
    children: [
      SizedBox(width: 72, child: Text(label)),
      Expanded(
        child: Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ),
      SizedBox(width: 56, child: Text(valueLabel)),
    ],
  );

  /// Text correction for text boxes inside the lasso selection.
  Future<void> _selectionTextTools() async {
    final page = _page;
    final texts = page.texts.where(selBoundsContains).toList();
    if (texts.isEmpty) {
      _phase4Snack('選択範囲内にテキストがありません。テキストを囲むように投げ縄で選んでください');
      return;
    }
    TextItem? target = texts.length == 1 ? texts.first : null;
    if (target == null) {
      target = await showDialog<TextItem>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('対象のテキストを選ぶ'),
          children: [
            for (final t in texts)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, t),
                child: Text(
                  t.text.replaceAll('\n', ' '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      );
      if (target == null || !mounted) return;
    }
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(
                  target!.text.replaceAll('\n', ' '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.spellcheck_outlined),
                title: const Text('スペルチェック・変換ダイアログ'),
                subtitle: const Text('候補選択、ローマ字⇔ひらがな、大小文字、漢字の読み'),
                onTap: () => Navigator.pop(ctx, 'dialog'),
              ),
              ListTile(
                leading: const Icon(Icons.translate_outlined),
                title: const Text('ローマ字→ひらがな'),
                onTap: () => Navigator.pop(ctx, 'toKana'),
              ),
              ListTile(
                leading: const Icon(Icons.abc_outlined),
                title: const Text('ひらがな→ローマ字'),
                onTap: () => Navigator.pop(ctx, 'toRomaji'),
              ),
              ListTile(
                leading: const Icon(Icons.text_fields_outlined),
                title: const Text('すべて大文字 / すべて小文字'),
                onTap: () => Navigator.pop(ctx, 'case'),
              ),
              ListTile(
                leading: const Icon(Icons.format_line_spacing_outlined),
                title: const Text('英語罫線に整列'),
                subtitle: const Text('ベースラインと行間を用紙の罫線に合わせます'),
                onTap: () => Navigator.pop(ctx, 'ruled'),
              ),
            ],
          ),
        ),
      ),
    );
    if (action == null || !mounted) return;
    final item = target;
    switch (action) {
      case 'dialog':
        final result = await showTextToolsDialog(
          context,
          initialText: item.text,
        );
        if (result == null || result == item.text || !mounted) return;
        _history.push(page.strokes, texts: page.texts);
        item.text = result;
      case 'toKana':
        _history.push(page.strokes, texts: page.texts);
        item.text = Romaji.toHiragana(item.text);
      case 'toRomaji':
        _history.push(page.strokes, texts: page.texts);
        item.text = Romaji.toRomaji(item.text);
      case 'case':
        _history.push(page.strokes, texts: page.texts);
        item.text = SpellCheck.isAllUpper(item.text)
            ? SpellCheck.convertCase(item.text, CaseStyle.lower)
            : SpellCheck.convertCase(item.text, CaseStyle.upper);
      case 'ruled':
        _history.push(page.strokes, texts: page.texts);
        alignTextToRuling(item, page.spacing);
        _phase4Snack('罫線に整列しました（行間 ${item.lineHeight?.toStringAsFixed(2)}）');
    }
    _changed();
  }
}

/// Snap a text box so its baseline sits on the paper ruling and its
/// line height matches the ruling pitch (English four-line ruling
/// helper). Pure so it is unit-testable.
void alignTextToRuling(TextItem item, double spacing) {
  if (spacing <= 0) return;
  final baseline = item.y + item.size;
  final snapped = (baseline / spacing).round() * spacing;
  item.y += snapped - baseline;
  item.lineHeight = (spacing / item.size).clamp(0.8, 3.0);
  if (item.letterSpacing == 0) item.letterSpacing = item.size * 0.02;
}

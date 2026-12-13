part of 'editor_screen.dart';

/// Batch-2 extensions: problem objects, smart lasso, advanced object
/// editing, PDF editing, dynamic objects, operability.
extension _EditorBatch2 on _EditorScreenState {
  Widget _adjustedImage(ImageItem img) {
    final filter = imageColorFilter(
      brightness: img.brightness,
      contrast: img.contrast,
      grayscale: img.grayscale,
      invert: img.invert,
      transparentBg: img.transparentBg,
      tintValue: img.tintValue,
    );
    final image = Image.file(File(img.path), fit: BoxFit.cover);
    return filter == null
        ? image
        : ColorFiltered(colorFilter: filter, child: image);
  }

  // ---------- dynamic objects ----------
  Widget _dynamicObjectWidget(DynamicObject o) {
    final page = _page;
    final visible =
        page.layerVisible(page.layerIdForObject(o)) &&
        !_hiddenLayerKinds.contains(
          page.layerById(page.layerIdForObject(o))?.kind,
        );
    if (!visible) return const SizedBox.shrink();
    final selected = _selectedObjects.contains(o.id);
    return Positioned(
      left: o.x,
      top: o.y,
      width: o.width,
      height: o.height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _objectMode
            ? () => setState(() {
                if (selected) {
                  _selectedObjects.remove(o.id);
                } else {
                  _selectedObjects.add(o.id);
                }
              })
            : specialistObjectKinds.contains(o.kind)
            ? () => _editDynamicObject(o)
            : null,
        onDoubleTap: () => _editDynamicObject(o),
        onLongPress: () => _dynamicObjectMenu(o),
        onPanUpdate: (_objectMode || _tool == Tool.pan) && !o.locked
            ? (d) {
                final targets = _selectedObjects.contains(o.id)
                    ? page.objects.where(
                        (e) =>
                            _selectedObjects.contains(e.id) ||
                            (o.groupId != null && e.groupId == o.groupId),
                      )
                    : [o];
                for (final t in targets) {
                  if (t.locked) continue;
                  t.x += d.delta.dx;
                  t.y += d.delta.dy;
                  // Smart guides / grid snap (10pt).
                  if (_snapEnabled) {
                    t.x = (t.x / 10).round() * 10;
                    t.y = (t.y / 10).round() * 10;
                  }
                }
                _tick.value++;
                setState(() {});
              }
            : null,
        onPanEnd: (_) => _changed(),
        child: Transform.rotate(
          angle: o.rotation,
          child: Opacity(
            opacity: page.layerOpacity(page.layerIdForObject(o)),
            child: Container(
              decoration: BoxDecoration(
                color: o.kind == 'sticky'
                    ? const Color(0xFFFFF3B0)
                    : Colors.white.withValues(alpha: 0.96),
                border: Border.all(
                  color: selected ? const Color(0xFF4C7DD9) : Colors.black26,
                  width: selected ? 2.5 : 1,
                ),
                borderRadius: BorderRadius.circular(10),
                boxShadow: const [
                  BoxShadow(color: Colors.black12, blurRadius: 6),
                ],
              ),
              padding: const EdgeInsets.all(8),
              child: _dynamicObjectBody(o),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dynamicObjectBody(DynamicObject o) {
    final d = o.data;
    final title = Text(
      o.title,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      overflow: TextOverflow.ellipsis,
    );
    switch (o.kind) {
      case 'table':
        final rows = ((d['rows'] as List?) ?? [])
            .map((r) => (r as List).map((e) => e.toString()).toList())
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            Expanded(
              child: SingleChildScrollView(
                child: Table(
                  border: TableBorder.all(color: Colors.black26),
                  children: [
                    for (final r in rows)
                      TableRow(
                        children: [
                          for (final c in r)
                            Padding(
                              padding: const EdgeInsets.all(4),
                              child: Text(
                                c,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      case 'checklist':
        final items = ((d['items'] as List?) ?? [])
            .map((e) => e.toString())
            .toList();
        final done = ((d['done'] as List?) ?? [])
            .map((e) => e == true)
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            Expanded(
              child: ListView(
                children: [
                  for (var i = 0; i < items.length; i++)
                    InkWell(
                      onTap: () {
                        while (done.length <= i) {
                          done.add(false);
                        }
                        done[i] = !done[i];
                        o.data['done'] = done;
                        setState(() {});
                        _changed();
                      },
                      child: Row(
                        children: [
                          Icon(
                            i < done.length && done[i]
                                ? Icons.check_box
                                : Icons.check_box_outline_blank,
                            size: 18,
                          ),
                          Expanded(child: Text(items[i])),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      case 'collapsible':
        final open = d['open'] == true;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () {
                o.data['open'] = !open;
                setState(() {});
                _changed();
              },
              child: Row(
                children: [
                  Icon(open ? Icons.expand_less : Icons.expand_more),
                  Expanded(child: title),
                ],
              ),
            ),
            if (open)
              Expanded(
                child: SingleChildScrollView(
                  child: Text((d['body'] ?? '').toString()),
                ),
              ),
          ],
        );
      case 'timer':
        final remain = (d['remainSec'] as num?)?.toInt() ?? 0;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            title,
            Text(
              '${remain ~/ 60}:${(remain % 60).toString().padLeft(2, '0')}',
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: Icon(
                    d['running'] == true ? Icons.pause : Icons.play_arrow,
                  ),
                  onPressed: () => _toggleObjectTimer(o),
                ),
                IconButton(
                  icon: const Icon(Icons.restart_alt),
                  onPressed: () {
                    o.data['remainSec'] = d['totalSec'] ?? 600;
                    o.data['running'] = false;
                    setState(() {});
                    _changed();
                  },
                ),
              ],
            ),
          ],
        );
      case 'problem':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text((d['question'] ?? '').toString()),
                    if (d['showHint'] == true) Text('ヒント: ${d['hint'] ?? ''}'),
                    if (d['showAnswer'] == true)
                      Text('答え: ${d['answer'] ?? ''}'),
                    if (d['showExplanation'] == true)
                      Text('解説: ${d['explanation'] ?? ''}'),
                  ],
                ),
              ),
            ),
            Wrap(
              spacing: 4,
              children: [
                for (final (key, label) in const [
                  ('showHint', 'ヒント'),
                  ('showAnswer', '答え'),
                  ('showExplanation', '解説'),
                ])
                  FilterChip(
                    label: Text(label, style: const TextStyle(fontSize: 11)),
                    selected: d[key] == true,
                    onSelected: (v) {
                      o.data[key] = v;
                      setState(() {});
                      _changed();
                    },
                  ),
              ],
            ),
          ],
        );
      case 'graph':
        final graphData = parseGraphObjectData(d);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            Expanded(
              child: GraphCanvas(
                functions: graphData.functions,
                params: graphData.params,
                viewport: graphData.viewport,
                showGrid: graphData.showGrid,
              ),
            ),
          ],
        );
      case 'stats':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            Expanded(child: StatsCanvas(data: parseStatsObjectData(d))),
          ],
        );
      case 'periodic':
      case 'sheet':
      case 'force':
      case 'motion':
      case 'physics':
      case 'circuit':
      case 'wave':
      case 'punnett':
      case 'foodchain':
      case 'strata':
      case 'solar':
      case 'moon':
      case 'timeline':
      case 'relation':
      case 'map':
      case 'music':
      case 'chord':
      case 'vertical':
      case 'ruby':
      case 'flowchart':
      case 'mindmap':
      case 'truthtable':
      case 'pyramid':
      case 'supplydemand':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            Expanded(
              child: SubjectObjectCanvas(kind: o.kind, data: d),
            ),
          ],
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            Expanded(
              child: SingleChildScrollView(
                child: Text(
                  (d['body'] ?? d['text'] ?? d['url'] ?? '').toString(),
                  style: TextStyle(
                    fontSize: o.kind == 'math' ? 20 : 14,
                    color: o.kind == 'link' ? Colors.blue : null,
                    decoration: o.kind == 'link'
                        ? TextDecoration.underline
                        : null,
                  ),
                ),
              ),
            ),
          ],
        );
    }
  }

  void _toggleObjectTimer(DynamicObject o) {
    final running = o.data['running'] == true;
    o.data['running'] = !running;
    _objectTimers[o.id]?.cancel();
    if (!running) {
      _objectTimers[o.id] = Timer.periodic(const Duration(seconds: 1), (t) {
        final remain = ((o.data['remainSec'] as num?)?.toInt() ?? 0) - 1;
        o.data['remainSec'] = remain < 0 ? 0 : remain;
        if (remain <= 0) {
          o.data['running'] = false;
          t.cancel();
        }
        if (mounted) setState(() {});
        _changed();
      });
    }
    setState(() {});
    _changed();
  }

  Future<void> _addObjectMenu() async {
    final kind = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(title: Text('動的オブジェクトを追加')),
              for (final k in const [
                'math',
                'table',
                'checklist',
                'sticky',
                'collapsible',
                'link',
                'timer',
                'problem',
              ])
                ListTile(
                  title: Text(DynamicObject.kindLabel(k)),
                  onTap: () => Navigator.pop(ctx, k),
                ),
              const Divider(),
              const ListTile(title: Text('専門ツール（開いて結果を挿入）')),
              for (final (kind, label, icon) in specialistToolMenu)
                ListTile(
                  leading: Icon(icon),
                  title: Text(label),
                  onTap: () => Navigator.pop(ctx, 'tool:$kind'),
                ),
            ],
          ),
        ),
      ),
    );
    if (kind == null) return;
    if (kind.startsWith('tool:')) {
      await _openSpecialistTool(kind.substring(5));
    } else {
      await _addDynamicObject(kind);
    }
  }

  /// Specialist-tool picker (graph / stats / periodic / sheet / …):
  /// opens the tool and inserts its result as a DynamicObject.
  Future<void> _subjectToolMenu() async {
    final kind = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text(
                  '専門ツールを開いてノートに挿入',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              for (final (toolKind, label, icon) in specialistToolMenu)
                ListTile(
                  leading: Icon(icon),
                  title: Text(label),
                  onTap: () => Navigator.pop(ctx, toolKind),
                ),
            ],
          ),
        ),
      ),
    );
    if (kind != null) await _openSpecialistTool(kind);
  }

  Future<void> _openSpecialistTool(
    String kind, {
    DynamicObject? existing,
  }) async {
    final screen = buildSpecialistTool(
      kind,
      initialData: existing?.data,
      onInsert: (insertKind, data) {
        final cleaned = Map<String, dynamic>.from(data)..remove('kind');
        cleaned['title'] ??= DynamicObject.kindLabel(insertKind);
        if (existing != null) {
          final linkId = existing.data['linkId'];
          existing.data = cleaned;
          if (linkId != null) existing.data['linkId'] = linkId;
          final note = _note;
          if (note != null) propagateObjectLinks(note, existing);
        } else {
          final offset = (_page.objects.length % 5) * 28.0;
          _page.objects.add(
            DynamicObject(
              kind: insertKind,
              x: 90 + offset,
              y: 90 + offset,
              width: insertKind == 'sheet' || insertKind == 'map' ? 420 : 360,
              height: insertKind == 'timeline' ? 320 : 260,
              data: cleaned,
            ),
          );
        }
        setState(() => _objectMode = true);
        _changed();
        final navigator = Navigator.of(context);
        if (navigator.canPop()) navigator.pop();
      },
    );
    if (screen == null) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _addDynamicObject(String kind) async {
    final o = DynamicObject(
      kind: kind,
      x: 90,
      y: 90,
      width: kind == 'table' ? 340 : 280,
      height: kind == 'timer' ? 150 : 180,
      data: switch (kind) {
        'math' => {'title': '数式', 'body': r'\frac{a}{b}'},
        'table' => {
          'title': '表',
          'rows': [
            ['項目', '値'],
            ['', ''],
            ['', ''],
          ],
        },
        'checklist' => {
          'title': 'チェックリスト',
          'items': ['やること'],
          'done': [false],
        },
        'sticky' => {'title': '付箋', 'body': ''},
        'collapsible' => {'title': '解説', 'body': '', 'open': false},
        'link' => {'title': '参照リンク', 'url': ''},
        'timer' => {
          'title': '問題演習タイマー',
          'totalSec': 600,
          'remainSec': 600,
          'running': false,
        },
        _ => {'title': DynamicObject.kindLabel(kind), 'body': ''},
      },
    );
    _page.objects.add(o);
    setState(() => _objectMode = true);
    _changed();
    await _editDynamicObject(o);
  }

  Future<void> _editDynamicObject(DynamicObject o) async {
    if (specialistObjectKinds.contains(o.kind)) {
      await _openSpecialistTool(o.kind, existing: o);
      return;
    }
    final titleC = TextEditingController(text: o.title);
    final bodyText = switch (o.kind) {
      'table' =>
        ((o.data['rows'] as List?) ?? [])
            .map((r) => (r as List).join(','))
            .join('\n'),
      'checklist' => ((o.data['items'] as List?) ?? []).join('\n'),
      'problem' => (o.data['question'] ?? '').toString(),
      'link' => (o.data['url'] ?? '').toString(),
      _ => (o.data['body'] ?? '').toString(),
    };
    final bodyC = TextEditingController(text: bodyText);
    final answerC = TextEditingController(
      text: (o.data['answer'] ?? '').toString(),
    );
    final hintC = TextEditingController(
      text: (o.data['hint'] ?? '').toString(),
    );
    final expC = TextEditingController(
      text: (o.data['explanation'] ?? '').toString(),
    );
    final minutesC = TextEditingController(
      text: '${(((o.data['totalSec'] as num?)?.toInt() ?? 600) / 60).round()}',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${DynamicObject.kindLabel(o.kind)}を編集'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleC,
                  decoration: const InputDecoration(labelText: 'タイトル'),
                ),
                TextField(
                  controller: bodyC,
                  maxLines: 5,
                  decoration: InputDecoration(
                    labelText: switch (o.kind) {
                      'table' => '表（1行に1行、カンマ区切り）',
                      'checklist' => '項目（1行に1つ）',
                      'problem' => '問題文',
                      'link' => 'URLまたは参照先',
                      'math' => '数式（TeX風）',
                      _ => '内容',
                    },
                  ),
                ),
                if (o.kind == 'problem') ...[
                  TextField(
                    controller: hintC,
                    decoration: const InputDecoration(labelText: 'ヒント'),
                  ),
                  TextField(
                    controller: answerC,
                    decoration: const InputDecoration(labelText: '答え'),
                  ),
                  TextField(
                    controller: expC,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: '解説'),
                  ),
                ],
                if (o.kind == 'timer')
                  TextField(
                    controller: minutesC,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '時間（分）'),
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
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    o.data['title'] = titleC.text.trim();
    switch (o.kind) {
      case 'table':
        o.data['rows'] = bodyC.text
            .split('\n')
            .map((r) => r.split(',').map((e) => e.trim()).toList())
            .toList();
      case 'checklist':
        o.data['items'] = bodyC.text
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
      case 'problem':
        o.data['question'] = bodyC.text.trim();
        o.data['hint'] = hintC.text.trim();
        o.data['answer'] = answerC.text.trim();
        o.data['explanation'] = expC.text.trim();
      case 'link':
        o.data['url'] = bodyC.text.trim();
      case 'timer':
        final sec = (int.tryParse(minutesC.text) ?? 10) * 60;
        o.data['totalSec'] = sec;
        o.data['remainSec'] = sec;
      default:
        o.data['body'] = bodyC.text;
    }
    final note = _note;
    if (note != null) propagateObjectLinks(note, o);
    setState(() {});
    _changed();
  }

  Future<void> _dynamicObjectMenu(DynamicObject o) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in [
              ('edit', '再編集'),
              ('duplicate', '複製'),
              ('bigger', '大きくする'),
              ('smaller', '小さくする'),
              ('rotate', '回転'),
              ('front', '前面へ'),
              ('back', '背面へ'),
              ('lock', o.locked ? 'ロック解除' : 'ロック'),
              ('layer', 'レイヤー移動'),
              (
                'link',
                o.data['linkId'] == null ? '同期リンクを作成（ページ間連携）' : '同期リンクを解除',
              ),
              ('linkDuplicate', '連携した複製を作る'),
              ('delete', '削除'),
            ])
              ListTile(
                title: Text(e.$2),
                onTap: () => Navigator.pop(ctx, e.$1),
              ),
          ],
        ),
      ),
    );
    if (action == null) return;
    switch (action) {
      case 'edit':
        await _editDynamicObject(o);
      case 'duplicate':
        final c = o.copy(freshId: true)
          ..x += 24
          ..y += 24;
        _page.objects.add(c);
      case 'bigger':
        o.width *= 1.2;
        o.height *= 1.2;
      case 'smaller':
        o.width *= 0.85;
        o.height *= 0.85;
      case 'rotate':
        o.rotation += math.pi / 12;
      case 'front':
        _page.objects
          ..remove(o)
          ..add(o);
      case 'back':
        _page.objects
          ..remove(o)
          ..insert(0, o);
      case 'lock':
        o.locked = !o.locked;
      case 'layer':
        await _moveObjectToLayer(o);
      case 'link':
        if (o.data['linkId'] == null) {
          ensureLinkId(o);
        } else {
          unlinkObject(o);
        }
      case 'linkDuplicate':
        ensureLinkId(o);
        final linked = o.copy(freshId: true)
          ..x += 32
          ..y += 32;
        _page.objects.add(linked);
      case 'delete':
        _page.objects.remove(o);
        _selectedObjects.remove(o.id);
    }
    setState(() {});
    _changed();
  }

  Future<void> _moveObjectToLayer(DynamicObject o) async {
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('移動先レイヤー'),
        children: [
          for (final l in _page.layers)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, l.id),
              child: Text(l.name),
            ),
        ],
      ),
    );
    if (id != null) o.layerId = id;
  }

  // ---------- problem registration ----------
  Future<void> _registerProblemFromSelection() async {
    final lib = _notifier.library;
    final note = _note!;
    final page = _page;
    final selBounds = _selectedStrokes.isEmpty
        ? null
        : _selectedStrokes
              .map((e) => e.bounds)
              .reduce(
                (a, b) => (
                  left: math.min(a.left, b.left),
                  top: math.min(a.top, b.top),
                  right: math.max(a.right, b.right),
                  bottom: math.max(a.bottom, b.bottom),
                ),
              );
    final selectedTexts = selBounds == null
        ? ''
        : page.texts
              .where(
                (t) =>
                    t.x >= selBounds.left - 20 &&
                    t.x <= selBounds.right + 20 &&
                    t.y >= selBounds.top - 30 &&
                    t.y <= selBounds.bottom + 20,
              )
              .map((t) => t.text)
              .join('\n');
    final question = selectedTexts.isNotEmpty
        ? selectedTexts
        : page.pdfText.split('\n').take(3).join('\n');
    final problem = ProblemObject(
      question: question,
      subject: note.subject,
      sourceNoteId: note.id,
      sourcePageId: page.id,
      sourceRef: '${note.title} ${(_pageIndex + 1)}ページ',
      imagePath: page.isPdf ? null : null,
    );
    lib.problems.add(problem);
    _changed();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('問題として登録しました（問題・復習タブで編集できます）'),
        action: SnackBarAction(
          label: '開く',
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ProblemScreen()),
          ),
        ),
      ),
    );
  }

  Future<void> _clipProblemFromPdf() async {
    // Crop the current PDF page region into an image problem + note object.
    final page = _page;
    if (!page.isPdf) {
      await _registerProblemFromSelection();
      return;
    }
    final rect = await _askCropRect();
    if (rect == null) return;
    final img = await PdfService.renderPage(
      page.pdfPath!,
      page.pdfPageIndex ?? 0,
      1600,
    );
    if (img == null) return;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final src = Rect.fromLTWH(
      rect.left / (page.pdfWidth ?? page.width) * img.width,
      rect.top / (page.pdfHeight ?? page.height) * img.height,
      rect.width / (page.pdfWidth ?? page.width) * img.width,
      rect.height / (page.pdfHeight ?? page.height) * img.height,
    );
    canvas.drawImageRect(
      img,
      src,
      Rect.fromLTWH(0, 0, rect.width * 2, rect.height * 2),
      Paint(),
    );
    final picture = recorder.endRecording();
    final cropped = await picture.toImage(
      (rect.width * 2).round().clamp(1, 4000),
      (rect.height * 2).round().clamp(1, 4000),
    );
    final bytes = await cropped.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return;
    final storage = Storage();
    final path = await storage.importBytes(
      bytes.buffer.asUint8List(),
      'problems',
      '.png',
    );
    final note = _note!;
    final problem = ProblemObject(
      question: '',
      imagePath: path,
      subject: note.subject,
      sourceNoteId: note.id,
      sourcePageId: page.id,
      sourceRef: '${note.title} ${(_pageIndex + 1)}ページ切り抜き',
    );
    _notifier.library.problems.add(problem);
    page.images.add(
      ImageItem(
        path: path,
        x: page.marginLeft + rect.left,
        y: page.marginTop + rect.top + rect.height + 16,
        width: rect.width,
        height: rect.height,
      ),
    );
    setState(() {});
    _changed();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('切り抜いて問題登録しました')));
    }
  }

  Future<Rect?> _askCropRect() async {
    final page = _page;
    var left = 0.0, top = 0.0;
    var width = (page.pdfWidth ?? page.width) / 2;
    var height = (page.pdfHeight ?? page.height) / 3;
    return showDialog<Rect>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('切り抜く範囲（PDF内座標）'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final e in [
                ('左', left, (double v) => left = v),
                ('上', top, (double v) => top = v),
                ('幅', width, (double v) => width = v),
                ('高さ', height, (double v) => height = v),
              ])
                Row(
                  children: [
                    SizedBox(width: 44, child: Text(e.$1)),
                    Expanded(
                      child: Slider(
                        value: e.$2.clamp(0, 1200),
                        min: 0,
                        max: 1200,
                        onChanged: (v) => setLocal(() => e.$3(v)),
                      ),
                    ),
                    Text(e.$2.round().toString()),
                  ],
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(ctx, Rect.fromLTWH(left, top, width, height)),
              child: const Text('切り抜く'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- smart lasso ----------
  Future<void> _smartLassoMenu() async {
    final kind = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(title: Text('選択の種類（手動指定）')),
              for (final e in const [
                ('auto', '自動判定'),
                ('math', '数式'),
                ('english', '英単語・英文'),
                ('japanese', '日本語・漢字'),
                ('shape', '図形'),
                ('problem', '問題'),
              ])
                ListTile(
                  title: Text(e.$2),
                  trailing: _selectionKind == e.$1
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(ctx, e.$1),
                ),
            ],
          ),
        ),
      ),
    );
    if (kind == null) return;
    setState(() => _selectionKind = kind);
    if (!mounted) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(title: Text('スマート操作（${_selectionKindLabel()}）')),
              for (final e in _smartActions())
                ListTile(
                  leading: Icon(e.$3),
                  title: Text(e.$2),
                  onTap: () => Navigator.pop(ctx, e.$1),
                ),
            ],
          ),
        ),
      ),
    );
    if (action != null) await _runSmartAction(action);
  }

  String _selectionKindLabel() => switch (_selectionKind) {
    'math' => '数式',
    'english' => '英単語・英文',
    'japanese' => '日本語・漢字',
    'shape' => '図形',
    'problem' => '問題',
    _ => '自動判定',
  };

  List<(String, String, IconData)> _smartActions() {
    final base = <(String, String, IconData)>[
      ('color', '色変更（一括）', Icons.palette_outlined),
      ('duplicate', '複製', Icons.copy),
      ('cut', '切り取り', Icons.content_cut),
      ('group', 'グループ化', Icons.group_work_outlined),
      ('ungroup', 'グループ解除', Icons.group_off_outlined),
      ('lock', 'ロック／解除', Icons.lock_outline),
      ('front', '前面へ', Icons.flip_to_front),
      ('back', '背面へ', Icons.flip_to_back),
      ('layer', 'レイヤー移動', Icons.layers_outlined),
      ('alignLeft', '左揃え', Icons.align_horizontal_left),
      ('alignCenter', '中央揃え', Icons.align_horizontal_center),
      ('alignRight', '右揃え', Icons.align_horizontal_right),
      ('distribute', '等間隔に配置', Icons.horizontal_distribute),
      ('stamp', 'スタンプとして保存', Icons.approval_outlined),
      ('delete', '削除', Icons.delete_outline),
    ];
    return switch (_selectionKind) {
      'math' => [
        ('recognize', '手書き認識してテキスト化', Icons.draw_outlined),
        ('mathEditor', '数式エディターで編集', Icons.functions),
        ('calculator', '計算機を開く', Icons.calculate_outlined),
        ('mathDrill', '類題を生成', Icons.quiz_outlined),
        ...base,
      ],
      'english' => [
        ('recognize', '手書き認識してテキスト化', Icons.draw_outlined),
        ('textTools', '辞書・スペル・読み上げ', Icons.menu_book_outlined),
        ('card', '暗記カード作成', Icons.style_outlined),
        ('chatgpt', 'ChatGPTで調べる（コピー）', Icons.chat_bubble_outline),
        ...base,
      ],
      'japanese' => [
        ('recognize', '手書き認識してテキスト化', Icons.draw_outlined),
        ('textTools', '漢字検索・読み・書き順', Icons.translate_outlined),
        ('card', '暗記カード作成', Icons.style_outlined),
        ('chatgpt', 'ChatGPTで調べる（コピー）', Icons.chat_bubble_outline),
        ...base,
      ],
      'shape' => [
        ('measure', '長さ・角度・面積を測る', Icons.architecture_outlined),
        ...base,
      ],
      'problem' => [
        ('problem', '問題オブジェクトに登録', Icons.quiz_outlined),
        ('card', '暗記カード作成', Icons.style_outlined),
        ...base,
      ],
      _ => base,
    };
  }

  List<Stroke> get _selectedStrokes =>
      _page.strokes.where((s) => _selected.contains(s.id)).toList();

  bool selBoundsContains(TextItem t) {
    if (_selectedStrokes.isEmpty) return false;
    final l = _selectedStrokes.map((e) => e.bounds.left).reduce(math.min);
    final r = _selectedStrokes.map((e) => e.bounds.right).reduce(math.max);
    final tp = _selectedStrokes.map((e) => e.bounds.top).reduce(math.min);
    final b = _selectedStrokes.map((e) => e.bounds.bottom).reduce(math.max);
    return t.x >= l - 20 && t.x <= r + 20 && t.y >= tp - 30 && t.y <= b + 20;
  }

  Future<void> _runSmartAction(String action) async {
    final page = _page;
    switch (action) {
      case 'color':
        final color = await showColorPalette(
          context,
          title: '選択範囲の色',
          current: _color,
        );
        if (color == null) return;
        _history.push(page.strokes, texts: page.texts);
        for (var i = 0; i < page.strokes.length; i++) {
          final s = page.strokes[i];
          if (_selected.contains(s.id)) {
            page.strokes[i] = Stroke(
              id: s.id,
              pen: s.pen,
              colorValue: color,
              width: s.width,
              shape: s.shape,
              layerId: s.layerId,
              locked: s.locked,
              groupId: s.groupId,
              points: s.points,
            );
          }
        }
        for (final t in page.texts) {
          if (selBoundsContains(t)) t.colorValue = color;
        }
      case 'duplicate':
        _history.push(page.strokes, texts: page.texts);
        final copies = _selectedStrokes
            .map(
              (s) => Stroke(
                pen: s.pen,
                colorValue: s.colorValue,
                width: s.width,
                shape: s.shape,
                groupId: s.groupId,
                points: s.points
                    .map(
                      (p) => InkPoint(
                        p.x + 24,
                        p.y + 24,
                        pressure: p.pressure,
                        tilt: p.tilt,
                        t: p.t,
                      ),
                    )
                    .toList(),
              ),
            )
            .toList();
        page.strokes.addAll(copies);
        setState(() {
          _selected
            ..clear()
            ..addAll(copies.map((s) => s.id));
        });
      case 'cut':
        _clipboard = _selectedStrokes;
        _history.push(page.strokes, texts: page.texts);
        page.strokes.removeWhere((s) => _selected.contains(s.id));
        setState(() {
          _selected.clear();
          _pastePending = true;
        });
      case 'group':
        final gid = newId();
        for (final s in _selectedStrokes) {
          s.groupId = gid;
        }
        for (final o in page.objects) {
          if (_selectedObjects.contains(o.id)) o.groupId = gid;
        }
      case 'ungroup':
        for (final s in _selectedStrokes) {
          s.groupId = null;
        }
        for (final o in page.objects) {
          if (_selectedObjects.contains(o.id)) o.groupId = null;
        }
      case 'lock':
        final anyUnlocked = _selectedStrokes.any((s) => !s.locked);
        for (final s in _selectedStrokes) {
          s.locked = anyUnlocked;
        }
      case 'front':
        final sel = _selectedStrokes;
        page.strokes.removeWhere((s) => _selected.contains(s.id));
        page.strokes.addAll(sel);
      case 'back':
        final sel = _selectedStrokes;
        page.strokes.removeWhere((s) => _selected.contains(s.id));
        page.strokes.insertAll(0, sel);
      case 'layer':
        final id = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('移動先レイヤー'),
            children: [
              for (final l in page.layers)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, l.id),
                  child: Text(l.name),
                ),
            ],
          ),
        );
        if (id == null) return;
        for (final s in _selectedStrokes) {
          s.layerId = id;
        }
      case 'alignLeft' || 'alignCenter' || 'alignRight':
        _alignSelection(action);
      case 'distribute':
        _distributeSelection();
      case 'stamp':
        await _saveStamp();
      case 'delete':
        _history.push(page.strokes, texts: page.texts);
        page.strokes.removeWhere((s) => _selected.contains(s.id) && !s.locked);
        page.objects.removeWhere(
          (o) => _selectedObjects.contains(o.id) && !o.locked,
        );
        setState(() {
          _selected.clear();
          _selectedObjects.clear();
        });
      case 'recognize':
        await _recognizeSelection(beautiful: false);
      case 'textTools':
        await _selectionTextTools();
      case 'mathDrill':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const MathDrillScreen()),
        );
      case 'mathEditor':
        await _insertMath();
      case 'calculator':
        await _openCalculator();
      case 'card':
        await _createCard();
      case 'chatgpt':
        await openChatGpt(context, prompt: _chatGptPrompt());
      case 'measure':
        _construction('distance');
      case 'problem':
        await _registerProblemFromSelection();
    }
    setState(() {});
    _changed();
  }

  void _alignSelection(String mode) {
    final sel = _selectedStrokes;
    if (sel.length < 2) return;
    _history.push(_page.strokes, texts: _page.texts);
    final target = switch (mode) {
      'alignLeft' => sel.map((s) => s.bounds.left).reduce(math.min),
      'alignRight' => sel.map((s) => s.bounds.right).reduce(math.max),
      _ =>
        sel
                .map((s) => (s.bounds.left + s.bounds.right) / 2)
                .reduce((a, b) => a + b) /
            sel.length,
    };
    for (var i = 0; i < _page.strokes.length; i++) {
      final s = _page.strokes[i];
      if (!_selected.contains(s.id)) continue;
      final dx = switch (mode) {
        'alignLeft' => target - s.bounds.left,
        'alignRight' => target - s.bounds.right,
        _ => target - (s.bounds.left + s.bounds.right) / 2,
      };
      _page.strokes[i] = Stroke(
        id: s.id,
        pen: s.pen,
        colorValue: s.colorValue,
        width: s.width,
        shape: s.shape,
        layerId: s.layerId,
        locked: s.locked,
        groupId: s.groupId,
        points: s.points
            .map(
              (p) => InkPoint(
                p.x + dx,
                p.y,
                pressure: p.pressure,
                tilt: p.tilt,
                t: p.t,
              ),
            )
            .toList(),
      );
    }
  }

  void _distributeSelection() {
    final sel = _selectedStrokes
      ..sort((a, b) => a.bounds.left.compareTo(b.bounds.left));
    if (sel.length < 3) return;
    _history.push(_page.strokes, texts: _page.texts);
    final first = (sel.first.bounds.left + sel.first.bounds.right) / 2;
    final last = (sel.last.bounds.left + sel.last.bounds.right) / 2;
    final step = (last - first) / (sel.length - 1);
    for (var idx = 0; idx < sel.length; idx++) {
      final s = sel[idx];
      final dx = first + step * idx - (s.bounds.left + s.bounds.right) / 2;
      final i = _page.strokes.indexWhere((e) => e.id == s.id);
      _page.strokes[i] = Stroke(
        id: s.id,
        pen: s.pen,
        colorValue: s.colorValue,
        width: s.width,
        shape: s.shape,
        layerId: s.layerId,
        locked: s.locked,
        groupId: s.groupId,
        points: s.points
            .map(
              (p) => InkPoint(
                p.x + dx,
                p.y,
                pressure: p.pressure,
                tilt: p.tilt,
                t: p.t,
              ),
            )
            .toList(),
      );
    }
  }

  Future<void> _saveStamp() async {
    final nameC = TextEditingController(text: 'スタンプ');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('スタンプとして保存'),
        content: TextField(
          controller: nameC,
          decoration: const InputDecoration(labelText: '名前'),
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
    if (ok != true) return;
    final sel = _selectedStrokes;
    if (sel.isEmpty) return;
    final minX = sel.map((s) => s.bounds.left).reduce(math.min);
    final minY = sel.map((s) => s.bounds.top).reduce(math.min);
    final normalized = sel
        .map(
          (s) => Stroke(
            pen: s.pen,
            colorValue: s.colorValue,
            width: s.width,
            shape: s.shape,
            points: s.points
                .map(
                  (p) => InkPoint(
                    p.x - minX,
                    p.y - minY,
                    pressure: p.pressure,
                    tilt: p.tilt,
                    t: p.t,
                  ),
                )
                .toList(),
          ),
        )
        .toList();
    _notifier.library.settings.customStamps.add(
      CustomStamp(name: nameC.text.trim(), strokes: normalized),
    );
    _changed();
  }

  Future<void> _stampMenu() async {
    final stamps = _notifier.library.settings.customStamps;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(title: Text('スタンプを押す')),
              for (final preset in const ['○', '◎', '★', '✓', '！', '？'])
                ListTile(
                  leading: Text(preset, style: const TextStyle(fontSize: 20)),
                  title: Text('記号 $preset'),
                  onTap: () => Navigator.pop(ctx, 'preset:$preset'),
                ),
              for (final s in stamps)
                ListTile(
                  leading: const Icon(Icons.approval_outlined),
                  title: Text(s.name),
                  subtitle: Text('${s.strokes.length}本の線'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      _notifier.library.settings.customStamps.remove(s);
                      Navigator.pop(ctx);
                      _changed();
                    },
                  ),
                  onTap: () => Navigator.pop(ctx, 'stamp:${s.id}'),
                ),
              if (stamps.isEmpty)
                const ListTile(
                  subtitle: Text('投げ縄で選択して「スタンプとして保存」で筆跡スタンプを作れます'),
                ),
            ],
          ),
        ),
      ),
    );
    if (action == null) return;
    final cx = _page.canvasWidth / 2, cy = _page.canvasHeight / 2;
    if (action.startsWith('preset:')) {
      _page.texts.add(
        TextItem(
          x: cx,
          y: cy,
          text: action.substring(7),
          size: 36,
          colorValue: _color,
        ),
      );
    } else {
      final stamp = stamps.where((s) => 'stamp:${s.id}' == action).firstOrNull;
      if (stamp == null) return;
      for (final s in stamp.strokes) {
        _page.strokes.add(
          Stroke(
            pen: s.pen,
            colorValue: s.colorValue,
            width: s.width,
            shape: s.shape,
            points: s.points
                .map(
                  (p) => InkPoint(
                    p.x + cx,
                    p.y + cy,
                    pressure: p.pressure,
                    tilt: p.tilt,
                    t: p.t,
                  ),
                )
                .toList(),
          ),
        );
      }
    }
    setState(() {});
    _changed();
  }

  // ---------- advanced editing toggles ----------
  Future<void> _advancedEditSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text('オブジェクト操作モード'),
                  subtitle: const Text('動的オブジェクトを選択・移動します（筆記と区別）'),
                  value: _objectMode,
                  onChanged: (v) {
                    setLocal(() {});
                    setState(() => _objectMode = v);
                  },
                ),
                SwitchListTile(
                  title: const Text('左右対称描画'),
                  subtitle: const Text('ページ中央を軸に鏡像も描きます'),
                  value: _symmetryDraw,
                  onChanged: (v) {
                    setLocal(() {});
                    setState(() => _symmetryDraw = v);
                  },
                ),
                SwitchListTile(
                  title: const Text('ベジェ曲線モード'),
                  subtitle: const Text('描いた線を滑らかなベジェ曲線に整えます'),
                  value: _bezierMode,
                  onChanged: (v) {
                    setLocal(() {});
                    setState(() => _bezierMode = v);
                  },
                ),
                SwitchListTile(
                  title: const Text('グリッド・ガイド吸着'),
                  subtitle: const Text('オブジェクト移動時に10ptグリッドへ吸着'),
                  value: _snapEnabled,
                  onChanged: (v) {
                    setLocal(() {});
                    setState(() => _snapEnabled = v);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.merge_type),
                  title: const Text('選択図形を結合'),
                  subtitle: const Text('選択中の線を1つの図形としてグループ化'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _runSmartAction('group');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.content_cut),
                  title: const Text('選択範囲を切り抜き'),
                  subtitle: const Text('選択中の線を切り取って貼り付け位置を選ぶ'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _runSmartAction('cut');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.approval_outlined),
                  title: const Text('スタンプ'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _stampMenu();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------- PDF editing ----------
  Future<void> _pdfEditSheet() async {
    final page = _page;
    if (!page.isPdf) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('PDFページで使えます')));
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          void apply(void Function() fn) {
            setLocal(fn);
            setState(() {});
            _changed();
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'PDF編集（元PDFは変更されません）',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  Row(
                    children: [
                      const SizedBox(width: 84, child: Text('明るさ')),
                      Expanded(
                        child: Slider(
                          value: page.pdfBrightness,
                          min: -0.6,
                          max: 0.6,
                          onChanged: (v) => apply(() => page.pdfBrightness = v),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const SizedBox(width: 84, child: Text('コントラスト')),
                      Expanded(
                        child: Slider(
                          value: page.pdfContrast,
                          min: 0.4,
                          max: 2,
                          onChanged: (v) => apply(() => page.pdfContrast = v),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const SizedBox(width: 84, child: Text('傾き補正')),
                      Expanded(
                        child: Slider(
                          value: page.pdfRotation,
                          min: -0.15,
                          max: 0.15,
                          onChanged: (v) => apply(() => page.pdfRotation = v),
                        ),
                      ),
                      Text('${(page.pdfRotation * 57.3).toStringAsFixed(1)}°'),
                    ],
                  ),
                  SwitchListTile(
                    title: const Text('白黒変換'),
                    value: page.pdfGrayscale,
                    onChanged: (v) => apply(() => page.pdfGrayscale = v),
                  ),
                  SwitchListTile(
                    title: const Text('色反転'),
                    value: page.pdfInvert,
                    onChanged: (v) => apply(() => page.pdfInvert = v),
                  ),
                  SwitchListTile(
                    title: const Text('背景を透明化'),
                    subtitle: const Text('白い部分を透かして下の用紙を見せます'),
                    value: page.pdfTransparent,
                    onChanged: (v) => apply(() => page.pdfTransparent = v),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.content_cut),
                        label: const Text('問題・図表を切り抜く'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _clipProblemFromPdf();
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.zoom_in),
                        label: const Text('部分拡大'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          setState(() {
                            _scale = (_scale * 1.8).clamp(0.1, 6);
                            _fitPending = false;
                          });
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.vertical_split),
                        label: const Text('左右分割配置'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _splitPdfPage(horizontal: true);
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.horizontal_split),
                        label: const Text('上下分割配置'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _splitPdfPage(horizontal: false);
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.link),
                        label: const Text('解答ノートと紐付け'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _linkAnswerNote();
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.space_bar),
                        label: const Text('問題ごとの余白'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _menuAction('smartMargin');
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.palette_outlined),
                        label: const Text('色調整（色味）'),
                        onPressed: () async {
                          final c = await showColorPalette(
                            context,
                            title: 'PDFの色味',
                            current: page.pdfTintValue ?? 0xFFFFFFFF,
                          );
                          if (c != null) apply(() => page.pdfTintValue = c);
                        },
                      ),
                      TextButton(
                        onPressed: () => apply(() {
                          page.pdfBrightness = 0;
                          page.pdfContrast = 1;
                          page.pdfGrayscale = false;
                          page.pdfInvert = false;
                          page.pdfTransparent = false;
                          page.pdfTintValue = null;
                          page.pdfRotation = 0;
                        }),
                        child: const Text('調整をリセット'),
                      ),
                    ],
                  ),
                  if (page.linkedAnswerNoteId != null)
                    ListTile(
                      leading: const Icon(Icons.link),
                      title: Text(
                        '解答ノート: ${_notifier.noteById(page.linkedAnswerNoteId!)?.title ?? '（削除済み）'}',
                      ),
                      trailing: TextButton(
                        onPressed: () {
                          final id = page.linkedAnswerNoteId!;
                          Navigator.pop(ctx);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => EditorScreen(noteId: id),
                            ),
                          );
                        },
                        child: const Text('開く'),
                      ),
                    ),
                  if (page.sourceRef != null)
                    ListTile(
                      leading: const Icon(Icons.source_outlined),
                      title: Text('参照元: ${page.sourceRef}'),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _splitPdfPage({required bool horizontal}) {
    final note = _note!;
    final page = _page;
    final copy = page.duplicate();
    if (horizontal) {
      page.marginRight = math.max(page.marginRight, 360);
      copy.marginLeft = math.max(copy.marginLeft, 360);
    } else {
      page.marginBottom = math.max(page.marginBottom, 300);
      copy.marginTop = math.max(copy.marginTop, 300);
    }
    copy.sourceRef = '${note.title} 分割配置';
    note.pages.insert(_pageIndex + 1, copy);
    setState(() {});
    _changed();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('分割配置用のページを追加しました（余白付き）')));
  }

  Future<void> _linkAnswerNote() async {
    final notes = _notifier.library.notes
        .where((n) => n.id != widget.noteId && !n.trashed)
        .toList();
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('解答ノートを選ぶ'),
        children: [
          for (final n in notes)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, n.id),
              child: Text(n.title),
            ),
          if (notes.isEmpty) const ListTile(title: Text('他のノートがありません')),
        ],
      ),
    );
    if (id == null) return;
    _page.linkedAnswerNoteId = id;
    setState(() {});
    _changed();
  }

  // ---------- operability ----------
  Future<void> _operabilitySheet() async {
    final settings = _notifier.library.settings;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ListTile(title: Text('操作性')),
                ListTile(
                  title: const Text('教科別ツールバープリセット'),
                  subtitle: Text(settings.toolbarPreset),
                  trailing: DropdownButton<String>(
                    value: settings.toolbarPreset,
                    items: [
                      for (final p in const [
                        '標準',
                        '数学',
                        '国語',
                        '英語',
                        '理科',
                        '社会',
                      ])
                        DropdownMenuItem(value: p, child: Text(p)),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      settings.toolbarPreset = v;
                      settings.quickTools = switch (v) {
                        '数学' => ['pen', 'shape', 'ruler', 'calculator'],
                        '国語' => ['pen', 'text', 'lasso', 'mask'],
                        '英語' => ['pen', 'text', 'mask', 'card'],
                        '理科' => ['pen', 'shape', 'ruler', 'image'],
                        '社会' => ['pen', 'text', 'image', 'mask'],
                        _ => ['pen', 'eraser', 'lasso', 'shape'],
                      };
                      setLocal(() {});
                      setState(() {});
                      _changed();
                    },
                  ),
                ),
                ListTile(
                  title: const Text('ツールバー位置'),
                  subtitle: Text(settings.toolbarPosition),
                  trailing: DropdownButton<String>(
                    value: settings.toolbarPosition,
                    items: [
                      for (final p in const ['top', 'bottom', 'left', 'right'])
                        DropdownMenuItem(value: p, child: Text(p)),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      settings.toolbarPosition = v;
                      setLocal(() {});
                      setState(() {});
                      _changed();
                    },
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.radar_outlined),
                  title: const Text('円形ツールメニュー'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _radialMenu();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.history),
                  title: const Text('ページ移動履歴'),
                  subtitle: Text(
                    _pageHistory.isEmpty
                        ? 'まだありません'
                        : _pageHistory.map((i) => '${i + 1}').join(' → '),
                  ),
                  onTap: _pageHistory.length < 2
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          setState(() {
                            _pageIndex = _pageHistory[_pageHistory.length - 2];
                            _fitPending = true;
                          });
                        },
                ),
                ListTile(
                  leading: const Icon(Icons.note_add_outlined),
                  title: const Text('クイックページ追加'),
                  onTap: () {
                    Navigator.pop(ctx);
                    final note = _note!;
                    note.pages.insert(
                      _pageIndex + 1,
                      NotePage(
                        paper: _page.paper,
                        paperColorValue: _page.paperColorValue,
                        lineColorValue: _page.lineColorValue,
                        spacing: _page.spacing,
                      ),
                    );
                    setState(() {
                      _pageIndex++;
                      _fitPending = true;
                    });
                    _changed();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.play_circle_outline),
                  title: const Text('筆記リプレイ'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _replaySheet();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _radialMenu() async {
    final tools = <(String, IconData, VoidCallback)>[
      ('ペン', Icons.edit, () => setState(() => _tool = Tool.pen)),
      ('消しゴム', Icons.auto_fix_off, () => setState(() => _tool = Tool.eraser)),
      ('投げ縄', Icons.gesture, () => setState(() => _tool = Tool.lasso)),
      ('図形', Icons.category_outlined, () => setState(() => _tool = Tool.shape)),
      ('テキスト', Icons.text_fields, () => setState(() => _tool = Tool.text)),
      ('移動', Icons.pan_tool_outlined, () => setState(() => _tool = Tool.pan)),
      ('定規', Icons.straighten, () => _menuAction('ruler')),
      ('計算機', Icons.calculate_outlined, () => _openCalculator()),
    ];
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        shape: const CircleBorder(),
        child: SizedBox(
          width: 300,
          height: 300,
          child: Stack(
            children: [
              for (var i = 0; i < tools.length; i++)
                Positioned(
                  left: 150 + 105 * math.cos(i * math.pi / 4) - 28,
                  top: 150 + 105 * math.sin(i * math.pi / 4) - 28,
                  child: Column(
                    children: [
                      IconButton.filledTonal(
                        icon: Icon(tools[i].$2),
                        onPressed: () {
                          Navigator.pop(ctx);
                          tools[i].$3();
                        },
                      ),
                      Text(tools[i].$1, style: const TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
              const Center(child: Text('ツール')),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _replaySheet() async {
    final strokes = _page.strokes;
    if (strokes.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('このページには手書きがありません')));
      return;
    }
    var shown = 0;
    Timer? timer;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          void play() {
            timer?.cancel();
            shown = 0;
            timer = Timer.periodic(const Duration(milliseconds: 120), (t) {
              shown++;
              if (shown >= strokes.length) t.cancel();
              setLocal(() {});
            });
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('筆記リプレイ $shown/${strokes.length}本'),
                  SizedBox(
                    height: 360,
                    child: CustomPaint(
                      painter: _ReplayPainter(
                        _page,
                        strokes.take(shown).toList(),
                      ),
                      size: Size.infinite,
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: play,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('再生'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () {
                          timer?.cancel();
                          setLocal(() => shown = strokes.length);
                        },
                        child: const Text('最後まで'),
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
    timer?.cancel();
  }

  Widget _floatingToolbox() {
    final settings = _notifier.library.settings;
    final pos = settings.toolbarPosition;
    final vertical = pos == 'left' || pos == 'right';
    final buttons = <Widget>[
      for (final id in settings.quickTools) _quickToolButton(id),
      IconButton(
        tooltip: '円形メニュー',
        icon: const Icon(Icons.radar_outlined),
        onPressed: _radialMenu,
      ),
    ];
    return Positioned(
      left: pos == 'left' ? 8 : (vertical ? null : 0),
      right: pos == 'right' ? 8 : (vertical ? null : 0),
      top: vertical ? 90 : null,
      bottom: pos == 'bottom' ? 84 : null,
      child: vertical || pos == 'bottom'
          ? Material(
              elevation: 4,
              borderRadius: BorderRadius.circular(999),
              child: vertical
                  ? Column(mainAxisSize: MainAxisSize.min, children: buttons)
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: buttons,
                    ),
            )
          : const SizedBox.shrink(),
    );
  }

  Widget _quickToolButton(String id) {
    final (icon, tip, fn) = switch (id) {
      'eraser' => (
        Icons.auto_fix_off,
        '消しゴム',
        () => setState(() => _tool = Tool.eraser),
      ),
      'lasso' => (
        Icons.gesture,
        '投げ縄',
        () => setState(() => _tool = Tool.lasso),
      ),
      'shape' => (
        Icons.category_outlined,
        '図形',
        () => setState(() => _tool = Tool.shape),
      ),
      'text' => (
        Icons.text_fields,
        'テキスト',
        () => setState(() => _tool = Tool.text),
      ),
      'mask' => (
        Icons.rectangle_outlined,
        '暗記マーカー',
        () => setState(() => _tool = Tool.mask),
      ),
      'ruler' => (Icons.straighten, '定規', () => _menuAction('ruler')),
      'calculator' => (
        Icons.calculate_outlined,
        '計算機',
        () => _openCalculator(),
      ),
      'card' => (Icons.style_outlined, '暗記カード', () => _createCard()),
      'image' => (Icons.image_outlined, '画像', () => _insertImage()),
      _ => (Icons.edit, 'ペン', () => setState(() => _tool = Tool.pen)),
    };
    return IconButton(tooltip: tip, icon: Icon(icon), onPressed: fn);
  }
}

class _ReplayPainter extends CustomPainter {
  _ReplayPainter(this.page, this.strokes);
  final NotePage page;
  final List<Stroke> strokes;
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(
      size.width / page.canvasWidth,
      size.height / page.canvasHeight,
    );
    canvas.scale(scale);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, page.canvasWidth, page.canvasHeight),
      Paint()..color = Color(page.paperColorValue),
    );
    for (final s in strokes) {
      if (s.points.length < 2) continue;
      final path = Path()..moveTo(s.points.first.x, s.points.first.y);
      for (final p in s.points.skip(1)) {
        path.lineTo(p.x, p.y);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = Color(s.colorValue)
          ..strokeWidth = s.width
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_ReplayPainter old) =>
      old.strokes.length != strokes.length;
}

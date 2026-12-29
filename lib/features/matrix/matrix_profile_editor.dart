// Draft-only profile operations. Each nested editor owns a private copy.
// A successful real-day preview is the only route that can commit this page.
part of 'matrix_rules_page.dart';

Future<bool> _discard(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('放弃本次修改？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('继续编辑'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('放弃'),
          ),
        ],
      ),
    ) ==
    true;

class _ProfileEditor extends ConsumerStatefulWidget {
  const _ProfileEditor({
    required this.initial,
    required this.origin,
    this.visible,
    this.template,
  });
  final RuleJson initial;
  final MatrixState origin;
  final MatrixScope? visible;
  final String? template;
  @override
  ConsumerState<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends ConsumerState<_ProfileEditor> {
  late final RuleJson p = matrixClone(widget.initial);
  late final TextEditingController name = TextEditingController(
    text: p['name'],
  );
  List<dynamic> get exceptions => p['exceptions'];
  bool get used => widget.origin.rules.activeId == p['id'];
  bool get changed => matrixCanonical(widget.initial) != matrixCanonical(p);
  bool get axes => p['mode'] == 'axes';
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  late final SyncLease originLease;
  @override
  void initState() {
    super.initState();
    originLease = ref.read(taskRepositoryProvider).ledger.lease;
  }

  Future<void> _preview(bool activate) async {
    FocusScope.of(context).unfocus();
    try {
      if (originLease != ref.read(taskRepositoryProvider).ledger.lease) {
        throw const FormatException('数据空间已变化，请重新打开方案');
      }
      p['name'] = name.text.trim();
      if (widget.template == '标签与分类' &&
          axes &&
          p['importance']['match'] == 'never') {
        throw const FormatException('请先选择重要条件');
      }
      final rulesBefore = widget.origin.rules;
      final proposed = p['name'] as String;
      if ({
        ...MatrixRules.names.values,
        '标签与分类',
        '长短期',
        for (final item in rulesBefore.profiles)
          if (item['id'] != p['id']) item['name'],
      }.contains(proposed)) {
        final next = rulesBefore.suggest(proposed);
        showQhMessage(
          ScaffoldMessenger.of(context),
          '名称已使用，可改为「$next」',
          actionLabel: '使用',
          onAction: () {
            if (mounted) {
              setState(() {
                name.text = next;
                p['name'] = next;
              });
            }
          },
        );
        return;
      }
      final rules = rulesBefore.upsert(p, activate: activate);
      if (rules.encoded == widget.origin.rules.encoded) {
        throw const FormatException('方案没有变化');
      }
      final saved = await Navigator.push<_Saved>(
        context,
        MaterialPageRoute(
          builder: (_) => _Preview(
            origin: widget.origin,
            candidate: rules,
            previewId: activate ? null : p['id'],
            action: used
                ? '保存更改'
                : activate
                ? '保存并使用'
                : '仅保存',
            visible: widget.visible,
          ),
        ),
      );
      if (mounted && saved != null) Navigator.pop(context, saved);
    } on FormatException catch (e) {
      if (mounted) showQhMessage(ScaffoldMessenger.of(context), e.message);
    }
  }

  Future<void> _group(String k) async {
    final next = await _editGroup(
      context,
      p[k],
      k == 'importance' ? '重要条件' : '紧急条件',
      window: k == 'urgency',
    );
    if (next != null && mounted) setState(() => p[k] = next);
  }

  Future<void> _mode() async {
    final change = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(axes ? '改用四档映射？' : '改用重要和紧急条件？'),
        content: const Text('将替换当前判断条件，保留指定象限的例外。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('切换'),
          ),
        ],
      ),
    );
    if (change != true || !mounted) return;
    final next = axes ? MatrixRules.priority : MatrixRules.classic;
    setState(() {
      final original = {
        'id': p['id'],
        'name': p['name'],
        'exceptions': exceptions,
      };
      p
        ..clear()
        ..addAll(matrixClone(next))
        ..addAll(original);
    });
  }

  Future<void> _exception([int? index]) async {
    final old = index == null ? null : exceptions[index];
    final g = await _editGroup(
      context,
      old?['when'] ?? matrixGroup([]),
      '匹配这些任务',
    );
    if (g == null || !mounted) return;
    final zone = await showChoiceSheet<String>(
      context,
      title: '指定象限',
      selected: old?['quadrant'] ?? '',
      choices: {for (final q in MatrixQuadrant.values) q.name: q.label},
    );
    if (!mounted || zone == null) return;
    final row = {
      'id': old?['id'] ?? const Uuid().v4(),
      'enabled': old?['enabled'] ?? true,
      'when': g,
      'quadrant': zone,
    };
    setState(() {
      if (index == null) {
        exceptions.add(row);
      } else {
        exceptions[index] = row;
      }
    });
  }

  void _move(int i, int to) {
    setState(() {
      final item = exceptions.removeAt(i);
      exceptions.insert(to, item);
    });
  }

  Widget _exceptionTile(int i, MatrixCatalog catalog) {
    final e = exceptions[i];
    final earlier = exceptions
        .take(i)
        .where(
          (a) =>
              a['enabled'] &&
              matrixCanonical(a['when']) == matrixCanonical(e['when']),
        )
        .firstOrNull;
    final hint = earlier == null || !e['enabled']
        ? ''
        : earlier['quadrant'] == e['quadrant']
        ? ' · 已被上方相同条件覆盖'
        : ' · 与上方条件冲突，按上方象限归类';
    return Material(
      key: ValueKey(e['id']),
      color: QhPalette.of(context).surface,
      child: ListTile(
        leading: ReorderableDragStartListener(
          index: i,
          child: const Icon(Symbols.drag_handle_rounded),
        ),
        title: Text(
          '${i + 1}. ${MatrixQuadrant.values.byName(e['quadrant']).label}${e['enabled'] ? '' : '（已暂停）'}',
        ),
        subtitle: Text('${catalog.groupLabel(e['when'])}$hint'),
        onTap: () => _exception(i),
        trailing: PopupMenuButton<String>(
          tooltip: '例外操作',
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'toggle',
              child: Text(e['enabled'] ? '暂停' : '启用'),
            ),
            if (i > 0) const PopupMenuItem(value: 'up', child: Text('上移')),
            if (i + 1 < exceptions.length)
              const PopupMenuItem(value: 'down', child: Text('下移')),
            const PopupMenuItem(value: 'copy', child: Text('复制')),
            const PopupMenuItem(value: 'remove', child: Text('删除')),
          ],
          onSelected: (v) {
            switch (v) {
              case 'up':
                _move(i, i - 1);
              case 'down':
                _move(i, i + 1);
              case 'toggle':
                setState(() => e['enabled'] = !e['enabled']);
              case 'remove':
                setState(() => exceptions.removeAt(i));
              case 'copy':
                setState(
                  () => exceptions.insert(
                    i + 1,
                    matrixClone(e)..['id'] = const Uuid().v4(),
                  ),
                );
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(matrixCatalogProvider);
    final evaluator = MatrixEvaluator(
      p,
      catalog,
      ref.watch(matrixTodayProvider),
    );
    return PopScope<_Saved>(
      canPop: !changed,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (await _discard(context) && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: QhPalette.of(context).canvas,
        appBar: AppBar(title: const Text('编辑方案')),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(QhSpacing.md),
            child: OverflowBar(
              spacing: QhSpacing.sm,
              children: [
                if (!used)
                  TextButton(
                    onPressed: () => _preview(false),
                    child: const Text('仅保存'),
                  ),
                FilledButton(
                  onPressed: () => _preview(true),
                  child: const Text('预览变化'),
                ),
              ],
            ),
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: QhSpacing.md),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
                child: TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: '方案名称'),
                  onChanged: (v) => setState(() => p['name'] = v),
                ),
              ),
              const _Heading('判断方式'),
              QhSectionCard(
                children: [
                  ListTile(
                    title: Text(axes ? '重要与紧急' : '按优先级映射'),
                    trailing: const Icon(Symbols.swap_horiz_rounded),
                    onTap: _mode,
                  ),
                  if (axes)
                    for (final key in ['importance', 'urgency'])
                      ListTile(
                        title: Text(key == 'importance' ? '重要条件' : '紧急条件'),
                        subtitle: Text(catalog.groupLabel(p[key])),
                        trailing: const Icon(Symbols.chevron_right_rounded),
                        onTap: () => _group(key),
                      )
                  else
                    for (final priority in TaskPriority.values.reversed)
                      ListTile(
                        title: Text('${priority.label}优先级'),
                        subtitle: Text(
                          MatrixQuadrant.values
                              .byName(p['mapping'][priority.wireValue])
                              .label,
                        ),
                        onTap: () async {
                          final zone = await showChoiceSheet(
                            context,
                            title: '指定象限',
                            selected:
                                p['mapping'][priority.wireValue] as String,
                            choices: {
                              for (final q in MatrixQuadrant.values)
                                q.name: q.label,
                            },
                          );
                          if (mounted && zone != null) {
                            setState(
                              () => p['mapping'][priority.wireValue] = zone,
                            );
                          }
                        },
                      ),
                  for (final w in evaluator.warnings) ListTile(title: Text(w)),
                ],
              ),
              const _Heading('指定象限的例外 · 从上到下优先匹配'),
              if (exceptions.isNotEmpty)
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: exceptions.length,
                  itemBuilder: (_, i) => _exceptionTile(i, catalog),
                  onReorderItem: _move,
                ),
              ListTile(
                leading: const Icon(Symbols.add_rounded),
                title: const Text('添加例外'),
                onTap: () => _exception(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

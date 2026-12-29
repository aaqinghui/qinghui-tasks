// Condition sheets edit local copies only. Empty groups become "never" only
// on explicit selection. Multi-tag matching retains each owning project and
// cannot silently turn a missing exclusion into a permissive filter.
part of 'matrix_rules_page.dart';

Future<RuleJson?> _editGroup(
  BuildContext context,
  RuleJson seed,
  String title, {
  bool window = false,
  bool limited = false,
}) => Navigator.push<RuleJson>(
  context,
  MaterialPageRoute(builder: (_) => _GroupEditor(seed, title, window, limited)),
);

class _GroupEditor extends ConsumerStatefulWidget {
  const _GroupEditor(this.seed, this.title, this.window, this.limited);
  final RuleJson seed;
  final String title;
  final bool window, limited;
  @override
  ConsumerState<_GroupEditor> createState() => _GroupState();
}

class _GroupState extends ConsumerState<_GroupEditor> {
  late final g = matrixClone(widget.seed);
  Future<void> _condition(String key, [int? i]) async {
    final items = g[key] as List;
    final RuleJson? old = i == null ? null : items[i];
    final types = <String, String>{
      'priority': '优先级',
      'tag': '标签',
      'category': '分类',
      'project': '清单',
      'pinned': '置顶',
      'span': '排期跨度',
      if (!widget.limited) 'date': '日期',
      if (widget.window &&
          key == 'include' &&
          (old?['type'] == 'window' ||
              !items.any((v) => v['type'] == 'window')))
        'window': '紧急窗口与长短期',
    };
    final k =
        old?['type'] as String? ??
        await showChoiceSheet<String>(
          context,
          title: '选择条件',
          selected: '',
          choices: types,
        );
    if (!mounted || k == null) return;
    final next = await Navigator.push<RuleJson>(
      context,
      MaterialPageRoute(builder: (_) => _AtomEditor(k, types[k]!, old)),
    );
    if (!mounted || next == null) return;
    setState(() {
      if (i == null) {
        items.add(next);
      } else {
        items[i] = next;
      }
      if (g['match'] == 'never') g['match'] = 'any';
    });
  }

  void _done() {
    if (g['match'] == 'never') {
      Navigator.pop(context, matrixGroup([], match: 'never'));
      return;
    }
    if ((g['include'] as List).isEmpty) {
      showQhMessage(ScaffoldMessenger.of(context), '请选择条件或明确选择都不满足');
      return;
    }
    Navigator.pop(context, g);
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(matrixCatalogProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [TextButton(onPressed: _done, child: const Text('完成'))],
      ),
      body: SafeArea(
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.all(QhSpacing.md),
              child: Wrap(
                spacing: QhSpacing.xs,
                children: [
                  for (final entry in const {
                    'any': '满足任一',
                    'all': '全部满足',
                    'never': '都不满足',
                  }.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: g['match'] == entry.key,
                      onSelected: (_) => setState(() => g['match'] = entry.key),
                    ),
                ],
              ),
            ),
            for (final k in ['include', 'exclude'])
              if (k == 'include' || g['match'] != 'never') ...[
                if (k == 'exclude') const _Heading('排除任一'),
                if (g['match'] != 'never')
                  for (int i = 0; i < (g[k] as List).length; i++)
                    ListTile(
                      title: Text(c.describe(g[k][i])),
                      subtitle: g[k][i]['long'] == null
                          ? null
                          : Text(
                              '长期 · ${c.groupLabel(g[k][i]['long']['when'])}',
                            ),
                      trailing: IconButton(
                        tooltip: '移除条件',
                        icon: const Icon(Symbols.remove_circle_outline_rounded),
                        onPressed: () =>
                            setState(() => (g[k] as List).removeAt(i)),
                      ),
                      onTap: () => _condition(k, i),
                    ),
                ListTile(
                  leading: const Icon(Symbols.add_rounded),
                  title: Text(k == 'include' ? '添加条件' : '添加排除条件'),
                  onTap: () => _condition(k),
                ),
              ],
          ],
        ),
      ),
    );
  }
}

class _AtomEditor extends ConsumerStatefulWidget {
  const _AtomEditor(this.type, this.title, this.initial);
  final String type, title;
  final RuleJson? initial;
  @override
  ConsumerState<_AtomEditor> createState() => _AtomState();
}

class _AtomState extends ConsumerState<_AtomEditor> {
  String get type => widget.type;
  late final RuleJson data = widget.initial == null
      ? _default()
      : matrixClone(widget.initial!);
  String query = '';
  RuleJson _default() => {
    'type': type,
    ...switch (type) {
      'pinned' => {'value': true},
      'span' => {'op': 'gte', 'days': 7},
      'window' => {'source': 'deadlineFirst', 'days': 1, 'overdue': true},
      'date' => {'source': 'deadlineFirst', 'op': 'today'},
      'tag' => {'match': 'any', 'refs': []},
      'priority' => {'values': []},
      _ => {'ids': []},
    },
  };
  final form = GlobalKey<FormState>();
  String get field => type == 'tag'
      ? 'refs'
      : type == 'priority'
      ? 'values'
      : 'ids';
  bool get multiple =>
      ['priority', 'category', 'tag', 'project'].contains(type);
  void _done() {
    if (!form.currentState!.validate()) return;
    if (multiple) {
      final items = data[field] as List;
      if (items.isEmpty || items.length > 64) {
        showQhMessage(ScaffoldMessenger.of(context), '请选择 1–64 项');
        return;
      }
      if (type == 'tag' &&
          data['match'] == 'all' &&
          items.map((v) => v['projectId']).toSet().length > 1) {
        showQhMessage(ScaffoldMessenger.of(context), '不同清单的标签只能选择满足任一');
        return;
      }
      if (!ref.read(matrixCatalogProvider).valid(data)) {
        showQhMessage(ScaffoldMessenger.of(context), '关联项已失效，请移除后重选');
        return;
      }
    }
    if (type == 'date' &&
        data['op'] == 'range' &&
        data['fromDays'] > data['toDays']) {
      showQhMessage(ScaffoldMessenger.of(context), '结束日不能早于开始日');
      return;
    }
    Navigator.pop(context, data);
  }

  Widget _select(String label, String key, Map<String, String> options) =>
      ListTile(
        title: Text(label),
        subtitle: Text(options[data[key]] ?? ''),
        trailing: const Icon(Symbols.expand_more_rounded),
        onTap: () async {
          final value = await showChoiceSheet<String>(
            context,
            title: label,
            selected: data[key],
            choices: options,
          );
          if (value != null && mounted) {
            setState(() {
              data[key] = value;
              if (type == 'date' && key == 'op') {
                if (value == 'range') {
                  data['fromDays'] ??= 0;
                  data['toDays'] ??= 3;
                } else {
                  data.remove('fromDays');
                  data.remove('toDays');
                }
              }
            });
          }
        },
      );
  Widget _number(
    RuleJson target,
    String key,
    String label, {
    int min = 0,
    int max = 365,
  }) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: QhSpacing.md,
      vertical: QhSpacing.sm,
    ),
    child: TextFormField(
      key: ValueKey(label),
      initialValue: target[key].toString(),
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label, suffixText: '天'),
      onChanged: (v) => target[key] = int.tryParse(v.trim()),
      validator: (v) {
        final n = int.tryParse(v?.trim() ?? '');
        return n == null || n < min || n > max ? '请输入 $min–$max 天' : null;
      },
    ),
  );
  Future<void> _long() async {
    final g = await _editGroup(
      context,
      data['long']?['when'] ?? matrixGroup([]),
      '哪些任务算长期',
      limited: true,
    );
    if (g == null || !mounted) return;
    setState(
      () => data['long'] = {'when': g, 'days': data['long']?['days'] ?? 7},
    );
  }

  Widget _options(MatrixCatalog c) {
    final store = ref.watch(taskControllerProvider);
    final chosen = data[field] as List;
    final options = <Object, String>{
      if (type == 'priority')
        for (final p in TaskPriority.values.reversed)
          p.wireValue: '${p.label}优先级',
      if (type == 'category')
        for (final v in store.categories) v.id: '${v.icon} ${v.name}',
      if (type == 'project')
        for (final v in store.projects) v.id: v.name,
      if (type == 'tag')
        for (final v in c.tags.values)
          if (c.projects.contains(v.projectId))
            {'projectId': v.projectId, 'tagId': v.id}:
                '#${v.name} · ${store.project(v.projectId).name}',
    };
    final keys = options.keys.map(matrixCanonical).toSet();
    for (final v in chosen) {
      if (!keys.contains(matrixCanonical(v))) options[v] = '已失效，点此移除';
    }
    final list = options.entries
        .where((e) => e.value.toLowerCase().contains(query))
        .toList();
    return Column(
      children: [
        if (type == 'tag')
          _select('标签关系', 'match', {'any': '满足任一', 'all': '全部满足'}),
        if (options.length > 8 || query.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(QhSpacing.md),
            child: TextField(
              decoration: InputDecoration(
                hintText: '搜索${widget.title}',
                prefixIcon: const Icon(Symbols.search_rounded),
              ),
              onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
            ),
          ),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.all(QhSpacing.lg),
            child: Text(query.isEmpty ? '暂无可用${widget.title}' : '没有找到结果'),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) {
              final e = list[i];
              final idx = chosen.indexWhere(
                (v) => matrixCanonical(v) == matrixCanonical(e.key),
              );
              return CheckboxListTile(
                title: Text(e.value),
                value: idx >= 0,
                onChanged: (_) => setState(() {
                  if (idx < 0) {
                    chosen.add(e.key);
                  } else {
                    chosen.removeAt(idx);
                  }
                }),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(matrixCatalogProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [TextButton(onPressed: _done, child: const Text('完成'))],
      ),
      body: SafeArea(
        child: Form(
          key: form,
          child: multiple
              ? _options(catalog)
              : ListView(
                  children: [
                    if (type == 'pinned')
                      SwitchListTile(
                        title: Text(data['value'] ? '已置顶' : '未置顶'),
                        value: data['value'],
                        onChanged: (v) => setState(() => data['value'] = v),
                      ),
                    if (type == 'span') ...[
                      _select('含开始日和结束日', 'op', {'gte': '至少', 'lte': '至多'}),
                      _number(data, 'days', '排期跨度', min: 1, max: 3650),
                    ],
                    if (type == 'date' || type == 'window')
                      _select('日期依据', 'source', matrixDateSources),
                    if (type == 'date') ...[
                      _select('日期范围', 'op', {
                        'today': '今天',
                        'overdue': '已过期',
                        'missing': '无可用日期',
                        'range': '今天起的日期范围',
                      }),
                      if (data['op'] == 'range') ...[
                        _number(data, 'fromDays', '从今天起第几天（今天为 0）'),
                        _number(data, 'toDays', '到第几天（含当天）'),
                      ],
                    ],
                    if (type == 'window') ...[
                      _number(data, 'days', '提前天数（0 表示当天）'),
                      SwitchListTile(
                        title: const Text('已过期也算紧急'),
                        value: data['overdue'],
                        onChanged: (v) => setState(() => data['overdue'] = v),
                      ),
                      ListTile(
                        title: const Text('长期任务'),
                        subtitle: Text(
                          data['long'] == null
                              ? '与普通任务相同'
                              : catalog.groupLabel(data['long']['when']),
                        ),
                        onTap: _long,
                        trailing: data['long'] == null
                            ? const Icon(Symbols.chevron_right_rounded)
                            : IconButton(
                                tooltip: '移除长期条件',
                                onPressed: () =>
                                    setState(() => data.remove('long')),
                                icon: const Icon(Symbols.close_rounded),
                              ),
                      ),
                      if (data['long'] != null)
                        _number(data['long'], 'days', '长期任务提前天数'),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

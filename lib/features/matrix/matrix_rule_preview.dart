// Revalidate against SQLite on the final real-day button, not just the
// Riverpod snapshot used when the editor opened. Never send UI closures
// into the isolate that expands recurring tasks.
part of 'matrix_rules_page.dart';

Future<MatrixDiff> _compare(
  List<Task> tasks,
  MatrixEvaluator a,
  MatrixEvaluator b,
  Set<String>? visible,
) {
  MatrixDiff run() => MatrixDiff.compare(
    tasks,
    a,
    b,
    visible: visible == null ? null : (task) => visible.contains(task.id),
  );
  if (tasks.length > 400 ||
      tasks.where((t) => t.repeats).take(20).length >= 20) {
    return Isolate.run(run);
  }
  return Future.value(run());
}

class _Preview extends ConsumerStatefulWidget {
  const _Preview({
    required this.origin,
    required this.candidate,
    required this.action,
    this.visible,
    this.restore = false,
    this.previewId,
    this.readOnly = false,
    this.initialDay,
  });
  final DateTime? initialDay;
  final MatrixState origin;
  final MatrixRules candidate;
  final String action;
  final String? previewId;
  final bool restore, readOnly;
  final MatrixScope? visible;
  @override
  ConsumerState<_Preview> createState() => _PreviewState();
}

class _PreviewState extends ConsumerState<_Preview> {
  late final scope = ref.read(taskRepositoryProvider).ledger.lease;
  DateTime day = dateOnly(DateTime.now());
  int generation = 0, revision = 0;
  MatrixDiff? result;
  String? error;
  Set<String> warnings = {};
  bool saving = false, showAll = false;
  MatrixQuadrant? from, to;
  int limit = 50;
  bool get simulated => day != dateOnly(DateTime.now());
  @override
  void initState() {
    super.initState();
    day = widget.initialDay ?? day;
    _refresh();
  }

  Future<void> _refresh() async {
    final token = ++generation;
    limit = 50;
    setState(() {
      result = null;
      error = null;
    });
    try {
      final repo = ref.read(taskRepositoryProvider);
      if (scope != repo.ledger.lease ||
          repo.matrix.read().revision != widget.origin.revision) {
        throw const FormatException('方案或数据空间已变，请返回后重新选择');
      }
      revision = repo.ledger.revision;
      final all = repo.listActive();
      final catalog = MatrixCatalog.from(
        repo.listProjects(),
        repo.listCategories(),
        repo.listTags(),
      );
      final a = MatrixEvaluator(widget.origin.rules.active, catalog, day);
      final b = MatrixEvaluator(
        widget.candidate.profile(widget.previewId ?? widget.candidate.activeId),
        catalog,
        day,
      );
      warnings = b.warnings;
      final ids = widget.visible == null
          ? null
          : {
              for (final root in all)
                if (matrixDisplayTask(root, day) case final t?)
                  if (widget.visible!(t)) t.id,
            };
      final diff = await _compare(all, a, b, ids);
      if (mounted && generation == token) {
        if (repo.ledger.revision != revision || repo.ledger.lease != scope) {
          setState(() => error = '数据已改变，请重新试算');
        } else {
          setState(() => result = diff);
        }
      }
    } on Exception catch (e) {
      if (mounted && generation == token) {
        setState(() => error = e is FormatException ? e.message : '试算失败，请重试');
      }
    }
  }

  void _save() {
    if (widget.readOnly || saving || result == null) return;
    final repo = ref.read(taskRepositoryProvider);
    final diff = result!;
    if (simulated ||
        revision != repo.ledger.revision ||
        repo.ledger.lease != scope) {
      day = dateOnly(DateTime.now());
      _refresh();
      showQhMessage(ScaffoldMessenger.of(context), '已按最新数据重新试算，请再次确认');
      return;
    }
    setState(() => saving = true);
    try {
      final next = repo.matrix.save(
        widget.candidate,
        expected: widget.origin.revision,
        inputRevision: revision,
        restore: widget.restore,
      );
      ref.invalidate(matrixStateProvider);
      if (!widget.restore && !MediaQuery.disableAnimationsOf(context)) {
        unawaited(HapticFeedback.lightImpact());
      }
      final message = widget.previewId != null
          ? '已保存备用方案，0 条任务换格'
          : '已应用 ${widget.candidate.active['name']} · ${diff.moves.length} 条换格${diff.visibleTotal == diff.before.reduce((a, b) => a + b) ? '' : '，当前可见 ${diff.visibleMoved} 条'}';
      Navigator.pop<_Saved>(context, (revision: next, message: message));
    } on Exception catch (e) {
      setState(() {
        saving = false;
        error = e is FormatException ? e.message : '未能保存，草稿已保留';
      });
    }
  }

  Future<void> _date() async {
    final d = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
      helpText: '模拟日期',
    );
    if (d != null && mounted) {
      day = d;
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final diff = result;
    final active = widget.candidate.profile(
      widget.previewId ?? widget.candidate.activeId,
    );
    final previous = widget.origin.rules.active;
    final catalog = ref.watch(matrixCatalogProvider);
    final moves =
        diff?.orderedMoves
            .where(
              (m) =>
                  (showAll || m.visible) &&
                  (from == null || m.from == from) &&
                  (to == null || m.to == to),
            )
            .toList() ??
        [];
    final ids = {for (final p in widget.candidate.profiles) p['id']};
    final removed = widget.origin.rules.profiles
        .where((p) => !ids.contains(p['id']))
        .map((p) => p['name'])
        .join('、');
    String summary(RuleJson p) => p['mode'] == 'axes'
        ? '重要 · ${catalog.groupLabel(p['importance'])}\n紧急 · ${catalog.groupLabel(p['urgency'])}'
        : [
            for (final v in TaskPriority.values.reversed)
              '${v.label} → ${MatrixQuadrant.values.byName(p['mapping'][v.wireValue]).label}',
          ].join('，');
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.previewId != null ? '如果使用此方案' : '预览变化'),
        leading: const BackButton(),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(QhSpacing.sm),
          child: OverflowBar(
            spacing: QhSpacing.sm,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(widget.readOnly ? '关闭' : '取消'),
              ),
              if (error != null)
                FilledButton(onPressed: _refresh, child: const Text('重新试算'))
              else if (!widget.readOnly)
                FilledButton(
                  onPressed: diff == null || saving ? null : _save,
                  child: Text(simulated ? '回到今天核对' : widget.action),
                ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.only(bottom: QhSpacing.lg),
          itemCount: 1 + (moves.length > limit ? limit + 1 : moves.length),
          itemBuilder: (context, i) {
            if (i > limit) {
              return TextButton(
                onPressed: () => setState(() => limit += 50),
                child: Text('加载更多（剩余 ${moves.length - limit} 条）'),
              );
            }
            if (i > 0) {
              final m = moves[i - 1];
              return ListTile(
                title: Text(m.task.title),
                subtitle: Text('${m.from.label} → ${m.to.label}'),
                onTap: () {
                  final reason = MatrixEvaluator(
                    active,
                    catalog,
                    day,
                  ).decide(m.task).reason;
                  showDialog<void>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      scrollable: true,
                      title: Text(m.task.title),
                      content: Text(reason),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('关闭'),
                        ),
                      ],
                    ),
                  );
                },
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  title: Text('${previous['name']} → ${active['name']}'),
                  subtitle: Text(summary(active)),
                ),
                if (active['exceptions'].isNotEmpty)
                  ExpansionTile(
                    title: Text('指定象限的例外 · ${active['exceptions'].length}'),
                    children: [
                      for (final e in active['exceptions'])
                        ListTile(
                          title: Text(
                            '${e['enabled'] ? '' : '已暂停 · '}${MatrixQuadrant.values.byName(e['quadrant']).label}',
                          ),
                          subtitle: Text(catalog.groupLabel(e['when'])),
                        ),
                    ],
                  ),
                if (removed.isNotEmpty) ListTile(title: Text('将移除 · $removed')),
                if (widget.restore)
                  ListTile(
                    title: const Text('将恢复整套方案'),
                    subtitle: Text(
                      widget.candidate.profiles.map((p) => p['name']).join('、'),
                    ),
                  ),
                for (final w in warnings)
                  ListTile(
                    leading: const Icon(Symbols.warning_rounded),
                    title: Text(w),
                  ),
                ListTile(
                  leading: const Icon(Symbols.event_rounded),
                  title: Text('${simulated ? '模拟' : '今天'} · ${isoDate(day)}'),
                  onTap: widget.readOnly ? null : _date,
                  trailing: simulated && !widget.readOnly
                      ? TextButton(
                          onPressed: () {
                            day = dateOnly(DateTime.now());
                            _refresh();
                          },
                          child: const Text('今天'),
                        )
                      : null,
                ),
                if (error != null)
                  ListTile(title: Text(error!))
                else if (diff == null)
                  const LinearProgressIndicator()
                else ...[
                  ListTile(
                    title: Text(
                      diff.visibleTotal == 0 && diff.before.every((v) => v == 0)
                          ? '当前没有待办'
                          : '全部 ${diff.before.reduce((a, b) => a + b)} 条中 ${diff.moves.length} 条换格，当前范围 ${diff.visibleTotal} 条中 ${diff.visibleMoved} 条换格',
                    ),
                    subtitle: diff.overlaps > 0
                        ? Text('${diff.overlaps} 条命中多条例外，按第一条归类')
                        : null,
                  ),
                  for (final q in MatrixQuadrant.values)
                    ListTile(
                      dense: true,
                      title: Text(q.label),
                      trailing: Text(
                        '${diff.before[q.index]} → ${diff.after[q.index]}',
                      ),
                      selected: q == to,
                      onTap: () => setState(() => to = to == q ? null : q),
                    ),
                  if (diff.moves.isNotEmpty)
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: () async {
                            final choice = await showChoiceSheet<int>(
                              context,
                              title: '原象限',
                              selected: from?.index ?? -1,
                              choices: {
                                -1: '所有来源',
                                for (final q in MatrixQuadrant.values)
                                  q.index: q.label,
                              },
                            );
                            if (mounted && choice != null) {
                              setState(
                                () => from = choice < 0
                                    ? null
                                    : MatrixQuadrant.values[choice],
                              );
                            }
                          },
                          child: Text(from?.label ?? '所有来源'),
                        ),
                        if (to != null)
                          TextButton(
                            onPressed: () => setState(() => to = null),
                            child: const Text('清除目标'),
                          ),
                        if (diff.visibleMoved != diff.moves.length)
                          TextButton(
                            onPressed: () => setState(() => showAll = !showAll),
                            child: Text(showAll ? '只看当前范围' : '查看全部变化'),
                          ),
                      ],
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

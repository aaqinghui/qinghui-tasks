// Management never depends on a visible daily group. Deleted records can
// be restored independently of task trash. Confirmation sheets pop before
// dispatching a durable command so cancellation has no side effects.
part of 'habit_page.dart';

Future<void> _actions(
  BuildContext c,
  WidgetRef ref,
  HabitProjector p,
  DateTime date, [
  List<HabitProjector>? group,
  int index = 0,
  ValueChanged<HabitProjector>? onCreated,
]) async {
  final h = p.habit;
  final d = p.day(date);
  final session = _HabitSession(ref.read(habitRepositoryProvider));
  final order = group == null ? null : _HabitOrder(session, date, group);
  final deleted = p.state == HabitState.deleted;
  final actions = <String, String>{
    if (!deleted) ...{
      if (group != null) 'detail': '当日明细',
      if (group != null &&
          d.planned &&
          !d.rest &&
          !d.future &&
          d.amount == 0 &&
          !d.conflict)
        'exempt': d.skipped ? '取消跳过' : '跳过这一天',
      if (group != null && index > 0) 'up': '上移',
      if (group != null && index + 1 < group.length) 'down': '下移',
      if (p.state != HabitState.ended) 'edit': '编辑习惯',
      'copy': '复制为新习惯',
      if (p.state == HabitState.active) 'pause': '暂停',
      if (p.state == HabitState.paused) 'resume': '继续习惯',
      if (p.state == HabitState.ended) 'renew': '续期',
      if (p.state == HabitState.archived)
        'unarchive': '恢复归档'
      else
        'archive': '归档',
      'delete': '删除',
    } else
      'restore': '恢复习惯',
  };
  final action = await showModalBottomSheet<String>(
    context: c,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(h.name),
              subtitle: Text(
                '${h.period.label} · ${d.rule.frequency}${group == null ? '' : ' · ${d.day}'}',
              ),
            ),
            for (final e in actions.entries) ...[
              if (e.key == 'detail') _heading(ctx, '所选日 · ${d.day}'),
              if (e.key ==
                  actions.keys.firstWhere(
                    (k) => k != 'detail' && k != 'exempt',
                  ))
                _heading(ctx, '整个习惯 · ${session.today}'),
              ListTile(
                title: Text(
                  e.value,
                  style: TextStyle(
                    color: e.key == 'delete'
                        ? Theme.of(ctx).colorScheme.error
                        : null,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, e.key),
              ),
            ],
          ],
        ),
      ),
    ),
  );
  if (action == null || !c.mounted) return;
  if (!session.accepts(c, ref, p, date, sameDay: true)) return;
  switch (action) {
    case 'up':
    case 'down':
      _write(
        c,
        ref,
        (r) => order!.move(r, index, index + (action == 'up' ? -1 : 1)),
      );
      return;
    case 'detail':
      await _daySheet(c, p, date);
      return;
    case 'exempt':
      _write(c, ref, (r) {
        final fresh = session.verify(r, p, date);
        requireHabit(
          fresh.days[d.day]?.stamp == p.days[d.day]?.stamp &&
              fresh.day(date).amount == 0,
          '记录已变化，请重新查看',
        );
        r.setSkipped(h.id, d.day, !d.skipped);
      });
      return;
    case 'edit':
    case 'copy':
      final id = await _page<String>(
        c,
        HabitEditor(existing: p, duplicate: action == 'copy'),
      );
      if (c.mounted && id != null && action == 'copy') {
        final r = ref.read(habitRepositoryProvider);
        if (identical(session.repo, r) &&
            session.lease == r.ledger.lease &&
            r.find('habit', id) != null) {
          final created = r.one(id, date: r.clock(), notes: false);
          if (onCreated != null) {
            onCreated(created);
          } else {
            _showCreated(c, created);
          }
        }
      }
      return;
  }
  if (!c.mounted) return;
  String? until;
  if (action == 'pause' || action == 'renew') {
    final choice = await showDialog<bool>(
      context: c,
      builder: (ctx) => SimpleDialog(
        title: Text(action == 'pause' ? '暂停至' : '续期至'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(action == 'pause' ? '手动恢复' : '长期坚持'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action == 'pause' ? '选择恢复日' : '选择结束日'),
          ),
        ],
      ),
    );
    if (choice == null || !c.mounted) return;
    if (choice) {
      final now = dateOnly(session.repo.clock()), min = addCalendarDays(now, 1);
      final picked = await _pick(
        c,
        min,
        minimum: (today) => addCalendarDays(today, 1),
        title: action == 'pause' ? '恢复日期' : '续期结束日期',
      );
      if (picked?.day == null || !c.mounted) return;
      until = isoDate(picked!.day!);
    }
  }
  if (!c.mounted) return;
  if (action == 'delete') {
    final full = ref.read(habitRepositoryProvider).one(h.id);
    final count =
        full.entries.values.fold<int>(0, (n, l) => n + l.length) +
        full.days.values.where((v) => activeChecks(v.value).isNotEmpty).length;
    final notes = full.notes.values
        .where((v) => v.value['cleared'] == false)
        .length;
    if (!await _confirm(
      c,
      '删除「${h.name}」？',
      '$count 条打卡和 $notes 篇日志将移至习惯的最近删除，停止提醒并从统计中隐藏。',
      '删除',
    )) {
      return;
    }
  }
  if (!c.mounted) return;
  if (action == 'restore' || action == 'unarchive') {
    final resulting = action == 'restore' && h.archived != null
        ? '已归档'
        : h.end != null && h.end!.compareTo(p.today) < 0
        ? '已结束'
        : p.resting(p.today, reason: 'pause')
        ? '暂停中'
        : h.start.compareTo(p.today) > 0
        ? '未开始'
        : '进行中';
    if (!await _confirm(c, '恢复「${h.name}」？', '恢复后状态为$resulting', '恢复')) return;
  }
  if (!c.mounted) return;
  if (!_write(c, ref, (r) {
    session.verify(r, p, date, sameDay: true);
    requireHabit(until == null || until.compareTo(r.today) > 0, '日期已变化，请重新选择');
    r.lifecycle(h.id, action, until: until, stamp: h.fact.stamp);
  })) {
    return;
  }
  final updated = ref.read(habitRepositoryProvider).find('habit', h.id)!;
  final messenger = ScaffoldMessenger.of(c);
  if (action == 'delete') {
    final commands = ref.read(habitRevisionProvider.notifier);
    showQhMessage(
      messenger,
      '已移至习惯的最近删除',
      actionLabel: '撤销',
      onAction: () {
        try {
          commands.run((r) {
            session.check(r);
            r.lifecycle(h.id, 'restore', stamp: updated.stamp);
          });
        } catch (_) {
          if (messenger.mounted) showQhMessage(messenger, '状态已变化，请从管理页核对');
        }
      },
    );
  } else {
    final repo = ref.read(habitRepositoryProvider);
    final state = repo.one(h.id, date: repo.clock(), notes: false).state;
    final destination = switch (state) {
      HabitState.active => '进行中',
      HabitState.paused => '暂停中',
      HabitState.archived => '已归档',
      HabitState.future => '未开始',
      HabitState.deleted => '最近删除',
      HabitState.ended => '已结束',
    };
    final result = switch (action) {
      'archive' => '已归档',
      'restore' || 'unarchive' || 'resume' => '已恢复为$destination',
      'renew' => until == null ? '已续期为长期坚持' : '已续期至 $until',
      'pause' => until == null ? '已暂停，手动恢复' : '已暂停，$until 恢复',
      _ => destination,
    };
    showQhMessage(
      messenger,
      '「${h.name}」$result',
      actionLabel: '查看习惯',
      onAction: () {
        if (c.mounted) _page(c, HabitDetail(id: h.id, date: date));
      },
    );
  }
}

class HabitManagement extends ConsumerStatefulWidget {
  const HabitManagement({super.key});
  @override
  ConsumerState<HabitManagement> createState() => _ManagementState();
}

class _ManagementState extends ConsumerState<HabitManagement> {
  HabitState? selected;
  @override
  Widget build(BuildContext context) {
    final now = dateOnly(ref.watch(habitRepositoryProvider).clock());
    final all = ref.watch(habitRangeProvider((now, now)));
    const titles = {
      null: '全部',
      HabitState.paused: '暂停中',
      HabitState.archived: '已归档',
      HabitState.ended: '已结束',
      HabitState.deleted: '最近删除',
    };
    final rows = all
        .where(
          (p) => selected == null
              ? p.state != HabitState.deleted
              : p.state == selected,
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('管理习惯')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: QhSpacing.md),
          children: [
            const QhSectionCard(
              children: [
                HabitVisibilitySwitch(calendar: false),
                HabitVisibilitySwitch(calendar: true),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(QhSpacing.md),
              child: _HabitChoices<HabitState?>(
                values: titles.keys.toList(),
                selected: selected,
                label: (s) => titles[s]!,
                change: (s) => setState(() => selected = s),
                track: false,
              ),
            ),
            if (rows.isEmpty)
              Column(
                children: [
                  Text(
                    selected == null ? '这里还没有习惯' : '${titles[selected]}中暂无习惯',
                  ),
                  if (selected != null)
                    TextButton(
                      onPressed: () => setState(() => selected = null),
                      child: const Text('查看全部'),
                    )
                  else
                    FilledButton(
                      onPressed: () async {
                        final id = await _page<String>(
                          context,
                          const HabitEditor(),
                        );
                        if (!context.mounted || id == null) return;
                        final repo = ref.read(habitRepositoryProvider);
                        if (repo.find('habit', id) != null) {
                          _showCreated(context, repo.one(id));
                        }
                      },
                      child: const Text('新建习惯'),
                    ),
                ],
              )
            else
              QhSectionCard(
                children: [
                  for (final p in rows)
                    ListTile(
                      leading: Icon(
                        _icons[p.habit.icon],
                        color: _colors(context)[p.habit.color],
                      ),
                      title: Text(p.habit.name),
                      subtitle: Text(
                        '${titles[p.state] ?? (p.state == HabitState.future ? '未开始' : '进行中')} · ${p.habit.period.label} · ${p.habit.start}',
                      ),
                      onTap: () => p.state == HabitState.deleted
                          ? _actions(context, ref, p, now)
                          : _page(
                              context,
                              HabitDetail(id: p.habit.id, date: now),
                            ),
                      trailing: IconButton(
                        tooltip: '管理${p.habit.name}',
                        icon: const Icon(Icons.more_horiz),
                        onPressed: () => _actions(context, ref, p, now),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

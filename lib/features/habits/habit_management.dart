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
]) async {
  final h = p.habit;
  final d = p.day(date);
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
                '${h.period.label} · ${d.rule.frequency} · ${h.start}',
              ),
            ),
            for (final e in actions.entries)
              ListTile(
                title: Text(e.value),
                onTap: () => Navigator.pop(ctx, e.key),
              ),
          ],
        ),
      ),
    ),
  );
  if (action == null || !c.mounted) return;
  switch (action) {
    case 'up':
    case 'down':
      _move(c, ref, group!, index, index + (action == 'up' ? -1 : 1));
      return;
    case 'detail':
      await _daySheet(c, p, date);
      return;
    case 'exempt':
      _write(c, ref, (r) => r.setSkipped(h.id, d.day, !d.skipped));
      return;
    case 'edit':
    case 'copy':
      final id = await _page<String>(
        c,
        HabitEditor(existing: p, duplicate: action == 'copy'),
      );
      if (c.mounted && id != null && action == 'copy') {
        showQhMessage(
          ScaffoldMessenger.of(c),
          '已创建新习惯',
          actionLabel: '查看',
          onAction: () {
            if (c.mounted) _page(c, HabitDetail(id: id, date: date));
          },
        );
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
      final min = addCalendarDays(dateOnly(DateTime.now()), 1);
      final picked = await _pick(c, min, min: min);
      if (picked == null || !c.mounted) return;
      until = isoDate(picked);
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
  if (!_write(
    c,
    ref,
    (r) => r.lifecycle(h.id, action, until: until, stamp: h.fact.stamp),
  )) {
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
          commands.run(
            (r) => r.lifecycle(h.id, 'restore', stamp: updated.stamp),
          );
        } catch (_) {
          if (messenger.mounted) showQhMessage(messenger, '状态已变化，请从管理页核对');
        }
      },
    );
  } else {
    showQhMessage(
      messenger,
      '已更新「${h.name}」',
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
    final now = dateOnly(DateTime.now());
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
              child: Wrap(
                spacing: QhSpacing.xs,
                children: [
                  for (final item in titles.entries)
                    ChoiceChip(
                      label: Text(item.value),
                      selected: selected == item.key,
                      onSelected: (_) => setState(() => selected = item.key),
                    ),
                ],
              ),
            ),
            if (rows.isEmpty)
              const Center(child: Text('这里还没有习惯'))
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

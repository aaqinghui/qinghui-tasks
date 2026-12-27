// Form state is private until a single Save command succeeds.
// Options that affect past accounting are immutable after creation.
// Templates create independent habits and never request permission on selection.
part of 'habit_page.dart';

const _presets = [
  HabitDraft(name: '早起', period: HabitPeriod.morning, icon: 1, color: 2),
  HabitDraft(
    name: '阅读',
    kind: HabitKind.minutes,
    target: 30,
    step: 10,
    icon: 2,
  ),
  HabitDraft(name: '喝水', kind: HabitKind.quantity, target: 8, icon: 3),
  HabitDraft(name: '跑步', quota: 3, icon: 4, color: 1),
  HabitDraft(
    name: '背单词',
    kind: HabitKind.quantity,
    unit: '个',
    target: 20,
    step: 5,
    icon: 5,
    color: 3,
  ),
  HabitDraft(
    name: '冥想',
    kind: HabitKind.minutes,
    target: 10,
    step: 5,
    icon: 6,
    color: 1,
  ),
];

class HabitEditor extends ConsumerStatefulWidget {
  const HabitEditor({
    super.key,
    this.existing,
    this.preset,
    this.duplicate = false,
  });
  final HabitProjector? existing;
  final HabitDraft? preset;
  final bool duplicate;
  @override
  ConsumerState<HabitEditor> createState() => _HabitEditorState();
}

class _HabitEditorState extends ConsumerState<HabitEditor> {
  final name = TextEditingController(),
      target = TextEditingController(),
      step = TextEditingController(),
      unit = TextEditingController();
  late HabitKind kind;
  late HabitPeriod period;
  late HabitMode mode;
  late int mask, quota, icon, color;
  late DateTime start;
  DateTime? end;
  late bool journal;
  late List<int> reminders;
  bool changed = false, leaving = false, saving = false;
  bool get editing => widget.existing != null && !widget.duplicate;
  late final String dataset;
  @override
  void initState() {
    super.initState();
    dataset = ref.read(habitRepositoryProvider).ledger.lease.dataset;
    final p = widget.existing;
    if (p != null) {
      final h = p.habit;
      final r = p.rules.first;
      fill(
        HabitDraft(
          name: h.name,
          unit: h.unit,
          kind: h.kind,
          target: r.target,
          step: h.step,
          quota: r.quota,
          mask: r.mask,
          period: h.period,
          color: h.color,
          icon: h.icon,
          journal: h.journal,
          start: editing ? h.start : null,
          end: editing ? h.end : null,
          reminders: editing ? h.reminders : [],
        ),
      );
    } else {
      fill(widget.preset ?? const HabitDraft(name: ''));
    }
  }

  void fill(HabitDraft draft) {
    name.text = draft.name;
    unit.text = draft.unit;
    target.text = '${draft.target}';
    step.text = '${draft.step}';
    period = draft.period;
    kind = draft.kind;
    icon = draft.icon;
    color = draft.color;
    quota = draft.quota == 0 ? 3 : draft.quota;
    mask = draft.mask == 0 ? 31 : draft.mask;
    mode = draft.quota > 0
        ? HabitMode.weekQuota
        : draft.mask > 0
        ? HabitMode.weekdays
        : HabitMode.daily;
    start = parseIsoDate(draft.start) ?? dateOnly(DateTime.now());
    end = parseIsoDate(draft.end);
    journal = draft.journal;
    reminders = [...draft.reminders];
  }

  @override
  void dispose() {
    for (final field in [name, unit, target, step]) {
      field.dispose();
    }
    super.dispose();
  }

  void update(VoidCallback action) => setState(() {
    action();
    changed = true;
  });
  Future<void> leave() async {
    if (changed && !await _confirm(context, '放弃修改？', '尚未保存本次编辑。', '放弃')) return;
    if (mounted) {
      setState(() => leaving = true);
      Navigator.pop(context);
    }
  }

  HabitDraft draft() => HabitDraft(
    name: name.text,
    kind: kind,
    period: period,
    unit: unit.text,
    step: kind == HabitKind.check ? 1 : int.tryParse(step.text) ?? 0,
    target: kind == HabitKind.check ? 1 : int.tryParse(target.text) ?? 0,
    mask: mode == HabitMode.weekdays ? mask : 0,
    quota: mode == HabitMode.weekQuota ? quota : 0,
    start: isoDate(start),
    end: end == null ? null : isoDate(end!),
    journal: journal,
    reminders: reminders,
    color: color,
    icon: icon,
  );
  Future<void> save() async {
    if (saving) return;
    saving = true;
    try {
      final r = ref.read(habitRepositoryProvider);
      final value = draft();
      if (mode == HabitMode.weekdays && mask == 0) {
        showQhMessage(ScaffoldMessenger.of(context), '请至少选择一天');
        return;
      }
      final old = widget.existing;
      if (r
          .rows('habit')
          .any(
            (f) =>
                f.value['name'] == value.name.trim() &&
                (!editing || f.id != old!.habit.id),
          )) {
        if (!await _confirm(
          context,
          '已有同名习惯',
          '仍要保存「${value.name}」吗？',
          '继续保存',
        )) {
          return;
        }
      }
      if (!mounted) return;
      late String id;
      if (_write(context, ref, (repo) {
        requireHabit(dataset == repo.ledger.lease.dataset, '数据空间已切换，请重新打开');
        if (editing) {
          id = old!.habit.id;
          repo.edit(
            id,
            value,
            stamp: old.habit.fact.stamp,
            planStamp: old.rules.first.fact.stamp,
          );
        } else {
          id = repo.create(value);
        }
      })) {
        if (value.reminders.isNotEmpty &&
            (!editing || old!.habit.reminders.isEmpty)) {
          ref.read(habitRevisionProvider.notifier).requestReminderPermission =
              true;
        }
        leaving = true;
        Navigator.of(context).pop(id);
      }
    } finally {
      saving = false;
    }
  }

  Widget field(
    String label,
    TextEditingController controller, {
    bool numeric = false,
    bool focus = false,
  }) => TextField(
    controller: controller,
    decoration: InputDecoration(labelText: label),
    autofocus: focus,
    onChanged: (_) => update(() {}),
    keyboardType: numeric ? TextInputType.number : TextInputType.text,
  );
  Widget options<T>(
    List<T> values,
    T selected,
    String Function(T) label,
    ValueChanged<T> onChange,
  ) => Wrap(
    spacing: QhSpacing.xs,
    children: [
      for (final item in values)
        ChoiceChip(
          label: Text(label(item)),
          selected: selected == item,
          onSelected: (_) => update(() => onChange(item)),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final p = widget.existing;
    final current = editing ? p!.rule(p.today) : null;
    final now = dateOnly(DateTime.now());
    final effective = start.isAfter(now)
        ? start
        : mode == HabitMode.weekQuota || current?.weekly == true
        ? addCalendarDays(habitMonday(now), 7)
        : addCalendarDays(now, 1);
    final d = draft();
    final planChanges =
        current != null &&
        (current.target != d.target ||
            current.mask != d.mask ||
            current.quota != d.quota);
    return PopScope(
      canPop: !changed || leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? '编辑习惯' : '新建习惯'),
          actions: [TextButton(onPressed: save, child: const Text('保存'))],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(QhSpacing.md),
            children: [
              field('习惯名称', name, focus: !editing && name.text.isEmpty),
              if (!editing)
                Wrap(
                  spacing: QhSpacing.xs,
                  children: [
                    for (final t in _presets)
                      ActionChip(
                        label: Text(t.name),
                        onPressed: () => update(() => fill(t)),
                      ),
                  ],
                ),
              _heading(context, '目标'),
              if (!editing)
                options(HabitKind.values, kind, (k) => k.label, (k) {
                  kind = k;
                  target.text = '1';
                  step.text = '1';
                  unit.text = k.unit;
                })
              else
                Text('${kind.label} · ${p!.habit.unit}'),
              if (kind != HabitKind.check) ...[
                if (kind == HabitKind.quantity && !editing) field('单位', unit),
                field(
                  '每天目标（${kind == HabitKind.quantity ? unit.text : kind.unit}）',
                  target,
                  numeric: true,
                ),
                field('快捷增加', step, numeric: true),
              ],
              _heading(context, '频率'),
              options(
                HabitMode.values,
                mode,
                (m) => ['每天', '指定星期', '每周任选'][m.index],
                (m) => mode = m,
              ),
              if (mode == HabitMode.weekdays)
                Wrap(
                  spacing: QhSpacing.xxs,
                  children: [
                    for (int i = 0; i < 7; i++)
                      FilterChip(
                        label: Text('周${'一二三四五六日'[i]}'),
                        selected: mask & (1 << i) != 0,
                        onSelected: (_) => update(() => mask ^= 1 << i),
                      ),
                  ],
                ),
              if (mode == HabitMode.weekQuota) ...[
                options(
                  [1, 2, 3, 4, 5, 6, 7],
                  quota,
                  (n) => '$n 天',
                  (n) => quota = n,
                ),
                if (kind != HabitKind.check)
                  Text(
                    '每天达到 ${target.text} ${kind == HabitKind.quantity ? unit.text : kind.unit} 算 1 天',
                  ),
              ],
              if (planChanges)
                ListTile(
                  title: Text('${isoDate(effective)} 起生效'),
                  subtitle: Text(
                    '${current.frequency} · ${current.target} → ${HabitRule.from(HabitFact('rule', '', '', '', d.rule)).frequency} · ${d.target}',
                  ),
                ),
              if (editing && p!.pending != null && !start.isAfter(now))
                TextButton(
                  onPressed: () => update(() {
                    final r = p.rule(p.today);
                    mode = r.mode;
                    mask = r.mask == 0 ? 31 : r.mask;
                    quota = r.quota == 0 ? 3 : r.quota;
                    target.text = '${r.target}';
                  }),
                  child: const Text('撤回待生效调整'),
                ),
              _heading(context, '时间段'),
              options(
                HabitPeriod.values,
                period,
                (e) => e.label,
                (v) => period = v,
              ),
              ListTile(
                title: const Text('开始日期'),
                subtitle: Text(isoDate(start)),
                enabled: !editing,
                onTap: () async {
                  final n = await _pick(context, start);
                  if (mounted && n != null) update(() => start = n);
                },
              ),
              ListTile(
                title: const Text('结束日期'),
                subtitle: Text(end == null ? '长期坚持' : isoDate(end!)),
                trailing: end == null
                    ? null
                    : IconButton(
                        tooltip: '清除结束日',
                        onPressed: () => update(() => end = null),
                        icon: const Icon(Icons.clear),
                      ),
                onTap: () async {
                  final min = editing && start.isBefore(now) ? now : start;
                  final n = await _pick(
                    context,
                    end != null && !end!.isBefore(min) ? end! : min,
                    min: min,
                  );
                  if (mounted && n != null) update(() => end = n);
                },
              ),
              ListTile(
                title: const Text('添加提醒'),
                leading: const Icon(Icons.notifications_outlined),
                enabled: reminders.length < 32,
                onTap: () async {
                  final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay.now(),
                  );
                  if (t != null && mounted) {
                    final n = t.hour * 60 + t.minute;
                    if (!reminders.contains(n)) {
                      update(() {
                        reminders.add(n);
                        reminders.sort();
                      });
                    }
                  }
                },
              ),
              Wrap(
                spacing: QhSpacing.xs,
                children: [
                  for (final t in reminders)
                    InputChip(
                      label: Text(formatWallTime(t)),
                      onDeleted: () => update(() => reminders.remove(t)),
                    ),
                ],
              ),
              SwitchListTile(
                title: const Text('打卡日志快捷入口'),
                value: journal,
                onChanged: (v) => update(() => journal = v),
              ),
              _heading(context, '图标和颜色'),
              Wrap(
                children: [
                  for (int i = 0; i < _icons.length; i++)
                    IconButton.filledTonal(
                      tooltip: '图标 ${i + 1}',
                      isSelected: i == icon,
                      onPressed: () => update(() => icon = i),
                      icon: Icon(
                        _icons[i],
                        color: i == icon ? _colors(context)[color] : null,
                      ),
                    ),
                ],
              ),
              Wrap(
                children: [
                  for (int i = 0; i < 5; i++)
                    IconButton(
                      tooltip: '颜色 ${i + 1}',
                      onPressed: () => update(() => color = i),
                      icon: Icon(
                        color == i ? Icons.check_circle : Icons.circle,
                        color: _colors(context)[i],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: QhSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }
}

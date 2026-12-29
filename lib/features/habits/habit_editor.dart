// Form state is private until a single Save command succeeds.
// Options that affect past accounting are immutable after creation.
// Templates create independent habits and never request permission on selection.
part of 'habit_page.dart';

// Never strip a sign or decimal separator and accidentally commit a different quantity.
int? _positiveInput(String text) => RegExp(r'^[0-9]+$').hasMatch(text.trim())
    ? int.tryParse(text.trim())
    : null;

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
  bool leaving = false, saving = false;
  bool get editing => widget.existing != null && !widget.duplicate;
  late final _HabitSession session;
  late final String baseline;
  @override
  void initState() {
    super.initState();
    session = _HabitSession(ref.read(habitRepositoryProvider));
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
    baseline = fingerprint;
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
    start = parseIsoDate(draft.start) ?? dateOnly(session.repo.clock());
    end = parseIsoDate(draft.end);
    journal = draft.journal;
    reminders = [...draft.reminders];
  }

  @override
  void dispose() {
    for (final node in focus.values) {
      node.dispose();
    }
    for (final field in [name, unit, target, step]) {
      field.dispose();
    }
    super.dispose();
  }

  String get fingerprint => jsonEncode([
    name.text,
    kind.index,
    period.index,
    mode.index,
    if (mode == HabitMode.weekdays) mask,
    if (mode == HabitMode.weekQuota) quota,
    if (kind != HabitKind.check) ...[target.text, step.text],
    if (kind == HabitKind.quantity) unit.text,
    icon,
    color,
    isoDate(start),
    if (end != null) isoDate(end!),
    journal,
    reminders,
  ]);
  bool get changed => fingerprint != baseline;
  final cache = <HabitKind, (String, String, String)>{};
  int generation = 0;
  final errors = <String, String>{};
  final focus = {
    for (final k in ['name', 'unit', 'target', 'step', 'mode', 'dates'])
      k: FocusNode(debugLabel: 'habit-$k'),
  };
  final anchors = {
    for (final k in ['name', 'goal', 'mode', 'dates']) k: GlobalKey(),
  };
  void update(VoidCallback action) {
    if (saving) return;
    setState(() {
      generation++;
      errors.clear();
      action();
    });
  }

  void selectKind(HabitKind next) {
    if (kind == next) return;
    FocusManager.instance.primaryFocus?.unfocus();
    update(() {
      cache[kind] = (target.text, step.text, unit.text);
      kind = next;
      final last = cache[next] ?? ('1', '1', next.unit);
      target.text = last.$1;
      step.text = last.$2;
      unit.text = last.$3;
    });
  }

  void template(HabitDraft t) {
    final previous = draft(), saved = Map.of(cache);
    final raw = (
      name.text,
      unit.text,
      target.text,
      step.text,
      mode,
      mask,
      quota,
    );
    FocusManager.instance.primaryFocus?.unfocus();
    update(() {
      fill(t);
      cache.clear();
      start = parseIsoDate(previous.start)!;
      end = parseIsoDate(previous.end);
      journal = previous.journal;
      reminders = [...previous.reminders];
    });
    final token = generation;
    showQhMessage(
      ScaffoldMessenger.of(context),
      '已填入「${t.name}」',
      actionLabel: '撤销',
      onAction: () {
        if (!mounted ||
            generation != token ||
            saving ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        update(() {
          fill(previous);
          cache
            ..clear()
            ..addAll(saved);
          name.text = raw.$1;
          unit.text = raw.$2;
          target.text = raw.$3;
          step.text = raw.$4;
          mode = raw.$5;
          mask = raw.$6;
          quota = raw.$7;
        });
      },
    );
  }

  Future<void> leave() async {
    if (saving) return;
    if (changed &&
        !await _confirm(context, '放弃修改？', '尚未保存本次编辑。', '放弃', cancel: '继续编辑')) {
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    setState(() => leaving = true);
    Navigator.pop(context);
  }

  HabitDraft draft() => HabitDraft(
    name: name.text,
    kind: kind,
    period: period,
    unit: unit.text,
    step: kind == HabitKind.check ? 1 : _positiveInput(step.text) ?? 0,
    target: kind == HabitKind.check ? 1 : _positiveInput(target.text) ?? 0,
    mask: mode == HabitMode.weekdays ? mask : 0,
    quota: mode == HabitMode.weekQuota ? quota : 0,
    start: isoDate(start),
    end: end == null ? null : isoDate(end!),
    journal: journal,
    reminders: [...reminders],
    icon: icon,
    color: color,
  );
  bool validate(HabitDraft d) {
    errors.clear();
    final n = d.name.trim(), u = d.unit.trim();
    if (n.isEmpty || n.characters.length > 60 || utf8.encode(n).length > 1024) {
      errors['name'] = '习惯名称应为 1–60 个字符，最多 1024 字节';
    }
    if (kind == HabitKind.quantity &&
        (u.isEmpty ||
            u.characters.length > 12 ||
            utf8.encode(u).length > 128)) {
      errors['goal'] = '请填写 1–12 个字符的单位，最多 128 字节';
    } else if (!habitAmount(d.target) || !habitAmount(d.step)) {
      errors['goal'] =
          '${!habitAmount(d.target) ? '每日目标' : '快捷增加'}应为 1 到 999,999 的整数';
    }
    if (mode == HabitMode.weekdays && mask == 0) errors['mode'] = '请至少选择一天';
    if (end != null && end!.isBefore(start)) errors['dates'] = '结束日期不能早于开始日期';
    if (errors.isEmpty) return true;
    setState(() {});
    final first = errors.keys.first;
    final field = first != 'goal'
        ? first
        : kind == HabitKind.quantity &&
              (u.isEmpty ||
                  u.characters.length > 12 ||
                  utf8.encode(u).length > 128)
        ? 'unit'
        : !habitAmount(d.target)
        ? 'target'
        : 'step';
    final key = anchors[first]!;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && key.currentContext != null && errors.containsKey(first)) {
        final node = focus[field]!;
        node.requestFocus();
        Scrollable.ensureVisible(
          node.context ?? key.currentContext!,
          alignment: .35,
        );
      }
    });
    return false;
  }

  Future<void> save() async {
    if (saving) return;
    final d = draft(), old = widget.existing;
    if (!validate(d)) return;
    final r = ref.read(habitRepositoryProvider);
    final openedDay = r.today;
    if (!identical(r, session.repo) || session.lease != r.ledger.lease) {
      showQhMessage(ScaffoldMessenger.of(context), '数据空间或同步目标已变化，请重新打开');
      return;
    }
    generation++;
    setState(() => saving = true);
    try {
      if (editing &&
          old != null &&
          openedDay != old.today &&
          old.pending == null) {
        final rule = old.rule(old.today);
        final now = parseIsoDate(openedDay)!;
        final affected =
            d.target != rule.target ||
            d.mask != rule.mask ||
            d.quota != rule.quota;
        final effective = start.isAfter(now)
            ? start
            : rule.weekly || d.quota > 0
            ? addCalendarDays(habitMonday(now), 7)
            : addCalendarDays(now, 1);
        if (affected &&
            !await _confirm(
              context,
              '日期已变化',
              '新规则将于 ${isoDate(effective)} 起生效，仍要保存吗？',
              '继续保存',
            )) {
          return;
        }
        if (!mounted) return;
      }
      if (r
          .rows('habit')
          .any(
            (f) =>
                f.value['name'] == d.name.trim() &&
                (!editing || f.id != old!.habit.id),
          )) {
        if (!await _confirm(
          context,
          '已有同名习惯',
          '${d.name.trim()} · ${d.target} ${kind == HabitKind.quantity ? d.unit : kind.unit} · ${period.label}，仍要保存吗？',
          '继续保存',
        )) {
          return;
        }
      }
      if (!mounted) return;
      late String id;
      if (_write(context, ref, (repo) {
        session.check(repo);
        requireHabit(openedDay == repo.today, '日期已变化，请核对后再保存');
        if (old != null) {
          final fresh = session.verify(repo, old, parseIsoDate(repo.today)!);
          final nowRule = fresh.rule(repo.today), before = old.rule(old.today);
          requireHabit(
            !editing ||
                before.fact.stamp == nowRule.fact.stamp &&
                    old.pending?.fact.stamp == fresh.pending?.fact.stamp,
            '原目标 ${before.target} 已改为 ${nowRule.target}，${nowRule.fact.day} 起生效。请重新打开核对',
          );
        }
        if (editing) {
          id = old!.habit.id;
          repo.edit(
            id,
            d,
            stamp: old.habit.fact.stamp,
            planStamp: old.rules.first.fact.stamp,
          );
        } else {
          id = repo.create(d);
        }
      })) {
        if (d.reminders.isNotEmpty &&
            (!editing || old!.habit.reminders.isEmpty)) {
          ref.read(habitRevisionProvider.notifier).requestReminderPermission =
              true;
        }
        leaving = true;
        ScaffoldMessenger.of(context).removeCurrentSnackBar();
        Navigator.of(context).pop(id);
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> appearance() async {
    var draftIcon = icon, draftColor = color;
    final choice = await showModalBottomSheet<(int, int)>(
      isScrollControlled: true,
      useSafeArea: true,
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, redraw) {
          final colors = _colors(c);
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(QhSpacing.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '图标和颜色',
                          style: Theme.of(c).textTheme.titleMedium,
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            Navigator.pop(c, (draftIcon, draftColor)),
                        child: const Text('完成'),
                      ),
                    ],
                  ),
                  Wrap(
                    children: [
                      for (int i = 0; i < _icons.length; i++)
                        IconButton(
                          tooltip: const [
                            '打卡',
                            '太阳',
                            '书本',
                            '水滴',
                            '跑步',
                            '单词',
                            '冥想',
                            '月亮',
                            '音乐',
                            '爱心',
                          ][i],
                          isSelected: i == draftIcon,
                          style: IconButton.styleFrom(
                            backgroundColor: i == draftIcon
                                ? QhPalette.of(c).primarySoft
                                : null,
                          ),
                          onPressed: () => redraw(() => draftIcon = i),
                          icon: Icon(
                            _icons[i],
                            color: i == draftIcon ? colors[draftColor] : null,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: QhSpacing.sm),
                  Wrap(
                    children: [
                      for (int i = 0; i < colors.length; i++)
                        IconButton(
                          tooltip: const ['主题色', '绿色', '琥珀', '紫色', '红色'][i],
                          isSelected: i == draftColor,
                          onPressed: () => redraw(() => draftColor = i),
                          icon: Icon(
                            i == draftColor ? Icons.check_circle : Icons.circle,
                            color: colors[i],
                          ),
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
    if (mounted && choice != null) {
      update(() {
        icon = choice.$1;
        color = choice.$2;
      });
    }
  }

  Future<void> dates(bool finish) async {
    final now = dateOnly(session.repo.clock());
    final min = finish
        ? (editing && start.isBefore(now) ? now : start)
        : _firstDay;
    final result = await _pick(
      context,
      finish ? (end ?? min) : start,
      title: finish ? '结束日期' : '开始日期',
      minimum: finish
          ? (today) => editing && start.isBefore(today) ? today : start
          : null,
      clear: finish,
    );
    if (!mounted || result == null) return;
    update(() {
      if (finish) {
        if (editing &&
            result.day != null &&
            result.day!.isBefore(dateOnly(session.repo.clock()))) {
          errors['dates'] = '日期已变化，请重新选择结束日期';
          return;
        }
        end = result.day;
      } else {
        start = result.day!;
      }
      if (end?.isBefore(start) == true) errors['dates'] = '结束日期不能早于开始日期';
    });
  }

  Future<void> remind() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(session.repo.clock()),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: w!,
      ),
    );
    if (!mounted || t == null) return;
    final minute = t.hour * 60 + t.minute;
    if (reminders.contains(minute)) {
      showQhMessage(ScaffoldMessenger.of(context), '已添加该提醒时间');
      return;
    }
    update(() {
      reminders
        ..add(minute)
        ..sort();
    });
  }

  Widget block(String key, List<Widget> items, {String? title}) => Padding(
    key: anchors[key],
    padding: const EdgeInsets.only(top: QhSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: QhSpacing.xs),
        ],
        AnimatedSize(
          duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context)
                ? 0
                : QhMotionMs.standardMs,
          ),
          alignment: Alignment.topCenter,
          curve: Curves.easeInOut,
          child: QhSectionCard(
            margin: EdgeInsets.zero,
            showDividers: false,
            children: [
              Padding(
                padding: const EdgeInsets.all(QhSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...items,
                    if (errors.containsKey(key))
                      Semantics(
                        liveRegion: true,
                        child: Padding(
                          padding: const EdgeInsets.all(QhSpacing.xs),
                          child: Text(
                            errors[key]!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  Widget chips(bool multi) {
    final p = QhPalette.of(context);
    return LayoutBuilder(
      builder: (c, b) {
        final minWidth = math.max(
          QhControl.minTouch,
          MediaQuery.textScalerOf(c).scale(15) + QhSpacing.md,
        );
        final columns = b.maxWidth >= minWidth * 7
            ? 7
            : b.maxWidth >= minWidth * 4
            ? 4
            : 3;
        return Wrap(
          alignment: WrapAlignment.center,
          children: [
            for (var i = 0; i < 7; i++)
              Builder(
                builder: (c) {
                  final on = multi ? mask & (1 << i) != 0 : quota == i + 1;
                  final label = multi ? '一二三四五六日'[i] : '${i + 1}';
                  return SizedBox(
                    width: b.maxWidth / columns,
                    child: Semantics(
                      selected: on,
                      inMutuallyExclusiveGroup: !multi,
                      child: Tooltip(
                        message: multi ? '周$label' : '每周 $label 天',
                        child: TextButton(
                          focusNode: multi && i == 0 ? focus['mode'] : null,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            backgroundColor: on ? p.primarySoft : null,
                            foregroundColor: on ? p.primary : p.ink,
                          ),
                          onPressed: () => update(() {
                            if (multi) {
                              mask ^= 1 << i;
                              if (mask == 0) errors['mode'] = '请至少选择一天';
                            } else {
                              quota = i + 1;
                            }
                          }),
                          child: Text(
                            label,
                            style: TextStyle(
                              fontWeight: on
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(habitRevisionProvider);
    final now = dateOnly(session.repo.clock());
    final p = widget.existing;
    final current = editing ? p!.rule(p.today) : null;
    final d = draft();
    final actualUnit = kind == HabitKind.quantity ? unit.text : kind.unit;
    final effective = start.isAfter(now)
        ? start
        : mode == HabitMode.weekQuota || current?.weekly == true
        ? addCalendarDays(habitMonday(now), 7)
        : addCalendarDays(now, 1);
    final planChanges =
        current != null &&
        (current.target != d.target ||
            current.mask != d.mask ||
            current.quota != d.quota);
    final palette = QhPalette.of(context);
    final noMatch =
        end != null &&
        mode == HabitMode.weekdays &&
        mask != 0 &&
        !List.generate(7, (i) => addCalendarDays(start, i)).any(
          (day) => !day.isAfter(end!) && mask & (1 << (day.weekday - 1)) != 0,
        );
    return PopScope(
      canPop: (!changed && !saving) || leaving,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? '编辑习惯' : '新建习惯'),
          actions: [
            TextButton(
              onPressed: saving ? null : save,
              child: const Text('保存'),
            ),
          ],
        ),
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: saving,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                0,
                QhSpacing.md,
                QhSpacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  block('name', [
                    Row(
                      children: [
                        IconButton.filledTonal(
                          tooltip: '图标和颜色',
                          onPressed: appearance,
                          icon: Icon(
                            _icons[icon],
                            color: _colors(context)[color],
                          ),
                        ),
                        const SizedBox(width: QhSpacing.xs),
                        Expanded(
                          child: TextField(
                            key: const ValueKey('habit-name'),
                            focusNode: focus['name'],
                            controller: name,
                            autofocus: !editing && name.text.isEmpty,
                            onChanged: (_) => update(() {}),
                            style: Theme.of(context).textTheme.titleMedium,
                            decoration: const InputDecoration(
                              hintText: '习惯名称',
                              contentPadding: EdgeInsets.symmetric(
                                vertical: QhSpacing.sm,
                              ),
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (!editing) ...[const Divider(), _Templates(template)],
                  ]),
                  block('goal', [
                    if (!editing)
                      _HabitChoices(
                        values: HabitKind.values,
                        selected: kind,
                        label: (k) => k.label,
                        change: selectKind,
                      )
                    else
                      Text('${kind.label} · $actualUnit'),
                    if (kind != HabitKind.check) ...[
                      if (kind == HabitKind.quantity && !editing)
                        TextField(
                          key: const ValueKey('habit-unit'),
                          focusNode: focus['unit'],
                          controller: unit,
                          onChanged: (_) => update(() {}),
                          textAlign: TextAlign.end,
                          decoration: const InputDecoration(
                            prefix: Text('计量单位'),
                            hintText: '单位',
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                          ),
                        ),
                      _AmountField(
                        '每日目标',
                        'habit-target',
                        focus['target']!,
                        target,
                        actualUnit,
                        () => update(() {}),
                      ),
                      const Divider(height: 1),
                      _AmountField(
                        '快捷增加',
                        'habit-step',
                        focus['step']!,
                        step,
                        actualUnit,
                        () => update(() {}),
                      ),
                    ],
                  ], title: '目标'),
                  block('mode', [
                    _HabitChoices(
                      values: HabitMode.values,
                      selected: mode,
                      label: (m) => ['每天', '指定星期', '每周任选'][m.index],
                      change: (m) => update(() => mode = m),
                    ),
                    if (mode != HabitMode.daily) ...[
                      const SizedBox(height: QhSpacing.xs),
                      chips(mode == HabitMode.weekdays),
                    ],
                    if (mode == HabitMode.weekQuota)
                      Text(
                        '每周任选 $quota 天${kind == HabitKind.check ? '' : '，每天达到 ${target.text} $actualUnit 算 1 天'}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: palette.mutedStrong,
                        ),
                      ),
                    if (planChanges &&
                        habitAmount(d.target) &&
                        (mode != HabitMode.weekdays || mask != 0))
                      ListTile(
                        title: Text('${isoDate(effective)} 起生效'),
                        subtitle: Text(
                          '${current.frequency} · ${current.target} $actualUnit → ${HabitRule.from(HabitFact('rule', '', '', '', d.rule)).frequency} · ${d.target} $actualUnit',
                        ),
                      ),
                    if (editing &&
                        p!.pending != null &&
                        !start.isAfter(now) &&
                        planChanges)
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
                  ], title: '频率'),
                  block('period', [
                    _HabitChoices(
                      values: HabitPeriod.values,
                      selected: period,
                      label: (e) => e.label,
                      change: (v) => update(() => period = v),
                    ),
                  ], title: '时间段'),
                  block('dates', [
                    _DateLine(
                      '开始日期',
                      start == now ? '今天' : _label(start, now),
                      Icons.calendar_today_outlined,
                      editing ? null : () => dates(false),
                    ),
                    const Divider(height: 1),
                    _DateLine(
                      '结束日期',
                      end == null ? '长期坚持' : _label(end!, now),
                      Icons.event_outlined,
                      () => dates(true),
                      focusNode: focus['dates'],
                    ),
                    if (noMatch) const Text('这段时间没有计划日，请核对星期和起止日期'),
                    if (!editing && start.isBefore(now))
                      Text(
                        '从 ${isoDate(start)} 起计入历史计划',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                  ]),
                  block('extra', [
                    _DateLine(
                      '添加提醒',
                      reminders.isEmpty ? '未设置' : '${reminders.length} 个提醒',
                      Icons.notifications_outlined,
                      reminders.length < 32 ? remind : null,
                    ),
                    if (reminders.isNotEmpty)
                      Wrap(
                        spacing: QhSpacing.xs,
                        runSpacing: QhSpacing.xxs,
                        children: [
                          for (final t in reminders)
                            InputChip(
                              label: Text(formatWallTime(t)),
                              onDeleted: () =>
                                  update(() => reminders.remove(t)),
                            ),
                        ],
                      ),
                    const Divider(height: 1),
                    QhSwitchTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: QhSpacing.xs,
                      ),
                      title: const Text('打卡日志快捷入口'),
                      value: journal,
                      onChanged: (v) => update(() => journal = v),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DateLine extends StatelessWidget {
  const _DateLine(
    this.title,
    this.value,
    this.icon,
    this.tap, {
    this.focusNode,
  });
  final FocusNode? focusNode;
  final String title, value;
  final IconData icon;
  final VoidCallback? tap;
  @override
  Widget build(BuildContext context) {
    final p = QhPalette.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: QhSpacing.xs),
      enabled: tap != null,
      focusNode: focusNode,
      onTap: tap,
      leading: Icon(icon, size: QhSpacing.lg),
      title: Wrap(
        spacing: QhSpacing.xs,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(title),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.mutedStrong),
          ),
        ],
      ),
      trailing: tap == null ? null : const Icon(Icons.chevron_right),
    );
  }
}

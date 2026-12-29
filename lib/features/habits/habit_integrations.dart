// These read models are deliberately separate from task counts and actions.
// The task empty-state check must see the same rows as the compact card.
// Week/month/year ratios use completed periods and drill down to dated facts.
part of 'habit_page.dart';

class HabitVisibilitySwitch extends ConsumerWidget {
  const HabitVisibilitySwitch({super.key, required this.calendar});
  final bool calendar;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = calendar ? 'calendarVisible' : 'todayVisible';
    return QhSwitchTile(
      title: Text(calendar ? '在日历显示习惯' : '在今天显示习惯'),
      value: ref.watch(habitSettingProvider(key)),
      onChanged: (v) => _write(context, ref, (r) => r.setPreference(key, v)),
    );
  }
}

List<HabitProjector> habitSectionRows(
  WidgetRef ref,
  DateTime date, {
  bool calendar = false,
}) {
  if (!ref.watch(
    habitSettingProvider(calendar ? 'calendarVisible' : 'todayVisible'),
  )) {
    return [];
  }
  final day = dateOnly(date);
  return visibleHabits(
    ref.watch(habitRangeProvider((day, day))),
    day,
    calendar: calendar,
  );
}

Set<String> markedHabitDays(WidgetRef ref, List<DateTime> dates) {
  if (dates.isEmpty || !ref.watch(habitSettingProvider('calendarVisible'))) {
    return {};
  }
  final rows = ref.watch(habitRangeProvider((dates.first, dates.last)));
  return {
    for (final day in dates)
      if (visibleHabits(rows, day, calendar: true).isNotEmpty) isoDate(day),
  };
}

class HabitSection extends ConsumerWidget {
  const HabitSection({
    super.key,
    required this.rows,
    required this.date,
    this.calendar = false,
  });
  final List<HabitProjector> rows;
  final DateTime date;
  final bool calendar;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collapsed =
        !calendar && ref.watch(habitSettingProvider('todayCollapsed'));
    final list = [
      ListTile(
        title: Text(calendar ? '习惯' : '今日习惯'),
        onTap: () =>
            _page(context, HabitPage(initialDate: calendar ? date : null)),
        trailing: calendar
            ? null
            : IconButton(
                tooltip: collapsed ? '展开习惯' : '折叠习惯',
                onPressed: () => _write(
                  context,
                  ref,
                  (r) => r.setPreference('todayCollapsed', !collapsed),
                ),
                icon: Icon(collapsed ? Icons.expand_more : Icons.expand_less),
              ),
      ),
      if (!calendar) _summary(rows, date),
      if (!collapsed) ...[
        for (final p in rows.take(calendar ? rows.length : 3))
          _tile(context, ref, p, date, calendar: calendar),
        if (!calendar && rows.length > 3)
          TextButton(
            onPressed: () => context.push('/habits'),
            child: Text('查看全部 ${rows.length} 项'),
          ),
      ],
    ];
    return calendar ? Column(children: list) : QhSectionCard(children: list);
  }
}

class HabitReview extends ConsumerWidget {
  const HabitReview({
    super.key,
    required this.first,
    required this.end,
    this.month = false,
  });
  final DateTime first, end;
  final bool month;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref
        .watch(habitRangeProvider((first, end)))
        .where(
          (p) =>
              p.habit.deleted == null &&
              p.habit.start.compareTo(isoDate(end)) <= 0 &&
              (p.habit.end == null ||
                  p.habit.end!.compareTo(isoDate(first)) >= 0 ||
                  p.stats(first, end).weekCount > 0),
        );
    if (rows.isEmpty) return const SizedBox.shrink();
    final total = _total(rows.map((p) => p.stats(first, end)));
    return QhSectionCard(
      margin: const EdgeInsets.only(bottom: QhSpacing.sm),
      children: [
        ListTile(
          title: const Text('习惯回顾'),
          subtitle: _rateText(total),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _page(
            context,
            HabitStatsPage(date: first, initialPeriod: month ? 1 : 0),
          ),
        ),
      ],
    );
  }
}

HabitStats _total(Iterable<HabitStats> values) {
  final result = HabitStats();
  for (final v in values) {
    result.hasDays |= v.hasDays;
    result.hasWeeks |= v.hasWeeks;
    result.upcoming |= v.upcoming;
    result.futurePeriod |= v.futurePeriod;
    result.exemptWeek |= v.exemptWeek;
    result.daySuccess += v.daySuccess;
    result.dayCount += v.dayCount;
    result.weekSuccess += v.weekSuccess;
    result.weekCount += v.weekCount;
  }
  return result;
}

class HabitStatsPage extends ConsumerStatefulWidget {
  const HabitStatsPage({
    super.key,
    required this.date,
    this.id,
    this.initialPeriod = 0,
  });
  final int initialPeriod;
  final DateTime date;
  final String? id;
  @override
  ConsumerState<HabitStatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<HabitStatsPage> {
  late int period = widget.initialPeriod;
  late DateTime selected = widget.date;
  HabitReportQuery get query =>
      (selected: selected, period: period, owner: widget.id);
  DateTime start(int delta) => habitPeriodStart(query, delta);
  @override
  Widget build(BuildContext context) {
    final first = start(0), last = addCalendarDays(start(1), -1);
    final data = ref.watch(habitReportProvider(query));
    final rows = data.asData?.value ?? const <HabitReport>[];
    final stats = {for (final row in rows) row: row.periods.last};
    final total = _total(stats.values);
    return Scaffold(
      appBar: AppBar(title: const Text('习惯统计')),
      body: SafeArea(
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
              child: _HabitChoices<int>(
                values: const [0, 1, 2],
                selected: period,
                label: (v) => const ['周', '月', '年'][v],
                change: (v) => setState(() => period = v),
              ),
            ),
            Row(
              children: [
                IconButton(
                  tooltip: '上一期',
                  onPressed: () => setState(() => selected = start(-1)),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    period == 2
                        ? '${first.year}年'
                        : period == 1
                        ? '${first.year}年${first.month}月'
                        : '${first.year}年${first.month}月${first.day}日 – ${last.year == first.year ? '' : '${last.year}年'}${last.month}月${last.day}日',
                    textAlign: TextAlign.center,
                  ),
                ),
                IconButton(
                  tooltip: '下一期',
                  onPressed: () => setState(() => selected = start(1)),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            if (data.isLoading)
              const LinearProgressIndicator()
            else if (data.hasError)
              TextButton(
                onPressed: () => ref.invalidate(habitReportProvider(query)),
                child: const Text('读取失败，重试'),
              )
            else
              _heading(context, '本期概览'),
            if (data.hasValue && rows.isEmpty)
              const Center(child: Text('暂无习惯'))
            else if (data.hasValue)
              QhSectionCard(
                children: [
                  ListTile(
                    title: _rateText(total),
                    subtitle:
                        rows.isNotEmpty &&
                            widget.id == null &&
                            stats[rows.first]!.achievedDays > 0
                        ? Text('达标天数最多 · ${rows.first.habit.name}')
                        : null,
                  ),
                ],
              ),
            for (final p in rows.where((p) => stats[p]!.relevant)) ...[
              _heading(context, p.habit.name),
              QhSectionCard(
                children: [
                  ListTile(
                    title: _rateText(stats[p]!),
                    subtitle: Text(
                      '达标 ${stats[p]!.achievedDays} 天 · ${stats[p]!.amount} ${p.habit.unit}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _page(
                      context,
                      HabitDetail(id: p.habit.id, date: first),
                    ),
                  ),
                  ExpansionTile(
                    title: const Text('最近四期'),
                    children: [
                      for (int i = -3; i <= 0; i++)
                        Builder(
                          builder: (c) {
                            final s = start(i);
                            final value = p.periods[i + 3];
                            return ListTile(
                              title: Text(isoDate(s)),
                              subtitle: _rateText(value),
                              trailing: Text('${value.amount} ${p.habit.unit}'),
                              onTap: () => _page(
                                context,
                                HabitDetail(id: p.habit.id, date: s),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

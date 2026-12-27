// Detail, heatmap and history all open the same editable day.
// Amount edits address one stamped entry, never replace the displayed total.
// The time of recording remains independent of the selected calendar date.
part of 'habit_page.dart';

Future<void> _daySheet(BuildContext c, HabitProjector p, DateTime date) =>
    _page<void>(c, _DayPage(id: p.habit.id, date: date));

Future<void> _amountDialog(
  BuildContext c,
  WidgetRef ref,
  HabitProjector p,
  DateTime date, {
  HabitFact? entry,
  bool note = false,
}) async {
  final d = p.day(date), h = p.habit;
  final old = p.notes[d.day];
  final oldValue = entry?.value['amount'] as int? ?? 0;
  var text = note
      ? (old?.value['text'] as String? ?? '')
      : entry == null
      ? ''
      : '$oldValue';
  final editingDay = isoDate(DateTime.now());
  await showDialog<void>(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        final n = int.tryParse(text.trim()) ?? 0;
        return AlertDialog(
          title: Text(
            note
                ? '打卡日志'
                : entry == null
                ? '本次增加'
                : '修改这笔',
          ),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${h.name} · ${d.day}'),
              TextFormField(
                initialValue: text,
                autofocus: true,
                minLines: note ? 3 : 1,
                maxLines: note ? 8 : 1,
                keyboardType: note
                    ? TextInputType.multiline
                    : TextInputType.number,
                decoration: InputDecoration(labelText: note ? '日志' : h.unit),
                onChanged: (s) => setLocal(() => text = s),
              ),
              if (!note)
                Text(
                  '保存后 ${d.amount - oldValue + n}/${d.rule.target} ${h.unit}',
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: !note && !habitAmount(n)
                  ? null
                  : () async {
                      if (isoDate(DateTime.now()) != editingDay &&
                          !await _confirm(
                            ctx,
                            '日期已变化',
                            '仍要保存到 ${d.day} 吗？',
                            '保存',
                          )) {
                        return;
                      }
                      if (!ctx.mounted || !c.mounted) return;
                      if (_write(c, ref, (r) {
                        if (note) {
                          r.note(h.id, d.day, text, stamp: old?.stamp ?? '');
                        } else if (entry != null) {
                          r.changeEntry(entry, n);
                        } else {
                          r.record(h.id, d.day, amount: n);
                        }
                      })) {
                        Navigator.pop(ctx);
                      }
                    },
              child: Text(
                !note && entry == null && d.day != p.today ? '补记' : '保存',
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _DayPage extends ConsumerWidget {
  const _DayPage({required this.id, required this.date});
  final String id;
  final DateTime date;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(habitHistoryProvider(id));
    if (p == null || p.state == HabitState.deleted) return _unavailable();
    final h = p.habit, d = p.day(date);
    final seen = activeChecks(p.days[d.day]?.value);
    final note = p.notes[d.day]?.value['text'] as String? ?? '';
    final can =
        p.state != HabitState.archived &&
        !d.future &&
        !d.rest &&
        d.planned &&
        !d.conflict;
    return Scaffold(
      appBar: AppBar(title: Text(d.day)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: QhSpacing.xxl),
          children: [
            _heading(context, h.name),
            QhSectionCard(
              children: [
                ListTile(
                  title: Text(
                    '${d.amount}/${d.rule.target} ${h.unit} · ${d.status}',
                  ),
                  subtitle: Text(d.rule.frequency),
                ),
                if (can && !d.skipped && (!d.done || h.kind != HabitKind.check))
                  ListTile(
                    leading: const Icon(Icons.add_circle_outline),
                    title: Text(d.day == p.today ? '打卡' : '补记'),
                    onTap: () => h.kind == HabitKind.check
                        ? _record(context, ref, p, date)
                        : _amountDialog(context, ref, p, date),
                  ),
                if (can && d.amount == 0)
                  ListTile(
                    title: Text(d.skipped ? '取消跳过' : '跳过这一天'),
                    onTap: () => _write(
                      context,
                      ref,
                      (r) => r.setSkipped(id, d.day, !d.skipped),
                    ),
                  ),
                if (seen.isNotEmpty)
                  ListTile(
                    title: const Text('已打卡'),
                    subtitle: Text(
                      _recordTime(
                        (p.days[d.day]!.value['checks']
                            as HabitJson)[seen.first],
                      ),
                    ),
                    trailing: can
                        ? TextButton(
                            onPressed: () async {
                              if (await _confirm(
                                    context,
                                    '撤销当日完成？',
                                    '撤销已看到的 ${seen.length} 次勾选，不删除日志。',
                                    '撤销',
                                  ) &&
                                  context.mounted) {
                                _write(
                                  context,
                                  ref,
                                  (r) => r.removeObserved(id, d.day, seen),
                                );
                              }
                            },
                            child: const Text('撤销'),
                          )
                        : null,
                  ),
                for (final e in p.entries[d.day] ?? const <HabitFact>[])
                  ListTile(
                    title: Text('${e.value['amount']} ${h.unit}'),
                    subtitle: Text(_recordTime(e.value)),
                    onTap: can
                        ? () => _amountDialog(context, ref, p, date, entry: e)
                        : null,
                    trailing: can
                        ? IconButton(
                            tooltip: '撤销这笔',
                            icon: const Icon(Icons.undo),
                            onPressed: () async {
                              if (await _confirm(
                                    context,
                                    '撤销这笔？',
                                    '${e.value['amount']} ${h.unit}',
                                    '撤销',
                                  ) &&
                                  context.mounted) {
                                _write(
                                  context,
                                  ref,
                                  (r) => r.changeEntry(e, null),
                                );
                              }
                            },
                          )
                        : null,
                  ),
                if (can || note.isNotEmpty)
                  ListTile(
                    title: Text(note.isEmpty ? '写日志' : note),
                    leading: const Icon(Icons.edit_note),
                    onTap: can
                        ? () => _amountDialog(context, ref, p, date, note: true)
                        : null,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _recordTime(HabitJson v) {
  final t = DateTime.fromMillisecondsSinceEpoch(
    v['recordedAt'],
    isUtc: true,
  ).add(Duration(minutes: v['offsetMinutes']));
  return '${v['backfilled'] == true ? '补记 · ' : ''}${t.year}-${t.month}-${t.day} ${formatWallTime(t.hour * 60 + t.minute)}';
}

Widget _unavailable() => Scaffold(
  appBar: AppBar(title: const Text('习惯')),
  body: const Center(child: Text('习惯已移除')),
);
String _ratio(int a, int b) =>
    b == 0 ? '—' : '$a/$b · ${(a * 100 / b).round()}%';
String _rates(HabitStats s) => [
  if (s.dayCount > 0 || s.weekCount == 0)
    '日达标 ${_ratio(s.daySuccess, s.dayCount)}',
  if (s.weekCount > 0) '周达标 ${_ratio(s.weekSuccess, s.weekCount)}',
].join('  ');

class HabitDetail extends ConsumerStatefulWidget {
  const HabitDetail({super.key, required this.id, required this.date});
  final String id;
  final DateTime date;
  @override
  ConsumerState<HabitDetail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<HabitDetail> {
  late DateTime date = widget.date;
  int limit = 20;
  @override
  Widget build(BuildContext context) {
    final p = ref.watch(habitHistoryProvider(widget.id));
    if (p == null || p.state == HabitState.deleted) return _unavailable();
    final h = p.habit, d = p.day(date), now = parseIsoDate(p.today)!;
    final stats = p.stats(parseIsoDate(h.start)!, now);
    final weekly = p.rule(p.today).weekly;
    final recent =
        {...p.entries.keys, ...p.days.keys, ...p.notes.keys}
            .where(
              (k) =>
                  p.day(parseIsoDate(k)!).amount > 0 ||
                  p.day(parseIsoDate(k)!).skipped ||
                  p.notes[k]?.value['cleared'] == false,
            )
            .toList()
          ..sort((a, b) => b.compareTo(a));
    final rate = p.stats(
      DateTime(date.year, date.month),
      DateTime(date.year, date.month + 1, 0),
    );
    final palette = QhPalette.of(context);
    final can = p.state != HabitState.archived;
    return Scaffold(
      appBar: AppBar(
        title: Text(h.name),
        actions: [
          IconButton(
            tooltip: '更多操作',
            onPressed: () => _actions(context, ref, p, date),
            icon: const Icon(Icons.more_horiz),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: QhSpacing.xxl),
          children: [
            _heading(context, '${d.day} · ${d.rule.frequency}'),
            QhSectionCard(
              children: [
                ListTile(
                  title: Text(
                    '${d.amount}/${d.rule.target} ${h.unit} · ${d.status}',
                  ),
                  onTap: () => _daySheet(context, p, date),
                  trailing:
                      d.writable &&
                          can &&
                          (!d.done || h.kind != HabitKind.check)
                      ? FilledButton(
                          onPressed: () => _record(context, ref, p, date),
                          child: Text(
                            d.day != p.today
                                ? '补记'
                                : h.kind == HabitKind.check
                                ? '打卡'
                                : '+${h.step}',
                          ),
                        )
                      : const Icon(Icons.chevron_right),
                ),
                if (h.journal && can && d.writable)
                  ListTile(
                    title: const Text('打卡日志'),
                    trailing: const Icon(Icons.edit_note),
                    onTap: () =>
                        _amountDialog(context, ref, p, date, note: true),
                  ),
                ListTile(
                  title: Text(
                    '累计达标 ${stats.achievedDays} 天 · ${stats.amount} ${h.unit}',
                  ),
                  subtitle: Text(
                    weekly
                        ? '连续 ${stats.weekStreak} 周 · 最长 ${stats.longestWeek} 周'
                        : '连续 ${stats.dayStreak} 次 · 最长 ${stats.longestDay} 次',
                  ),
                ),
                if (p.pending != null)
                  ListTile(
                    title: Text(
                      '${p.pending!.fact.day} 起 · ${p.pending!.frequency} · ${p.pending!.target} ${h.unit}',
                    ),
                  ),
              ],
            ),
            Row(
              children: [
                IconButton(
                  tooltip: '上个月',
                  onPressed: () => setState(
                    () => date = DateTime(date.year, date.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    '${date.year} 年 ${date.month} 月',
                    textAlign: TextAlign.center,
                  ),
                ),
                IconButton(
                  tooltip: '下个月',
                  onPressed: () => setState(
                    () => date = DateTime(date.year, date.month + 1),
                  ),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            QhSectionCard(
              showDividers: false,
              children: [
                _calendar(context, p, date),
                ListTile(
                  title: Text(_rates(rate)),
                  subtitle: Text('本月 ${rate.amount} ${h.unit}'),
                  trailing: const Icon(Icons.insights),
                  onTap: () =>
                      _page(context, HabitStatsPage(date: date, id: h.id)),
                ),
              ],
            ),
            _heading(context, '${date.year} 年热力图'),
            QhSectionCard(
              showDividers: false,
              children: [
                _Heatmap(p: p, year: date.year),
                ListTile(
                  title: Text(
                    '✓ 达标　◐ 部分　× 漏打　— 跳过　休 休息',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      _page(context, HabitStatsPage(date: date, id: h.id)),
                ),
              ],
            ),
            _heading(context, '打卡记录'),
            if (recent.isNotEmpty)
              QhSectionCard(
                children: [
                  for (final key in recent.take(limit))
                    ListTile(
                      title: Text(key),
                      subtitle: Text(p.day(parseIsoDate(key)!).status),
                      trailing: Text(
                        '${p.day(parseIsoDate(key)!).amount} ${h.unit}',
                      ),
                      onTap: () => _daySheet(context, p, parseIsoDate(key)!),
                    ),
                  if (recent.length > limit)
                    TextButton(
                      onPressed: () => setState(() => limit += 20),
                      child: const Text('更多记录'),
                    ),
                ],
              )
            else
              const Center(child: Text('暂无打卡记录')),
          ],
        ),
      ),
    );
  }
}

String _dayMarker(HabitDay day) {
  if (day.conflict) return '?';
  if (!day.planned || day.future) return '';
  if (day.done) return '✓';
  if (day.skipped) return '—';
  if (day.rest) return '休';
  if (day.amount > 0) return '◐';
  if (day.missed) return '×';
  return day.past || day.rule.weekly ? '' : '·';
}

Color _dayColor(BuildContext c, HabitDay d) {
  final p = QhPalette.of(c);
  return d.done
      ? p.green
      : d.amount > 0
      ? p.amber
      : d.skipped
      ? p.violetSoft
      : d.rest
      ? p.canvas
      : d.missed
      ? p.redSoft
      : !d.eligible || d.future
      ? p.canvas
      : p.line;
}

Widget _calendar(BuildContext c, HabitProjector p, DateTime month) {
  final dates = monthGridDates(month);
  return Table(
    children: [
      TableRow(
        children: [for (final s in '一二三四五六日'.split('')) Center(child: Text(s))],
      ),
      for (int i = 0; i < dates.length; i += 7)
        TableRow(
          children: [
            for (final dt in dates.getRange(i, i + 7))
              Builder(
                builder: (context) {
                  if (dt.month != month.month) return const SizedBox.shrink();
                  final d = p.day(dt);
                  final marker = _dayMarker(d);
                  return Semantics(
                    label: '${d.day} ${d.status}',
                    button: true,
                    child: InkWell(
                      onTap: () => _daySheet(c, p, dt),
                      child: Container(
                        alignment: Alignment.center,
                        constraints: const BoxConstraints(
                          minHeight: kMinInteractiveDimension,
                        ),
                        decoration: BoxDecoration(
                          color: _dayColor(c, d).withValues(alpha: 0.17),
                          borderRadius: BorderRadius.circular(QhRadii.sm),
                        ),
                        child: Text(
                          '${dt.day}\n$marker',
                          textAlign: TextAlign.center,
                          style: Theme.of(c).textTheme.bodyMedium,
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
    ],
  );
}

class _Heatmap extends StatelessWidget {
  const _Heatmap({required this.p, required this.year});
  final HabitProjector p;
  final int year;
  @override
  Widget build(BuildContext context) {
    final first = habitMonday(DateTime(year));
    final n = calendarDayDifference(first, DateTime(year + 1));
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (int col = 0; col < n; col += 7)
            Column(
              children: [
                for (int i = col; i < col + 7; i++)
                  Builder(
                    builder: (c) {
                      final dt = addCalendarDays(first, i);
                      final d = p.day(dt);
                      if (dt.year != year) {
                        return const SizedBox.square(dimension: QhSpacing.md);
                      }
                      return Semantics(
                        label: '${d.day} ${d.status}',
                        button: true,
                        child: InkWell(
                          onTap: () => _daySheet(context, p, dt),
                          child: Container(
                            width: QhSpacing.md,
                            height: QhSpacing.md,
                            padding: const EdgeInsets.all(1),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: _dayColor(c, d),
                                borderRadius: BorderRadius.circular(
                                  QhSpacing.xxs,
                                ),
                              ),
                              child: ExcludeSemantics(
                                child: Center(
                                  child: FittedBox(
                                    child: Text(
                                      _dayMarker(d),
                                      style: Theme.of(c).textTheme.labelSmall,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

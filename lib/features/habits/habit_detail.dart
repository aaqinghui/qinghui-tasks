// Detail, heatmap and history open a single day. Calendar rows pass
// a read-only boundary through to the individual records.
// Amount edits address one stamped entry, never replace the displayed total.
// The time of recording remains independent of the selected calendar date.
part of 'habit_page.dart';

Future<void> _daySheet(
  BuildContext c,
  HabitProjector p,
  DateTime date, {
  bool readOnly = false,
}) => _page<void>(c, _DayPage(id: p.habit.id, date: date, readOnly: readOnly));

Future<void> _amountDialog(
  BuildContext c,
  WidgetRef ref,
  HabitProjector p,
  DateTime date, {
  HabitFact? entry,
  bool note = false,
  ValueChanged<String>? onAdded,
  ValueChanged<HabitFact>? onRemoved,
}) async {
  final d = p.day(date), h = p.habit;
  final old = p.notes[d.day];
  final oldValue = entry?.value['amount'] as int? ?? 0;
  var text = note
      ? (old?.value['text'] as String? ?? '')
      : entry == null
      ? ''
      : '$oldValue';
  final session = _HabitSession(ref.read(habitRepositoryProvider));
  final editingDay = session.today;
  final repo = ref.read(habitRepositoryProvider);
  final lease = repo.ledger.lease;
  bool submitting = false;
  String? failure;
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
                decoration: InputDecoration(
                  labelText: note ? '日志' : h.unit,
                  errorText: !note && text.trim().isNotEmpty && !habitAmount(n)
                      ? '请输入 1 到 999,999 之间的整数'
                      : null,
                  errorMaxLines: 3,
                ),
                onChanged: (s) => setLocal(() {
                  text = s;
                  failure = null;
                }),
              ),
              if (!note)
                Text(
                  '保存后 ${d.amount - oldValue + (habitAmount(n) ? n : 0)}/${d.rule.target} ${h.unit}',
                ),
              if (failure != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    failure!,
                    style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: submitting || !note && !habitAmount(n)
                  ? null
                  : () async {
                      if (submitting) return;
                      submitting = true;
                      if (repo.today != editingDay &&
                          !await _confirm(
                            ctx,
                            '日期已变化',
                            '仍要保存到 ${d.day} 吗？',
                            '保存',
                          )) {
                        submitting = false;
                        return;
                      }
                      if (!ctx.mounted || !c.mounted) return;
                      String? error;
                      if (!identical(repo, ref.read(habitRepositoryProvider)) ||
                          lease != repo.ledger.lease) {
                        error = '数据空间已变化，请重新打开';
                      } else if (!note && entry == null) {
                        try {
                          session.verify(repo, p, date, record: true);
                        } on FormatException catch (e) {
                          setLocal(() {
                            submitting = false;
                            failure = e.message;
                          });
                          return;
                        }
                        error = _commitRecord(
                          c,
                          ref,
                          p,
                          date,
                          amount: n,
                          onAdded: onAdded,
                          onRemoved: onRemoved,
                        );
                      } else {
                        try {
                          ref.read(habitRevisionProvider.notifier).run((r) {
                            if (note) {
                              session.verify(r, p, date);
                              r.note(
                                h.id,
                                d.day,
                                text,
                                stamp: old?.stamp ?? '',
                              );
                            } else {
                              session.verify(r, p, date);
                              r.changeEntry(entry!, n);
                            }
                          });
                        } on Exception catch (e) {
                          error = e is FormatException
                              ? e.message
                              : '保存失败，输入已保留';
                        }
                      }
                      if (error == null) {
                        Navigator.pop(ctx);
                      } else {
                        setLocal(() {
                          submitting = false;
                          failure = error;
                        });
                      }
                    },
              child: Text(
                failure != null
                    ? '重试'
                    : !note && entry == null && d.day != p.today
                    ? '补记'
                    : '保存',
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _DayPage extends ConsumerStatefulWidget {
  const _DayPage({
    required this.id,
    required this.date,
    required this.readOnly,
  });
  final String id;
  final DateTime date;
  final bool readOnly;
  @override
  ConsumerState<_DayPage> createState() => _DayPageState();
}

class _DayPageState extends ConsumerState<_DayPage> {
  // Only insertions acknowledged on this day animate. A repository refresh,
  // remote row or reopening history must never masquerade as a new check.
  final _local = <String, int>{};
  // A removed row is inert for the short exit animation. Its amount has
  // already left the committed projection and all day and week totals.
  final _leaving = <String, HabitFact>{};
  void _removed(HabitFact e) {
    if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
    setState(() => _leaving[e.id] = e);
  }

  int _sequence = 0;
  void _added(String key) {
    _local[key] = ++_sequence;
  }

  Widget _entry(String id, Widget child) {
    if (_leaving.containsKey(id)) {
      return TweenAnimationBuilder<double>(
        key: ValueKey('habit-leaving-$id'),
        tween: Tween(begin: 1, end: 0),
        duration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context)
              ? 0
              : QhMotionMs.standardMs,
        ),
        curve: Curves.easeInOut,
        child: ExcludeSemantics(child: IgnorePointer(child: child)),
        builder: (_, v, row) => ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: v,
            child: Opacity(opacity: v, child: row),
          ),
        ),
        onEnd: () {
          if (mounted) {
            setState(() {
              _leaving.remove(id);
              _local.remove(id);
            });
          }
        },
      );
    }
    return KeyedSubtree(
      key: ValueKey('habit-entry-$id'),
      child: _local.containsKey(id)
          ? _HabitArrival(id: id, child: child)
          : child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.id, date = widget.date;
    final p = ref.watch(habitHistoryProvider(id));
    if (p == null || p.state == HabitState.deleted) return _unavailable();
    final h = p.habit, d = p.day(date);
    final seen = activeChecks(p.days[d.day]?.value);
    final note = p.notes[d.day]?.value['text'] as String? ?? '';
    final entries = [...?p.entries[d.day], ..._leaving.values];
    if (_local.isNotEmpty || _leaving.isNotEmpty) {
      // The projector already sorts by instant. Only exact millisecond ties
      // need the order of this screen's accepted taps instead of random IDs.
      entries.sort((a, b) {
        final byTime = (b.value['recordedAt'] as int).compareTo(
          a.value['recordedAt'],
        );
        if (byTime != 0) return byTime;
        final byTap = (_local[b.id] ?? 0).compareTo(_local[a.id] ?? 0);
        return byTap != 0 ? byTap : a.id.compareTo(b.id);
      });
    }
    final times = [for (final e in entries) _recordTime(e.value)];
    final counts = <String, int>{};
    for (final t in times) {
      counts[t] = (counts[t] ?? 0) + 1;
    }
    final can =
        !widget.readOnly &&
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
                        ? _record(context, ref, p, date, onAdded: _added)
                        : _amountDialog(
                            context,
                            ref,
                            p,
                            date,
                            onAdded: _added,
                            onRemoved: _removed,
                          ),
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
              ],
            ),
            if (seen.isNotEmpty || entries.isNotEmpty) ...[
              _heading(context, '逐笔记录'),
              QhSectionCard(
                children: [
                  if (seen.isNotEmpty)
                    _entry(
                      seen.first,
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
                                  final authority = _HabitSession(
                                    ref.read(habitRepositoryProvider),
                                  );
                                  if (await _confirm(
                                        context,
                                        '撤销当日完成？',
                                        '撤销已看到的 ${seen.length} 次勾选，不删除日志。',
                                        '撤销',
                                      ) &&
                                      context.mounted) {
                                    _write(context, ref, (r) {
                                      authority.verify(r, p, date);
                                      r.removeObserved(id, d.day, seen);
                                    });
                                  }
                                },
                                child: const Text('撤销'),
                              )
                            : null,
                      ),
                    ),
                  for (final (index, e) in entries.indexed)
                    _entry(
                      e.id,
                      ListTile(
                        title: Text('${e.value['amount']} ${h.unit}'),
                        subtitle: Text(
                          counts[times[index]]! > 1
                              ? '${times[index]} · 第 ${entries.length - index} 笔'
                              : times[index],
                        ),
                        onTap: can
                            ? () =>
                                  _amountDialog(context, ref, p, date, entry: e)
                            : null,
                        trailing: can
                            ? IconButton(
                                tooltip: '撤销这笔',
                                icon: const Icon(Icons.undo),
                                onPressed: () async {
                                  final authority = _HabitSession(
                                    ref.read(habitRepositoryProvider),
                                  );
                                  if (await _confirm(
                                        context,
                                        '撤销这笔？',
                                        '${e.value['amount']} ${h.unit}',
                                        '撤销',
                                      ) &&
                                      context.mounted) {
                                    if (_write(context, ref, (r) {
                                      authority.verify(r, p, date);
                                      r.changeEntry(e, null);
                                    })) {
                                      _removed(e);
                                    }
                                  }
                                },
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ],
            if (can || note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: QhSpacing.md),
                child: QhSectionCard(
                  children: [
                    ListTile(
                      title: Text(note.isEmpty ? '写日志' : note),
                      leading: const Icon(Icons.edit_note),
                      onTap: can
                          ? () =>
                                _amountDialog(context, ref, p, date, note: true)
                          : null,
                    ),
                  ],
                ),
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
  return '${v['backfilled'] == true ? '补记 · ' : ''}${t.year}-${t.month}-${t.day} ${formatWallTime(t.hour * 60 + t.minute)}:${t.second.toString().padLeft(2, '0')}';
}

Widget _unavailable() => Scaffold(
  appBar: AppBar(title: const Text('习惯')),
  body: const Center(child: Text('习惯已移除')),
);
String _ratio(int a, int b) =>
    b == 0 ? '—' : '$a/$b · ${(a * 100 / b).round()}%';
String _rates(HabitStats s) {
  final rates = [
    if (s.hasDays || s.dayCount > 0) '日达标 ${_ratio(s.daySuccess, s.dayCount)}',
    if (s.hasWeeks || s.weekCount > 0)
      '周达标 ${_ratio(s.weekSuccess, s.weekCount)}${s.weekCount == 0 && s.exemptWeek ? ' · 免考核' : ''}',
  ];
  if (rates.isEmpty) return s.upcoming ? '尚未开始' : '本期没有计划';
  return rates.join('  ') + (s.futurePeriod ? ' · 未结算' : '');
}

Widget _rateText(HabitStats stats) {
  const hint = '达标率按已结束周期统计';
  final value = _rates(stats);
  if (!stats.hasDays && !stats.hasWeeks) return Text(value);
  return Tooltip(
    message: hint,
    excludeFromSemantics: true,
    child: Text(value, semanticsLabel: '$value，$hint'),
  );
}

class HabitDetail extends ConsumerStatefulWidget {
  const HabitDetail({super.key, required this.id, required this.date});
  final String id;
  final DateTime date;
  @override
  ConsumerState<HabitDetail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<HabitDetail> {
  DateTime get date => widget.date;
  late DateTime month = DateTime(date.year, date.month);
  DateTime get browseDay =>
      month.year == date.year && month.month == date.month ? date : month;
  void changeMonth(int delta) {
    final next = DateTime(month.year, month.month + delta);
    if (_within(next)) setState(() => month = next);
  }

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
    final rate = p.stats(month, DateTime(month.year, month.month + 1, 0));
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
                      ? d.day == p.today && h.kind != HabitKind.check
                            ? HabitAction(
                                tooltip: '${h.name}，增加 ${h.step}',
                                onTap: () => _record(context, ref, p, date),
                                color: _colors(context)[h.color],
                                done: d.done,
                                step: h.step,
                                water:
                                    _icons[h.icon] == Icons.water_drop_outlined,
                              )
                            : FilledButton(
                                onPressed: () => _record(context, ref, p, date),
                                child: Text(d.day != p.today ? '补记' : '打卡'),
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
                  onPressed: month.isAfter(_firstDay)
                      ? () => changeMonth(-1)
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    '${month.year} 年 ${month.month} 月',
                    textAlign: TextAlign.center,
                  ),
                ),
                IconButton(
                  tooltip: '下个月',
                  onPressed: month.isBefore(_lastDay)
                      ? () => changeMonth(1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            QhSectionCard(
              showDividers: false,
              children: [
                _calendar(context, p, month),
                ListTile(
                  title: _rateText(rate),
                  subtitle: Text('本月 ${rate.amount} ${h.unit}'),
                  trailing: const Icon(Icons.insights),
                  onTap: () => _page(
                    context,
                    HabitStatsPage(date: month, id: h.id, initialPeriod: 1),
                  ),
                ),
              ],
            ),
            _heading(context, '${month.year} 年热力图'),
            QhSectionCard(
              showDividers: false,
              children: [
                _Heatmap(p: p, date: browseDay),
                ListTile(
                  title: Text(
                    '✓ 达标　◐ 部分　× 漏打　— 跳过　休 休息',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _page(
                    context,
                    HabitStatsPage(date: browseDay, id: h.id, initialPeriod: 2),
                  ),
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
                          color: d.done
                              ? QhPalette.of(c).greenSoft
                              : d.amount > 0
                              ? QhPalette.of(c).amberSoft
                              : _dayColor(c, d),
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

class _Heatmap extends StatefulWidget {
  const _Heatmap({required this.p, required this.date});
  final HabitProjector p;
  final DateTime date;
  @override
  State<_Heatmap> createState() => _HeatmapState();
}

class _HeatmapState extends State<_Heatmap> {
  late String _selected = isoDate(widget.date);
  final _horizontal = ScrollController(keepScrollOffset: false);
  @override
  void initState() {
    super.initState();
    _revealWeek();
  }

  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  // Reveal the selected week only on entry or an explicit month change.
  // Do not move the outer detail list or override a user's horizontal drag.
  void _revealWeek() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_horizontal.hasClients) return;
      final position = _horizontal.position;
      if (position.isScrollingNotifier.value) return;
      final first = habitMonday(DateTime(widget.date.year));
      final week = calendarDayDifference(first, parseIsoDate(_selected)!) ~/ 7;
      final x =
          (week + .5) *
          math.max(
            QhSpacing.lg,
            MediaQuery.textScalerOf(context).scale(15) + QhSpacing.xxs,
          );
      final offset = (x - position.viewportDimension / 2).clamp(
        0.0,
        position.maxScrollExtent,
      );
      if (position.pixels != offset) _horizontal.jumpTo(offset);
    });
  }

  @override
  void didUpdateWidget(_Heatmap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.date != widget.date ||
        oldWidget.p.habit.id != widget.p.habit.id) {
      _selected = isoDate(widget.date);
      _revealWeek();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p, year = widget.date.year;
    final palette = QhPalette.of(context);
    final first = habitMonday(DateTime(year));
    final n = calendarDayDifference(first, DateTime(year + 1));
    final cell = math.max(
      QhSpacing.lg,
      MediaQuery.textScalerOf(context).scale(15) + QhSpacing.xxs,
    );
    return Column(
      children: [
        TextButton.icon(
          onPressed: () async {
            final chosen = await _pick(
              context,
              parseIsoDate(_selected)!,
              title: '查看记录',
            );
            if (!context.mounted || chosen?.day == null) return;
            final day = chosen!.day!;
            if (day.year == year) {
              setState(() => _selected = isoDate(day));
              _revealWeek();
            }
            await _daySheet(context, widget.p, day);
          },
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text(_selected),
        ),
        Row(
          children: [
            Column(
              children: [
                SizedBox(height: cell),
                for (final s in '一二三四五六日'.split(''))
                  SizedBox(
                    height: cell,
                    width: cell,
                    child: Center(
                      child: Text(
                        s,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ),
              ],
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _horizontal,
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (int col = 0; col < n; col += 7)
                      Column(
                        children: [
                          SizedBox(
                            height: cell,
                            width: cell,
                            child: Builder(
                              builder: (c) {
                                final day = addCalendarDays(first, col + 6);
                                return Center(
                                  child: day.year == year && day.day <= 7
                                      ? Text(
                                          '${day.month}',
                                          semanticsLabel: '${day.month}月',
                                          style: Theme.of(
                                            c,
                                          ).textTheme.labelSmall,
                                        )
                                      : null,
                                );
                              },
                            ),
                          ),
                          for (int i = col; i < col + 7; i++)
                            Builder(
                              builder: (c) {
                                final dt = addCalendarDays(first, i);
                                final d = p.day(dt);
                                if (dt.year != year) {
                                  return SizedBox.square(dimension: cell);
                                }
                                final selected = _selected == d.day;
                                return Semantics(
                                  key: ValueKey('habit-heat-${d.day}'),
                                  selected: selected,
                                  label: '${d.day} ${d.status}',
                                  button: true,
                                  child: InkWell(
                                    onTap: () {
                                      setState(() => _selected = d.day);
                                      _daySheet(context, p, dt);
                                    },
                                    child: Container(
                                      width: cell,
                                      height: cell,
                                      foregroundDecoration: selected
                                          ? BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    QhSpacing.xxs,
                                                  ),
                                              border: Border.all(
                                                color: palette.primary,
                                                width:
                                                    QhControl.taskCheckStroke,
                                              ),
                                            )
                                          : null,
                                      padding: const EdgeInsets.all(
                                        QhControl.habitHeatInset,
                                      ),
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
                                                style: Theme.of(
                                                  c,
                                                ).textTheme.labelSmall,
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
              ),
            ),
          ],
        ),
      ],
    );
  }
}

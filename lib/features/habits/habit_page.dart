// Habit home and compact integrations share row actions and committed data.
// Selected calendar days belong to a route; a live "today" follows midnight.
// Keep the management action outside content so an empty list can be restored.
import '../../design/main_drawer.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart' show HapticFeedback, LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../design/material.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../design/generated/qh_tokens.dart';
import '../../application/habit_controller.dart';
import '../../domain/models/habit.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/habit_projector.dart';
import '../../data/database/sync_ledger.dart' show SyncLease;
import '../../data/repositories/habit_repository.dart';
import '../../data/repositories/habit_reports.dart';
import 'habit_tiles.dart';
import 'habit_action.dart';

part 'habit_editor.dart';
part 'habit_choices.dart';
part 'habit_context.dart';
part 'habit_date_sheet.dart';
part 'habit_detail.dart';
part 'habit_record_feedback.dart';
part 'habit_management.dart';
part 'habit_integrations.dart';

const _icons = [
  Icons.check_circle_outline,
  Icons.wb_sunny_outlined,
  Icons.menu_book_rounded,
  Icons.water_drop_outlined,
  Icons.directions_run,
  Icons.translate,
  Icons.spa_outlined,
  Icons.bedtime_outlined,
  Icons.music_note_outlined,
  Icons.favorite_outline,
];
List<Color> _colors(BuildContext context) {
  final p = QhPalette.of(context);
  return [p.primary, p.green, p.amber, p.violet, p.highRed];
}

Future<T?> _page<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));
Widget _heading(BuildContext c, String title) => Padding(
  padding: const EdgeInsets.fromLTRB(
    QhSpacing.lg,
    QhSpacing.md,
    QhSpacing.lg,
    QhSpacing.xs,
  ),
  child: Text(title, style: Theme.of(c).textTheme.titleSmall),
);
bool _write(
  BuildContext context,
  WidgetRef ref,
  void Function(HabitRepository r) action,
) {
  try {
    ref.read(habitRevisionProvider.notifier).run(action);
    return true;
  } catch (e) {
    showQhMessage(
      ScaffoldMessenger.of(context),
      e is FormatException ? e.message : '保存失败，请重试',
    );
    return false;
  }
}

Future<bool> _confirm(
  BuildContext c,
  String title,
  String description,
  String action, {
  String cancel = '取消',
}) async =>
    await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

Future<void> _record(
  BuildContext c,
  WidgetRef ref,
  HabitProjector p,
  DateTime date, {
  ValueChanged<String>? onAdded,
}) async {
  final d = p.day(date), h = p.habit;
  if (!d.writable || h.kind == HabitKind.check && d.done) {
    await _daySheet(c, p, date);
    return;
  }
  final repo = ref.read(habitRepositoryProvider);
  final ticket = _HabitSession(repo);
  final lease = ticket.lease;
  if (repo.today != d.day &&
      !await _confirm(
        c,
        '补记「${h.name}」',
        '记录到 ${d.day}${h.kind == HabitKind.check ? '' : ' · 增加 ${h.step} ${h.unit}'}',
        '补记',
      )) {
    return;
  }
  if (!c.mounted) return;
  bool current() =>
      c.mounted &&
      identical(ref.read(habitRepositoryProvider), repo) &&
      repo.ledger.lease == lease;
  if (!ticket.accepts(c, ref, p, date, record: true)) return;
  final messenger = ScaffoldMessenger.of(c);
  final error = _commitRecord(c, ref, p, date, onAdded: onAdded);
  if (error == null) return;
  messenger.removeCurrentSnackBar();
  showQhMessage(
    messenger,
    error,
    actionLabel: '重试',
    onAction: () {
      // The previous SnackBarAction finishes dismissing before a retry can
      // publish its own undo. Never redirect the retry to a different day.
      scheduleMicrotask(() {
        if (!current() || ModalRoute.of(c)?.isCurrent == false) return;
        if (repo.find('habit', h.id)?.stamp != h.fact.stamp) {
          showQhMessage(messenger, '习惯已变化，请重新查看');
          return;
        }
        _record(c, ref, p, date, onAdded: onAdded);
      });
    },
  );
}

HabitSummary _summary(
  List<HabitProjector> rows,
  DateTime date, {
  DateTime? today,
}) {
  int dp = 0, dc = 0, wp = 0, wc = 0;
  for (final p in rows) {
    final d = p.day(date);
    if (d.rule.weekly) {
      final w = p.week(date);
      if (w.assessed) {
        wc++;
        if (w.reached) wp++;
      }
    } else if (d.eligible) {
      dc++;
      if (d.done) dp++;
    }
  }
  return HabitSummary(
    days: (dp, dc),
    weeks: (wp, wc),
    dayLabel: today == null || date == today
        ? '今日完成'
        : date.isAfter(today)
        ? '当日计划'
        : '当日完成',
    future: today != null && date.isAfter(today),
    weekLabel: today == null || habitMonday(date) == habitMonday(today)
        ? '本周达标'
        : '该周达标',
  );
}

Widget _tile(
  BuildContext c,
  WidgetRef ref,
  HabitProjector p,
  DateTime date, {
  VoidCallback? menu,
  bool calendar = false,
  int? dragIndex,
}) {
  final h = p.habit, d = p.day(date);
  final w = d.rule.weekly ? p.week(date) : null;
  final binary = h.kind == HabitKind.check;
  final can = d.writable && !calendar;
  final progress = [
    if (w != null)
      '${h.period.label} · ${habitMonday(date) == habitMonday(parseIsoDate(p.today)!) ? '本周' : '该周'} ${w.done}/${w.target} 天${w.assessed ? '' : ' · 免考核'}',
    if (binary || !can || d.done) d.status,
  ].join(' · ');
  // A retry must expire if this slot is reused for another date.
  return Builder(
    key: ValueKey((h.id, d.day, calendar)),
    builder: (rowContext) => HabitRow(
      key: ValueKey('habit-${h.id}'),
      name: h.name,
      icon: _icons[h.icon],
      tint: _colors(c)[h.color],
      progress: progress,
      meter: binary
          ? null
          : (value: d.amount, goal: d.rule.target, unit: h.unit),
      done: d.done,
      step: can && !binary ? h.step : null,
      onMenu: menu,
      dragIndex: dragIndex,
      onOpen: () => calendar
          ? _daySheet(c, p, date, readOnly: true)
          : _page(c, HabitDetail(id: h.id, date: date)),
      onValue: can && !binary ? () => _amountDialog(c, ref, p, date) : null,
      actionLabel: !can ? '查看当日明细' : null,
      onRecord: () => can
          ? _record(rowContext, ref, p, date)
          : _daySheet(c, p, date, readOnly: calendar),
    ),
  );
}

class HabitPage extends ConsumerStatefulWidget {
  const HabitPage({super.key, this.embedded = false, this.initialDate});
  final DateTime? initialDate;
  final bool embedded;
  @override
  ConsumerState<HabitPage> createState() => _HabitPageState();
}

class _HabitPageState extends ConsumerState<HabitPage> {
  late DateTime? selected = widget.initialDate;
  String? highlight;
  final anchor = GlobalKey();
  final scroll = ScrollController();
  Timer? highlightTimer;
  @override
  void dispose() {
    highlightTimer?.cancel();
    scroll.dispose();
    super.dispose();
  }

  _HabitOrder? order;
  QhArrivalSignal? arrival;
  double swipe = 0;
  DateTime get now => dateOnly(ref.read(habitRepositoryProvider).clock());
  @override
  void initState() {
    super.initState();
    if (selected != null) {
      final d = dateOnly(selected!);
      selected = d == now ? null : d;
    }
  }

  void choose(DateTime d) {
    if (!_within(d)) return;
    setState(() {
      selected = d == now ? null : d;
      order = null;
      highlight = null;
      arrival = null;
    });
  }

  Future<void> _new([HabitDraft? preset]) async {
    final session = _HabitSession(ref.read(habitRepositoryProvider));
    final id = await _page<String>(context, HabitEditor(preset: preset));
    if (id == null || !mounted) return;
    final r = ref.read(habitRepositoryProvider);
    if (!identical(session.repo, r) ||
        session.lease != r.ledger.lease ||
        r.find('habit', id) == null) {
      return;
    }
    _created(r.one(id, date: now));
  }

  void _created(HabitProjector p) {
    if (!mounted) return;
    final id = p.habit.id;
    if (selected != null) {
      _showCreated(context, p);
      return;
    }
    setState(() {
      highlight = id;
      arrival = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || highlight != id) return;
      final target = anchor.currentContext;
      if (target != null) {
        await Scrollable.ensureVisible(target, alignment: .45);
        if (!mounted || highlight != id) return;
        setState(() => arrival = QhArrivalSignal());
      } else {
        _showCreated(context, p);
      }
    });
    highlightTimer?.cancel();
    highlightTimer = Timer(
      const Duration(milliseconds: QhMotionMs.arrivalMs),
      () {
        if (mounted && highlight == id) {
          setState(() {
            highlight = null;
            arrival = null;
          });
        }
      },
    );
  }

  Widget _dateHeader(DateTime date, DateTime monday, QhPalette p) {
    final live = now;
    final prev = addCalendarDays(date, -7), next = addCalendarDays(date, 7);
    final title = Tooltip(
      message: '选择日期',
      child: InkWell(
        borderRadius: BorderRadius.circular(QhRadii.md),
        splashFactory: NoSplash.splashFactory,
        onTap: () async {
          final picked = await _pick(context, date, title: '选择日期');
          if (mounted && picked?.day != null) choose(picked!.day!);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: QhControl.minTouch),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _label(date, live),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Icon(Icons.expand_more, color: p.mutedStrong, size: QhSpacing.lg),
            ],
          ),
        ),
      ),
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Visibility(
          visible: date != live,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: TextButton(
            onPressed: () => choose(now),
            style: TextButton.styleFrom(foregroundColor: p.mutedStrong),
            child: const Text('今天'),
          ),
        ),
        IconButton(
          tooltip: '上一周',
          onPressed: _within(prev) ? () => choose(prev) : null,
          icon: const Icon(Icons.chevron_left),
        ),
        IconButton(
          tooltip: '下一周',
          onPressed: _within(next) ? () => choose(next) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
    return ColoredBox(
      color: p.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.xs,
          0,
          QhSpacing.xs,
          QhSpacing.sm,
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: QhSpacing.xs),
              child: LayoutBuilder(
                builder: (c, b) {
                  final large =
                      MediaQuery.textScalerOf(c).scale(16) *
                              (_label(date, live).length + 1) +
                          3 * QhControl.minTouch >
                      b.maxWidth;
                  return large
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            title,
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: actions,
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(child: title),
                            actions,
                          ],
                        );
                },
              ),
            ),
            GestureDetector(
              onHorizontalDragStart: (_) => swipe = 0,
              onHorizontalDragUpdate: (e) => swipe += e.delta.dx,
              onHorizontalDragEnd: (_) {
                if (swipe.abs() > QhControl.minTouch) {
                  choose(swipe < 0 ? next : prev);
                }
              },
              child: Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Builder(
                      builder: (c) {
                        final day = addCalendarDays(monday, i);
                        return Expanded(
                          child: _DayButton(
                            day: day,
                            selected: date,
                            today: live,
                            week: true,
                            onTap: _within(day) ? () => choose(day) : null,
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = this.now;
    final date = selected ?? now;
    final all = ref.watch(habitRangeProvider((date, date)));
    final rows = visibleHabits(all, date);
    final monday = habitMonday(date);
    final groups = <String, List<HabitProjector>>{
      for (final period in HabitPeriod.values) period.label: [],
      '每周任选': [],
    };
    for (final p in rows) {
      groups[_groupOf(p, date)]!.add(p);
    }
    final p = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        leading: widget.embedded
            ? IconButton(
                tooltip: '打开清单导航',
                icon: const Icon(Icons.menu_rounded),
                onPressed: () => MainDrawerScope.show(context),
              )
            : null,
        title: const Text('习惯'),
        actions: [
          IconButton(
            tooltip: '习惯统计',
            onPressed: () => _page(context, HabitStatsPage(date: date)),
            icon: const Icon(Icons.bar_chart_rounded),
          ),
          IconButton(
            tooltip: '添加习惯',
            onPressed: _new,
            icon: const Icon(Icons.add),
          ),
          IconButton(
            tooltip: '管理习惯',
            onPressed: () => context.push('/habits/manage'),
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          controller: scroll,
          padding: const EdgeInsets.only(bottom: QhSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _dateHeader(date, monday, p),
              _summary(rows, date, today: now),
              if (rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(QhSpacing.xl),
                  child: Column(
                    children: [
                      Text(
                        all.isEmpty ? '还没有习惯' : '这一天没有安排',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: QhSpacing.md),
                      FilledButton(onPressed: _new, child: const Text('新建习惯')),
                      if (all.isEmpty)
                        _Templates(_new, compact: true)
                      else
                        TextButton(
                          onPressed: () => context.push('/habits/manage'),
                          child: const Text('查看全部'),
                        ),
                    ],
                  ),
                ),
              for (final group in groups.entries)
                if (group.value.isNotEmpty) ...[
                  _heading(context, group.key),
                  QhSectionCard(
                    showDividers: false,
                    children: [
                      ReorderableListView.builder(
                        shrinkWrap: true,
                        primary: false,
                        physics: const NeverScrollableScrollPhysics(),
                        buildDefaultDragHandles: false,
                        itemCount: group.value.length,
                        onReorderStart: (_) => order = _HabitOrder(
                          _HabitSession(ref.read(habitRepositoryProvider)),
                          date,
                          group.value,
                        ),
                        onReorderItem: (from, to) {
                          final frozen = order;
                          order = null;
                          if (frozen != null && frozen.day == date) {
                            _write(
                              context,
                              ref,
                              (r) => frozen.move(r, from, to),
                            );
                          }
                        },
                        itemBuilder: (context, index) {
                          final v = group.value[index];
                          return KeyedSubtree(
                            key: ValueKey(v.habit.id),
                            child: QhArrival(
                              key: highlight == v.habit.id ? anchor : null,
                              signal: highlight == v.habit.id ? arrival : null,
                              paintKey: ValueKey('habit-created-${v.habit.id}'),
                              color: p.primarySoft,
                              radius: QhRadii.row,
                              child: _tile(
                                context,
                                ref,
                                v,
                                date,
                                dragIndex: index,
                                menu: () => _actions(
                                  context,
                                  ref,
                                  v,
                                  date,
                                  group.value,
                                  index,
                                  _created,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

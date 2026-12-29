// Habit home and compact integrations share row actions and committed data.
// Selected calendar days belong to a route; a live "today" follows midnight.
// Keep the management action outside content so an empty list can be restored.
import '../../design/main_drawer.dart';
import 'dart:async';
import 'package:flutter/services.dart' show HapticFeedback;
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
import '../../data/repositories/habit_repository.dart';
import '../../data/repositories/habit_reports.dart';
import 'habit_tiles.dart';
import 'habit_action.dart';

part 'habit_editor.dart';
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
Future<DateTime?> _pick(
  BuildContext c,
  DateTime initial, {
  DateTime? min,
  DateTime? max,
}) => showDatePicker(
  context: c,
  initialDate: initial,
  firstDate: min ?? DateTime(1900),
  lastDate: max ?? DateTime(2200),
);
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
  String action,
) async =>
    await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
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
  final lease = repo.ledger.lease;
  if (isoDate(DateTime.now()) != d.day &&
      !await _confirm(c, '补记「${h.name}」', '记录到 ${d.day}', '补记')) {
    return;
  }
  if (!c.mounted) return;
  bool current() =>
      c.mounted &&
      identical(ref.read(habitRepositoryProvider), repo) &&
      repo.ledger.lease == lease;
  if (!current()) return;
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

HabitSummary _summary(List<HabitProjector> rows, DateTime date) {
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
  return HabitSummary(days: (dp, dc), weeks: (wp, wc));
}

Widget _tile(
  BuildContext c,
  WidgetRef ref,
  HabitProjector p,
  DateTime date, {
  VoidCallback? menu,
  bool calendar = false,
}) {
  final h = p.habit, d = p.day(date);
  final w = d.rule.weekly ? p.week(date) : null;
  final binary = h.kind == HabitKind.check;
  final can = d.writable && !calendar;
  final progress = [
    if (w != null)
      '${h.period.label} · 本周 ${w.done}/${w.target} 天${w.assessed ? '' : ' · 免考核'}',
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

  Future<void> _new() async {
    final id = await _page<String>(context, const HabitEditor());
    if (id == null || !mounted) return;
    final p = ref.read(habitRepositoryProvider).one(id, date: DateTime.now());
    if (selected != null && dateOnly(selected!) != dateOnly(DateTime.now())) {
      showQhMessage(
        ScaffoldMessenger.of(context),
        '已新建「${p.habit.name}」',
        actionLabel: '查看',
        onAction: () {
          if (mounted) {
            _page(
              context,
              HabitDetail(id: id, date: parseIsoDate(p.habit.start)!),
            );
          }
        },
      );
      return;
    }
    setState(() {
      highlight = id;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = anchor.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target, alignment: 0.45);
      } else {
        showQhMessage(
          ScaffoldMessenger.of(context),
          '首次计划 ${p.habit.start}',
          actionLabel: '查看',
          onAction: () {
            if (mounted) {
              _page(
                context,
                HabitDetail(id: id, date: parseIsoDate(p.habit.start)!),
              );
            }
          },
        );
      }
    });
    highlightTimer?.cancel();
    highlightTimer = Timer(const Duration(seconds: 2), () {
      if (mounted && highlight == id) setState(() => highlight = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = dateOnly(DateTime.now());
    final date = selected ?? now;
    final all = ref.watch(habitRangeProvider((date, date)));
    final rows = visibleHabits(all, date);
    final monday = habitMonday(date);
    final groups = <String, List<HabitProjector>>{};
    for (final period in HabitPeriod.values) {
      groups[period.label] = rows
          .where((p) => p.habit.period == period && !p.day(date).rule.weekly)
          .toList();
    }
    groups['每周任选'] = rows.where((p) => p.day(date).rule.weekly).toList();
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
              Row(
                children: [
                  IconButton(
                    tooltip: '上一周',
                    onPressed: () =>
                        setState(() => selected = addCalendarDays(date, -7)),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: () async {
                        final d = await _pick(context, date);
                        if (mounted && d != null) setState(() => selected = d);
                      },
                      child: Text(isoDate(date)),
                    ),
                  ),
                  if (date != now)
                    TextButton(
                      onPressed: () => setState(() => selected = null),
                      child: const Text('今天'),
                    ),
                  IconButton(
                    tooltip: '下一周',
                    onPressed: () =>
                        setState(() => selected = addCalendarDays(date, 7)),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Row(
                children: [
                  for (int i = 0; i < 7; i++)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final d = addCalendarDays(monday, i);
                          return Semantics(
                            selected: d == date,
                            label: isoDate(d),
                            child: TextButton(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: QhSpacing.xs,
                                ),
                                backgroundColor: d == date
                                    ? p.primarySoft
                                    : null,
                                foregroundColor: d == date || d == now
                                    ? p.primary
                                    : p.ink,
                              ),
                              onPressed: () => setState(
                                () => selected = d == now ? null : d,
                              ),
                              child: Text(
                                '${'一二三四五六日'[i]}\n${d.day}',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
              _summary(rows, date),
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
                        Wrap(
                          spacing: QhSpacing.xs,
                          children: [
                            for (final preset in _presets.take(3))
                              ActionChip(
                                label: Text(preset.name),
                                onPressed: () =>
                                    _page(context, HabitEditor(preset: preset)),
                              ),
                          ],
                        )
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
                        onReorderItem: (from, to) =>
                            _move(context, ref, group.value, from, to),
                        itemBuilder: (context, index) {
                          final v = group.value[index];
                          return ReorderableDelayedDragStartListener(
                            key: ValueKey(v.habit.id),
                            index: index,
                            child: ColoredBox(
                              key: highlight == v.habit.id ? anchor : null,
                              color: highlight == v.habit.id
                                  ? p.primarySoft
                                  : p.surface,
                              child: _tile(
                                context,
                                ref,
                                v,
                                date,
                                menu: () => _actions(
                                  context,
                                  ref,
                                  v,
                                  date,
                                  group.value,
                                  index,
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

void _move(
  BuildContext c,
  WidgetRef ref,
  List<HabitProjector> rows,
  int from,
  int to,
) {
  if (from == to) return;
  final ids = rows.map((p) => p.habit.id).toList();
  ids.insert(to, ids.removeAt(from));
  _write(c, ref, (r) => r.reorder(ids));
}

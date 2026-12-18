import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../../application/navigation_controller.dart';
import '../../application/external_calendar_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/external_event.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/lunar_calendar.dart';
import '../../domain/services/recurrence.dart';
import '../tasks/quick_add_sheet.dart';
import '../tasks/task_editor_sheet.dart';
import '../tasks/task_row.dart';

enum _CalendarMode { month, week, threeDay, day, year, agenda }

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});

  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  _CalendarMode _mode = _CalendarMode.month;
  List<ExternalEvent> _events = const [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _visibleMonth = DateTime(now.year, now.month);
  }

  void _goToday() {
    final now = DateTime.now();
    setState(() {
      _selectedDate = DateTime(now.year, now.month, now.day);
      _visibleMonth = DateTime(now.year, now.month);
    });
  }

  void _shiftMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
      if (_selectedDate.year != _visibleMonth.year ||
          _selectedDate.month != _visibleMonth.month) {
        _selectedDate = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
      }
    });
  }

  void _shiftPeriod(int direction) {
    if (_mode == _CalendarMode.month) {
      _shiftMonth(direction);
      return;
    }
    if (_mode == _CalendarMode.year) {
      setState(() {
        _visibleMonth = DateTime(_visibleMonth.year + direction, 1);
        _selectedDate = DateTime(_visibleMonth.year, 1, 1);
      });
      return;
    }
    final days = switch (_mode) {
      _CalendarMode.week => 7 * direction,
      _CalendarMode.threeDay => 3 * direction,
      _CalendarMode.day => direction,
      _ => 0,
    };
    if (days == 0) return;
    setState(() {
      _selectedDate = addCalendarDays(_selectedDate, days);
      _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);
    });
  }

  String _periodLabel() {
    final monday = addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));
    return switch (_mode) {
      _CalendarMode.month => '${_visibleMonth.year}年${_visibleMonth.month}月',
      _CalendarMode.week =>
        '${monday.month}月${monday.day}日 - '
            '${addCalendarDays(monday, 6).month}月'
            '${addCalendarDays(monday, 6).day}日',
      _CalendarMode.threeDay =>
        '${_selectedDate.month}月${_selectedDate.day}日 - '
            '${addCalendarDays(_selectedDate, 2).month}月'
            '${addCalendarDays(_selectedDate, 2).day}日',
      _CalendarMode.day || _CalendarMode.agenda =>
        '${_selectedDate.year}年${_selectedDate.month}月${_selectedDate.day}日',
      _CalendarMode.year => '${_visibleMonth.year}年',
    };
  }

  String _quickAddPrefix(DateTime date) {
    return '${date.year}年${date.month}月${date.day}日 ';
  }

  List<ExternalEvent> _eventsOn(DateTime date) {
    return _events.where((event) => event.covers(date)).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final focused = ref.watch(calendarFocusProvider);
    if (focused != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _selectedDate = dateOnly(focused.date);
          _visibleMonth = DateTime(focused.date.year, focused.date.month);
          _mode = switch (focused.view) {
            CalendarTargetView.month => _CalendarMode.month,
            CalendarTargetView.week => _CalendarMode.week,
            CalendarTargetView.threeDay => _CalendarMode.threeDay,
            CalendarTargetView.day => _CalendarMode.day,
            CalendarTargetView.year => _CalendarMode.year,
            CalendarTargetView.agenda => _CalendarMode.agenda,
          };
        });
        ref.read(calendarFocusProvider.notifier).clear();
      });
    }
    final store = ref.watch(taskControllerProvider);
    _events = ref.watch(externalEventsProvider).events;
    final today = dateOnly(DateTime.now());
    late DateTime rangeStart;
    late DateTime rangeEnd;
    switch (_mode) {
      case _CalendarMode.month:
        final first = DateTime(_visibleMonth.year, _visibleMonth.month);
        rangeStart = addCalendarDays(first, -(first.weekday - 1));
        rangeEnd = addCalendarDays(rangeStart, 41);
      case _CalendarMode.week:
        rangeStart = addCalendarDays(
          _selectedDate,
          -(_selectedDate.weekday - 1),
        );
        rangeEnd = addCalendarDays(rangeStart, 6);
      case _CalendarMode.threeDay:
        rangeStart = _selectedDate;
        rangeEnd = addCalendarDays(_selectedDate, 2);
      case _CalendarMode.day:
        rangeStart = _selectedDate;
        rangeEnd = _selectedDate;
      case _CalendarMode.year:
        rangeStart = DateTime(_visibleMonth.year, 1, 1);
        rangeEnd = DateTime(_visibleMonth.year, 12, 31);
      case _CalendarMode.agenda:
        rangeStart = addCalendarDays(today, -7);
        rangeEnd = addCalendarDays(today, 45);
    }
    final projected = RecurrenceProjector.projectRange(
      store.tasks,
      start: rangeStart,
      end: rangeEnd,
    );
    final tasksByDate = <DateTime, List<Task>>{};
    for (final task in projected) {
      if (task.completed || task.dueDate == null) continue;
      final date = dateOnly(task.dueDate!);
      (tasksByDate[date] ??= []).add(task);
    }
    for (final tasks in tasksByDate.values) {
      tasks.sort((left, right) {
        final time = (left.dueTimeMinutes ?? 1440).compareTo(
          right.dueTimeMinutes ?? 1440,
        );
        if (time != 0) return time;
        return left.id.compareTo(right.id);
      });
    }
    final selectedTasks = tasksByDate[_selectedDate] ?? const <Task>[];
    return Column(
      children: [
        QhPageHeader(
          title: '日历',
          actions: [
            IconButton(
              tooltip: '外部日历',
              onPressed: () => context.push('/external-calendars'),
              icon: const Icon(Symbols.calendar_add_on_rounded),
            ),
            IconButton(
              tooltip: '回到今天',
              onPressed: _goToday,
              icon: const Icon(Symbols.today_rounded),
            ),
            PopupMenuButton<_CalendarMode>(
              tooltip: '切换日历视图',
              initialValue: _mode,
              onSelected: (mode) => setState(() => _mode = mode),
              itemBuilder: (context) => const [
                PopupMenuItem(value: _CalendarMode.month, child: Text('月视图')),
                PopupMenuItem(value: _CalendarMode.week, child: Text('周视图')),
                PopupMenuItem(
                  value: _CalendarMode.threeDay,
                  child: Text('三日视图'),
                ),
                PopupMenuItem(value: _CalendarMode.day, child: Text('日视图')),
                PopupMenuItem(value: _CalendarMode.year, child: Text('年视图')),
                PopupMenuItem(value: _CalendarMode.agenda, child: Text('日程列表')),
              ],
              icon: const Icon(Symbols.calendar_view_month_rounded),
            ),
          ],
        ),
        Expanded(
          child: switch (_mode) {
            _CalendarMode.month => _buildMonth(
              context,
              store: store,
              today: today,
              tasksByDate: tasksByDate,
              selectedTasks: selectedTasks,
            ),
            _CalendarMode.week => _buildWeek(
              context,
              store: store,
              today: today,
              tasksByDate: tasksByDate,
            ),
            _CalendarMode.threeDay => _buildThreeDays(
              context,
              store: store,
              today: today,
              tasksByDate: tasksByDate,
            ),
            _CalendarMode.day => _buildDay(
              context,
              store: store,
              today: today,
              tasksByDate: tasksByDate,
            ),
            _CalendarMode.year => _buildYear(
              context,
              store: store,
              today: today,
              tasksByDate: tasksByDate,
            ),
            _CalendarMode.agenda => _buildAgenda(
              context,
              store: store,
              today: today,
              tasksByDate: tasksByDate,
            ),
          },
        ),
      ],
    );
  }

  Widget _buildMonth(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
    required List<Task> selectedTasks,
  }) {
    final palette = QhPalette.of(context);
    final first = DateTime(_visibleMonth.year, _visibleMonth.month);
    final start = addCalendarDays(first, -(first.weekday - 1));
    final days = List.generate(42, (index) => addCalendarDays(start, index));
    final preferences = ref.watch(appPreferencesProvider);
    final annotatedHeading = preferences.showLunar || preferences.showHolidays;
    final annotations = LunarCalendar.annotations(
      days,
      showLunar: preferences.showLunar,
      showHolidays: preferences.showHolidays,
      showObservances: preferences.showHolidays && preferences.showObservances,
    );
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              0,
              QhSpacing.md,
              QhSpacing.sm,
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: '上个月',
                  onPressed: () => _shiftMonth(-1),
                  icon: const Icon(Symbols.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(
                    '${_visibleMonth.year}年${_visibleMonth.month}月',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: '下个月',
                  onPressed: () => _shiftMonth(1),
                  icon: const Icon(Symbols.chevron_right_rounded),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
            child: Row(
              children: [
                for (final weekday in const ['一', '二', '三', '四', '五', '六', '日'])
                  Expanded(
                    child: Center(
                      child: Text(
                        weekday,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: palette.mutedStrong),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: QhSpacing.xs),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: annotatedHeading ? 82 : 70,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final date = days[index];
              final annotation = annotations[date];
              final secondary = annotation?.secondary ?? '';
              final badge = annotation?.badge;
              final badgeLabel = switch (badge) {
                LunarDayBadge.rest => '休',
                LunarDayBadge.work => '班',
                null => '',
              };
              final inMonth = date.month == _visibleMonth.month;
              final selected = date == _selectedDate;
              final isToday = date == today;
              final taskCount = tasksByDate[date]?.length ?? 0;
              final eventCount = _eventsOn(date).length;
              return Semantics(
                button: true,
                selected: selected,
                label:
                    '${date.month}月${date.day}日'
                    '${isToday ? '，今天' : ''}'
                    '${secondary.isEmpty ? '' : '，$secondary'}'
                    '${badgeLabel.isEmpty ? '' : '，$badgeLabel'}'
                    '，${taskCount + eventCount} 项日程',
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(QhRadii.sm),
                      onTap: () => setState(() => _selectedDate = date),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: annotatedHeading ? 36 : 42,
                            height: annotatedHeading ? 36 : 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: selected
                                  ? palette.primary
                                  : Colors.transparent,
                              border: isToday && !selected
                                  ? Border.all(
                                      color: palette.primary,
                                      width: 1.5,
                                    )
                                  : null,
                            ),
                            child: Text(
                              '${date.day}',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: selected
                                        ? Colors.white
                                        : inMonth
                                        ? date.weekday >= 6
                                              ? palette.holidayRed
                                              : palette.ink
                                        : palette.muted.withValues(alpha: 0.55),
                                  ),
                            ),
                          ),
                          if (secondary.isNotEmpty)
                            Text(
                              secondary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 10,
                                height: 1.2,
                                fontWeight:
                                    annotation?.holidayName.isNotEmpty == true
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: !inMonth
                                    ? palette.muted.withValues(alpha: 0.7)
                                    : annotation?.statutoryHoliday == true
                                    ? palette.holidayRed
                                    : annotation?.holidayName.isNotEmpty == true
                                    ? palette.ink
                                    : palette.mutedStrong,
                              ),
                            )
                          else if (annotatedHeading)
                            const SizedBox(height: 12),
                          const SizedBox(height: 3),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (
                                var dot = 0;
                                dot < (taskCount + eventCount).clamp(0, 3);
                                dot++
                              )
                                Container(
                                  width: 5,
                                  height: 5,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: selected
                                        ? palette.primary
                                        : dot < taskCount
                                        ? palette.green
                                        : palette.violet,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (badgeLabel.isNotEmpty)
                      Positioned(
                        top: 3,
                        right: 4,
                        child: Text(
                          badgeLabel,
                          style: TextStyle(
                            fontSize: 9,
                            height: 1,
                            fontWeight: FontWeight.w600,
                            color: badge == LunarDayBadge.rest
                                ? palette.holidayRed
                                : palette.mutedStrong,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }, childCount: days.length),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.md,
              QhSpacing.md,
              QhSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    taskDateLabel(_selectedDate, today),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => showQuickAddSheet(
                    context,
                    initialText: _quickAddPrefix(_selectedDate),
                  ),
                  icon: const Icon(Symbols.add_rounded, size: 18),
                  label: const Text('添加'),
                ),
              ],
            ),
          ),
        ),
        if (selectedTasks.isEmpty && _eventsOn(_selectedDate).isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: QhSpacing.xl),
              child: Text(
                '这一天没有安排',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
              ),
            ),
          )
        else
          SliverToBoxAdapter(
            child: _CalendarTaskCard(
              tasks: selectedTasks,
              store: store,
              today: today,
              showDate: false,
            ),
          ),
        for (final event in _eventsOn(_selectedDate))
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                QhSpacing.xs,
                QhSpacing.md,
                0,
              ),
              child: _ExternalEventCard(event: event),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 112)),
      ],
    );
  }

  Widget _periodBar(BuildContext context, {String? tooltip}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        0,
        QhSpacing.md,
        QhSpacing.sm,
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: tooltip ?? '上一段时间',
            onPressed: () => _shiftPeriod(-1),
            icon: const Icon(Symbols.chevron_left_rounded),
          ),
          Expanded(
            child: Text(
              _periodLabel(),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          IconButton(
            tooltip: '下一段时间',
            onPressed: () => _shiftPeriod(1),
            icon: const Icon(Symbols.chevron_right_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildWeek(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
  }) {
    final palette = QhPalette.of(context);
    final monday = addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));
    final days = List.generate(
      7,
      (index) => dateOnly(addCalendarDays(monday, index)),
    );
    final tasks = tasksByDate[_selectedDate] ?? const <Task>[];
    return ListView(
      padding: const EdgeInsets.only(bottom: 112),
      children: [
        _periodBar(context),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: QhSpacing.xs),
          child: Row(
            children: [
              for (var index = 0; index < days.length; index++)
                Expanded(
                  child: _WeekDayButton(
                    date: days[index],
                    selected: days[index] == _selectedDate,
                    today: days[index] == today,
                    hasTasks: tasksByDate[days[index]]?.isNotEmpty == true,
                    hasEvents: _eventsOn(days[index]).isNotEmpty,
                    onTap: () => setState(() => _selectedDate = days[index]),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: QhSpacing.sm),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.md,
            QhSpacing.sm,
            QhSpacing.md,
            QhSpacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  taskDateLabel(_selectedDate, today),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton.icon(
                onPressed: () => showQuickAddSheet(
                  context,
                  initialText: _quickAddPrefix(_selectedDate),
                ),
                icon: const Icon(Symbols.add_rounded, size: 18),
                label: const Text('添加'),
              ),
            ],
          ),
        ),
        if (tasks.isEmpty && _eventsOn(_selectedDate).isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: QhSpacing.xl),
            child: Text(
              '这一天没有安排',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
            ),
          )
        else
          _CalendarTaskCard(
            tasks: tasks,
            store: store,
            today: today,
            showDate: false,
          ),
        for (final event in _eventsOn(_selectedDate))
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.xs,
              QhSpacing.md,
              0,
            ),
            child: _ExternalEventCard(event: event),
          ),
      ],
    );
  }

  Widget _buildThreeDays(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
  }) {
    final days = List.generate(
      3,
      (index) => addCalendarDays(_selectedDate, index),
    );
    return Column(
      children: [
        _periodBar(context),
        Expanded(
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              0,
              QhSpacing.md,
              112,
            ),
            children: [
              for (final day in days)
                SizedBox(
                  width: MediaQuery.sizeOf(context).width * 0.62,
                  child: Padding(
                    padding: const EdgeInsets.only(right: QhSpacing.sm),
                    child: Material(
                      color: QhPalette.of(context).surface,
                      borderRadius: BorderRadius.circular(QhRadii.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(QhSpacing.sm),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    taskDateLabel(day, today),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                ),
                                Text(
                                  '${day.day}日',
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: QhPalette.of(
                                          context,
                                        ).mutedStrong,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          Divider(height: 1, color: QhPalette.of(context).line),
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.all(QhSpacing.xs),
                              children: [
                                for (final task
                                    in tasksByDate[day] ?? const <Task>[])
                                  _CompactCalendarTask(
                                    task: task,
                                    store: store,
                                  ),
                                for (final event in _eventsOn(day))
                                  _CompactExternalEvent(event: event),
                                if ((tasksByDate[day] ?? const []).isEmpty &&
                                    _eventsOn(day).isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.all(QhSpacing.md),
                                    child: Text(
                                      '暂无安排',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: QhPalette.of(
                                              context,
                                            ).mutedStrong,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDay(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
  }) {
    final tasks = tasksByDate[_selectedDate] ?? const <Task>[];
    final palette = QhPalette.of(context);
    return ListView(
      padding: const EdgeInsets.only(bottom: 112),
      children: [
        _periodBar(context),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.md,
            QhSpacing.xs,
            QhSpacing.md,
            QhSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  taskDateLabel(_selectedDate, today),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              TextButton.icon(
                onPressed: () => showQuickAddSheet(
                  context,
                  initialText: _quickAddPrefix(_selectedDate),
                ),
                icon: const Icon(Symbols.add_rounded, size: 18),
                label: const Text('添加'),
              ),
            ],
          ),
        ),
        if (tasks.isEmpty && _eventsOn(_selectedDate).isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: QhSpacing.xxl),
            child: Text(
              '这一天没有安排',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
            ),
          )
        else
          _CalendarTaskCard(
            tasks: tasks,
            store: store,
            today: today,
            showDate: false,
          ),
        for (final event in _eventsOn(_selectedDate))
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.xs,
              QhSpacing.md,
              0,
            ),
            child: _ExternalEventCard(event: event),
          ),
      ],
    );
  }

  Widget _buildYear(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
  }) {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _periodBar(context)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.md,
            0,
            QhSpacing.md,
            112,
          ),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: QhSpacing.sm,
              crossAxisSpacing: QhSpacing.sm,
              childAspectRatio: 0.92,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final month = index + 1;
              return _MiniMonth(
                year: _visibleMonth.year,
                month: month,
                selectedDate: _selectedDate,
                today: today,
                tasksByDate: tasksByDate,
                eventsOn: _eventsOn,
                onSelect: (date) {
                  setState(() {
                    _visibleMonth = DateTime(date.year, date.month);
                    _selectedDate = date;
                    _mode = _CalendarMode.month;
                  });
                },
              );
            }, childCount: 12),
          ),
        ),
      ],
    );
  }

  Widget _buildAgenda(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
  }) {
    final palette = QhPalette.of(context);
    final start = addCalendarDays(today, -7);
    final end = addCalendarDays(today, 45);
    final dates =
        tasksByDate.keys
            .where((date) => !date.isBefore(start) && !date.isAfter(end))
            .toList()
          ..sort();
    if (dates.isEmpty) {
      return const QhEmptyState(
        icon: Symbols.event_note_rounded,
        title: '近期没有日程',
        message: '给任务设置日期后，会出现在这里。',
      );
    }
    final children = <Widget>[];
    for (final date in dates) {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.md,
            QhSpacing.sm,
            QhSpacing.md,
            QhSpacing.xs,
          ),
          child: Text(
            taskDateLabel(date, today),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: date.isBefore(today) ? palette.highRed : palette.ink,
            ),
          ),
        ),
      );
      children.add(
        _CalendarTaskCard(
          tasks: tasksByDate[date]!,
          store: store,
          today: today,
          showDate: false,
          margin: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
        ),
      );
    }
    final external =
        _events
            .where(
              (event) =>
                  !event.startDate.isBefore(start) &&
                  !event.startDate.isAfter(end),
            )
            .toList()
          ..sort((left, right) => left.startDate.compareTo(right.startDate));
    for (final event in external) {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.md,
            QhSpacing.sm,
            QhSpacing.md,
            QhSpacing.xs,
          ),
          child: Text(
            '${taskDateLabel(event.startDate, today)} · 外部日历',
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: palette.violet),
          ),
        ),
      );
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
          child: _ExternalEventCard(event: event),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 112),
      children: children,
    );
  }
}

class _WeekDayButton extends StatelessWidget {
  const _WeekDayButton({
    required this.date,
    required this.selected,
    required this.today,
    required this.hasTasks,
    required this.hasEvents,
    required this.onTap,
  });

  final DateTime date;
  final bool selected;
  final bool today;
  final bool hasTasks;
  final bool hasEvents;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    const labels = ['一', '二', '三', '四', '五', '六', '日'];
    return InkWell(
      borderRadius: BorderRadius.circular(QhRadii.md),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: QhSpacing.xs),
        child: Column(
          children: [
            Text(
              labels[date.weekday - 1],
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: palette.mutedStrong),
            ),
            const SizedBox(height: QhSpacing.xs),
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? palette.primary : Colors.transparent,
                shape: BoxShape.circle,
                border: today && !selected
                    ? Border.all(color: palette.primary, width: 1.5)
                    : null,
              ),
              child: Text(
                '${date.day}',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: selected ? Colors.white : palette.ink,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: hasTasks
                    ? palette.green
                    : hasEvents
                    ? palette.violet
                    : Colors.transparent,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactCalendarTask extends StatelessWidget {
  const _CompactCalendarTask({required this.task, required this.store});

  final Task task;
  final TaskStoreState store;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final category = store.category(task.categoryId);
    return Padding(
      padding: const EdgeInsets.only(bottom: QhSpacing.xs),
      child: Material(
        color: colorFromHex(category.color).withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(QhRadii.sm),
        child: InkWell(
          borderRadius: BorderRadius.circular(QhRadii.sm),
          onTap: () => showTaskEditor(context, task.id),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.dueTimeMinutes == null
                      ? '全天'
                      : formatWallTime(task.dueTimeMinutes!),
                  style: Theme.of(
                    context,
                  ).textTheme.labelMedium?.copyWith(color: palette.mutedStrong),
                ),
                const SizedBox(height: 3),
                Text(
                  task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniMonth extends StatelessWidget {
  const _MiniMonth({
    required this.year,
    required this.month,
    required this.selectedDate,
    required this.today,
    required this.tasksByDate,
    required this.eventsOn,
    required this.onSelect,
  });

  final int year;
  final int month;
  final DateTime selectedDate;
  final DateTime today;
  final Map<DateTime, List<Task>> tasksByDate;
  final List<ExternalEvent> Function(DateTime) eventsOn;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final first = DateTime(year, month);
    final start = addCalendarDays(first, -(first.weekday - 1));
    final weeks = List.generate(
      6,
      (week) =>
          List.generate(7, (day) => addCalendarDays(start, week * 7 + day)),
    );
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(QhRadii.lg),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(QhSpacing.xs),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '$month月',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  for (final week in weeks)
                    Expanded(
                      child: Row(
                        children: [
                          for (final date in week)
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => onSelect(date),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 18,
                                      height: 18,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: date == selectedDate
                                            ? palette.primary
                                            : date == today
                                            ? palette.primarySoft
                                            : Colors.transparent,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Text(
                                        '${date.day}',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          color: date == selectedDate
                                              ? Colors.white
                                              : date.month == month
                                              ? palette.ink
                                              : palette.muted.withValues(
                                                  alpha: 0.45,
                                                ),
                                        ),
                                      ),
                                    ),
                                    Container(
                                      width: 3,
                                      height: 3,
                                      margin: const EdgeInsets.only(top: 1),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color:
                                            tasksByDate[date]?.isNotEmpty ==
                                                    true ||
                                                eventsOn(date).isNotEmpty
                                            ? palette.green
                                            : Colors.transparent,
                                      ),
                                    ),
                                  ],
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
      ),
    );
  }
}

class _ExternalEventCard extends StatelessWidget {
  const _ExternalEventCard({required this.event});

  final ExternalEvent event;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final color = colorFromHex(event.color, fallback: palette.violet);
    return Material(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(QhRadii.md),
      child: Padding(
        padding: const EdgeInsets.all(QhSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 4,
              height: 42,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: QhSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${event.allDay || event.startTimeMinutes == null ? '全天' : formatWallTime(event.startTimeMinutes!)}'
                    ' · ${event.calendarName}'
                    '${event.location.isEmpty ? '' : ' · ${event.location}'}',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
                  ),
                  Text(
                    '只读外部日程',
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: color),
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

class _CompactExternalEvent extends StatelessWidget {
  const _CompactExternalEvent({required this.event});

  final ExternalEvent event;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final color = colorFromHex(event.color, fallback: palette.violet);
    return Container(
      margin: const EdgeInsets.only(bottom: QhSpacing.xs),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(QhRadii.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            event.allDay || event.startTimeMinutes == null
                ? '全天'
                : formatWallTime(event.startTimeMinutes!),
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: color),
          ),
          const SizedBox(height: 3),
          Text(
            event.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _CalendarTaskCard extends ConsumerWidget {
  const _CalendarTaskCard({
    required this.tasks,
    required this.store,
    required this.today,
    required this.showDate,
    this.margin = const EdgeInsets.symmetric(horizontal: QhSpacing.md),
  });

  final List<Task> tasks;
  final TaskStoreState store;
  final DateTime today;
  final bool showDate;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: margin,
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(QhRadii.lg),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var index = 0; index < tasks.length; index++) ...[
              if (index > 0)
                Divider(height: 1, indent: 64, color: palette.line),
              TaskRow(
                task: tasks[index],
                category: store.category(tasks[index].categoryId),
                today: today,
                showDate: showDate,
                onTap: () => showTaskEditor(context, tasks[index].id),
                onToggle: () {
                  final task = tasks[index];
                  final completed = !task.completed;
                  if (task.occurrenceDate == null) {
                    ref
                        .read(taskControllerProvider.notifier)
                        .setCompleted(task.id, completed);
                  } else {
                    ref
                        .read(taskControllerProvider.notifier)
                        .setOccurrenceCompleted(
                          task.id,
                          task.occurrenceDate!,
                          completed,
                        );
                  }
                  if (completed) {
                    showQhMessage(
                      ScaffoldMessenger.of(context),
                      '已完成“${task.title}”',
                      actionLabel: '撤销',
                      onAction: () {
                        if (task.occurrenceDate == null) {
                          ref
                              .read(taskControllerProvider.notifier)
                              .setCompleted(task.id, false);
                        } else {
                          ref
                              .read(taskControllerProvider.notifier)
                              .setOccurrenceCompleted(
                                task.id,
                                task.occurrenceDate!,
                                false,
                              );
                        }
                      },
                    );
                  }
                },
                onDelete: () {
                  final task = tasks[index];
                  ref
                      .read(taskControllerProvider.notifier)
                      .moveToTrash(task.id);
                  showQhMessage(
                    ScaffoldMessenger.of(context),
                    '已删除“${task.title}”',
                    actionLabel: '撤销',
                    onAction: () {
                      ref
                          .read(taskControllerProvider.notifier)
                          .restoreFromTrash(task.id);
                    },
                  );
                },
                onLongPress: () => showTaskEditor(context, tasks[index].id),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

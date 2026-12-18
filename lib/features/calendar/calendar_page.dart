import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../../application/navigation_controller.dart';
import '../../application/external_calendar_controller.dart';
import '../../application/organizer_controller.dart';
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

enum _CalendarMenuAction {
  month,
  weekGrid,
  weekList,
  threeDay,
  day,
  year,
  agenda,
}

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});

  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  _CalendarMode _mode = _CalendarMode.month;
  bool _weekGrid = true;
  DateTime? _threeDayAnchor;
  List<ExternalEvent> _events = const [];
  final _timelineController = ScrollController();

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _visibleMonth = DateTime(now.year, now.month);
  }

  @override
  void dispose() {
    _timelineController.dispose();
    super.dispose();
  }

  void _goToday() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _selectedDate = today;
      _visibleMonth = DateTime(now.year, now.month);
      _threeDayAnchor = today;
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
    if (_mode == _CalendarMode.threeDay) {
      final start = addCalendarDays(
        _threeDayAnchor ?? _selectedDate,
        3 * direction,
      );
      setState(() {
        _threeDayAnchor = start;
        _selectedDate = start;
        _visibleMonth = DateTime(start.year, start.month);
      });
      return;
    }
    final days = switch (_mode) {
      _CalendarMode.week => 7 * direction,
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
    final threeStart = _threeDayAnchor ?? _selectedDate;
    return switch (_mode) {
      _CalendarMode.month => '${_visibleMonth.year}年${_visibleMonth.month}月',
      _CalendarMode.week =>
        '${monday.month}月${monday.day}日 - '
            '${addCalendarDays(monday, 6).month}月'
            '${addCalendarDays(monday, 6).day}日',
      _CalendarMode.threeDay =>
        '${threeStart.month}月${threeStart.day}日 - '
            '${addCalendarDays(threeStart, 2).month}月'
            '${addCalendarDays(threeStart, 2).day}日',
      _CalendarMode.day || _CalendarMode.agenda =>
        '${_selectedDate.year}年${_selectedDate.month}月${_selectedDate.day}日',
      _CalendarMode.year => '${_visibleMonth.year}年',
    };
  }

  String _quickAddPrefix(DateTime date) {
    return '${date.year}年${date.month}月${date.day}日 ';
  }

  Future<void> _showCalendarFilterSheet(BuildContext context) async {
    final store = ref.read(taskControllerProvider);
    final organizer = ref.read(organizerControllerProvider);
    final preferences = ref.read(appPreferencesProvider);
    var selectedCategories = preferences.calendarCategoryIds.toSet();
    var selectedProject = preferences.calendarProjectId;
    var selectedTag = preferences.calendarTagId;
    var selectedPriority = preferences.calendarPriority;
    final categories = store.categories;
    final projects = store.projects;
    final allTags = organizer.tags
        .where((tag) => !tag.deleted)
        .toList(growable: false);
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final projectTags = allTags
              .where(
                (tag) =>
                    selectedProject == '全部' || tag.projectId == selectedProject,
              )
              .toList(growable: false);
          if (selectedTag != '全部' &&
              !projectTags.any((tag) => tag.id == selectedTag)) {
            selectedTag = '全部';
          }
          final palette = QhPalette.of(context);
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.82,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.lg,
                      QhSpacing.sm,
                      QhSpacing.xs,
                      QhSpacing.xs,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '筛选',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭筛选',
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const Icon(Symbols.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: palette.line),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(
                        QhSpacing.lg,
                        QhSpacing.md,
                        QhSpacing.lg,
                        QhSpacing.md,
                      ),
                      children: [
                        _FilterSheetSection(
                          title: '来源/分类',
                          children: [
                            ChoiceChip(
                              key: const ValueKey('calendar-filter-all'),
                              label: const Text('全部来源'),
                              selected: selectedCategories.isEmpty,
                              onSelected: (_) => setSheetState(
                                () => selectedCategories = <String>{},
                              ),
                            ),
                            for (final category in categories)
                              ChoiceChip(
                                key: ValueKey(
                                  'calendar-filter-category-${category.id}',
                                ),
                                avatar: Text(category.icon),
                                label: Text(category.name),
                                selected: selectedCategories.contains(
                                  category.id,
                                ),
                                onSelected: (_) {
                                  final next = {...selectedCategories};
                                  if (next.contains(category.id)) {
                                    next.remove(category.id);
                                  } else {
                                    next.add(category.id);
                                  }
                                  if (categories.isNotEmpty &&
                                      next.containsAll(
                                        categories.map((item) => item.id),
                                      )) {
                                    next.clear();
                                  }
                                  setSheetState(
                                    () => selectedCategories = next,
                                  );
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: QhSpacing.md),
                        _FilterSheetSection(
                          title: '清单',
                          children: [
                            ChoiceChip(
                              key: const ValueKey(
                                'calendar-filter-project-all',
                              ),
                              label: const Text('全部清单'),
                              selected: selectedProject == '全部',
                              onSelected: (_) => setSheetState(() {
                                selectedProject = '全部';
                                selectedTag = '全部';
                              }),
                            ),
                            for (final project in projects)
                              ChoiceChip(
                                key: ValueKey(
                                  'calendar-filter-project-${project.id}',
                                ),
                                label: Text(project.name),
                                selected: selectedProject == project.id,
                                onSelected: (_) => setSheetState(() {
                                  selectedProject = project.id;
                                  if (selectedTag != '全部' &&
                                      !allTags.any(
                                        (tag) =>
                                            tag.id == selectedTag &&
                                            tag.projectId == project.id,
                                      )) {
                                    selectedTag = '全部';
                                  }
                                }),
                              ),
                          ],
                        ),
                        if (projectTags.isNotEmpty) ...[
                          const SizedBox(height: QhSpacing.md),
                          _FilterSheetSection(
                            title: '标签',
                            children: [
                              ChoiceChip(
                                key: const ValueKey('calendar-filter-tag-all'),
                                label: const Text('全部标签'),
                                selected: selectedTag == '全部',
                                onSelected: (_) =>
                                    setSheetState(() => selectedTag = '全部'),
                              ),
                              for (final tag in projectTags)
                                ChoiceChip(
                                  key: ValueKey(
                                    'calendar-filter-tag-${tag.id}',
                                  ),
                                  label: Text('#${tag.name}'),
                                  selected: selectedTag == tag.id,
                                  onSelected: (_) =>
                                      setSheetState(() => selectedTag = tag.id),
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: QhSpacing.md),
                        _FilterSheetSection(
                          title: '优先级',
                          children: [
                            ChoiceChip(
                              label: const Text('全部优先级'),
                              selected: selectedPriority == '全部',
                              onSelected: (_) =>
                                  setSheetState(() => selectedPriority = '全部'),
                            ),
                            for (final priority in TaskPriority.values)
                              ChoiceChip(
                                label: Text(priority.label),
                                selected:
                                    selectedPriority == priority.wireValue,
                                onSelected: (_) => setSheetState(
                                  () => selectedPriority = priority.wireValue,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: palette.line),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.md,
                      QhSpacing.xs,
                      QhSpacing.md,
                      QhSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        TextButton(
                          key: const ValueKey('calendar-filter-clear'),
                          onPressed: () => setSheetState(() {
                            selectedCategories = <String>{};
                            selectedProject = '全部';
                            selectedTag = '全部';
                            selectedPriority = '全部';
                          }),
                          child: const Text('清除筛选'),
                        ),
                        const Spacer(),
                        FilledButton(
                          key: const ValueKey('calendar-filter-apply'),
                          onPressed: () => Navigator.of(sheetContext).pop(true),
                          child: const Text('应用'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (result != true || !mounted) return;
    ref
        .read(appPreferencesProvider.notifier)
        .setCalendarFilter(
          categoryIds: selectedCategories,
          projectId: selectedProject,
          tagId: selectedTag,
          priority: selectedPriority,
        );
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
          final requested = dateOnly(focused.date);
          _selectedDate = requested;
          _visibleMonth = DateTime(focused.date.year, focused.date.month);
          if (focused.view == CalendarTargetView.threeDay) {
            _threeDayAnchor = requested;
          }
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
    final organizer = ref.watch(organizerControllerProvider);
    final preferences = ref.watch(appPreferencesProvider);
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
        final start = _threeDayAnchor ?? _selectedDate;
        rangeStart = start;
        rangeEnd = addCalendarDays(start, 2);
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
    final selectedTagName = organizer.tags
        .where((tag) => tag.id == preferences.calendarTagId)
        .map((tag) => tag.name)
        .firstOrNull;
    bool matchesCalendarFilter(Task task) {
      if (preferences.calendarCategoryIds.isNotEmpty &&
          !preferences.calendarCategoryIds.contains(task.categoryId)) {
        return false;
      }
      if (preferences.calendarProjectId != '全部' &&
          task.projectId != preferences.calendarProjectId) {
        return false;
      }
      if (preferences.calendarTagId != '全部') {
        final matchesTag =
            task.labels.contains(preferences.calendarTagId) ||
            (selectedTagName != null &&
                task.labels.any(
                  (label) =>
                      label.toLowerCase() == selectedTagName.toLowerCase(),
                ));
        if (!matchesTag) return false;
      }
      if (preferences.calendarPriority != '全部' &&
          task.priority.wireValue != preferences.calendarPriority) {
        return false;
      }
      return true;
    }

    final tasksByDate = <DateTime, List<Task>>{};
    for (final task in projected) {
      if (task.completed || !matchesCalendarFilter(task)) continue;
      final start = task.dueDate ?? task.endDate;
      if (start == null) continue;
      final first = dateOnly(start);
      final rawEnd = task.endDate == null ? first : dateOnly(task.endDate!);
      final last = rawEnd.isBefore(first) ? first : rawEnd;
      for (var day = first; !day.isAfter(last); day = addCalendarDays(day, 1)) {
        (tasksByDate[day] ??= []).add(task);
      }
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
    final activeFilterCount =
        (preferences.calendarCategoryIds.isNotEmpty ? 1 : 0) +
        (preferences.calendarProjectId != '全部' ? 1 : 0) +
        (preferences.calendarTagId != '全部' ? 1 : 0) +
        (preferences.calendarPriority != '全部' ? 1 : 0);
    return Column(
      children: [
        QhPageHeader(
          title: '日历',
          actions: [
            IconButton(
              tooltip: '筛选日程',
              onPressed: () => _showCalendarFilterSheet(context),
              icon: Badge(
                isLabelVisible: activeFilterCount > 0,
                label: Text('$activeFilterCount'),
                child: const Icon(Symbols.filter_list_rounded),
              ),
            ),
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
            PopupMenuButton<_CalendarMenuAction>(
              tooltip: '切换日历视图',
              onSelected: (action) => setState(() {
                switch (action) {
                  case _CalendarMenuAction.month:
                    _mode = _CalendarMode.month;
                  case _CalendarMenuAction.weekGrid:
                    _mode = _CalendarMode.week;
                    _weekGrid = true;
                  case _CalendarMenuAction.weekList:
                    _mode = _CalendarMode.week;
                    _weekGrid = false;
                  case _CalendarMenuAction.threeDay:
                    _mode = _CalendarMode.threeDay;
                    _threeDayAnchor = _selectedDate;
                  case _CalendarMenuAction.day:
                    _mode = _CalendarMode.day;
                  case _CalendarMenuAction.year:
                    _mode = _CalendarMode.year;
                  case _CalendarMenuAction.agenda:
                    _mode = _CalendarMode.agenda;
                }
              }),
              itemBuilder: (context) => [
                _calendarModeItem(
                  _CalendarMenuAction.month,
                  _CalendarMode.month,
                  '月视图',
                ),
                _calendarModeItem(
                  _CalendarMenuAction.weekGrid,
                  _CalendarMode.week,
                  '周网格',
                  selected: _weekGrid,
                ),
                _calendarModeItem(
                  _CalendarMenuAction.weekList,
                  _CalendarMode.week,
                  '周列表',
                  selected: !_weekGrid,
                ),
                _calendarModeItem(
                  _CalendarMenuAction.threeDay,
                  _CalendarMode.threeDay,
                  '三日视图',
                ),
                _calendarModeItem(
                  _CalendarMenuAction.day,
                  _CalendarMode.day,
                  '日视图',
                ),
                _calendarModeItem(
                  _CalendarMenuAction.year,
                  _CalendarMode.year,
                  '年视图',
                ),
                _calendarModeItem(
                  _CalendarMenuAction.agenda,
                  _CalendarMode.agenda,
                  '日程列表',
                ),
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
            _CalendarMode.week =>
              _weekGrid
                  ? _buildWeekGrid(
                      context,
                      store: store,
                      today: today,
                      tasksByDate: tasksByDate,
                    )
                  : _buildWeek(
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

  PopupMenuItem<_CalendarMenuAction> _calendarModeItem(
    _CalendarMenuAction action,
    _CalendarMode mode,
    String label, {
    bool? selected,
  }) {
    final active = selected ?? _mode == mode;
    return PopupMenuItem<_CalendarMenuAction>(
      key: ValueKey('calendar-action-${action.name}'),
      value: action,
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: active ? const Icon(Symbols.check_rounded, size: 18) : null,
          ),
          const SizedBox(width: 8),
          Text(label),
        ],
      ),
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

  Widget _buildWeekGrid(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
  }) {
    final monday = addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));
    final days = List.generate(
      7,
      (index) => dateOnly(addCalendarDays(monday, index)),
    );
    return Column(
      children: [
        _periodBar(context),
        Expanded(
          child: _CalendarTimeline(
            days: days,
            tasksByDate: tasksByDate,
            eventsByDate: {for (final day in days) day: _eventsOn(day)},
            today: today,
            store: store,
            scrollController: _timelineController,
            onOpenTask: (task) => showTaskEntry(context, task),
            onAddSlot: _openSlotQuickAdd,
            onSelectDay: (day) => setState(() => _selectedDate = day),
            onExternalTap: (event) => showQhMessage(
              ScaffoldMessenger.of(context),
              '外部日历“${event.calendarName}”为只读日程',
            ),
          ),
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
    final start = _threeDayAnchor ?? _selectedDate;
    final days = List.generate(3, (index) => addCalendarDays(start, index));
    return Column(
      children: [
        _periodBar(context),
        Expanded(
          child: _CalendarTimeline(
            days: days,
            tasksByDate: tasksByDate,
            eventsByDate: {for (final day in days) day: _eventsOn(day)},
            today: today,
            store: store,
            scrollController: _timelineController,
            onOpenTask: (task) => showTaskEntry(context, task),
            onAddSlot: _openSlotQuickAdd,
            onSelectDay: (day) => setState(() => _selectedDate = day),
            onExternalTap: (event) => showQhMessage(
              ScaffoldMessenger.of(context),
              '外部日历“${event.calendarName}”为只读日程',
            ),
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
    return Column(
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
        Expanded(
          child: _CalendarTimeline(
            days: [_selectedDate],
            tasksByDate: {_selectedDate: tasks},
            eventsByDate: {_selectedDate: _eventsOn(_selectedDate)},
            today: today,
            store: store,
            scrollController: _timelineController,
            onOpenTask: (task) => showTaskEntry(context, task),
            onAddSlot: _openSlotQuickAdd,
            onExternalTap: (event) => showQhMessage(
              ScaffoldMessenger.of(context),
              '外部日历“${event.calendarName}”为只读日程',
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openSlotQuickAdd(DateTime date, int minutes) async {
    await showQuickAddSheet(
      context,
      initialText: '${_quickAddPrefix(date)}${formatWallTime(minutes)} ',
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

class _FilterSheetSection extends StatelessWidget {
  const _FilterSheetSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: QhSpacing.xs),
        Wrap(
          spacing: QhSpacing.xs,
          runSpacing: QhSpacing.xs,
          children: children,
        ),
      ],
    );
  }
}

class _CalendarTimeline extends StatelessWidget {
  const _CalendarTimeline({
    required this.days,
    required this.tasksByDate,
    required this.eventsByDate,
    required this.today,
    required this.store,
    required this.scrollController,
    required this.onOpenTask,
    required this.onAddSlot,
    this.onSelectDay,
    required this.onExternalTap,
  });

  static const _hourHeight = 56.0;
  static const _timeGutter = 48.0;

  final List<DateTime> days;
  final Map<DateTime, List<Task>> tasksByDate;
  final Map<DateTime, List<ExternalEvent>> eventsByDate;
  final DateTime today;
  final TaskStoreState store;
  final ScrollController scrollController;
  final ValueChanged<Task> onOpenTask;
  final void Function(DateTime date, int minutes) onAddSlot;
  final ValueChanged<DateTime>? onSelectDay;
  final ValueChanged<ExternalEvent> onExternalTap;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final dayWidth = days.length == 1
            ? (constraints.maxWidth - _timeGutter)
                  .clamp(160.0, 640.0)
                  .toDouble()
            : 150.0;
        final gridWidth = _timeGutter + days.length * dayWidth;
        return Scrollbar(
          controller: scrollController,
          child: SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.only(bottom: 112),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: gridWidth,
                child: Column(
                  children: [
                    Row(
                      children: [
                        const SizedBox(width: _timeGutter),
                        for (final day in days)
                          SizedBox(
                            width: dayWidth,
                            child: _timelineDayHeader(
                              context,
                              day,
                              isToday: day == today,
                            ),
                          ),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(
                          width: _timeGutter,
                          child: Padding(
                            padding: EdgeInsets.only(top: 6, right: 6),
                            child: Text(
                              '全天',
                              textAlign: TextAlign.right,
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                        for (final day in days)
                          SizedBox(
                            width: dayWidth,
                            child: _allDayRow(
                              context,
                              day,
                              tasksByDate[day] ?? const <Task>[],
                              eventsByDate[day] ?? const <ExternalEvent>[],
                            ),
                          ),
                      ],
                    ),
                    SizedBox(
                      height: 24 * _hourHeight,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: _timeGutter,
                            child: Column(
                              children: [
                                for (var hour = 0; hour < 24; hour++)
                                  SizedBox(
                                    height: _hourHeight,
                                    child: Align(
                                      alignment: Alignment.topRight,
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          right: 6,
                                        ),
                                        child: Text(
                                          hour == 0
                                              ? ''
                                              : '${hour.toString().padLeft(2, '0')}:00',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: palette.mutedStrong,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          for (final day in days)
                            _TimelineDayColumn(
                              day: day,
                              width: dayWidth,
                              hourHeight: _hourHeight,
                              tasks: tasksByDate[day] ?? const <Task>[],
                              events:
                                  eventsByDate[day] ?? const <ExternalEvent>[],
                              today: today,
                              store: store,
                              onOpenTask: onOpenTask,
                              onAddSlot: onAddSlot,
                              onExternalTap: onExternalTap,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _timelineDayHeader(
    BuildContext context,
    DateTime day, {
    required bool isToday,
  }) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onSelectDay == null ? null : () => onSelectDay!(day),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            taskDateLabel(day, today),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: isToday ? palette.primary : palette.ink,
            ),
          ),
        ),
      ),
    );
  }

  Widget _allDayRow(
    BuildContext context,
    DateTime day,
    List<Task> tasks,
    List<ExternalEvent> events,
  ) {
    final allDayTasks = tasks.where((task) => !_isTimedOnDay(task, day));
    final allDayEvents = events.where(
      (event) => event.allDay || !_eventStartsOn(event, day),
    );
    final values = [...allDayTasks, ...allDayEvents];
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
        child: values.isEmpty
            ? const SizedBox(height: 28)
            : Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final task in allDayTasks)
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(task.title, overflow: TextOverflow.ellipsis),
                      onPressed: () => onOpenTask(task),
                    ),
                  for (final event in allDayEvents)
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: CircleAvatar(
                        radius: 4,
                        backgroundColor: colorFromHex(event.color),
                      ),
                      label: Text(event.title, overflow: TextOverflow.ellipsis),
                      onPressed: () => onExternalTap(event),
                    ),
                ],
              ),
      ),
    );
  }

  static bool _isTimedOnDay(Task task, DateTime day) {
    final start = task.dueDate ?? task.endDate;
    return task.dueTimeMinutes != null &&
        start != null &&
        dateOnly(start) == day;
  }

  static bool _eventStartsOn(ExternalEvent event, DateTime day) {
    return !event.allDay &&
        event.startTimeMinutes != null &&
        event.startDate == day &&
        event.endDate == day;
  }
}

class _TimelineDayColumn extends StatelessWidget {
  const _TimelineDayColumn({
    required this.day,
    required this.width,
    required this.hourHeight,
    required this.tasks,
    required this.events,
    required this.today,
    required this.store,
    required this.onOpenTask,
    required this.onAddSlot,
    required this.onExternalTap,
  });

  final DateTime day;
  final double width;
  final double hourHeight;
  final List<Task> tasks;
  final List<ExternalEvent> events;
  final DateTime today;
  final TaskStoreState store;
  final ValueChanged<Task> onOpenTask;
  final void Function(DateTime date, int minutes) onAddSlot;
  final ValueChanged<ExternalEvent> onExternalTap;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final blocks = _placedBlocks();
    final now = DateTime.now();
    final showNow = day == dateOnly(now);
    final nowOffset = (now.hour * 60 + now.minute) / 60 * hourHeight;
    return SizedBox(
      key: ValueKey('timeline-day-${isoDate(day)}'),
      width: width,
      height: 24 * hourHeight,
      child: Stack(
        children: [
          Positioned.fill(
            child: Column(
              children: [
                for (var hour = 0; hour < 24; hour++)
                  Container(
                    height: hourHeight,
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: palette.line, width: 0.7),
                        left: BorderSide(color: palette.line, width: 0.7),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Positioned.fill(
            child: GestureDetector(
              key: ValueKey('timeline-slot-${isoDate(day)}'),
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              onTapUp: (details) {
                final raw = (details.localPosition.dy / hourHeight * 60)
                    .floor()
                    .clamp(0, 1439);
                onAddSlot(day, (raw ~/ 30) * 30);
              },
            ),
          ),
          if (showNow)
            Positioned(
              top: nowOffset,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Container(height: 1.5, color: palette.highRed),
              ),
            ),
          for (final block in blocks)
            Positioned(
              top: block.start / 60 * hourHeight,
              left: 2 + (width - 4) * block.column / block.maxColumns,
              width:
                  (width - 4) / block.maxColumns -
                  (block.maxColumns > 1 ? 1 : 0),
              height: ((block.end - block.start) / 60 * hourHeight)
                  .clamp(28.0, 24 * hourHeight)
                  .toDouble(),
              child: Material(
                color: block.task != null
                    ? colorFromHex(
                        store.category(block.task!.categoryId).color,
                      ).withValues(alpha: 0.2)
                    : colorFromHex(block.event!.color).withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(5),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => block.task != null
                      ? onOpenTask(block.task!)
                      : onExternalTap(block.event!),
                  child: ClipRect(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 3, 4, 2),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Text(
                          block.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: palette.ink,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<_TimelineBlock> _placedBlocks() {
    final blocks = <_TimelineBlock>[];
    for (final task in tasks) {
      if (!_CalendarTimeline._isTimedOnDay(task, day)) continue;
      final start = task.dueTimeMinutes!;
      final endsOnStartDay =
          task.endDate == null || dateOnly(task.endDate!) == day;
      final end =
          endsOnStartDay &&
              task.endTimeMinutes != null &&
              task.endTimeMinutes! > start
          ? task.endTimeMinutes!
          : (start + 30).clamp(start, 1440);
      blocks.add(
        _TimelineBlock(start: start, end: end, title: task.title, task: task),
      );
    }
    for (final event in events) {
      if (!_CalendarTimeline._eventStartsOn(event, day)) continue;
      final start = event.startTimeMinutes!;
      final end = event.endTimeMinutes != null && event.endTimeMinutes! > start
          ? event.endTimeMinutes!
          : (start + 30).clamp(start, 1440);
      blocks.add(
        _TimelineBlock(
          start: start,
          end: end,
          title: event.title,
          event: event,
        ),
      );
    }
    blocks.sort((left, right) {
      final start = left.start.compareTo(right.start);
      if (start != 0) return start;
      final end = right.end.compareTo(left.end);
      return end != 0 ? end : left.title.compareTo(right.title);
    });
    var cursor = 0;
    while (cursor < blocks.length) {
      final clusterStart = cursor;
      var clusterEnd = blocks[cursor].end;
      cursor++;
      while (cursor < blocks.length && blocks[cursor].start < clusterEnd) {
        if (blocks[cursor].end > clusterEnd) clusterEnd = blocks[cursor].end;
        cursor++;
      }
      final cluster = blocks.sublist(clusterStart, cursor);
      final columnEnds = <int>[];
      var maxColumns = 1;
      for (final block in cluster) {
        var column = 0;
        while (column < columnEnds.length && columnEnds[column] > block.start) {
          column++;
        }
        if (column == columnEnds.length) {
          columnEnds.add(block.end);
        } else {
          columnEnds[column] = block.end;
        }
        block.column = column;
        maxColumns = maxColumns < column + 1 ? column + 1 : maxColumns;
      }
      for (final block in cluster) {
        block.maxColumns = maxColumns;
      }
    }
    return blocks;
  }
}

class _TimelineBlock {
  _TimelineBlock({
    required this.start,
    required this.end,
    required this.title,
    this.task,
    this.event,
  });

  final int start;
  final int end;
  final String title;
  final Task? task;
  final ExternalEvent? event;
  int column = 0;
  int maxColumns = 1;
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
                onTap: () => showTaskEntry(context, tasks[index]),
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
                onLongPress: () => showTaskEntry(context, tasks[index]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

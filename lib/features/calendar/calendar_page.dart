import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/lunar_calendar.dart';
import '../../domain/services/recurrence.dart';
import '../tasks/task_editor_sheet.dart';
import '../tasks/task_row.dart';

enum _CalendarMode { month, week, threeDay, day, year, agenda }

enum _CalendarMonthStyle { compact, schedule }

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});

  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  _CalendarMode _mode = _CalendarMode.month;
  _CalendarMonthStyle _monthStyle = _CalendarMonthStyle.schedule;
  bool _weekGrid = true;
  DateTime? _expandedDate;
  DateTime? _monthExpansionAnchor;
  bool _searchOpen = false;
  final _searchController = TextEditingController();
  String _query = '';
  bool _searchAllLists = true;
  List<ExternalEvent> _events = const [];
  final _timelineController = ScrollController();
  late final CalendarDrawerBlockController _drawerBlockController;
  late final CalendarExpandedActiveController _expandedActiveController;
  String? _lastSavedCalendarState;

  @override
  void initState() {
    super.initState();
    _drawerBlockController = ref.read(calendarDrawerBlockedProvider.notifier);
    _expandedActiveController = ref.read(
      calendarExpandedActiveProvider.notifier,
    );
    final preferences = ref.read(sharedPreferencesProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _selectedDate =
        parseIsoDate(preferences.getString('calendar.selected_date')) ?? today;
    _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);
    final mode = preferences.getString('calendar.mode');
    _mode = _CalendarMode.values.firstWhere(
      (item) => item.name == mode,
      orElse: () => _CalendarMode.month,
    );
    final style = preferences.getString('calendar.month_style');
    _monthStyle = _CalendarMonthStyle.values.firstWhere(
      (item) => item.name == style,
      orElse: () => _CalendarMonthStyle.schedule,
    );
    _weekGrid = preferences.getBool('calendar.week_grid') ?? true;
  }

  @override
  void dispose() {
    _timelineController.dispose();
    _searchController.dispose();
    _drawerBlockController.setBlocked(false);
    _expandedActiveController.setActive(false);
    super.dispose();
  }

  void _goToday() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _selectedDate = today;
      _visibleMonth = DateTime(now.year, now.month);
      _expandedDate = null;
      _monthExpansionAnchor = null;
    });
  }

  int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  void _onMonthChanged(DateTime month) {
    final day = _selectedDate.day.clamp(
      1,
      _daysInMonth(month.year, month.month),
    );
    final selected = DateTime(month.year, month.month, day);
    setState(() {
      _selectedDate = selected;
      _visibleMonth = DateTime(month.year, month.month);
      _expandedDate = null;
      _monthExpansionAnchor = null;
    });
  }

  void _shiftPeriod(int direction) {
    DateTime next;
    switch (_mode) {
      case _CalendarMode.year:
        final year = _selectedDate.year + direction;
        next = DateTime(
          year,
          _selectedDate.month,
          _selectedDate.day.clamp(1, _daysInMonth(year, _selectedDate.month)),
        );
      case _CalendarMode.month:
        final month = DateTime(
          _selectedDate.year,
          _selectedDate.month + direction,
        );
        next = DateTime(
          month.year,
          month.month,
          _selectedDate.day.clamp(1, _daysInMonth(month.year, month.month)),
        );
      case _CalendarMode.week:
        next = addCalendarDays(_selectedDate, 7 * direction);
      case _CalendarMode.threeDay:
        next = addCalendarDays(_selectedDate, 3 * direction);
      case _CalendarMode.agenda:
      case _CalendarMode.day:
        next = addCalendarDays(_selectedDate, direction);
    }
    setState(() {
      _selectedDate = dateOnly(next);
      _visibleMonth = DateTime(next.year, next.month);
      _expandedDate = null;
      _monthExpansionAnchor = null;
    });
  }

  String _modeTitle(_CalendarMode mode) {
    return switch (mode) {
      _CalendarMode.agenda => '列表',
      _CalendarMode.year => '年',
      _CalendarMode.month => '月',
      _CalendarMode.week => '周',
      _CalendarMode.threeDay => '3日',
      _CalendarMode.day => '日',
    };
  }

  String _periodLabel() {
    final monday = addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));
    return switch (_mode) {
      _CalendarMode.month => '${_selectedDate.year}年${_selectedDate.month}月',
      _CalendarMode.week =>
        '${monday.month}月${monday.day}日 – '
            '${addCalendarDays(monday, 6).month}月'
            '${addCalendarDays(monday, 6).day}日',
      _CalendarMode.threeDay =>
        '${_selectedDate.month}月${_selectedDate.day}日 · 三日',
      _CalendarMode.day => todayDisplayLabel(_selectedDate),
      _CalendarMode.agenda => '${_selectedDate.month}月${_selectedDate.day}日 起',
      _CalendarMode.year => '${_selectedDate.year}年',
    };
  }

  String _compactPeriodLabel() {
    final monday = addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));
    return switch (_mode) {
      _CalendarMode.month =>
        '${_selectedDate.year}.${_selectedDate.month.toString().padLeft(2, '0')}',
      _CalendarMode.week =>
        '${monday.month}.${monday.day}–'
            '${addCalendarDays(monday, 6).month}.${addCalendarDays(monday, 6).day}',
      _CalendarMode.threeDay =>
        '${_selectedDate.month}.${_selectedDate.day} · 3日',
      _CalendarMode.day => '${_selectedDate.month}月${_selectedDate.day}日',
      _CalendarMode.agenda => '${_selectedDate.month}月${_selectedDate.day}日',
      _CalendarMode.year => '${_selectedDate.year}',
    };
  }

  ({DateTime start, DateTime end}) _rangeForMode(DateTime today) {
    final selected = dateOnly(_selectedDate);
    switch (_mode) {
      case _CalendarMode.month:
        return (
          start: DateTime(selected.year, selected.month, 1),
          end: DateTime(selected.year, selected.month + 1, 0),
        );
      case _CalendarMode.year:
        return (
          start: DateTime(selected.year, 1, 1),
          end: DateTime(selected.year, 12, 31),
        );
      case _CalendarMode.week:
        final monday = addCalendarDays(selected, -(selected.weekday - 1));
        return (start: monday, end: addCalendarDays(monday, 6));
      case _CalendarMode.threeDay:
        return (start: selected, end: addCalendarDays(selected, 2));
      case _CalendarMode.day:
        return (start: selected, end: selected);
      case _CalendarMode.agenda:
        return (start: selected, end: addCalendarDays(selected, 6));
    }
  }

  void _setMode(_CalendarMode mode) {
    setState(() {
      _mode = mode;
      _expandedDate = null;
      _monthExpansionAnchor = null;
    });
  }

  void _toggleSearch() {
    if (_searchOpen) {
      _closeSearch();
    } else {
      setState(() {
        _searchOpen = true;
        _expandedDate = null;
        _monthExpansionAnchor = null;
      });
      ref.read(searchOverlayActiveProvider.notifier).setActive(true);
    }
  }

  void _closeSearch() {
    if (!_searchOpen) return;
    _searchController.clear();
    setState(() {
      _searchOpen = false;
      _query = '';
      _searchAllLists = true;
    });
    ref.read(searchOverlayActiveProvider.notifier).setActive(false);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDate = dateOnly(picked);
      _visibleMonth = DateTime(picked.year, picked.month);
      _expandedDate = null;
      _monthExpansionAnchor = null;
    });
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
      showDragHandle: false,
      isDismissible: false,
      enableDrag: false,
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
                maxHeight: MediaQuery.sizeOf(context).height * 0.84,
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
    ref.listen(searchCloseRequestProvider, (_, _) {
      if (_searchOpen) _closeSearch();
    });
    ref.listen(calendarCollapseRequestProvider, (_, _) {
      if (_expandedDate != null) {
        setState(() {
          _expandedDate = null;
          _monthExpansionAnchor = null;
        });
      }
    });
    final focused = ref.watch(calendarFocusProvider);
    if (focused != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          final requested = dateOnly(focused.date);
          _selectedDate = requested;
          _visibleMonth = DateTime(focused.date.year, focused.date.month);
          _expandedDate = null;
          _monthExpansionAnchor = null;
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
    var preferences = ref.watch(appPreferencesProvider);
    if (preferences.calendarProjectId != '全部' &&
        !store.projects.any(
          (project) => project.id == preferences.calendarProjectId,
        )) {
      preferences = preferences.copyWith(
        calendarProjectId: '全部',
        calendarTagId: '全部',
      );
    }
    if (preferences.calendarTagId != '全部' &&
        !organizer.tags.any(
          (tag) => !tag.deleted && tag.id == preferences.calendarTagId,
        )) {
      preferences = preferences.copyWith(calendarTagId: '全部');
    }
    _events = ref.watch(externalEventsProvider).events;
    final today = dateOnly(DateTime.now());
    if (ref.read(calendarSelectedDateProvider) != dateOnly(_selectedDate)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref
              .read(calendarSelectedDateProvider.notifier)
              .select(dateOnly(_selectedDate));
        }
      });
    }
    final tagNames = {for (final tag in organizer.tags) tag.id: tag.name};
    final range = _rangeForMode(today);
    final rangeTasks = _projectedTasks(
      store: store,
      preferences: preferences,
      start: range.start,
      end: range.end,
      tagNames: tagNames,
      maxPerTask: 1000,
    );
    final pendingCount = rangeTasks
        .where((task) => task.status == TaskStatus.open)
        .length;
    final tasksByDate = _tasksByDate(range.start, range.end, tasks: rangeTasks);
    final selectedTasks = _tasksOnDate(
      _selectedDate,
      store: store,
      preferences: preferences,
      tagNames: tagNames,
    );
    final activeFilterCount =
        (preferences.calendarCategoryIds.isNotEmpty ? 1 : 0) +
        (preferences.calendarProjectId != '全部' ? 1 : 0) +
        (preferences.calendarTagId != '全部' ? 1 : 0);
    final disableDrawerGesture =
        (_mode != _CalendarMode.agenda && _mode != _CalendarMode.year) ||
        _searchOpen;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(calendarDrawerBlockedProvider.notifier)
          .setBlocked(disableDrawerGesture);
      ref
          .read(calendarFabCircleProvider.notifier)
          .setCircle(_mode == _CalendarMode.month);
      ref
          .read(calendarExpandedActiveProvider.notifier)
          .setActive(_expandedDate != null);
    });
    final stateKey =
        '${isoDate(_selectedDate)}|${_mode.name}|${_monthStyle.name}|$_weekGrid';
    if (stateKey != _lastSavedCalendarState) {
      _lastSavedCalendarState = stateKey;
      final preferences = ref.read(sharedPreferencesProvider);
      preferences.setString('calendar.selected_date', isoDate(_selectedDate));
      preferences.setString('calendar.mode', _mode.name);
      preferences.setString('calendar.month_style', _monthStyle.name);
      preferences.setBool('calendar.week_grid', _weekGrid);
    }
    final query = _query.trim();
    final blankSearch = _searchOpen && _searchAllLists && query.isEmpty;
    Widget body;
    if (blankSearch) {
      body = ColoredBox(
        color: QhPalette.of(context).canvas,
        child: const SizedBox.expand(),
      );
    } else if (query.isNotEmpty) {
      body = _buildSearchResults(
        context,
        store: store,
        organizer: organizer,
        preferences: preferences,
        rangeTasks: rangeTasks,
        query: query,
        today: today,
        tagNames: tagNames,
      );
    } else {
      body = switch (_mode) {
        _CalendarMode.month => _buildMonth(
          context,
          store: store,
          organizer: organizer,
          preferences: preferences,
          today: today,
          selectedTasks: selectedTasks,
          tagNames: tagNames,
        ),
        _CalendarMode.week =>
          _weekGrid
              ? _buildWeekGrid(
                  context,
                  store: store,
                  today: today,
                  tasksByDate: tasksByDate,
                )
              : _buildWeekList(
                  context,
                  store: store,
                  today: today,
                  tagNames: tagNames,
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
          tagNames: tagNames,
        ),
      };
    }
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    final overflowMenu = _CalendarOverflowMenu(
      mode: _mode,
      monthStyle: _monthStyle,
      weekGrid: _weekGrid,
      searchOpen: _searchOpen,
      filterActive: activeFilterCount > 0,
      onToday: _goToday,
      onPickDate: _pickDate,
      onToggleSearch: _toggleSearch,
      onOpenFilter: () => _showCalendarFilterSheet(context),
      onMode: _setMode,
      onMonthStyle: (style) => setState(() {
        _monthStyle = style;
        if (style == _CalendarMonthStyle.compact) {
          _expandedDate = null;
          _monthExpansionAnchor = null;
        }
      }),
      onWeekGrid: (value) => setState(() {
        _weekGrid = value;
        _expandedDate = null;
        _monthExpansionAnchor = null;
      }),
    );
    final periodTitle = largeFont ? _compactPeriodLabel() : _periodLabel();
    final summaryLabel = largeFont
        ? '${_modeTitle(_mode)}视图 · $pendingCount 项'
        : '${_modeTitle(_mode)}视图 · $pendingCount 项待完成';
    final header = largeFont
        ? Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: '打开清单导航',
                        onPressed: () => Scaffold.of(context).openDrawer(),
                        icon: const Icon(Symbols.menu_rounded),
                      ),
                      IconButton(
                        tooltip: '上一个时间段',
                        onPressed: _searchOpen ? null : () => _shiftPeriod(-1),
                        icon: const Icon(Symbols.chevron_left_rounded),
                      ),
                      Expanded(
                        child: Text(
                          periodTitle,
                          maxLines: _mode == _CalendarMode.week ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.start,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      IconButton(
                        tooltip: '下一个时间段',
                        onPressed: _searchOpen ? null : () => _shiftPeriod(1),
                        icon: const Icon(Symbols.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 4, 0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          summaryLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: QhPalette.of(context).mutedStrong,
                              ),
                        ),
                      ),
                      overflowMenu,
                    ],
                  ),
                ),
              ),
            ],
          )
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: QhSpacing.xxs),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Row(
                children: [
                  IconButton(
                    tooltip: '打开清单导航',
                    onPressed: () => Scaffold.of(context).openDrawer(),
                    icon: const Icon(Symbols.menu_rounded),
                  ),
                  IconButton(
                    tooltip: '上一个时间段',
                    onPressed: _searchOpen ? null : () => _shiftPeriod(-1),
                    icon: const Icon(Symbols.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          periodTitle,
                          textAlign: TextAlign.start,
                          maxLines: _mode == _CalendarMode.week ? 2 : 1,
                          overflow: TextOverflow.clip,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        Text(
                          summaryLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.start,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: QhPalette.of(context).mutedStrong,
                              ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '下一个时间段',
                    onPressed: _searchOpen ? null : () => _shiftPeriod(1),
                    icon: const Icon(Symbols.chevron_right_rounded),
                  ),
                  overflowMenu,
                ],
              ),
            ),
          );
    return Column(
      children: [
        Material(
          color: QhPalette.of(context).surface,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              header,
              if (_searchOpen) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    QhSpacing.md,
                    QhSpacing.xs,
                    QhSpacing.md,
                    QhSpacing.xs,
                  ),
                  child: TextField(
                    key: const ValueKey('calendar-search-input'),
                    controller: _searchController,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: _searchAllLists ? '任务、清单或标签' : '搜索当前范围',
                      prefixIcon: const Icon(Symbols.search_rounded),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: '清空搜索',
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(Symbols.close_rounded),
                            ),
                    ),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
                  child: QhSearchScopeControl(
                    allLists: _searchAllLists,
                    onChanged: (value) =>
                        setState(() => _searchAllLists = value),
                  ),
                ),
              ],
              Divider(
                height: 1,
                thickness: 1,
                color: QhPalette.of(context).line,
              ),
            ],
          ),
        ),
        Expanded(child: body),
      ],
    );
  }

  bool _matchesCalendarFilter(
    Task task,
    AppPreferences preferences,
    Map<String, String> tagNames,
  ) {
    if (preferences.calendarCategoryIds.isNotEmpty &&
        !preferences.calendarCategoryIds.contains(task.categoryId)) {
      return false;
    }
    if (preferences.calendarProjectId != '全部' &&
        task.projectId != preferences.calendarProjectId) {
      return false;
    }
    if (preferences.calendarTagId != '全部') {
      final selectedTagName = tagNames[preferences.calendarTagId];
      final matchesTag =
          task.labels.contains(preferences.calendarTagId) ||
          (selectedTagName != null &&
              task.labels.any(
                (label) => label.toLowerCase() == selectedTagName.toLowerCase(),
              ));
      if (!matchesTag) return false;
    }
    return true;
  }

  List<Task> _projectedTasks({
    required TaskStoreState store,
    required AppPreferences preferences,
    required DateTime start,
    required DateTime end,
    required Map<String, String> tagNames,
    int maxPerTask = 1000,
  }) {
    return RecurrenceProjector.projectRange(
          store.tasks,
          start: start,
          end: end,
          maxPerTask: maxPerTask,
        )
        .where(
          (task) =>
              task.status != TaskStatus.cancelled &&
              !task.deleted &&
              _matchesCalendarFilter(task, preferences, tagNames) &&
              (preferences.completedMode != CompletedDisplayMode.hide ||
                  !task.completed),
        )
        .toList(growable: false);
  }

  Map<DateTime, List<Task>> _tasksByDate(
    DateTime rangeStart,
    DateTime rangeEnd, {
    required List<Task> tasks,
  }) {
    final start = dateOnly(rangeStart);
    final end = dateOnly(rangeEnd);
    final map = <DateTime, List<Task>>{};
    for (final task in tasks) {
      final rawStart = task.dueDate ?? task.endDate;
      if (rawStart == null) continue;
      final first = dateOnly(rawStart);
      final rawEnd = task.endDate == null ? first : dateOnly(task.endDate!);
      final last = rawEnd.isBefore(first) ? first : rawEnd;
      var day = first.isBefore(start) ? start : first;
      final stop = last.isAfter(end) ? end : last;
      while (!day.isAfter(stop)) {
        (map[day] ??= []).add(task);
        day = addCalendarDays(day, 1);
      }
    }
    for (final list in map.values) {
      list.sort((left, right) {
        final time = (left.dueTimeMinutes ?? 1440).compareTo(
          right.dueTimeMinutes ?? 1440,
        );
        if (time != 0) return time;
        final pinned = (right.pinned ? 1 : 0).compareTo(left.pinned ? 1 : 0);
        if (pinned != 0) return pinned;
        return left.id.compareTo(right.id);
      });
    }
    return map;
  }

  Map<DateTime, List<Task>> _tasksByDateForMonth(
    DateTime month, {
    required TaskStoreState store,
    required AppPreferences preferences,
    required Map<String, String> tagNames,
  }) {
    final first = DateTime(month.year, month.month);
    final gridStart = addCalendarDays(first, -(first.weekday - 1));
    final gridEnd = addCalendarDays(gridStart, 41);
    final tasks = _projectedTasks(
      store: store,
      preferences: preferences,
      start: gridStart,
      end: gridEnd,
      tagNames: tagNames,
      maxPerTask: 64,
    );
    return _tasksByDate(gridStart, gridEnd, tasks: tasks);
  }

  List<Task> _tasksOnDate(
    DateTime date, {
    required TaskStoreState store,
    required AppPreferences preferences,
    required Map<String, String> tagNames,
  }) {
    final normalized = dateOnly(date);
    final tasks = _projectedTasks(
      store: store,
      preferences: preferences,
      start: normalized,
      end: normalized,
      tagNames: tagNames,
      maxPerTask: 64,
    );
    final map = _tasksByDate(normalized, normalized, tasks: tasks);
    return map[normalized] ?? const <Task>[];
  }

  Map<DateTime, List<ExternalEvent>> _eventsByDate(
    DateTime start,
    DateTime end,
  ) {
    final rangeStart = dateOnly(start);
    final rangeEnd = dateOnly(end);
    final map = <DateTime, List<ExternalEvent>>{};
    for (final event in _events) {
      var day = dateOnly(event.startDate);
      final last = dateOnly(event.endDate);
      if (last.isBefore(rangeStart) || day.isAfter(rangeEnd)) continue;
      if (day.isBefore(rangeStart)) day = rangeStart;
      final stop = last.isAfter(rangeEnd) ? rangeEnd : last;
      while (!day.isAfter(stop)) {
        (map[day] ??= []).add(event);
        day = addCalendarDays(day, 1);
      }
    }
    for (final list in map.values) {
      list.sort((left, right) {
        final time = (left.startTimeMinutes ?? 1440).compareTo(
          right.startTimeMinutes ?? 1440,
        );
        return time != 0 ? time : left.title.compareTo(right.title);
      });
    }
    return map;
  }

  bool _matchesQuery(Task task, String query, Map<String, String> tagNames) {
    final normalized = query.toLowerCase();
    return task.title.toLowerCase().contains(normalized) ||
        task.note.toLowerCase().contains(normalized) ||
        task.url.toLowerCase().contains(normalized) ||
        task.checklistItems.any(
          (item) => item.title.toLowerCase().contains(normalized),
        ) ||
        task.labels.any((label) {
          final name = tagNames[label] ?? label;
          return name.toLowerCase().contains(
            normalized.startsWith('#') ? normalized.substring(1) : normalized,
          );
        });
  }

  Widget _buildSearchResults(
    BuildContext context, {
    required TaskStoreState store,
    required OrganizerStoreState organizer,
    required AppPreferences preferences,
    required List<Task> rangeTasks,
    required String query,
    required DateTime today,
    required Map<String, String> tagNames,
  }) {
    final pool = _searchAllLists
        ? store.tasks
              .where((task) => !task.deleted && !task.purged)
              .toList(growable: false)
        : rangeTasks;
    final results =
        pool
            .where((task) => _matchesQuery(task, query, tagNames))
            .toList(growable: false)
          ..sort((left, right) {
            final leftDate = left.dueDate ?? left.endDate;
            final rightDate = right.dueDate ?? right.endDate;
            if (leftDate == null && rightDate == null) {
              return left.title.compareTo(right.title);
            }
            if (leftDate == null) return 1;
            if (rightDate == null) return -1;
            final date = leftDate.compareTo(rightDate);
            return date != 0 ? date : left.title.compareTo(right.title);
          });
    final normalized = query.toLowerCase();
    final tagQuery = normalized.startsWith('#')
        ? normalized.substring(1)
        : normalized;
    final projects = _searchAllLists
        ? [...store.projects, ...store.archivedProjects]
              .where(
                (project) => store
                    .project(project.id)
                    .name
                    .toLowerCase()
                    .contains(normalized),
              )
              .toList(growable: false)
        : const <TaskProject>[];
    final tags = _searchAllLists && tagQuery.isNotEmpty
        ? organizer.tags
              .where(
                (tag) =>
                    !tag.deleted && tag.name.toLowerCase().contains(tagQuery),
              )
              .toList(growable: false)
        : const <TaskTag>[];
    if (results.isEmpty && projects.isEmpty && tags.isEmpty) {
      return const QhEmptyState(
        icon: Symbols.search_off_rounded,
        title: '没有找到结果',
        message: '换个关键词再试试',
      );
    }
    final palette = QhPalette.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.xs,
        QhSpacing.md,
        112,
      ),
      children: [
        if (results.isNotEmpty) ...[
          QhGroupHeading(
            title: '任务',
            count: results.length,
            dotColor: palette.primary,
          ),
          QhSectionCard(
            showDividers: true,
            children: [
              for (final task in results)
                ListTile(
                  title: Text(
                    task.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    store.project(task.projectId).name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => showTaskEntry(context, task),
                ),
            ],
          ),
          const SizedBox(height: QhSpacing.sm),
        ],
        if (projects.isNotEmpty) ...[
          QhGroupHeading(
            title: '清单',
            count: projects.length,
            dotColor: palette.primary,
          ),
          QhSectionCard(
            showDividers: true,
            children: [
              for (final project in projects)
                ListTile(
                  leading: const Icon(Symbols.folder_open_rounded),
                  title: Text(store.project(project.id).name),
                  subtitle: project.archived ? const Text('已归档') : null,
                  onTap: () => _openSearchProject(project),
                ),
            ],
          ),
          const SizedBox(height: QhSpacing.sm),
        ],
        if (tags.isNotEmpty) ...[
          QhGroupHeading(
            title: '标签',
            count: tags.length,
            dotColor: palette.primary,
          ),
          QhSectionCard(
            showDividers: true,
            children: [
              for (final tag in tags)
                ListTile(
                  leading: const Icon(Symbols.label_rounded),
                  title: Text('#${tag.name}'),
                  subtitle: Text(store.project(tag.projectId).name),
                  onTap: () => _openSearchTag(tag),
                ),
            ],
          ),
        ],
      ],
    );
  }

  void _openSearchProject(TaskProject project) {
    _closeSearch();
    ref
        .read(taskLocationProvider.notifier)
        .select(
          project.id == 'inbox'
              ? const TaskLocation.inbox()
              : TaskLocation.project(project.id),
        );
    ref.read(mainTabProvider.notifier).select(MainTab.tasks);
  }

  void _openSearchTag(TaskTag tag) {
    _closeSearch();
    ref
        .read(taskTagFilterRequestProvider.notifier)
        .request(tag.projectId, tag.id);
    ref.read(mainTabProvider.notifier).select(MainTab.tasks);
  }

  Widget _buildMonth(
    BuildContext context, {
    required TaskStoreState store,
    required OrganizerStoreState organizer,
    required AppPreferences preferences,
    required DateTime today,
    required List<Task> selectedTasks,
    required Map<String, String> tagNames,
  }) {
    final palette = QhPalette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final largeFont =
            MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
        final annotated = preferences.showLunar || preferences.showHolidays;
        final desiredHeight = annotated
            ? (largeFont
                  ? QhControl.calendarMonthAnnotatedLargeHeight
                  : QhControl.calendarMonthAnnotatedHeight)
            : (largeFont
                  ? QhControl.calendarMonthLargeHeight
                  : QhControl.calendarMonthCompactHeight);
        final compactHeight = math.min(
          desiredHeight,
          math.max(200.0, constraints.maxHeight - 120),
        );
        final visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);

        Widget pageFor(BuildContext pageContext, DateTime month) {
          return _MonthGridPage(
            month: month,
            selectedDate: _selectedDate,
            tasksByDate: _tasksByDateForMonth(
              month,
              store: store,
              preferences: preferences,
              tagNames: tagNames,
            ),
            eventsOn: _eventsOn,
            categories: store.categories,
            showLunar: preferences.showLunar,
            showHolidays: preferences.showHolidays,
            showObservances:
                preferences.showHolidays && preferences.showObservances,
            maxTasks: preferences.calendarMaxTasksPerDay,
            maxTitleChars: preferences.calendarTitleChars,
            onSelectDate: _onDayTap,
          );
        }

        if (_monthStyle == _CalendarMonthStyle.compact) {
          return Column(
            children: [
              SizedBox(
                height: compactHeight,
                child: _SwipeMonthPager(
                  month: visibleMonth,
                  onMonthChanged: _onMonthChanged,
                  builder: pageFor,
                ),
              ),
              Divider(height: 1, thickness: 0.7, color: palette.line),
              Expanded(
                child: _CalendarSelectedDayPanel(
                  date: _selectedDate,
                  tasks: selectedTasks,
                  events: _eventsOn(_selectedDate),
                  store: store,
                  today: today,
                  completedMode: preferences.completedMode,
                  tagNames: tagNames,
                  showClose: false,
                  inline: false,
                  onAdd: () =>
                      showTaskEditor(context, null, initialDate: _selectedDate),
                  onClose: () {},
                ),
              ),
            ],
          );
        }

        final expandedDate = _expandedDate;
        final isExpanded =
            expandedDate != null &&
            expandedDate.year == visibleMonth.year &&
            expandedDate.month == visibleMonth.month;
        return _SwipeMonthPager(
          month: visibleMonth,
          enabled: _expandedDate == null,
          onMonthChanged: _onMonthChanged,
          builder: (pageContext, month) {
            final byDate = _tasksByDateForMonth(
              month,
              store: store,
              preferences: preferences,
              tagNames: tagNames,
            );
            if (!isExpanded) {
              return _MonthGridPage(
                month: month,
                selectedDate: _selectedDate,
                tasksByDate: byDate,
                eventsOn: _eventsOn,
                categories: store.categories,
                showLunar: preferences.showLunar,
                showHolidays: preferences.showHolidays,
                showObservances:
                    preferences.showHolidays && preferences.showObservances,
                maxTasks: preferences.calendarMaxTasksPerDay,
                maxTitleChars: preferences.calendarTitleChars,
                onSelectDate: _onDayTap,
              );
            }
            final day = dateOnly(expandedDate);
            final dayTasks =
                byDate[day] ??
                _tasksOnDate(
                  day,
                  store: store,
                  preferences: preferences,
                  tagNames: tagNames,
                );
            return _MonthGridPage(
              month: month,
              selectedDate: _selectedDate,
              tasksByDate: byDate,
              eventsOn: _eventsOn,
              categories: store.categories,
              showLunar: preferences.showLunar,
              showHolidays: preferences.showHolidays,
              showObservances:
                  preferences.showHolidays && preferences.showObservances,
              maxTasks: preferences.calendarMaxTasksPerDay,
              maxTitleChars: preferences.calendarTitleChars,
              onSelectDate: _onDayTap,
              expandedDate: day,
              anchorDate: _monthExpansionAnchor ?? day,
              expandedPanel: _CalendarSelectedDayPanel(
                date: day,
                tasks: dayTasks,
                events: _eventsOn(day),
                store: store,
                today: today,
                completedMode: preferences.completedMode,
                tagNames: tagNames,
                showClose: true,
                inline: true,
                onAdd: () => showTaskEditor(context, null, initialDate: day),
                onClose: () => setState(() {
                  _expandedDate = null;
                  _monthExpansionAnchor = null;
                }),
              ),
            );
          },
        );
      },
    );
  }

  void _onDayTap(DateTime date) {
    final normalized = dateOnly(date);
    setState(() {
      final visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month);
      final inVisibleMonth =
          normalized.year == visibleMonth.year &&
          normalized.month == visibleMonth.month;
      final currentExpanded = _expandedDate;
      _selectedDate = normalized;
      _visibleMonth = DateTime(normalized.year, normalized.month);
      if (_monthStyle == _CalendarMonthStyle.schedule &&
          inVisibleMonth &&
          normalized != currentExpanded) {
        _expandedDate = normalized;
        if (currentExpanded == null || _monthExpansionAnchor == null) {
          _monthExpansionAnchor = normalized;
        }
      } else {
        _expandedDate = null;
        _monthExpansionAnchor = null;
      }
    });
  }

  Widget _buildWeekList(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<String, String> tagNames,
  }) {
    final preferences = ref.watch(appPreferencesProvider);
    final monday = addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));
    final days = List.generate(7, (index) => addCalendarDays(monday, index));
    final tasks = _projectedTasks(
      store: store,
      preferences: preferences,
      start: monday,
      end: addCalendarDays(monday, 6),
      tagNames: tagNames,
      maxPerTask: 64,
    );
    final byDate = _tasksByDate(
      monday,
      addCalendarDays(monday, 6),
      tasks: tasks,
    );
    final eventsByDate = _eventsByDate(monday, addCalendarDays(monday, 6));
    final palette = QhPalette.of(context);
    return Column(
      children: [
        _CalendarDateStrip(
          days: days.map(dateOnly).toList(growable: false),
          selectedDate: _selectedDate,
          tasksByDate: byDate,
          eventsOn: _eventsOn,
          onSelect: (day) => setState(() {
            _selectedDate = dateOnly(day);
            _visibleMonth = DateTime(day.year, day.month);
          }),
          onSwipeRange: _shiftPeriod,
        ),
        Expanded(
          child: tasks.isEmpty && eventsByDate.isEmpty
              ? const QhEmptyState(
                  icon: Symbols.event_note_rounded,
                  title: '这段时间没有安排',
                )
              : ListView(
                  padding: const EdgeInsets.only(
                    top: QhSpacing.xs,
                    bottom: 112,
                  ),
                  children: [
                    for (final day in days)
                      if ((byDate[dateOnly(day)] ?? const []).isNotEmpty ||
                          (eventsByDate[dateOnly(day)] ?? const [])
                              .isNotEmpty) ...[
                        QhGroupHeading(
                          title: calendarAgendaDateLabel(day, today),
                          count:
                              (byDate[dateOnly(day)] ?? const []).length +
                              (eventsByDate[dateOnly(day)] ?? const []).length,
                          dotColor: palette.primary,
                        ),
                        if ((byDate[dateOnly(day)] ?? const []).isNotEmpty)
                          QhSectionCard(
                            showDividers: false,
                            children: [
                              for (final task in byDate[dateOnly(day)]!)
                                TaskRow(
                                  task: task,
                                  category: store.category(task.categoryId),
                                  today: today,
                                  tagNames: tagNames,
                                  groupDate: isoDate(day),
                                  onTap: () => showTaskEntry(context, task),
                                  onToggle: () {
                                    if (task.occurrenceDate == null) {
                                      ref
                                          .read(taskControllerProvider.notifier)
                                          .setCompleted(
                                            task.id,
                                            !task.completed,
                                          );
                                    } else {
                                      ref
                                          .read(taskControllerProvider.notifier)
                                          .setOccurrenceCompleted(
                                            task.id,
                                            task.occurrenceDate!,
                                            !task.completed,
                                          );
                                    }
                                  },
                                  onLongPress: () =>
                                      showTaskEntry(context, task),
                                ),
                            ],
                          ),
                        for (final event
                            in eventsByDate[dateOnly(day)] ??
                                const <ExternalEvent>[])
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              QhSpacing.md,
                              QhSpacing.xs,
                              QhSpacing.md,
                              QhSpacing.xs,
                            ),
                            child: _ExternalEventCard(event: event),
                          ),
                      ],
                  ],
                ),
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
        _CalendarDateStrip(
          days: days,
          selectedDate: _selectedDate,
          tasksByDate: tasksByDate,
          eventsOn: _eventsOn,
          onSelect: (day) => setState(() {
            _selectedDate = day;
            _visibleMonth = DateTime(day.year, day.month);
          }),
          onSwipeRange: _shiftPeriod,
        ),
        Expanded(
          child: _CalendarTimeline(
            days: days,
            tasksByDate: tasksByDate,
            eventsByDate: {for (final day in days) day: _eventsOn(day)},
            today: today,
            store: store,
            scrollController: _timelineController,
            onOpenTask: (task) => showTaskEntry(context, task),
            onAddSlot: _openSlotTask,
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
    final days = List.generate(
      3,
      (index) => addCalendarDays(_selectedDate, index),
    );
    return Column(
      children: [
        _CalendarDateStrip(
          days: days,
          selectedDate: _selectedDate,
          tasksByDate: tasksByDate,
          eventsOn: _eventsOn,
          onSelect: (day) => setState(() {
            _selectedDate = day;
            _visibleMonth = DateTime(day.year, day.month);
          }),
          onSwipeRange: _shiftPeriod,
        ),
        Expanded(
          child: _CalendarTimeline(
            days: days,
            tasksByDate: tasksByDate,
            eventsByDate: {for (final day in days) day: _eventsOn(day)},
            today: today,
            store: store,
            scrollController: _timelineController,
            onOpenTask: (task) => showTaskEntry(context, task),
            onAddSlot: _openSlotTask,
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
    return _CalendarTimeline(
      days: [_selectedDate],
      tasksByDate: {_selectedDate: tasks},
      eventsByDate: {_selectedDate: _eventsOn(_selectedDate)},
      today: today,
      store: store,
      scrollController: _timelineController,
      onOpenTask: (task) => showTaskEntry(context, task),
      onAddSlot: _openSlotTask,
      onSwipeRange: _shiftPeriod,
      onExternalTap: (event) => showQhMessage(
        ScaffoldMessenger.of(context),
        '外部日历“${event.calendarName}”为只读日程',
      ),
    );
  }

  Future<void> _openSlotTask(DateTime date, int minutes) async {
    await showTaskEditor(
      context,
      null,
      initialDate: date,
      initialDueTimeMinutes: minutes,
    );
  }

  Widget _buildYear(
    BuildContext context, {
    required TaskStoreState store,
    required DateTime today,
    required Map<DateTime, List<Task>> tasksByDate,
  }) {
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.xs,
            QhSpacing.xs,
            QhSpacing.xs,
            96,
          ),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: largeFont
                  ? 2
                  : QhControl.calendarYearColumns.round(),
              mainAxisSpacing: QhSpacing.xs,
              crossAxisSpacing: QhSpacing.xs,
              childAspectRatio: largeFont ? 1.0 : 0.78,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final month = index + 1;
              return _MiniMonth(
                year: _visibleMonth.year,
                month: month,
                selectedDate: _selectedDate,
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
    required Map<String, String> tagNames,
  }) {
    final palette = QhPalette.of(context);
    final start = dateOnly(_selectedDate);
    final end = addCalendarDays(start, 6);
    final days = List.generate(7, (index) => addCalendarDays(start, index));
    final eventsByDate = _eventsByDate(start, end);
    final dates = <DateTime>{
      ...tasksByDate.keys.where(
        (date) => !date.isBefore(start) && !date.isAfter(end),
      ),
      ...eventsByDate.keys,
    }.toList()..sort();
    final children = <Widget>[];
    for (final date in dates) {
      final dayTasks = tasksByDate[date] ?? const <Task>[];
      final dayEvents = eventsByDate[date] ?? const <ExternalEvent>[];
      if (dayTasks.isEmpty && dayEvents.isEmpty) continue;
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.md,
            QhSpacing.sm,
            QhSpacing.md,
            QhSpacing.xs,
          ),
          child: Text(
            calendarAgendaDateLabel(date, today),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: date.isBefore(today) ? palette.highRed : palette.ink,
            ),
          ),
        ),
      );
      if (dayTasks.isNotEmpty) {
        children.add(
          _CalendarTaskCard(
            tasks: dayTasks,
            store: store,
            today: today,
            showDate: false,
            tagNames: tagNames,
            margin: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
          ),
        );
      }
      for (final event in dayEvents) {
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.xs,
              QhSpacing.md,
              QhSpacing.xs,
            ),
            child: _ExternalEventCard(event: event),
          ),
        );
      }
    }
    return Column(
      children: [
        _CalendarDateStrip(
          days: days,
          selectedDate: _selectedDate,
          tasksByDate: tasksByDate,
          eventsOn: _eventsOn,
          onSelect: (day) => setState(() {
            _selectedDate = dateOnly(day);
            _visibleMonth = DateTime(day.year, day.month);
          }),
          onSwipeRange: _shiftPeriod,
        ),
        Expanded(
          child: dates.isEmpty
              ? const QhEmptyState(
                  icon: Symbols.event_note_rounded,
                  title: '这一周没有日程',
                  message: '给任务设置日期后，会出现在这里。',
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 112),
                  children: children,
                ),
        ),
      ],
    );
  }
}

class _CalendarOverflowMenu extends StatefulWidget {
  const _CalendarOverflowMenu({
    required this.mode,
    required this.monthStyle,
    required this.weekGrid,
    required this.searchOpen,
    required this.filterActive,
    required this.onToday,
    required this.onPickDate,
    required this.onToggleSearch,
    required this.onOpenFilter,
    required this.onMode,
    required this.onMonthStyle,
    required this.onWeekGrid,
  });

  final _CalendarMode mode;
  final _CalendarMonthStyle monthStyle;
  final bool weekGrid;
  final bool searchOpen;
  final bool filterActive;
  final VoidCallback onToday;
  final VoidCallback onPickDate;
  final VoidCallback onToggleSearch;
  final VoidCallback onOpenFilter;
  final ValueChanged<_CalendarMode> onMode;
  final ValueChanged<_CalendarMonthStyle> onMonthStyle;
  final ValueChanged<bool> onWeekGrid;

  @override
  State<_CalendarOverflowMenu> createState() => _CalendarOverflowMenuState();
}

class _CalendarOverflowMenuState extends State<_CalendarOverflowMenu> {
  final _controller = MenuController();

  LocalHistoryEntry? _menuEntry;
  LocalHistoryEntry? _displayEntry;
  bool get _display => _displayEntry != null;
  final _levelFocus = FocusNode();

  void _opened() {
    final entry = LocalHistoryEntry(
      onRemove: () {
        _menuEntry = null;
        if (mounted && _controller.isOpen) _controller.close();
      },
    );
    _menuEntry = entry;
    ModalRoute.of(context)!.addLocalHistoryEntry(entry);
  }

  void _closed() {
    _displayEntry?.remove();
    _menuEntry?.remove();
  }

  @override
  void dispose() {
    _closed();
    _levelFocus.dispose();
    super.dispose();
  }

  void _openDisplay() {
    if (_display) return;
    final entry = LocalHistoryEntry(
      onRemove: () {
        _displayEntry = null;
        if (mounted && _controller.isOpen) {
          setState(() {});
          _levelFocus.requestFocus();
        }
      },
    );
    ModalRoute.of(context)!.addLocalHistoryEntry(entry);
    setState(() => _displayEntry = entry);
    _levelFocus.requestFocus();
  }

  void _back() {
    if (_display) {
      _displayEntry?.remove();
    } else {
      _controller.close();
    }
  }

  String _modeTitle(_CalendarMode mode) {
    return switch (mode) {
      _CalendarMode.agenda => '列表',
      _CalendarMode.year => '年',
      _CalendarMode.month => '月',
      _CalendarMode.week => '周',
      _CalendarMode.threeDay => '3日',
      _CalendarMode.day => '日',
    };
  }

  void _run(VoidCallback callback) {
    _controller.close();
    callback();
  }

  Widget _modeItem(
    BuildContext context,
    _CalendarMode mode,
    String keyName, {
    bool? selected,
  }) {
    final active = selected ?? widget.mode == mode;
    return MenuItemButton(
      key: ValueKey('calendar-action-$keyName'),
      onPressed: () => _run(() => widget.onMode(mode)),
      leadingIcon: SizedBox(
        width: 18,
        child: active ? const Icon(Symbols.check_rounded, size: 18) : null,
      ),
      child: Text('${_modeTitle(mode)}视图'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        MenuAnchor(
          controller: _controller,
          alignmentOffset: const Offset(-188, 4),
          onOpen: _opened,
          onClose: _closed,
          menuChildren: [
            Focus(
              canRequestFocus: false,
              onKeyEvent: (_, event) {
                if (event.logicalKey != LogicalKeyboardKey.escape) {
                  return KeyEventResult.ignored;
                }
                if (event is KeyDownEvent) _back();
                return KeyEventResult.handled;
              },
              child: IntrinsicWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_display) ...[
                      MenuItemButton(
                        key: const ValueKey('calendar-display-back'),
                        focusNode: _levelFocus,
                        closeOnActivate: false,
                        onPressed: _back,
                        leadingIcon: const Icon(Symbols.arrow_back_rounded),
                        child: const Text('视图与显示'),
                      ),
                      const Divider(height: 1),

                      _modeItem(context, _CalendarMode.agenda, 'list'),
                      _modeItem(context, _CalendarMode.year, 'year'),
                      _modeItem(context, _CalendarMode.month, 'month'),
                      _modeItem(context, _CalendarMode.week, 'week'),
                      _modeItem(context, _CalendarMode.threeDay, 'threeDay'),
                      _modeItem(context, _CalendarMode.day, 'day'),
                      if (widget.mode == _CalendarMode.month) ...[
                        const Divider(height: 1),
                        MenuItemButton(
                          key: const ValueKey('calendar-style-compact'),
                          onPressed: () => _run(
                            () => widget.onMonthStyle(
                              _CalendarMonthStyle.compact,
                            ),
                          ),
                          leadingIcon: SizedBox(
                            width: 18,
                            child:
                                widget.monthStyle == _CalendarMonthStyle.compact
                                ? const Icon(Symbols.check_rounded, size: 18)
                                : null,
                          ),
                          child: const Text('简约月历'),
                        ),
                        MenuItemButton(
                          key: const ValueKey('calendar-style-schedule'),
                          onPressed: () => _run(
                            () => widget.onMonthStyle(
                              _CalendarMonthStyle.schedule,
                            ),
                          ),
                          leadingIcon: SizedBox(
                            width: 18,
                            child:
                                widget.monthStyle ==
                                    _CalendarMonthStyle.schedule
                                ? const Icon(Symbols.check_rounded, size: 18)
                                : null,
                          ),
                          child: const Text('日程月历'),
                        ),
                      ],
                      if (widget.mode == _CalendarMode.week) ...[
                        const Divider(height: 1),
                        MenuItemButton(
                          key: const ValueKey('calendar-action-weekGrid'),
                          onPressed: () => _run(() {
                            widget.onMode(_CalendarMode.week);
                            widget.onWeekGrid(true);
                          }),
                          leadingIcon: SizedBox(
                            width: 18,
                            child: widget.weekGrid
                                ? const Icon(Symbols.check_rounded, size: 18)
                                : null,
                          ),
                          child: const Text('周网格'),
                        ),
                        MenuItemButton(
                          key: const ValueKey('calendar-action-weekList'),
                          onPressed: () => _run(() {
                            widget.onMode(_CalendarMode.week);
                            widget.onWeekGrid(false);
                          }),
                          leadingIcon: SizedBox(
                            width: 18,
                            child: !widget.weekGrid
                                ? const Icon(Symbols.check_rounded, size: 18)
                                : null,
                          ),
                          child: const Text('周列表'),
                        ),
                      ],
                    ] else ...[
                      if (!widget.searchOpen) ...[
                        MenuItemButton(
                          key: const ValueKey('calendar-menu-today'),
                          onPressed: () => _run(widget.onToday),
                          leadingIcon: const Icon(
                            Symbols.today_rounded,
                            size: 20,
                          ),
                          child: const Text('回到今天'),
                        ),
                        MenuItemButton(
                          key: const ValueKey('calendar-menu-pick-date'),
                          onPressed: () => _run(widget.onPickDate),
                          leadingIcon: const Icon(
                            Symbols.calendar_month_rounded,
                            size: 20,
                          ),
                          child: const Text('选择日期'),
                        ),
                      ],
                      MenuItemButton(
                        key: const ValueKey('calendar-menu-search'),
                        onPressed: () => _run(widget.onToggleSearch),
                        leadingIcon: Icon(
                          widget.searchOpen
                              ? Symbols.close_rounded
                              : Symbols.search_rounded,
                          size: 20,
                        ),
                        child: Text(widget.searchOpen ? '关闭搜索' : '搜索任务'),
                      ),
                      if (!widget.searchOpen) ...[
                        MenuItemButton(
                          key: const ValueKey('calendar-filter-menu-item'),
                          onPressed: () => _run(widget.onOpenFilter),
                          leadingIcon: const Icon(
                            Symbols.filter_alt_rounded,
                            size: 20,
                          ),
                          child: Row(
                            children: [
                              const Text('筛选'),
                              if (widget.filterActive) ...[
                                const SizedBox(width: QhSpacing.sm),
                                Text(
                                  '已启用',
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(color: palette.mutedStrong),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        MenuItemButton(
                          closeOnActivate: false,
                          focusNode: _levelFocus,
                          onPressed: _openDisplay,
                          key: const ValueKey('calendar-view-display-menu'),
                          leadingIcon: const Icon(
                            Symbols.tune_rounded,
                            size: 20,
                          ),
                          trailingIcon: const Icon(
                            Symbols.chevron_right_rounded,
                            size: 18,
                          ),

                          child: Row(
                            children: [
                              const Text('视图与显示'),
                              const SizedBox(width: QhSpacing.sm),
                              Text(
                                '${_modeTitle(widget.mode)}视图',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: palette.mutedStrong),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ],
          builder: (context, controller, _) => IconButton(
            key: const ValueKey('calendar-overflow-menu'),
            tooltip: widget.filterActive && !widget.searchOpen
                ? '日历视图与更多，筛选已启用'
                : '日历视图与更多',
            onPressed: () {
              if (controller.isOpen) {
                controller.close();
              } else {
                controller.open();
              }
            },
            icon: const Icon(Symbols.more_vert_rounded),
          ),
        ),
        if (widget.filterActive && !widget.searchOpen)
          Positioned(
            right: 7,
            top: 7,
            child: IgnorePointer(
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: palette.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SwipeMonthPager extends StatefulWidget {
  const _SwipeMonthPager({
    required this.month,
    required this.builder,
    required this.onMonthChanged,
    this.enabled = true,
  });

  final DateTime month;
  final Widget Function(BuildContext context, DateTime month) builder;
  final ValueChanged<DateTime> onMonthChanged;
  final bool enabled;

  @override
  State<_SwipeMonthPager> createState() => _SwipeMonthPagerState();
}

class _SwipeMonthPagerState extends State<_SwipeMonthPager>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation;
  double _offset = 0;
  double _startOffset = 0;
  double _targetOffset = 0;
  double _width = 1;
  int _direction = 0;
  bool _dragging = false;
  bool _animating = false;

  @override
  void initState() {
    super.initState();
    _animation =
        AnimationController(
            vsync: this,
            duration: const Duration(milliseconds: 180),
          )
          ..addListener(_onTick)
          ..addStatusListener(_onStatus);
  }

  void _onTick() {
    if (!mounted) return;
    final t = Curves.easeOutCubic.transform(_animation.value);
    setState(() {
      _offset = _startOffset + (_targetOffset - _startOffset) * t;
    });
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    final direction = _direction;
    setState(() {
      _animating = false;
      _direction = 0;
      _offset = 0;
    });
    if (direction != 0) {
      final next = DateTime(widget.month.year, widget.month.month + direction);
      widget.onMonthChanged(next);
    }
  }

  @override
  void didUpdateWidget(covariant _SwipeMonthPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.month != widget.month && !_animating && !_dragging) {
      _offset = 0;
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  void _animateTo(double target, int direction) {
    if (_width <= 0) return;
    setState(() {
      _animating = true;
      _startOffset = _offset;
      _targetOffset = target;
      _direction = direction;
    });
    _animation.forward(from: 0);
  }

  void _onDragStart(DragStartDetails details) {
    if (!widget.enabled || _animating) return;
    _animation.stop();
    setState(() => _dragging = true);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    setState(() {
      _offset = (_offset + details.delta.dx).clamp(-_width, _width);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    final velocity = details.primaryVelocity ?? 0;
    final predicted = _offset + velocity * 0.10;
    var direction = 0;
    if (predicted <= -_width * 0.24 || velocity < -500) {
      direction = 1;
    } else if (predicted >= _width * 0.24 || velocity > 500) {
      direction = -1;
    }
    final target = direction == 1
        ? -_width
        : direction == -1
        ? _width
        : 0.0;
    _animateTo(target, direction);
  }

  void _onDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _animateTo(0, 0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth;
        final nextMonth = DateTime(widget.month.year, widget.month.month + 1);
        final previousMonth = DateTime(
          widget.month.year,
          widget.month.month - 1,
        );
        return ClipRect(
          child: GestureDetector(
            key: const ValueKey('calendar-month-pager'),
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: _onDragStart,
            onHorizontalDragUpdate: _onDragUpdate,
            onHorizontalDragEnd: _onDragEnd,
            onHorizontalDragCancel: _onDragCancel,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fill(
                  child: Transform.translate(
                    offset: Offset(_offset, 0),
                    child: widget.builder(context, widget.month),
                  ),
                ),
                if (_offset < 0)
                  Positioned.fill(
                    child: Transform.translate(
                      offset: Offset(_offset + _width, 0),
                      child: widget.builder(context, nextMonth),
                    ),
                  ),
                if (_offset > 0)
                  Positioned.fill(
                    child: Transform.translate(
                      offset: Offset(_offset - _width, 0),
                      child: widget.builder(context, previousMonth),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MonthGridPage extends StatelessWidget {
  const _MonthGridPage({
    required this.month,
    required this.selectedDate,
    required this.tasksByDate,
    required this.eventsOn,
    required this.categories,
    required this.showLunar,
    required this.showHolidays,
    required this.showObservances,
    required this.maxTasks,
    required this.maxTitleChars,
    required this.onSelectDate,
    this.expandedDate,
    this.anchorDate,
    this.expandedPanel,
  });

  final DateTime month;
  final DateTime selectedDate;
  final Map<DateTime, List<Task>> tasksByDate;
  final List<ExternalEvent> Function(DateTime date) eventsOn;
  final List<TaskCategory> categories;
  final bool showLunar;
  final bool showHolidays;
  final bool showObservances;
  final int maxTasks;
  final int maxTitleChars;
  final ValueChanged<DateTime> onSelectDate;
  final DateTime? expandedDate;
  final DateTime? anchorDate;
  final Widget? expandedPanel;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final days = monthGridDates(month);
    final annotated = showLunar || showHolidays;
    final annotations = LunarCalendar.annotations(
      days,
      showLunar: showLunar,
      showHolidays: showHolidays,
      showObservances: showHolidays && showObservances,
    );
    final categoryColors = {
      for (final category in categories)
        category.id: colorFromHex(category.color),
    };
    final weeks = <List<DateTime>>[
      for (var index = 0; index < days.length; index += 7)
        days.sublist(index, index + 7),
    ];
    Widget weekRow(List<DateTime> week, Animation<double> progress) {
      return Row(
        children: [
          for (final date in week)
            Expanded(
              child: _MonthDayCell(
                progress: progress,
                date: date,
                month: month,
                selected: dateOnly(date) == dateOnly(selectedDate),
                today: dateOnly(date) == dateOnly(DateTime.now()),
                inMonth: date.month == month.month,
                tasks: tasksByDate[dateOnly(date)] ?? const [],
                events: eventsOn(dateOnly(date)),
                categoryColors: categoryColors,
                annotation: annotations[date],
                annotated: annotated,
                maxTasks: maxTasks,
                maxTitleChars: maxTitleChars,
                onTap: () => onSelectDate(dateOnly(date)),
              ),
            ),
        ],
      );
    }

    final anchor = anchorDate ?? expandedDate;
    final anchorRow = anchor == null
        ? -1
        : weeks.indexWhere(
            (week) => week.any((date) => dateOnly(date) == dateOnly(anchor)),
          );
    final weekdayHeader = Row(
      children: [
        for (final label in const ['一', '二', '三', '四', '五', '六', '日'])
          Expanded(
            child: SizedBox(
              height: 28,
              child: Center(
                child: Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: palette.mutedStrong),
                ),
              ),
            ),
          ),
      ],
    );
    return ColoredBox(
      color: palette.surface,
      child: Column(
        children: [
          weekdayHeader,
          Expanded(
            child: _ExpandingMonth(
              key: ValueKey(month),
              weekCount: weeks.length,
              anchor: anchorRow,
              panel: expandedPanel,
              row: (index, progress) => DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      width: 0.7,
                      color: palette.line.withValues(alpha: 0.65),
                    ),
                  ),
                ),
                child: weekRow(weeks[index], progress),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Keep the week cells at their original layout height. Only their visible
// bounds change, so the mark slots stay stable while bars shrink into dots.
class _ExpandingMonth extends StatefulWidget {
  const _ExpandingMonth({
    super.key,
    required this.weekCount,
    required this.anchor,
    required this.panel,
    required this.row,
  });

  final int weekCount;
  final int anchor;
  final Widget? panel;
  final Widget Function(int, Animation<double>) row;

  @override
  State<_ExpandingMonth> createState() => _ExpandingMonthState();
}

class _ExpandingMonthState extends State<_ExpandingMonth>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;
  late final Animation<double> _progress;
  int _anchor = 0;
  Widget? _panel;

  @override
  void initState() {
    super.initState();
    _motion =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: QhMotionMs.emphasizedMs),
        )..addStatusListener((status) {
          if (status == AnimationStatus.dismissed && mounted) {
            setState(() => _panel = null);
          }
        });
    _progress = _motion.drive(CurveTween(curve: Curves.fastOutSlowIn));
    _sync();
  }

  @override
  void didUpdateWidget(_ExpandingMonth oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.panel != null && widget.anchor >= 0) {
      _panel = widget.panel;
      _anchor = widget.anchor;
      if (_motion.isDismissed || _motion.status == AnimationStatus.reverse) {
        _motion.forward();
      }
    } else if (_motion.isDismissed) {
      _panel = null;
    } else if (_motion.status != AnimationStatus.reverse) {
      _motion.reverse();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = List.generate(
      widget.weekCount,
      (i) => widget.row(i, _progress),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        final normal = height / rows.length;
        final compact = math.min(normal, QhControl.calendarExpandedRowHeight);
        final panelHeight =
            height - compact * (_anchor + 1 < rows.length ? 2 : 1);
        return AnimatedBuilder(
          animation: _progress,
          builder: (context, child) {
            final t = _progress.value;
            double mix(double start, double end) => start + (end - start) * t;
            Widget layer(int index) {
              final offset = index - _anchor;
              final retained = offset == 0 || offset == 1;
              final target = offset <= 0
                  ? offset * normal
                  : offset == 1
                  ? height - compact
                  : height + (offset - 2) * normal;
              return Positioned(
                left: 0,
                right: 0,
                top: mix(index * normal, target),
                child: IgnorePointer(
                  ignoring: t > 0 && !retained,
                  child: Opacity(
                    opacity: retained ? 1 : 1 - t,
                    child: ClipRect(
                      child: Align(
                        alignment: Alignment.topCenter,
                        heightFactor: retained && normal > 0
                            ? mix(1, compact / normal)
                            : 1,
                        child: SizedBox(height: normal, child: rows[index]),
                      ),
                    ),
                  ),
                ),
              );
            }

            return ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  for (var i = 0; i < rows.length; i++) layer(i),
                  if (child != null && t > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: mix((_anchor + 1) * normal, compact),
                      child: IgnorePointer(
                        ignoring: widget.panel == null,
                        child: Opacity(
                          opacity: t,
                          child: ClipRect(
                            child: Align(
                              alignment: Alignment.topCenter,
                              heightFactor: t,
                              child: SizedBox(
                                height: panelHeight,
                                child: child,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
          child: _panel,
        );
      },
    );
  }
}

class _MonthDayCell extends StatelessWidget {
  final Animation<double> progress;

  const _MonthDayCell({
    required this.progress,
    required this.date,
    required this.month,
    required this.selected,
    required this.today,
    required this.inMonth,
    required this.tasks,
    required this.events,
    required this.categoryColors,
    required this.annotation,
    required this.annotated,
    required this.maxTasks,
    required this.maxTitleChars,
    required this.onTap,
  });

  final DateTime date;
  final DateTime month;
  final bool selected;
  final bool today;
  final bool inMonth;
  final List<Task> tasks;
  final List<ExternalEvent> events;
  final Map<String, Color> categoryColors;
  final LunarDayAnnotation? annotation;
  final bool annotated;
  final int maxTasks;
  final int maxTitleChars;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final secondary = annotation?.secondary ?? '';
    final badge = annotation?.badge;
    final badgeLabel = switch (badge) {
      LunarDayBadge.rest => '休',
      LunarDayBadge.work => '班',
      null => '',
    };
    const circleSize = 30.0;
    final foreground = selected
        ? Colors.white
        : inMonth
        ? palette.ink
        : palette.muted.withValues(alpha: 0.55);
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${date.month}月${date.day}日'
          '${today ? '，今天' : ''}'
          '${secondary.isEmpty ? '' : '，$secondary'}'
          '${badgeLabel.isEmpty ? '' : '，$badgeLabel'}'
          '，${tasks.length + events.length} 项日程',
      child: ExcludeSemantics(
        child: InkWell(
          key: ValueKey('month-day-${isoDate(date)}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 1),
            child: Column(
              children: [
                SizedBox(
                  height: annotated ? 36 : 34,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: circleSize,
                        height: circleSize,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected
                              ? palette.primary
                              : Colors.transparent,
                          shape: BoxShape.circle,
                          border: today && !selected
                              ? Border.all(color: palette.primary, width: 1.25)
                              : null,
                        ),
                        child: Text(
                          '${date.day}',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: foreground,
                                fontWeight: selected || today
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                        ),
                      ),
                      if (badgeLabel.isNotEmpty)
                        Positioned(
                          top: 0,
                          right: 1,
                          child: Text(
                            badgeLabel,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  fontSize: QhType.captionSize,
                                  height:
                                      QhType.captionLineHeight /
                                      QhType.captionSize,
                                  color: badge == LunarDayBadge.rest
                                      ? palette.holidayRed
                                      : palette.mutedStrong,
                                ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (annotated)
                  Text(
                    secondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: QhType.captionSize,
                      height: QhType.captionLineHeight / QhType.captionSize,
                      color: !inMonth
                          ? palette.muted.withValues(alpha: 0.7)
                          : annotation?.statutoryHoliday == true
                          ? palette.holidayRed
                          : annotation?.holidayName.isNotEmpty == true
                          ? palette.ink
                          : palette.mutedStrong,
                      fontWeight: annotation?.holidayName.isNotEmpty == true
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                Expanded(
                  child: _MonthTaskMarks(
                    progress: progress,
                    tasks: tasks,
                    events: events,
                    categoryColors: categoryColors,
                    maxTasks: maxTasks,
                    maxTitleChars: maxTitleChars,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthTaskMarks extends StatelessWidget {
  final Animation<double> progress;

  const _MonthTaskMarks({
    required this.progress,
    required this.tasks,
    required this.events,
    required this.categoryColors,
    required this.maxTasks,
    required this.maxTitleChars,
  });

  final List<Task> tasks;
  final List<ExternalEvent> events;
  final Map<String, Color> categoryColors;
  final int maxTasks;
  final int maxTitleChars;

  String _truncate(String value) {
    final trimmed = value.trim();
    if (trimmed.length <= maxTitleChars) return trimmed;
    return trimmed.substring(0, maxTitleChars).trimRight();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    if (tasks.isEmpty && events.isEmpty) return const SizedBox.shrink();
    final entries =
        <_MonthEntry>[
          for (final task in tasks) _MonthEntry.task(task),
          for (final event in events) _MonthEntry.event(event),
        ]..sort((left, right) {
          final completed = (left.completed ? 1 : 0).compareTo(
            right.completed ? 1 : 0,
          );
          if (completed != 0) return completed;
          final time = (left.timeMinutes ?? 0).compareTo(
            right.timeMinutes ?? 0,
          );
          if (time != 0) return time;
          return left.title.compareTo(right.title);
        });
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        if (height <= 4) return const SizedBox.shrink();
        // design/parity/interaction-rules.json — calendarMonth
        const gap = 1.0;
        const dot = 5.0;
        const pitch = 9.0;
        final dots = math.min(3, entries.length);
        final slot = (height - gap * (maxTasks - 1)) / maxTasks;
        final barHeight = slot.clamp(4.2, 14.0);
        final visible = math.min(entries.length, maxTasks);
        final width = constraints.maxWidth;
        return AnimatedBuilder(
          animation: progress,
          builder: (context, _) {
            final t = slot < 4.2 ? 1.0 : progress.value;
            final w = width + (dot - width) * t;
            final h = barHeight + (dot - barHeight) * t;
            return Stack(
              fit: StackFit.expand,
              children: [
                for (var i = 0; i < (t == 1 ? dots : visible); i++)
                  Positioned(
                    left:
                        ((width - dot) / 2 + (i - (dots - 1) / 2) * pitch) * t,
                    top: i * (barHeight + gap) * (1 - t) + dot * t,
                    width: w,
                    height: h,
                    child: Opacity(
                      opacity: i < dots ? 1 : 1 - t,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(dot / 2),
                          color: entries[i]
                              .color(categoryColors, palette)
                              .withValues(alpha: t),
                        ),
                        child: t == 1
                            ? null
                            : Opacity(
                                opacity: 1 - t,
                                child: FittedBox(
                                  fit: BoxFit.fill,
                                  child: SizedBox(
                                    width: width,
                                    height: barHeight,
                                    child: _MonthTaskBar(
                                      color: entries[i].color(
                                        categoryColors,
                                        palette,
                                      ),
                                      title: _truncate(entries[i].title),
                                      completed: entries[i].completed,
                                      overflow: i == visible - 1
                                          ? entries.length - visible
                                          : 0,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _MonthEntry {
  const _MonthEntry.task(Task value) : task = value, event = null;
  const _MonthEntry.event(ExternalEvent value) : task = null, event = value;

  final Task? task;
  final ExternalEvent? event;

  bool get completed => task?.completed ?? false;

  int? get timeMinutes =>
      task?.dueTimeMinutes ??
      (event != null && !event!.allDay ? event!.startTimeMinutes : null);

  String get title {
    final value = task?.title ?? event?.title ?? '';
    return value.trim().isEmpty ? '未命名日程' : value.trim();
  }

  Color color(Map<String, Color> categoryColors, QhPalette palette) {
    final task = this.task;
    if (task != null) {
      return categoryColors[task.categoryId] ?? palette.green;
    }
    final raw = event?.color ?? '';
    return raw.isEmpty ? palette.violet : colorFromHex(raw);
  }
}

class _MonthTaskBar extends StatelessWidget {
  const _MonthTaskBar({
    required this.color,
    required this.title,
    required this.completed,
    required this.overflow,
  });

  final Color color;
  final String title;
  final bool completed;
  final int overflow;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(3),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Container(width: 2, color: color),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 8,
                    height: 1,
                    color: completed ? palette.muted : palette.ink,
                    decoration: completed ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
            ),
          ),
          if (overflow > 0)
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: Text(
                '+$overflow',
                style: TextStyle(
                  fontSize: 6,
                  height: 1,
                  color: palette.mutedStrong,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CalendarSelectedDayPanel extends ConsumerStatefulWidget {
  const _CalendarSelectedDayPanel({
    required this.date,
    required this.tasks,
    required this.events,
    required this.store,
    required this.today,
    required this.completedMode,
    required this.tagNames,
    required this.showClose,
    required this.inline,
    required this.onAdd,
    required this.onClose,
  });

  final DateTime date;
  final List<Task> tasks;
  final List<ExternalEvent> events;
  final TaskStoreState store;
  final DateTime today;
  final CompletedDisplayMode completedMode;
  final Map<String, String> tagNames;
  final bool showClose;
  final bool inline;
  final VoidCallback onAdd;
  final VoidCallback onClose;

  @override
  ConsumerState<_CalendarSelectedDayPanel> createState() =>
      _CalendarSelectedDayPanelState();
}

class _CalendarSelectedDayPanelState
    extends ConsumerState<_CalendarSelectedDayPanel> {
  late bool _completedExpanded;

  @override
  void initState() {
    super.initState();
    _completedExpanded = widget.completedMode == CompletedDisplayMode.show;
  }

  @override
  void didUpdateWidget(covariant _CalendarSelectedDayPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.completedMode != widget.completedMode) {
      _completedExpanded = widget.completedMode == CompletedDisplayMode.show;
    }
  }

  void _toggle(Task task) {
    final completing = !task.completed;
    if (task.occurrenceDate == null) {
      ref
          .read(taskControllerProvider.notifier)
          .setCompleted(task.id, completing);
    } else {
      ref
          .read(taskControllerProvider.notifier)
          .setOccurrenceCompleted(task.id, task.occurrenceDate!, completing);
    }
    if (completing) {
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
                .setOccurrenceCompleted(task.id, task.occurrenceDate!, false);
          }
        },
      );
    }
  }

  Future<void> _showQuickActions(Task task) async {
    final palette = QhPalette.of(context);
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: false,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.sm,
            QhSpacing.xs,
            QhSpacing.sm,
            QhSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  QhSpacing.xs,
                  QhSpacing.md,
                  QhSpacing.sm,
                ),
                child: Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (!task.completed)
                ListTile(
                  leading: Icon(
                    Symbols.push_pin_rounded,
                    color: palette.primary,
                  ),
                  title: Text(task.pinned ? '取消置顶' : '置顶任务'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    ref
                        .read(taskControllerProvider.notifier)
                        .setPinned(task.id, !task.pinned);
                  },
                ),
              ListTile(
                leading: const Icon(Symbols.edit_rounded),
                title: const Text('编辑任务'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  showTaskEntry(context, task);
                },
              ),
              if (task.occurrenceDate != null)
                ListTile(
                  leading: Icon(
                    Symbols.skip_next_rounded,
                    color: palette.mutedStrong,
                  ),
                  title: const Text('跳过本次'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    ref
                        .read(taskControllerProvider.notifier)
                        .setOccurrenceOverride(
                          task.id,
                          task.occurrenceDate!,
                          const {'deleted': true},
                        );
                  },
                ),
              ListTile(
                leading: Icon(
                  Symbols.delete_outline_rounded,
                  color: palette.highRed,
                ),
                title: Text(
                  task.occurrenceDate != null || task.repeats
                      ? '删除重复系列'
                      : '删除任务',
                  style: TextStyle(color: palette.highRed),
                ),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  final repeating = task.occurrenceDate != null || task.repeats;
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: Text(repeating ? '删除重复系列？' : '删除任务？'),
                      content: Text(
                        repeating
                            ? '这会删除「${task.title}」的整个重复系列，其他日期也不会再出现。'
                            : '删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(false),
                          child: const Text('取消'),
                        ),
                        TextButton(
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(true),
                          child: const Text('删除'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true || !mounted) return;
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
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final active = widget.tasks
        .where((task) => !task.completed)
        .toList(growable: false);
    final completed = widget.tasks
        .where((task) => task.completed)
        .toList(growable: false);
    final showCompleted =
        widget.completedMode != CompletedDisplayMode.hide &&
        completed.isNotEmpty;
    final completedVisible =
        widget.completedMode == CompletedDisplayMode.show || _completedExpanded;
    final content = <Widget>[
      for (final task in active)
        TaskRow(
          key: ValueKey(
            'calendar-task-${task.id}-${task.occurrenceDate ?? ''}',
          ),
          task: task,
          category: widget.store.category(task.categoryId),
          today: widget.today,
          tagNames: widget.tagNames,
          onTap: () => showTaskEntry(context, task),
          onToggle: () => _toggle(task),
          onLongPress: () => _showQuickActions(task),
        ),
      if (showCompleted) ...[
        QhGroupHeading(
          title: '已完成',
          count: completed.length,
          dotColor: palette.green,
          expanded: widget.completedMode == CompletedDisplayMode.collapse
              ? completedVisible
              : null,
          onToggle: widget.completedMode == CompletedDisplayMode.collapse
              ? () => setState(() => _completedExpanded = !_completedExpanded)
              : null,
        ),
        if (completedVisible)
          for (final task in completed)
            TaskRow(
              key: ValueKey(
                'calendar-completed-${task.id}-${task.occurrenceDate ?? ''}',
              ),
              task: task,
              category: widget.store.category(task.categoryId),
              today: widget.today,
              tagNames: widget.tagNames,
              onTap: () => showTaskEntry(context, task),
              onToggle: () => _toggle(task),
              onLongPress: () => _showQuickActions(task),
            ),
      ],
      for (final event in widget.events)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.xs,
            QhSpacing.xs,
            QhSpacing.xs,
            0,
          ),
          child: _ExternalEventCard(event: event),
        ),
    ];
    return Padding(
      padding: widget.inline
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(
              QhSpacing.xs,
              0,
              QhSpacing.xs,
              QhSpacing.xs,
            ),
      child: Material(
        key: const ValueKey('month-day-panel'),
        color: palette.canvas,
        borderRadius: BorderRadius.circular(QhRadii.lg),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 6, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          calendarAgendaDateLabel(widget.date, widget.today),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          '${active.length} 项待完成',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '在当天添加任务',
                    onPressed: widget.onAdd,
                    icon: Icon(
                      Symbols.add_rounded,
                      size: 20,
                      color: palette.primary,
                    ),
                  ),
                  if (widget.showClose)
                    IconButton(
                      tooltip: '收起当天日程',
                      onPressed: widget.onClose,
                      icon: Icon(
                        Symbols.close_rounded,
                        size: 18,
                        color: palette.mutedStrong,
                      ),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: palette.line),
            Expanded(
              child: widget.tasks.isEmpty && widget.events.isEmpty
                  ? Center(
                      child: Text(
                        '当天没有安排',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: palette.mutedStrong,
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                      children: content,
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
    required this.tasksByDate,
    required this.eventsOn,
    required this.onSelect,
  });

  final int year;
  final int month;
  final DateTime selectedDate;
  final Map<DateTime, List<Task>> tasksByDate;
  final List<ExternalEvent> Function(DateTime) eventsOn;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final taskIds = <String>{};
    final eventIds = <String>{};
    final dayMarks = <DateTime, Color>{};
    for (var day = 1; day <= daysInMonth; day++) {
      final date = DateTime(year, month, day);
      final tasks = (tasksByDate[date] ?? const <Task>[])
          .where((task) => !task.completed && task.status == TaskStatus.open)
          .toList(growable: false);
      final events = eventsOn(date);
      for (final task in tasks) {
        final occurrence = task.occurrenceDate;
        taskIds.add(occurrence == null ? task.id : '${task.id}|$occurrence');
      }
      for (final event in events) {
        eventIds.add(event.id);
      }
      if (tasks.isNotEmpty || events.isNotEmpty) {
        dayMarks[date] = events.isNotEmpty
            ? colorFromHex(events.first.color, fallback: palette.violet)
            : palette.primary;
      }
    }
    final count = taskIds.length + eventIds.length;
    final selectedMonth =
        selectedDate.year == year && selectedDate.month == month;
    final clampedDay = selectedDate.day.clamp(1, daysInMonth);
    final background = selectedMonth ? palette.primarySoft : palette.surface;
    final readable = selectedMonth ? palette.primary : palette.ink;
    return Semantics(
      button: true,
      selected: selectedMonth,
      label: '$year年$month月，$count 项',
      child: ExcludeSemantics(
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(QhRadii.button),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('calendar-year-month-$month'),
            onTap: () => onSelect(DateTime(year, month, clampedDay)),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.xs,
                vertical: 7,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$month月',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: readable,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      Text(
                        '$count',
                        maxLines: 1,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: selectedMonth
                                  ? palette.primary
                                  : palette.mutedStrong,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Expanded(
                    child: CustomPaint(
                      painter: _YearMonthDotsPainter(
                        month: DateTime(year, month),
                        selectedDate: selectedMonth
                            ? DateTime(year, month, clampedDay)
                            : null,
                        dayMarks: dayMarks,
                        baseColor: palette.line,
                        accentColor: palette.primary,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _YearMonthDotsPainter extends CustomPainter {
  _YearMonthDotsPainter({
    required this.month,
    required this.selectedDate,
    required this.dayMarks,
    required this.baseColor,
    required this.accentColor,
  });

  final DateTime month;
  final DateTime? selectedDate;
  final Map<DateTime, Color> dayMarks;
  final Color baseColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final dates = monthGridDates(month);
    const columns = 7;
    const rows = 6;
    final cellWidth = size.width / columns;
    final cellHeight = size.height / rows;
    final basePaint = Paint()..color = baseColor;
    final markPaint = Paint();
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var index = 0; index < dates.length; index++) {
      final date = dateOnly(dates[index]);
      if (date.year != month.year || date.month != month.month) continue;
      final center = Offset(
        (index % columns + 0.5) * cellWidth,
        (index ~/ columns + 0.5) * cellHeight,
      );
      final markColor = dayMarks[date];
      final isSelected = selectedDate != null && date == selectedDate;
      if (isSelected) {
        final selectedColor = markColor ?? accentColor;
        markPaint.color = selectedColor;
        canvas.drawCircle(center, 2.3, markPaint);
        ringPaint.color = selectedColor;
        canvas.drawCircle(center, 3.3, ringPaint);
      } else if (markColor != null) {
        markPaint.color = markColor;
        canvas.drawCircle(center, 1.7, markPaint);
      } else {
        canvas.drawCircle(center, 0.8, basePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _YearMonthDotsPainter oldDelegate) {
    return oldDelegate.month != month ||
        oldDelegate.selectedDate != selectedDate ||
        oldDelegate.baseColor != baseColor ||
        oldDelegate.accentColor != accentColor ||
        !_sameMarks(oldDelegate.dayMarks, dayMarks);
  }

  bool _sameMarks(Map<DateTime, Color> left, Map<DateTime, Color> right) {
    if (left.length != right.length) return false;
    for (final entry in left.entries) {
      if (right[entry.key] != entry.value) return false;
    }
    return true;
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

class _CalendarDateStrip extends StatefulWidget {
  const _CalendarDateStrip({
    required this.days,
    required this.selectedDate,
    required this.tasksByDate,
    required this.onSelect,
    required this.onSwipeRange,
    this.eventsOn,
  });

  final List<DateTime> days;
  final DateTime selectedDate;
  final Map<DateTime, List<Task>> tasksByDate;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<int> onSwipeRange;
  final List<ExternalEvent> Function(DateTime)? eventsOn;

  @override
  State<_CalendarDateStrip> createState() => _CalendarDateStripState();
}

class _CalendarDateStripState extends State<_CalendarDateStrip> {
  double _dragTotal = 0;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    const labels = ['一', '二', '三', '四', '五', '六', '日'];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _dragTotal = 0,
      onHorizontalDragUpdate: (details) {
        _dragTotal += details.primaryDelta ?? 0;
      },
      onHorizontalDragEnd: (_) {
        if (_dragTotal.abs() >= QhControl.calendarSwipe) {
          widget.onSwipeRange(_dragTotal < 0 ? 1 : -1);
        }
      },
      child: ColoredBox(
        color: palette.surface,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: QhSpacing.sm,
            vertical: QhSpacing.xxs,
          ),
          child: Row(
            children: [
              for (var index = 0; index < widget.days.length; index++) ...[
                if (index > 0)
                  const SizedBox(width: QhControl.calendarStripGap),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final date = widget.days[index];
                      final normalized = dateOnly(date);
                      final selected =
                          normalized == dateOnly(widget.selectedDate);
                      final hasTasks =
                          (widget.tasksByDate[normalized] ?? const <Task>[])
                              .isNotEmpty ||
                          (widget.eventsOn?.call(normalized).isNotEmpty ??
                              false);
                      final dotColor = !hasTasks
                          ? Colors.transparent
                          : selected
                          ? Colors.white
                          : palette.primary;
                      return Semantics(
                        button: true,
                        selected: selected,
                        label:
                            '${date.month}月${date.day}日，'
                            '${labels[date.weekday - 1]}',
                        child: GestureDetector(
                          key: ValueKey('calendar-strip-${isoDate(date)}'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => widget.onSelect(normalized),
                          child: AnimatedContainer(
                            duration: const Duration(
                              milliseconds: QhMotionMs.standardMs,
                            ),
                            constraints: BoxConstraints(
                              minHeight: largeFont
                                  ? QhControl.calendarStripLargeHeight
                                  : QhControl.calendarStripHeight,
                            ),
                            padding: const EdgeInsets.symmetric(
                              vertical: QhSpacing.xxs,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? palette.primary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(QhRadii.lg),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  labels[date.weekday - 1],
                                  maxLines: 1,
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: selected
                                            ? Colors.white
                                            : palette.mutedStrong,
                                      ),
                                ),
                                Text(
                                  '${date.day}',
                                  maxLines: 1,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: selected
                                            ? Colors.white
                                            : palette.ink,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                const SizedBox(height: 1),
                                AnimatedContainer(
                                  duration: const Duration(
                                    milliseconds: QhMotionMs.standardMs,
                                  ),
                                  width: 3,
                                  height: 3,
                                  decoration: BoxDecoration(
                                    color: dotColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CalendarTimeline extends StatefulWidget {
  const _CalendarTimeline({
    required this.days,
    required this.tasksByDate,
    required this.eventsByDate,
    required this.today,
    required this.store,
    required this.scrollController,
    required this.onOpenTask,
    required this.onAddSlot,
    required this.onExternalTap,
    this.onSwipeRange,
  });

  final List<DateTime> days;
  final Map<DateTime, List<Task>> tasksByDate;
  final Map<DateTime, List<ExternalEvent>> eventsByDate;
  final DateTime today;
  final TaskStoreState store;
  final ScrollController scrollController;
  final ValueChanged<Task> onOpenTask;
  final void Function(DateTime date, int minutes) onAddSlot;
  final ValueChanged<ExternalEvent> onExternalTap;
  final ValueChanged<int>? onSwipeRange;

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

  @override
  State<_CalendarTimeline> createState() => _CalendarTimelineState();
}

class _CalendarTimelineState extends State<_CalendarTimeline> {
  bool? _showFullDay;
  String? _autoScrollKey;
  double _dayDragTotal = 0;

  bool _initialShowFullDay() {
    final hour = DateTime.now().hour;
    return hour < 7 || hour > 20;
  }

  @override
  void didUpdateWidget(covariant _CalendarTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldKey =
        '${oldWidget.days.isEmpty ? '' : isoDate(oldWidget.days.first)}|'
        '${oldWidget.days.length}';
    final newKey =
        '${widget.days.isEmpty ? '' : isoDate(widget.days.first)}|'
        '${widget.days.length}';
    if (oldKey != newKey) {
      _showFullDay = null;
      _autoScrollKey = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final now = DateTime.now();
    final fullDay = _showFullDay ??= _initialShowFullDay();
    final firstHour = fullDay ? 0 : 7;
    final lastHour = fullDay ? 23 : 20;
    final hours = List.generate(lastHour - firstHour + 1, (i) => firstHour + i);
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    final hourHeight = largeFont
        ? QhControl.timelineHourHeightLarge
        : QhControl.timelineHourHeight;
    final allDayHeight = largeFont
        ? QhControl.timelineAllDayHeightLarge
        : QhControl.timelineAllDayHeight;
    final dateHeaderHeight = largeFont
        ? QhControl.timelineDateHeaderHeightLarge
        : QhControl.timelineDateHeaderHeight;
    final gutterWidth = largeFont
        ? QhControl.timelineGutterWidthLarge
        : QhControl.timelineGutterWidth;
    final hasMultipleDays = widget.days.length > 1;
    final hasToday = widget.days.any((day) => dateOnly(day) == dateOnly(now));
    final showNow = hasToday && now.hour >= firstHour && now.hour <= lastHour;
    final currentTimeOffset = showNow
        ? (hasMultipleDays ? dateHeaderHeight : 0.0) +
              allDayHeight +
              (now.hour - firstHour + now.minute / 60) * hourHeight
        : 0.0;
    final autoScrollKey =
        '${widget.days.isEmpty ? '' : isoDate(widget.days.first)}|'
        '${widget.days.length}|$fullDay|$showNow';
    if (_autoScrollKey != autoScrollKey) {
      _autoScrollKey = autoScrollKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.scrollController.hasClients) return;
        final position = widget.scrollController.position;
        final target = showNow
            ? currentTimeOffset - QhControl.calendarNowScrollLead
            : 0.0;
        widget.scrollController.jumpTo(
          target.clamp(0.0, position.maxScrollExtent),
        );
      });
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final fitColumns = widget.days.length <= 3;
        final availableWidth = math.max(
          0.0,
          constraints.maxWidth - gutterWidth,
        );
        final weekColumnWidth = largeFont
            ? QhControl.timelineWeekColumnWidthLarge
            : QhControl.timelineWeekColumnWidth;
        final gridWidth = fitColumns
            ? availableWidth
            : weekColumnWidth * widget.days.length;
        final totalHeight =
            (hasMultipleDays ? dateHeaderHeight : 0.0) +
            allDayHeight +
            hours.length * hourHeight;
        Widget columnFor(DateTime day) {
          return _TimelineDayColumn(
            day: day,
            hourHeight: hourHeight,
            allDayHeight: allDayHeight,
            dateHeaderHeight: hasMultipleDays ? dateHeaderHeight : null,
            firstHour: firstHour,
            lastHour: lastHour,
            tasks: widget.tasksByDate[day] ?? const <Task>[],
            events: widget.eventsByDate[day] ?? const <ExternalEvent>[],
            today: widget.today,
            onOpenTask: widget.onOpenTask,
            onAddSlot: widget.onAddSlot,
            onExternalTap: widget.onExternalTap,
          );
        }

        final columnArea = SizedBox(
          width: gridWidth,
          height: totalHeight,
          child: Stack(
            children: [
              Positioned.fill(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final day in widget.days)
                      if (fitColumns)
                        Expanded(child: columnFor(day))
                      else
                        SizedBox(width: weekColumnWidth, child: columnFor(day)),
                  ],
                ),
              ),
              if (showNow)
                Positioned(
                  top: currentTimeOffset - 0.75,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: SizedBox(
                      height: 7,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            left: 0,
                            right: 0,
                            top: 2.75,
                            child: Container(
                              height: 1.5,
                              color: palette.highRed,
                            ),
                          ),
                          Positioned(
                            left: 0,
                            top: 0,
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: palette.highRed,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
        final scrollableColumns = fitColumns
            ? columnArea
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: columnArea,
              );
        final gutter = SizedBox(
          width: gutterWidth,
          height: totalHeight,
          child: Column(
            children: [
              if (hasMultipleDays) SizedBox(height: dateHeaderHeight),
              SizedBox(
                height: allDayHeight,
                child: Center(
                  child: Text(
                    '全天',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: palette.mutedStrong,
                    ),
                  ),
                ),
              ),
              for (final hour in hours)
                SizedBox(
                  height: hourHeight,
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: QhControl.timelineHourLabelTopInset,
                        right: QhControl.timelineHourLabelInset,
                      ),
                      child: Text(
                        '${hour.toString().padLeft(2, '0')}:00',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: palette.mutedStrong,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
        Widget timeline = Scrollbar(
          controller: widget.scrollController,
          child: SingleChildScrollView(
            controller: widget.scrollController,
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    gutter,
                    Expanded(child: scrollableColumns),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(
                    right: QhSpacing.xs,
                    bottom: 2,
                  ),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 24),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => setState(() {
                        _showFullDay = !fullDay;
                        _autoScrollKey = null;
                      }),
                      child: Text(
                        fullDay ? '收起夜间时段' : '显示全天时段',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        if (widget.days.length == 1 && widget.onSwipeRange != null) {
          timeline = GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) => _dayDragTotal = 0,
            onHorizontalDragUpdate: (details) {
              _dayDragTotal += details.primaryDelta ?? 0;
            },
            onHorizontalDragEnd: (_) {
              if (_dayDragTotal.abs() >= QhControl.calendarSwipe) {
                widget.onSwipeRange!(_dayDragTotal < 0 ? 1 : -1);
              }
            },
            child: timeline,
          );
        }
        return timeline;
      },
    );
  }
}

class _TimelineDayColumn extends StatelessWidget {
  const _TimelineDayColumn({
    required this.day,
    required this.hourHeight,
    required this.allDayHeight,
    required this.dateHeaderHeight,
    required this.firstHour,
    required this.lastHour,
    required this.tasks,
    required this.events,
    required this.today,
    required this.onOpenTask,
    required this.onAddSlot,
    required this.onExternalTap,
  });

  final DateTime day;
  final double hourHeight;
  final double allDayHeight;
  final double? dateHeaderHeight;
  final int firstHour;
  final int lastHour;
  final List<Task> tasks;
  final List<ExternalEvent> events;
  final DateTime today;
  final ValueChanged<Task> onOpenTask;
  final void Function(DateTime date, int minutes) onAddSlot;
  final ValueChanged<ExternalEvent> onExternalTap;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    final theme = Theme.of(context).textTheme;
    final hours = List.generate(
      lastHour - firstHour + 1,
      (index) => firstHour + index,
    );
    final gridHeight = hours.length * hourHeight;
    final lineColor = palette.line.withValues(alpha: 0.4);
    final allDayTasks = tasks
        .where((task) => !_CalendarTimeline._isTimedOnDay(task, day))
        .toList(growable: false);
    final allDayEvents = events
        .where((event) => !_CalendarTimeline._eventStartsOn(event, day))
        .toList(growable: false);
    final allDayItems = <_TimelineAllDayItem>[
      for (final task in allDayTasks)
        _TimelineAllDayItem(
          title: task.title,
          tint: _taskPriorityTint(task, palette),
          onTap: () => onOpenTask(task),
        ),
      for (final event in allDayEvents)
        _TimelineAllDayItem(
          title: event.title,
          tint: colorFromHex(event.color, fallback: palette.violet),
          onTap: () => onExternalTap(event),
        ),
    ];
    final blocks = _placedBlocks();
    final isToday = dateOnly(day) == dateOnly(today);
    return SizedBox(
      key: ValueKey('timeline-day-${isoDate(day)}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dateHeaderHeight != null)
            SizedBox(
              height: dateHeaderHeight,
              child: Center(
                child: Text(
                  '${day.month}/${day.day}',
                  maxLines: 1,
                  style: theme.labelMedium?.copyWith(
                    color: isToday ? palette.highRed : palette.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          Container(
            height: allDayHeight,
            padding: const EdgeInsets.symmetric(
              horizontal: QhSpacing.xxs,
              vertical: 3,
            ),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: lineColor, width: 0.7),
                left: BorderSide(color: lineColor, width: 0.7),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in allDayItems.take(2))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: _TimelineAllDayChip(
                      item: item,
                      largeFont: largeFont,
                    ),
                  ),
                if (allDayItems.length > 2)
                  Text(
                    '+${allDayItems.length - 2}',
                    maxLines: 1,
                    style: theme.labelSmall?.copyWith(color: palette.muted),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: gridHeight,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: Column(
                        children: [
                          for (final hour in hours)
                            Container(
                              key: ValueKey(
                                'timeline-hour-${isoDate(day)}-$hour',
                              ),
                              height: hourHeight,
                              decoration: BoxDecoration(
                                border: Border(
                                  top: BorderSide(color: lineColor, width: 0.7),
                                  left: BorderSide(
                                    color: lineColor,
                                    width: 0.7,
                                  ),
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
                          final totalMinutes = hours.length * 60;
                          final raw =
                              (details.localPosition.dy / hourHeight * 60)
                                  .floor()
                                  .clamp(0, totalMinutes - 1);
                          onAddSlot(
                            day,
                            (firstHour * 60 + (raw ~/ 60) * 60).clamp(
                              0,
                              23 * 60,
                            ),
                          );
                        },
                      ),
                    ),
                    for (final block in blocks)
                      Positioned(
                        top:
                            (block.visibleStart - firstHour * 60) /
                            60 *
                            hourHeight,
                        left: 2 + (width - 4) * block.column / block.maxColumns,
                        width: math.max(
                          0,
                          (width - 4) / block.maxColumns -
                              (block.maxColumns > 1 ? 1 : 0),
                        ),
                        height:
                            ((block.visibleEnd - block.visibleStart) /
                                    60 *
                                    hourHeight)
                                .clamp(28.0, gridHeight)
                                .toDouble(),
                        child: _TimelineBlockChip(
                          block: block,
                          largeFont: largeFont,
                          onTap: () => block.task != null
                              ? onOpenTask(block.task!)
                              : onExternalTap(block.event!),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Color _taskPriorityTint(Task task, QhPalette palette) {
    return switch (task.priority) {
      TaskPriority.high => palette.highRed,
      TaskPriority.medium => palette.amber,
      TaskPriority.low => palette.primary,
      TaskPriority.none => palette.green,
    };
  }

  List<_TimelineBlock> _placedBlocks() {
    final rangeStart = firstHour * 60;
    final rangeEnd = (lastHour + 1) * 60;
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
      final visibleStart = math.max(start, rangeStart);
      final visibleEnd = math.min(end, rangeEnd);
      if (visibleEnd <= visibleStart) continue;
      blocks.add(
        _TimelineBlock(
          start: start,
          end: end,
          visibleStart: visibleStart,
          visibleEnd: visibleEnd,
          title: task.title,
          task: task,
        ),
      );
    }
    for (final event in events) {
      if (!_CalendarTimeline._eventStartsOn(event, day)) continue;
      final start = event.startTimeMinutes!;
      final end = event.endTimeMinutes != null && event.endTimeMinutes! > start
          ? event.endTimeMinutes!
          : (start + 30).clamp(start, 1440);
      final visibleStart = math.max(start, rangeStart);
      final visibleEnd = math.min(end, rangeEnd);
      if (visibleEnd <= visibleStart) continue;
      blocks.add(
        _TimelineBlock(
          start: start,
          end: end,
          visibleStart: visibleStart,
          visibleEnd: visibleEnd,
          title: event.title,
          event: event,
        ),
      );
    }
    blocks.sort((left, right) {
      final start = left.visibleStart.compareTo(right.visibleStart);
      if (start != 0) return start;
      final end = right.visibleEnd.compareTo(left.visibleEnd);
      return end != 0 ? end : left.title.compareTo(right.title);
    });
    var cursor = 0;
    while (cursor < blocks.length) {
      final clusterStart = cursor;
      var clusterEnd = blocks[cursor].visibleEnd;
      cursor++;
      while (cursor < blocks.length &&
          blocks[cursor].visibleStart < clusterEnd) {
        if (blocks[cursor].visibleEnd > clusterEnd) {
          clusterEnd = blocks[cursor].visibleEnd;
        }
        cursor++;
      }
      final cluster = blocks.sublist(clusterStart, cursor);
      final columnEnds = <int>[];
      var maxColumns = 1;
      for (final block in cluster) {
        var column = 0;
        while (column < columnEnds.length &&
            columnEnds[column] > block.visibleStart) {
          column++;
        }
        if (column == columnEnds.length) {
          columnEnds.add(block.visibleEnd);
        } else {
          columnEnds[column] = block.visibleEnd;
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

class _TimelineAllDayItem {
  const _TimelineAllDayItem({
    required this.title,
    required this.tint,
    required this.onTap,
  });

  final String title;
  final Color tint;
  final VoidCallback onTap;
}

class _TimelineAllDayChip extends StatelessWidget {
  const _TimelineAllDayChip({required this.item, required this.largeFont});

  final _TimelineAllDayItem item;
  final bool largeFont;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final background = Color.alphaBlend(
      item.tint.withValues(alpha: 0.14),
      palette.surface,
    );
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: item.onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: item.tint, width: 2)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(5, 3, 5, 3),
            child: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: palette.ink,
                fontSize: largeFont ? 12 : 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelineBlockChip extends StatelessWidget {
  const _TimelineBlockChip({
    required this.block,
    required this.largeFont,
    required this.onTap,
  });

  final _TimelineBlock block;
  final bool largeFont;
  final VoidCallback onTap;

  Color _tint(QhPalette palette) {
    final task = block.task;
    if (task != null) {
      return switch (task.priority) {
        TaskPriority.high => palette.highRed,
        TaskPriority.medium => palette.amber,
        TaskPriority.low => palette.primary,
        TaskPriority.none => palette.green,
      };
    }
    return colorFromHex(block.event?.color ?? '', fallback: palette.violet);
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final tint = _tint(palette);
    final background = Color.alphaBlend(
      tint.withValues(alpha: 0.14),
      palette.surface,
    );
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: tint, width: 2)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(5, 4, 5, 4),
            child: Align(
              alignment: Alignment.topLeft,
              child: Text(
                block.title,
                maxLines: largeFont ? 4 : 1,
                overflow: largeFont ? TextOverflow.clip : TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: palette.ink,
                  fontSize: largeFont ? 12 : 11,
                  height: largeFont ? 16 / 12 : 13 / 11,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelineBlock {
  _TimelineBlock({
    required this.start,
    required this.end,
    required this.visibleStart,
    required this.visibleEnd,
    required this.title,
    this.task,
    this.event,
  });

  final int start;
  final int end;
  final int visibleStart;
  final int visibleEnd;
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
    this.tagNames = const {},
    this.margin = const EdgeInsets.symmetric(horizontal: QhSpacing.md),
  });

  final List<Task> tasks;
  final TaskStoreState store;
  final DateTime today;
  final bool showDate;
  final Map<String, String> tagNames;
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
                tagNames: tagNames,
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

// Calendar page: month/week/three-day/day/year/agenda projections and timelines.
// Owns gesture priority, expanded-day state, filters and read-only external
// events; task writes go through TaskController so sync outbox stays atomic.
// Layout values come from design tokens and shared interaction rules.
import 'dart:async';
import 'package:go_router/go_router.dart';
import '../../application/transfer_controller.dart';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../habits/habit_page.dart';
import '../../app/app_preferences.dart';
import '../../application/navigation_controller.dart';
import '../../application/external_calendar_controller.dart';
import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../application/task_action_scope.dart';
import '../tasks/completion_feedback.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/services/task_markdown.dart';
import '../../domain/models/external_event.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../domain/services/calendar_scheduling.dart';
import '../../domain/services/interaction_rules.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/lunar_calendar.dart';
import '../../domain/services/recurrence.dart';
import 'external_event_detail.dart';
import '../tasks/task_delete_confirmation.dart';
import '../tasks/task_editor_sheet.dart';
import '../tasks/task_row.dart';
import '../tasks/task_transfer.dart';
import '../../data/repositories/task_repository.dart' show TaskHistory;
import 'calendar_scheduling_ui.dart';

part 'calendar_date_strip.dart';
part 'calendar_period_pager.dart';
part 'calendar_timeline_items.dart';
part 'calendar_agenda_scroll.dart';
part 'calendar_agenda_completion.dart';
part 'calendar_completion.dart';
part 'calendar_widgets.dart';

part 'calendar_month_grid.dart';
part 'calendar_month_expansion.dart';

part 'calendar_agenda_task_card.dart';
part 'calendar_filters.dart';
part 'calendar_month_view.dart';
part 'calendar_navigation.dart';
part 'calendar_overflow_menu.dart';
part 'calendar_projection.dart';
part 'calendar_schedule_actions.dart';
part 'calendar_search.dart';
part 'calendar_selected_day.dart';
part 'calendar_timeline.dart';
part 'calendar_timeline_column.dart';
part 'calendar_week_day_views.dart';
part 'calendar_year_agenda_views.dart';
part 'calendar_year_grid.dart';

enum _CalendarMode { month, week, threeDay, day, year, agenda }

enum _CalendarMonthStyle { compact, schedule }

/// Local wall clock used by calendar navigation and timeline indicators.
final calendarClockProvider = Provider<DateTime Function()>(
  (_) => DateTime.now,
);

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key, this.desktopFocus});
  final CalendarFocus? desktopFocus;

  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  void _updateState(VoidCallback change) => setState(change);

  DateTime get _now => ref.read(calendarClockProvider)();
  Timer? _midnight;
  late final AppLifecycleListener _lifecycle;
  void _scheduleCalendarDay() {
    _midnight?.cancel();
    final now = _now;
    _midnight = Timer(
      addCalendarDays(dateOnly(now), 1).difference(now),
      _refreshClock,
    );
  }

  void _refreshClock() {
    if (!mounted) return;
    _scheduleCalendarDay();
    setState(() {});
  }

  bool _hasEnteredCalendar = false;
  AppPreferences? _desktopPreferences;
  late DateTime _selectedDate;
  DateTime? _listStart;
  DateTime get _agendaStart => _listStart ?? _selectedDate;
  final _agendaKey = GlobalKey<_CalendarAgendaListState>();
  final _weekListKey = GlobalKey<_CalendarAgendaListState>();
  final _expandedDays = <(bool, DateTime)>{};
  int _jumpRevision = 0;
  DateTime? _resumeAgendaDay;
  double _resumeAgendaOffset = 0;
  late DateTime _visibleMonth;
  _CalendarMode _mode = _CalendarMode.month;
  _CalendarMonthStyle _monthStyle = _CalendarMonthStyle.schedule;
  bool _weekGrid = true;
  bool _largeYear = false;
  DateTime? _expandedDate;
  DateTime? _monthExpansionAnchor;
  bool _searchOpen = false;
  final _searchController = TextEditingController();
  String _query = '';
  bool _searchAllLists = true;
  bool _adjustSchedule = false;
  List<ExternalEvent> _events = const [];
  List<ExternalEvent>? _fileInput, _remoteInput;
  final _timelineController = ScrollController(keepScrollOffset: false);
  final _timelineKey = GlobalKey<_CalendarTimelineState>();
  _TimelineAnchor? _searchAnchor;
  double? _searchWeekOffset;
  bool _waitingOpen = false;
  String? _lastSavedCalendarState;
  String? _lastExternalRangeKey;
  final Expando<String> _projectedListKeys = Expando<String>();
  final Map<String, List<Task>> _projectedTaskCache = {};
  final Map<String, Map<DateTime, List<Task>>> _tasksByDateCache = {};
  final Map<DateTime, List<ExternalEvent>> _eventsByDateCache = {};
  Object? _projectionTasksSource;
  String? _projectionFilterKey;
  int _projectionGeneration = 0;
  Object? _eventsSource;
  Object? _searchStoreSource;
  Object? _searchOrganizerSource;
  Object? _searchEventsSource;
  int _searchSourceGeneration = 0;
  Timer? _searchTimer;
  String? _activeSearchKey;
  String? _scheduledSearchKey;
  String? _searchResultKey;
  _CalendarSearchResult? _searchResult;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshClock);
    _scheduleCalendarDay();
    final preferences = ref.read(sharedPreferencesProvider);
    final now = _now;
    final today = DateTime(now.year, now.month, now.day);
    // A browsing position is session state. Ignore legacy calendar.selected_date
    // without erasing display preferences or the user's preferred launch tab.
    _selectedDate = today;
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
    final target = widget.desktopFocus;
    if (target != null) {
      _hasEnteredCalendar = true;
      _selectedDate = dateOnly(target.date);
      _visibleMonth = DateTime(target.date.year, target.date.month);
      _mode = _CalendarMode.values.byName(target.view.name);
      _desktopPreferences = ref
          .read(appPreferencesProvider)
          .copyWith(
            calendarCategoryIds: const [],
            calendarProjectId: '全部',
            calendarTagId: '全部',
            calendarPriority: '全部',
          );
    }
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _lifecycle.dispose();
    _cancelCalendarSearchTimer();
    _timelineController.dispose();
    _searchController.dispose();
    // Drawer-block and expanded flags live in the provider scope. Writing them
    // while unmounting trips Riverpod's lifecycle assertion, and a rebuilt
    // CalendarPage publishes fresh values from its first build instead.
    super.dispose();
  }

  List<ExternalEvent> _eventsOn(DateTime date) {
    if (!identical(_events, _eventsSource)) {
      _eventsSource = _events;
      _eventsByDateCache.clear();
    }
    final normalized = dateOnly(date);
    final cached = _eventsByDateCache[normalized];
    if (cached != null) return cached;
    if (_eventsByDateCache.length >= 512) _eventsByDateCache.clear();
    return _eventsByDateCache[normalized] = _events
        .where((event) => event.covers(normalized))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(searchCloseRequestProvider, (_, _) {
      if (widget.desktopFocus == null && _searchOpen) _closeSearch();
    });
    ref.listen(calendarCollapseRequestProvider, (_, _) {
      if (widget.desktopFocus == null && _expandedDate != null) {
        setState(() {
          _expandedDate = null;
          _monthExpansionAnchor = null;
        });
      }
    });
    final focused = widget.desktopFocus == null
        ? ref.watch(calendarFocusProvider)
        : null;
    final active = ref.watch(
      mainTabProvider.select((tab) => tab == MainTab.calendar),
    );
    // IndexedStack mounts hidden tabs eagerly, possibly before midnight.
    // Explicit widget navigation always takes precedence over the first visit.
    if (!_hasEnteredCalendar && (active || focused != null)) {
      _hasEnteredCalendar = true;
      final date = dateOnly(focused?.date ?? _now);
      _listStart = null;
      _selectedDate = date;
      _visibleMonth = DateTime(date.year, date.month);
    }
    if (focused != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !identical(ref.read(calendarFocusProvider), focused)) {
          return;
        }
        setState(() {
          final requested = dateOnly(focused.date);
          _listStart = null;
          _jumpRevision++;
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
    ref.listen(
      appPreferencesProvider.select((p) => p.completedMode),
      (_, _) => _expandedDays.clear(),
    );
    ref.listen(taskRepositoryProvider, (_, _) {
      _expandedDays.clear();
      _resumeAgendaDay = null;
      _jumpRevision++;
    });
    final store = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final rawPreferences =
        _desktopPreferences ??
        ref.watch<AppPreferences>(appPreferencesProvider);
    final preferences = _normalizeCalendarFilters(
      rawPreferences,
      store,
      organizer,
    );
    if (widget.desktopFocus == null &&
        !_sameCalendarFilter(rawPreferences, preferences)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final latest = ref.read(appPreferencesProvider);
        final normalized = _normalizeCalendarFilters(
          latest,
          ref.read(taskControllerProvider),
          ref.read(organizerControllerProvider),
        );
        if (_sameCalendarFilter(latest, normalized)) return;
        ref
            .read(appPreferencesProvider.notifier)
            .setCalendarFilter(
              categoryIds: normalized.calendarCategoryIds.toSet(),
              projectId: normalized.calendarProjectId,
              tagId: normalized.calendarTagId,
              priority: normalized.calendarPriority,
            );
      });
    }
    final today = dateOnly(_now);
    if (widget.desktopFocus == null &&
        ref.read(calendarSelectedDateProvider) != dateOnly(_selectedDate)) {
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
    final visibleWindow = (
      start: addCalendarDays(range.start, -7),
      end: addCalendarDays(range.end, 7),
      tasks: false,
    );
    final projection = ref.watch(calendarWindowProvider(visibleWindow));
    final devices = ref.watch(deviceEventsProvider(visibleWindow));
    final revoked = ref.watch(deviceRevokedProvider);
    final sourcePending =
        revoked || devices.isLoading || projection.errors.isNotEmpty;
    final files = projection.events;
    final remote = ref.watch(externalEventsProvider).events;
    // Search debouncing keys the source by identity. Rebuilding the widget
    // on completion must not itself schedule a fresh search.
    if (!identical(files, _fileInput) || !identical(remote, _remoteInput)) {
      _fileInput = files;
      _remoteInput = remote;
      _events = files.isEmpty ? remote : [...remote, ...files];
    }
    final externalRangeKey = '${isoDate(range.start)}|${isoDate(range.end)}';
    if (externalRangeKey != _lastExternalRangeKey) {
      _lastExternalRangeKey = externalRangeKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _lastExternalRangeKey != externalRangeKey) return;
        ref
            .read(externalEventsProvider.notifier)
            .ensureRange(range.start, range.end);
      });
    }
    final projected = _projectedTasks(
      store: store,
      preferences: preferences,
      start: range.start,
      end: range.end,
      tagNames: tagNames,
      maxPerTask: 1000,
    );
    final rangeTasks = _mode == _CalendarMode.month
        ? projected
        : projected
              .where((t) => _lastCalendarDay(t)?.isBefore(range.start) != true)
              .toList(growable: false);
    final pendingCount = rangeTasks
        .where((task) => task.status == TaskStatus.open)
        .length;
    final tasksByDate = _tasksByDate(
      range.start,
      range.end,
      tasks: projected,
      exclusiveMidnight: _mode != _CalendarMode.month,
    );
    final selectedTasks = _tasksOnDate(
      _selectedDate,
      store: store,
      preferences: preferences,
      tagNames: tagNames,
    );
    final activeFilterCount =
        (preferences.calendarCategoryIds.isNotEmpty ? 1 : 0) +
        (preferences.calendarProjectId != '全部' ? 1 : 0) +
        (preferences.calendarTagId != '全部' ? 1 : 0) +
        (preferences.calendarPriority != '全部' ? 1 : 0);
    final disableDrawerGesture =
        (_mode != _CalendarMode.agenda && _mode != _CalendarMode.year) ||
        _searchOpen;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.desktopFocus != null) return;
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
    final stateKey = '${_mode.name}|${_monthStyle.name}|$_weekGrid';
    if (widget.desktopFocus == null && stateKey != _lastSavedCalendarState) {
      _lastSavedCalendarState = stateKey;
      final preferences = ref.read(sharedPreferencesProvider);
      preferences.setString('calendar.mode', _mode.name);
      preferences.setString('calendar.month_style', _monthStyle.name);
      preferences.setBool('calendar.week_grid', _weekGrid);
    }
    final query = _query.trim();
    final blankSearch = _searchOpen && _searchAllLists && query.isEmpty;
    final monthOrder = QhAppearanceScope.orderOf(context, 'calendar');
    final inlineSummary =
        _mode != _CalendarMode.month || monthOrder.first == 'summary';
    final centeredTitle =
        QhAppearanceScope.layoutOf(context, 'title', page: 'calendar') ==
        'centre';
    Widget body;
    if (blankSearch) {
      _resetCalendarSearch();
      body = ColoredBox(
        color: QhPalette.of(context).canvas,
        child: const SizedBox.expand(),
      );
    } else if (query.isNotEmpty) {
      final searchKey = _calendarSearchKey(
        store: store,
        organizer: organizer,
        events: _events,
        preferences: preferences,
        range: range,
        query: query,
        tagNames: tagNames,
      );
      final result = _searchResultKey == searchKey ? _searchResult : null;
      if (result == null) {
        _ensureCalendarSearch(
          key: searchKey,
          store: store,
          organizer: organizer,
          rangeTasks: rangeTasks,
          events: _events,
          range: range,
          query: query,
          tagNames: tagNames,
        );
      } else {
        _activeSearchKey = searchKey;
        _cancelCalendarSearchTimer();
      }
      body = result == null
          ? _buildCalendarSearchLoading(context)
          : _buildSearchResults(context, store: store, data: result);
    } else {
      _resetCalendarSearch();
      body = switch (_mode) {
        _CalendarMode.month => _buildMonthWithOrder(
          context,
          store: store,
          organizer: organizer,
          preferences: preferences,
          today: today,
          selectedTasks: selectedTasks,
          tagNames: tagNames,
          pendingCount: pendingCount,
          order: monthOrder,
        ),
        _CalendarMode.week when !_weekGrid => _buildWeekList(
          context,
          sourcePending: sourcePending,
          store: store,
          today: today,
          tagNames: tagNames,
        ),
        _CalendarMode.week ||
        _CalendarMode.threeDay ||
        _CalendarMode.day => _timeView(
          context,
          store: store,
          today: today,
          start: range.start,
          selected: _selectedDate,
          tasksByDate: tasksByDate,
          controller: _timelineController,
          tagNames: tagNames,
        ),
        _CalendarMode.year => _buildYear(
          context,
          store: store,
          today: today,
          tasksByDate: tasksByDate,
        ),
        _CalendarMode.agenda => _buildAgenda(
          context,
          sourcePending: sourcePending,
          store: store,
          today: today,
          tasks: rangeTasks,
          tasksByDate: tasksByDate,
          completedMode: preferences.completedMode,
          tagNames: tagNames,
        ),
      };
    }
    if (!_searchOpen &&
        _mode != _CalendarMode.month &&
        _mode != _CalendarMode.agenda) {
      body = _CalendarPeriodPager(
        period: (_mode, _weekGrid, range.start, _jumpRevision),
        onChange: _shiftPeriod,
        preview: (direction) =>
            _neighbor(context, direction, store, preferences, today, tagNames),
        child: body,
      );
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
        _waitingOpen = false;
        _searchWeekOffset = null;
        _searchAnchor = null;
        if (!value) _adjustSchedule = false;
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
                      widget.desktopFocus != null
                          ? const BackButton()
                          : IconButton(
                              tooltip: '打开清单导航',
                              onPressed: () =>
                                  Scaffold.of(context).openDrawer(),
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
                          textAlign: centeredTitle
                              ? TextAlign.center
                              : TextAlign.start,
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
                        child: inlineSummary
                            ? Text(
                                summaryLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: QhPalette.of(context).mutedStrong,
                                    ),
                              )
                            : const SizedBox.shrink(),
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
                  widget.desktopFocus != null
                      ? const BackButton()
                      : IconButton(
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
                        SizedBox(
                          width: double.infinity,
                          child: Text(
                            periodTitle,
                            textAlign: centeredTitle
                                ? TextAlign.center
                                : TextAlign.start,
                            maxLines: _mode == _CalendarMode.week ? 2 : 1,
                            overflow: TextOverflow.clip,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        if (inlineSummary)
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
    return QhAppearancePage(
      page: 'calendar',
      child: Column(
        children: [
          Material(
            color: QhPalette.of(context).surface,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                header,
                if (_searchOpen) ...[
                  QhSearchScopeLayout(
                    searchField: Padding(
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
                                    _onCalendarSearchChanged('');
                                  },
                                  icon: const Icon(Symbols.close_rounded),
                                ),
                        ),
                        onChanged: _onCalendarSearchChanged,
                      ),
                    ),
                    allLists: _searchAllLists,
                    onChanged: _onCalendarSearchScopeChanged,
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
          if (revoked && _mode != _CalendarMode.month)
            ListTile(
              dense: true,
              title: const Text('本地日历权限已关闭'),
              trailing: TextButton(
                onPressed: () => context.push('/external-calendars'),
                child: const Text('管理日历'),
              ),
            ),
          if (devices.isLoading &&
              ref.watch(deviceChoicesProvider).isNotEmpty &&
              _mode != _CalendarMode.month)
            const LinearProgressIndicator(minHeight: 2),
          if (projection.errors.isNotEmpty)
            ListTile(
              dense: true,
              title: Text(
                projection.errors.first,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: TextButton(
                onPressed: () {
                  if (devices.hasError) {
                    ref.invalidate(deviceEventsProvider(visibleWindow));
                  } else {
                    ref.invalidate(fileCalendarsProvider);
                  }
                },
                child: const Text('重试'),
              ),
            ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

// Timeline projections clip intervals to local wall days. The source event
// retains its absolute bounds, and the month grid keeps its own date rules.
// A visual fallback for an absent end must never become a saved end time.
part of 'calendar_page.dart';

DateTime? _lastCalendarDay(Task task) {
  final start = task.dueDate;
  final last = task.endDate;
  if (start != null &&
      last != null &&
      dateOnly(last).isAfter(dateOnly(start)) &&
      task.dueTimeMinutes != null &&
      task.endTimeMinutes == 0) {
    return addCalendarDays(dateOnly(last), -1);
  }
  return last == null ? start : dateOnly(last);
}

List<_CalendarAgendaEntry> _entriesFor(
  DateTime day,
  Map<DateTime, List<Task>> tasks,
  Map<DateTime, List<ExternalEvent>> events,
) => [
  for (final t in tasks[day] ?? const <Task>[]) _CalendarAgendaEntry.task(t),
  for (final e in events[day] ?? const <ExternalEvent>[])
    _CalendarAgendaEntry.event(e),
]..sort(_compareAgendaEntries);

extension _TimeEntry on _CalendarAgendaEntry {
  bool get timed => task != null
      ? task!.dueTimeMinutes != null
      : !event!.allDay && event!.startTimeMinutes != null;

  ({int start, int end, String label})? segment(DateTime day) {
    if (!timed) return null;
    final first = dateOnly(task?.dueDate ?? task?.endDate ?? event!.startDate);
    final last = dateOnly(task?.endDate ?? event?.endDate ?? first);
    final rawStart = task?.dueTimeMinutes ?? event!.startTimeMinutes!;
    final rawEnd = task?.endTimeMinutes ?? event?.endTimeMinutes;
    final offset = calendarDayDifference(first, day) * 1440;
    final days = calendarDayDifference(first, last);
    final start = rawStart - offset;
    // Event end dates can already have been normalised to the preceding
    // day by the source. A zero end on that last day still means 24:00.
    final midnight =
        event != null &&
        rawEnd == 0 &&
        (event!.endUtc == null ||
            dateOnly(event!.endUtc!.toLocal()).isAfter(last));
    final absoluteEnd =
        days * 1440 + (midnight ? 1440 : (rawEnd ?? rawStart + 30));
    final known = rawEnd != null && absoluteEnd > rawStart;
    final finish =
        (absoluteEnd > rawStart ? absoluteEnd : rawStart + 30) - offset;
    if (finish <= 0 || start >= 1440) return null;
    final from = math.max(0, start), to = math.min(1440, finish);
    final label = known
        ? '${formatWallTime(from)}–${to == 1440 ? '24:00' : formatWallTime(to)}'
        : formatWallTime(from);
    return (start: from, end: to, label: label);
  }
}

extension _DayDetail on _CalendarPageState {
  Future<void> _showDayItems(
    DateTime date,
    List<_CalendarAgendaEntry> entries,
    Map<String, String> tagNames,
  ) async {
    final keys = entries.map((e) => e.key).toSet();
    final scope = CalendarActionScope(
      ProviderScope.containerOf(context, listen: false),
    );
    final adjust = _adjustSchedule;
    final range = _rangeForMode(date);
    final visibleWindow = (
      start: addCalendarDays(range.start, -7),
      end: addCalendarDays(range.end, 7),
      tasks: false,
    );
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: FractionallySizedBox(
          heightFactor: .72,
          child: Consumer(
            builder: (context, ref, _) {
              final current = ref.watch(taskControllerProvider);
              final prefs =
                  _desktopPreferences ??
                  ref.watch<AppPreferences>(appPreferencesProvider);
              final local = ref.watch(calendarWindowProvider(visibleWindow));
              final events = ref.watch(externalEventsProvider);
              // A sheet can outlive a refresh or a data-space switch.
              if (!mounted || !scope.current) {
                return const Center(child: Text('工作区已切换'));
              }
              final live =
                  RecurrenceProjector.projectRange(
                        current.tasks,
                        start: date,
                        end: date,
                      )
                      .where(
                        (t) =>
                            keys.contains(_CalendarAgendaEntry.task(t).key) &&
                            !t.deleted &&
                            t.status != TaskStatus.cancelled &&
                            (prefs.completedMode != CompletedDisplayMode.hide ||
                                !t.completed),
                      )
                      .toList();
              final available = [...local.events, ...events.events]
                  .where(
                    (e) =>
                        e.covers(date) &&
                        keys.contains(_CalendarAgendaEntry.event(e).key),
                  )
                  .toList();
              return Column(
                key: const ValueKey('calendar-day-details'),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 16, right: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            todayDisplayLabel(date),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => Navigator.pop(sheet),
                          icon: const Icon(Symbols.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _CalendarAgendaList(
                      owner: this,
                      selected: date,
                      week: true,
                      revision: _jumpRevision,
                      tasks: live,
                      events: available,
                      rangeStart: date,
                      rangeEnd: date,
                      today: dateOnly(_now),
                      store: current,
                      tagNames: tagNames,
                      completedMode: prefs.completedMode,
                      emptyTitle: '当天暂无安排',
                      emptyMessage: '',
                      onOpen: adjust
                          ? (t) {
                              Navigator.pop(sheet);
                              _chooseSchedule(t);
                            }
                          : null,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

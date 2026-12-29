// Month-view composition and expansion state for selected dates.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

extension _CalendarMonthView on _CalendarPageState {
  Widget _buildMonthWithOrder(
    BuildContext context, {
    required TaskStoreState store,
    required OrganizerStoreState organizer,
    required AppPreferences preferences,
    required DateTime today,
    required List<Task> selectedTasks,
    required Map<String, String> tagNames,
    required int pendingCount,
    required List<String> order,
  }) {
    final grid = _buildMonth(
      context,
      store: store,
      organizer: organizer,
      preferences: preferences,
      today: today,
      selectedTasks: selectedTasks,
      tagNames: tagNames,
    );
    if (order.firstOrNull == 'summary') return grid;
    final summary = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: QhSpacing.md,
        vertical: QhSpacing.xs,
      ),
      child: Text(
        '${_monthStyle == _CalendarMonthStyle.schedule ? '日程月历' : '简约月历'}'
        ' · $pendingCount 项待完成',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: QhPalette.of(context).mutedStrong,
        ),
      ),
    );
    final children = <Widget>[];
    for (final slot in order) {
      if (slot == 'grid') {
        children.add(Expanded(child: grid));
      } else if (slot == 'summary') {
        children.add(summary);
      }
    }
    if (!order.contains('grid')) children.insert(0, Expanded(child: grid));
    return Column(children: children);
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
            dotsOnly: true,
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
                onClose: () => _updateState(() {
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
    final visibleMonth =
        '${_visibleMonth.year.toString().padLeft(4, '0')}-'
        '${_visibleMonth.month.toString().padLeft(2, '0')}';
    final currentExpanded = _expandedDate == null
        ? ''
        : isoDate(_expandedDate!);
    final nextExpanded = QhInteractionRules.expandedMonthDate(
      visibleMonth,
      currentExpanded,
      isoDate(normalized),
      _monthStyle == _CalendarMonthStyle.schedule,
    );
    final nextAnchor = QhInteractionRules.monthExpansionAnchor(
      _monthExpansionAnchor == null ? '' : isoDate(_monthExpansionAnchor!),
      currentExpanded,
      nextExpanded,
    );
    _updateState(() {
      _selectedDate = normalized;
      _visibleMonth = DateTime(normalized.year, normalized.month);
      _expandedDate = parseIsoDate(nextExpanded);
      _monthExpansionAnchor = parseIsoDate(nextAnchor);
    });
  }
}

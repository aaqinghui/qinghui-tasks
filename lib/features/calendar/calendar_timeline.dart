// Timeline viewport, scrolling and day-range navigation.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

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
    this.schedulingEnabled = false,
    this.onScheduleDrop,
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
  final bool schedulingEnabled;
  final Future<void> Function(Task task, DateTime date, int minutes)?
  onScheduleDrop;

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
    final dense = QhAppearanceScope.layoutOf(context, 'timeline') == 'dense';
    final hourHeight = dense
        ? (largeFont
              ? QhControl.timelineHourHeightDenseLarge
              : QhControl.timelineHourHeightDense)
        : (largeFont
              ? QhControl.timelineHourHeightLarge
              : QhControl.timelineHourHeight);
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
            schedulingEnabled: widget.schedulingEnabled,
            onScheduleDrop: widget.onScheduleDrop,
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

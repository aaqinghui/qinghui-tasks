// Swipe pager, day cells and task marks for the calendar month grid.
// The calendar page supplies shared range state and event projections.
// Day taps and grid swipes dispatch navigation rather than mutating tasks.
part of 'calendar_page.dart';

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

class _MonthGridPage extends ConsumerWidget {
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
    this.dotsOnly = false,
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
  final bool dotsOnly;
  final DateTime? expandedDate;
  final DateTime? anchorDate;
  final Widget? expandedPanel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = QhPalette.of(context);
    final days = monthGridDates(month);
    final marked = markedHabitDays(ref, days);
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
                dotsOnly: dotsOnly,
                hasHabit: marked.contains(isoDate(date)),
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

class _MonthDayCell extends StatelessWidget {
  final Animation<double> progress;

  final bool hasHabit;
  final bool dotsOnly;
  const _MonthDayCell({
    required this.dotsOnly,
    required this.hasHabit,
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
    const circleSize = QhControl.calendarDateSurface;
    final foreground = selected
        ? Colors.white
        : inMonth
        ? palette.ink
        : palette.muted.withValues(alpha: 0.55);
    return Semantics(
      button: true,
      selected: selected,
      onTap: onTap,
      label:
          '${date.month}月${date.day}日'
          '${today ? '，今天' : ''}'
          '${secondary.isEmpty ? '' : '，$secondary'}'
          '${badgeLabel.isEmpty ? '' : '，$badgeLabel'}'
          '，${tasks.length + events.length} 项日程${hasHabit ? '，有习惯' : ''}',
      child: ExcludeSemantics(
        child: QhLocalPress(
          key: ValueKey('month-day-${isoDate(date)}'),
          onTap: onTap,
          highlightColor: Colors.transparent,
          releaseCurve: const _DayRelease(),
          releaseMs: QhMotionMs.settleMs,
          builder: (pressure) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 1),
            child: Column(
              children: [
                SizedBox(
                  height: annotated ? 36 : 34,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (hasHabit)
                        Positioned(
                          top: 0,
                          left: 0,
                          child: Icon(
                            Icons.track_changes_rounded,
                            size: QhSpacing.sm,
                            color: palette.green,
                          ),
                        ),
                      AnimatedBuilder(
                        animation: pressure,
                        builder: (_, child) => Transform.scale(
                          scale:
                              1 -
                              (1 - QhControl.calendarDatePress) *
                                  pressure.value,
                          transformHitTests: false,
                          child: child,
                        ),
                        child: Container(
                          width: circleSize,
                          height: circleSize,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected
                                ? palette.primary
                                : Colors.transparent,
                            shape: BoxShape.circle,
                            border: today && !selected
                                ? Border.all(
                                    color: palette.primary,
                                    width: 1.25,
                                  )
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
                    dotsOnly: dotsOnly,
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

// Only a resolved tap overshoots. A swipe that wins the gesture restores
// the circle without selecting a date or bouncing the calendar row.
class _DayRelease extends Curve {
  const _DayRelease();
  @override
  double transformInternal(double t) {
    const peak =
        (QhControl.calendarDatePeak - QhControl.calendarDatePress) /
        (1 - QhControl.calendarDatePress);
    const split = .64;
    return t < split
        ? peak * Curves.easeOut.transform(t / split)
        : peak +
              (1 - peak) *
                  Curves.easeInOut.transform((t - split) / (1 - split));
  }
}

class _MonthTaskMarks extends StatelessWidget {
  final Animation<double> progress;
  final bool dotsOnly;

  const _MonthTaskMarks({
    required this.dotsOnly,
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

  // Give each color its first slot in agenda order. Repeats fill unused
  // slots so three red tasks still look different from a single red task.
  List<Color> _compactColors(
    List<_MonthEntry> entries,
    QhPalette palette,
    int count,
  ) {
    final distinct = <Color>{};
    final repeats = <Color>[];
    for (final entry in entries) {
      final color = entry.color(categoryColors, palette);
      if (!distinct.add(color) && repeats.length < count - 1) {
        repeats.add(color);
      }
      if (distinct.length == count) break;
    }
    return [...distinct, ...repeats.take(count - distinct.length)];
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
    // design/parity/interaction-rules.json — calendarMonth
    const dot = 5.0;
    const pitch = 9.0;
    final dots = math.min(3, entries.length);
    if (dotsOnly) {
      return Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          height: dot * 3,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: pitch - dot,
            children: [
              for (final color in _compactColors(entries, palette, dots))
                SizedBox.square(
                  dimension: dot,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        if (height <= 4) return const SizedBox.shrink();
        const gap = 1.0;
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

  int? get timeMinutes {
    final task = this.task;
    if (task != null) return task.dueTimeMinutes ?? task.endTimeMinutes;
    final event = this.event!;
    return event.startTimeMinutes ?? event.endTimeMinutes;
  }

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
        color: color.withValues(
          alpha: completed
              ? QhControl.calendarMarkDoneTint
              : QhControl.calendarMarkTint,
        ),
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
                    color: completed
                        ? palette.mutedStrong
                        : Color.lerp(
                            palette.ink,
                            color,
                            QhControl.calendarMarkInk,
                          ),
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

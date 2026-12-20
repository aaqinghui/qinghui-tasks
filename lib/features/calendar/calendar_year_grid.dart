// Compact year grid and painting for event marks.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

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
    final centered = QhAppearanceScope.layoutOf(context, 'month') == 'centre';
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
                crossAxisAlignment: centered
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$month月',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: centered
                              ? TextAlign.center
                              : TextAlign.start,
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

// A month has two distinct targets. Its heading keeps the existing direct
// month route. Its date field opens a local selection draft. Tiny preview
// numbers are never exposed as dozens of overlapping buttons.
part of 'calendar_page.dart';

Color _yearMark(QhPalette colors, int n) => switch (n) {
  0 => Colors.transparent,
  1 => colors.primarySoft,
  2 => Color.alphaBlend(colors.primary.withValues(alpha: .23), colors.surface),
  _ => Color.alphaBlend(colors.primary.withValues(alpha: .42), colors.surface),
};

class _MiniMonth extends StatelessWidget {
  const _MiniMonth({
    required this.year,
    required this.month,
    required this.selectedDate,
    required this.today,
    required this.heading,
    required this.compactDigits,
    required this.tasksByDate,
    required this.eventsOn,
    required this.onSelect,
  });
  final int year, month;
  final DateTime selectedDate, today;
  final double heading;
  final bool compactDigits;
  final Map<DateTime, List<Task>> tasksByDate;
  final List<ExternalEvent> Function(DateTime) eventsOn;
  final void Function(DateTime date, {bool day}) onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = QhPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final dates = monthGridDates(DateTime(year, month));
    final ids = <String>{};
    final counts = <DateTime, int>{};
    for (final day in dates.where((d) => d.month == month)) {
      final items = <String>{
        for (final t in tasksByDate[day] ?? const <Task>[])
          if (t.status == TaskStatus.open && !t.completed)
            'task-${taskSelectionKey(t)}',
        for (final e in eventsOn(day)) 'event-${e.subscriptionId}-${e.id}',
      };
      ids.addAll(items);
      counts[day] = items.length;
    }
    final selected = selectedDate.year == year && selectedDate.month == month;
    final clamped = DateTime(
      year,
      month,
      selectedDate.day.clamp(1, counts.length),
    );
    final centered = QhAppearanceScope.layoutOf(context, 'month') == 'centre';
    final summary = '$year年$month月，${ids.length} 项';
    return Column(
      children: [
        Semantics(
          label: summary,
          selected: selected,
          button: true,
          child: InkWell(
            key: ValueKey('calendar-year-month-$month'),
            borderRadius: BorderRadius.circular(QhRadii.row),
            onTap: () => onSelect(clamped),
            child: ExcludeSemantics(
              child: SizedBox(
                height: heading,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$month月',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: centered
                            ? TextAlign.center
                            : TextAlign.start,
                        style: theme.titleSmall?.copyWith(
                          color: selected ? colors.primary : colors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Flexible(
                      flex: 0,
                      child: Text(
                        '${ids.length}',
                        maxLines: 1,
                        style: theme.labelMedium?.copyWith(
                          color: colors.mutedStrong,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: Semantics(
            button: true,
            label: '放大$year年$month月并选择日期',
            child: InkWell(
              key: ValueKey('calendar-year-preview-$month'),
              borderRadius: BorderRadius.circular(QhRadii.row),
              onTap: () async {
                final choice = await _chooseDate(context, counts, clamped);
                if (choice != null && context.mounted) {
                  onSelect(choice.date, day: choice.day);
                }
              },
              child: ExcludeSemantics(
                child: Column(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          for (final s in '一二三四五六日'.split(''))
                            Expanded(
                              child: Center(
                                child: compactDigits
                                    ? const SizedBox.shrink()
                                    : Text(
                                        s,
                                        maxLines: 1,
                                        style: theme.labelSmall?.copyWith(
                                          fontSize: QhType.captionSize,
                                          color: colors.mutedStrong,
                                        ),
                                      ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    for (int week = 0; week < 6; week++)
                      Expanded(
                        child: Row(
                          children: [
                            for (int i = 0; i < 7; i++)
                              Expanded(
                                child: _day(
                                  context,
                                  dates.elementAtOrNull(week * 7 + i),
                                  counts,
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
        ),
      ],
    );
  }

  Widget _day(BuildContext context, DateTime? d, Map<DateTime, int> counts) {
    if (d == null || d.month != month) return const SizedBox.shrink();
    final colors = QhPalette.of(context);
    final selected = d == selectedDate;
    final n = counts[d]!;
    final fill = selected ? colors.primary : _yearMark(colors, n);
    return Center(
      child: Container(
        alignment: Alignment.center,
        width: compactDigits ? 12 : null,
        height: compactDigits ? 12 : null,
        decoration: BoxDecoration(
          color: compactDigits && n == 0 && !selected ? colors.line : fill,
          shape: BoxShape.circle,
          border: d == today && !selected
              ? Border.all(color: colors.primary)
              : null,
        ),
        child: compactDigits
            ? null
            : Text(
                '${d.day}',
                maxLines: 1,
                style: TextStyle(
                  fontSize: QhType.labelMediumSize,
                  height: 1.1,
                  fontWeight: n > 0 || selected
                      ? FontWeight.w600
                      : FontWeight.normal,
                  color: selected ? Colors.white : colors.ink,
                ),
              ),
      ),
    );
  }

  Future<({DateTime date, bool day})?> _chooseDate(
    BuildContext context,
    Map<DateTime, int> counts,
    DateTime initial,
  ) {
    var chosen = initial;
    return showModalBottomSheet<({DateTime date, bool day})>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (ctx, update) {
          final colors = QhPalette.of(ctx);
          final theme = Theme.of(ctx).textTheme;
          final dates = monthGridDates(DateTime(year, month));
          final large = MediaQuery.textScalerOf(ctx).scale(16) >= 22.4;
          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * .87,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 16, right: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('$year年$month月', style: theme.titleLarge),
                        ),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => Navigator.pop(sheet),
                          icon: const Icon(Symbols.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final list = large || box.maxWidth < 336;
                        Widget cell(DateTime d) {
                          final active = d == chosen, n = counts[d]!;
                          return Semantics(
                            button: true,
                            selected: active,
                            label: '$year年${todayDisplayLabel(d)}，$n 项',
                            child: InkWell(
                              key: ValueKey('calendar-year-date-${isoDate(d)}'),
                              onTap: () => update(() => chosen = d),
                              child: ExcludeSemantics(
                                child: Container(
                                  alignment: Alignment.center,
                                  padding: list
                                      ? const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 12,
                                        )
                                      : EdgeInsets.zero,
                                  decoration: BoxDecoration(
                                    color: active ? colors.primarySoft : null,
                                    borderRadius: BorderRadius.circular(
                                      QhRadii.row,
                                    ),
                                  ),
                                  child: list
                                      ? Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                todayDisplayLabel(d),
                                                style: theme.bodyLarge,
                                              ),
                                            ),
                                            Text(
                                              '$n 项',
                                              style: theme.bodyMedium,
                                            ),
                                            if (active)
                                              Icon(
                                                Symbols.check_rounded,
                                                color: colors.primary,
                                              ),
                                          ],
                                        )
                                      : Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              '${d.day}',
                                              style: theme.bodyLarge?.copyWith(
                                                fontWeight: active
                                                    ? FontWeight.bold
                                                    : null,
                                                color: active
                                                    ? colors.primary
                                                    : colors.ink,
                                              ),
                                            ),
                                            Container(
                                              width: 6,
                                              height: 6,
                                              decoration: BoxDecoration(
                                                color: n == 0
                                                    ? Colors.transparent
                                                    : colors.primary,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ),
                          );
                        }

                        if (list) {
                          return ListView(
                            shrinkWrap: true,
                            children: [for (final d in counts.keys) cell(d)],
                          );
                        }
                        return SingleChildScrollView(
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  for (final d in '一二三四五六日'.split(''))
                                    Expanded(
                                      child: Center(
                                        child: Text(d, style: theme.bodySmall),
                                      ),
                                    ),
                                ],
                              ),
                              for (int i = 0; i < dates.length; i += 7)
                                SizedBox(
                                  height: 52,
                                  child: Row(
                                    children: [
                                      for (final d in dates.skip(i).take(7))
                                        Expanded(
                                          child: d.month == month
                                              ? cell(d)
                                              : const SizedBox.shrink(),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      '${todayDisplayLabel(chosen)} · ${counts[chosen]} 项',
                      style: theme.bodyMedium,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => Navigator.pop(sheet, (
                              date: chosen,
                              day: false,
                            )),
                            child: const Text('进入月视图'),
                          ),
                        ),
                        Expanded(
                          child: FilledButton(
                            onPressed: () =>
                                Navigator.pop(sheet, (date: chosen, day: true)),
                            child: const Text('查看这一天'),
                          ),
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
  }
}

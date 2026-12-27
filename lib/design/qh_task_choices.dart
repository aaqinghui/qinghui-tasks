// Task metadata uses the same colors in editors, filters and board cards.
// A checkmark occupies a permanent slot so selection cannot resize a date.
// Full text stays available when large type moves choices into a column.
part of 'qh_components.dart';

/// Only qualify names that collide in the currently visible tag options.
Map<String, String> qhTagOptionLabels(
  Iterable<TaskTag> tags,
  Iterable<TaskProject> projects,
) {
  final names = <String, int>{};
  final projectsById = {for (final p in projects) p.id: p.name};
  for (final t in tags) {
    names.update(t.name.toLowerCase(), (count) => count + 1, ifAbsent: () => 1);
  }
  return {
    for (final t in tags)
      t.id: names[t.name.toLowerCase()] == 1
          ? '#${t.name}'
          : '#${t.name} · ${projectsById[t.projectId] ?? t.projectId}',
  };
}

Color qhPriorityColor(TaskPriority p, QhPalette palette) => switch (p) {
  TaskPriority.high => palette.highRed,
  TaskPriority.medium => palette.amber,
  TaskPriority.low => palette.primary,
  TaskPriority.none => palette.mutedStrong,
};

Widget priorityFlag(BuildContext context, TaskPriority p) => Icon(
  Symbols.flag_rounded,
  size: QhControl.taskCheckMark,
  fill: p == TaskPriority.none ? 0 : 1,
  color: qhPriorityColor(p, QhPalette.of(context)),
);

Widget qhColorDot(String hex) => DecoratedBox(
  decoration: BoxDecoration(color: colorFromHex(hex), shape: BoxShape.circle),
  child: const SizedBox.square(dimension: QhSpacing.sm),
);

class QhPriorityChoices extends StatelessWidget {
  const QhPriorityChoices({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    const all = TaskFilterCriteria.all;
    return QhFilterSection(
      title: '优先级',
      children: [
        for (final p in <TaskPriority?>[null, ...TaskPriority.values])
          ChoiceChip(
            label: Text(p?.label ?? '全部'),
            showCheckmark: false,
            avatar: p == null ? null : priorityFlag(context, p),
            labelPadding: const EdgeInsets.symmetric(horizontal: QhSpacing.xxs),
            selectedColor: palette.primarySoft,
            selected: value == (p?.wireValue ?? all),
            onSelected: (_) => onChanged(p?.wireValue ?? all),
          ),
      ],
    );
  }
}

class QhDateChoices extends StatelessWidget {
  const QhDateChoices({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final TaskFilterDateScope value;
  final ValueChanged<TaskFilterDateScope> onChanged;
  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final rows =
        QhAppearanceScope.layoutOf(context, 'options') == 'rows' ||
        MediaQuery.textScalerOf(context).scale(16) >= 24;
    Widget option(TaskFilterDateScope scope) {
      final active = value == scope;
      return ChoiceChip(
        selected: active,
        onSelected: (_) => onChanged(scope),
        showCheckmark: false,
        selectedColor: palette.primarySoft,
        side: BorderSide(color: active ? palette.primary : palette.line),
        labelPadding: const EdgeInsets.symmetric(horizontal: QhSpacing.xxs),
        label: Row(
          mainAxisSize: scope == TaskFilterDateScope.all
              ? MainAxisSize.min
              : MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                scope.label,
                style: TextStyle(color: active ? palette.primary : palette.ink),
              ),
            ),
            const SizedBox(width: QhSpacing.xxs),
            Icon(
              Symbols.check_rounded,
              size: QhControl.taskCheckMark,
              color: active ? palette.primary : Colors.transparent,
            ),
          ],
        ),
      );
    }

    const pairs = [
      [TaskFilterDateScope.today, TaskFilterDateScope.next7Days],
      [TaskFilterDateScope.overdue, TaskFilterDateScope.noDate],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('日期', style: Theme.of(context).textTheme.titleSmall),
            ),
            Flexible(
              flex: 2,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: option(TaskFilterDateScope.all),
              ),
            ),
          ],
        ),
        for (final pair in pairs)
          if (rows)
            ...pair.map(option)
          else
            Row(
              children: [
                Expanded(child: option(pair.first)),
                const SizedBox(width: QhSpacing.xs),
                Expanded(child: option(pair.last)),
              ],
            ),
      ],
    );
  }
}

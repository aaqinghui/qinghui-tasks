// Filter by the event's own scope, not the task's current list.
// Range endpoints are local calendar dates with an exclusive next midnight.
// Discarding this sheet preserves the timeline and cursor.
part of 'activity_page.dart';

const _types = <String, Set<String>>{
  '创建': {'create', 'projectCreate'},
  '文字': {'title', 'note', 'itemTitle', 'url'},
  '排期与属性': {
    'schedule',
    'deadline',
    'priority',
    'reminders',
    'repeat',
    'category',
    'column',
    'pinned',
    'parent',
    'labels',
    'sort',
  },
  '任务状态': {'complete', 'reopen', 'skip', 'unskip', 'cancel'},
  '待办': {
    'itemTitle',
    'itemComplete',
    'itemReopen',
    'itemAdd',
    'itemRemove',
    'itemOrder',
  },
  '清单变动': {
    'project',
    'projectName',
    'archive',
    'unarchive',
    'projectComplete',
    'projectReopen',
  },
  '删除与还原': {'trash', 'restore'},
};

class _Filters {
  const _Filters({
    this.types = const {},
    this.project,
    this.source,
    this.range,
  });
  final Set<String> types;
  final String? project, source;
  final DateTimeRange? range;
  bool get active =>
      types.isNotEmpty || project != null || source != null || range != null;
  Set<String> get kinds => types.expand((t) => _types[t]!).toSet();
  DateTime? get end {
    final date = range?.end;
    return date == null ? null : DateTime(date.year, date.month, date.day + 1);
  }
}

Future<_Filters?> _filterSheet(
  BuildContext context,
  _Filters current,
  Map<String, String>? projects,
) {
  final types = {...current.types};
  var source = current.source, project = current.project;
  var range = current.range;
  return showModalBottomSheet<_Filters>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(QhSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('筛选动态', style: Theme.of(context).textTheme.titleLarge),
              TextButton(
                onPressed: () async {
                  final now = DateTime.now();
                  final value = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(1900),
                    lastDate: DateTime(now.year + 10),
                    initialDateRange: range,
                  );
                  if (context.mounted && value != null) {
                    update(() => range = value);
                  }
                },
                child: Text(
                  range == null
                      ? '选择日期范围'
                      : '${isoDate(range!.start)} 至 ${isoDate(range!.end)}',
                ),
              ),
              if (range != null)
                TextButton(
                  onPressed: () => update(() => range = null),
                  child: const Text('不限日期'),
                ),
              const Text('操作类型'),
              Wrap(
                spacing: QhSpacing.xs,
                children: [
                  for (final t in _types.keys)
                    FilterChip(
                      label: Text(t),
                      selected: types.contains(t),
                      onSelected: (yes) => update(() {
                        if (yes) {
                          types.add(t);
                        } else {
                          types.remove(t);
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: QhSpacing.sm),
              const Text('操作来源'),
              Wrap(
                spacing: QhSpacing.xs,
                children: [
                  for (final pair in _sources.entries)
                    ChoiceChip(
                      label: Text(pair.value),
                      selected: source == pair.key,
                      onSelected: (yes) =>
                          update(() => source = yes ? pair.key : null),
                    ),
                ],
              ),
              if (projects != null)
                DropdownButton<String>(
                  isExpanded: true,
                  hint: const Text('全部清单'),
                  value: projects.containsKey(project) ? project : null,
                  items: [
                    const DropdownMenuItem(value: null, child: Text('全部清单')),
                    for (final p in projects.entries)
                      DropdownMenuItem(
                        value: p.key,
                        child: Text(p.value, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (value) => update(() => project = value),
                ),
              const SizedBox(height: QhSpacing.md),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: QhSpacing.md,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, const _Filters()),
                    child: const Text('清除筛选'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(
                      context,
                      _Filters(
                        types: types,
                        source: source,
                        project: project,
                        range: range,
                      ),
                    ),
                    child: const Text('应用'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

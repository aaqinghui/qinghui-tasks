// The weekly review and detail list share the same row, access checks
// and guarded schedule command. Original keys survive cross-period moves.
// Resolve the visible task again when edits or account changes arrive.
part of 'weekly_review_page.dart';

extension _StatisticsRows on _WeeklyReviewPageState {
  String _selectionTitle(_Selection s, StatisticsPeriod period, int count) {
    final days = s.bucket == null
        ? period
        : period.buckets.elementAt(s.bucket!);
    final unknown = {
      StatMetric.unknownCreated,
      StatMetric.unknownFinished,
    }.contains(s.metric);
    return [
      if (!unknown)
        if (days.start == days.last) _day(days.start) else _range(days),
      if (s.project != null || _project != null)
        _projectName((s.project ?? _project)!),
      if (s.category != null || _category != null)
        _categoryName((s.category ?? _category)!),
      '$count 项',
    ].join(' · ');
  }

  List<Widget> _reviewSections(TaskStatistics data) {
    final past = !data.now.isBefore(data.period.next);
    final unknown = data[StatMetric.unknownReview];
    Widget header(Widget child) => SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: QhSpacing.md,
          vertical: QhSpacing.xs,
        ),
        child: child,
      ),
    );
    if (data.review.isEmpty && unknown.isEmpty) {
      return [
        if (data.complete)
          header(
            _empty(_filtered ? '当前筛选没有结果' : '这周还没有可回顾的任务', clear: _filtered),
          ),
      ];
    }
    final sections = <Widget>[];
    for (final group in data.review.entries) {
      sections.add(
        header(Text(_projectName(group.key), style: _type.titleLarge)),
      );
      for (final entry in group.value.entries) {
        final metric = entry.key, items = entry.value;
        final title = switch (metric) {
          StatMetric.finished => '本周完成',
          StatMetric.repeated => '本周重复日程',
          StatMetric.follow when past => '按当前排期回看',
          _ => metric.label,
        };
        sections.add(
          header(
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: _type.titleSmall?.copyWith(
                      color: _palette.mutedStrong,
                    ),
                  ),
                ),
                Text('${items.length}', style: _type.labelLarge),
              ],
            ),
          ),
        );
        sections.add(
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
            sliver: SliverList.builder(
              itemCount: items.length,
              itemBuilder: (context, i) =>
                  _taskRow(items[i], metric, review: true),
            ),
          ),
        );
      }
    }
    if (unknown.isNotEmpty) {
      sections.add(
        header(
          ListTile(
            title: Text(StatMetric.unknownReview.label),
            trailing: Text('${unknown.length}'),
            onTap: () => _open(const _Selection(StatMetric.unknownReview)),
          ),
        ),
      );
    }
    return sections;
  }

  bool _readOnly(Task task) {
    final root = _tasks[task.id];
    return root == null ||
        root.hasUnsupportedRule ||
        _conflicts.contains(task.id) ||
        _projects[root.projectId]?.archived != false ||
        _projects[task.projectId]?.archived != false ||
        !_categories.containsKey(task.categoryId) ||
        !_categories.containsKey(root.categoryId);
  }

  String _when(Task task, StatMetric metric) {
    final key = task.occurrenceDate;
    final original = key == null ? null : parseIsoDate(key);
    final start = task.dueDate;
    final end = TaskStatistics.dayOf(task);
    final deadline = task.deadlineDate;
    final finished = task.completedAt?.toLocal();
    final clock = task.dueTimeMinutes;
    final isReview =
        metric == StatMetric.follow ||
        metric == StatMetric.deadlines ||
        metric == StatMetric.unknownReview;
    final reviewWeek = StatisticsPeriod.at(_reviewDay);
    final nextWeek = StatisticsPeriod.at(reviewWeek.next);
    String date(DateTime d) =>
        d.year == _now.year ? _day(d) : '${d.year}年${_day(d)}';
    return [
      if (original != null && start != original) '原 ${date(original)}',
      if (metric == StatMetric.created)
        '创建于 ${date(task.createdAt.toLocal())}'
      else if (metric == StatMetric.finished && finished != null)
        '完成于 ${date(finished)}'
      else if (end != null)
        [
          if (original != null && start != original) '现',
          if (start != null && start != end) '${date(start)} 至',
          date(end),
          if (clock != null) formatWallTime(clock),
        ].join(' '),
      if (key != null) '重复' else if (task.repeats) '系列',
      if (metric == StatMetric.unknownReview &&
          start != null &&
          start.isBefore(reviewWeek.next) &&
          end != null &&
          !end.isBefore(reviewWeek.start))
        '本周安排',
      if (isReview && deadline != null)
        '${metric == StatMetric.unknownReview && nextWeek.contains(deadline) ? '下周' : ''}截止 ${date(deadline)}',
      if (isReview && task.completed && finished != null)
        '随后完成于 ${date(finished)}'
      else if (metric != StatMetric.finished && metric != StatMetric.created)
        task.completed
            ? '已完成'
            : isReview
            ? '当前未完成'
            : end != null && end.isBefore(dateOnly(_now))
            ? '已过期'
            : '待办',
    ].join(' · ');
  }

  Widget _taskRow(Task task, StatMetric metric, {bool review = false}) {
    final readonly = _readOnly(task);
    final canArrange =
        !readonly &&
        task.isOpen &&
        (!task.repeats || task.occurrenceDate != null) &&
        (TaskStatistics.dayOf(task) != null ||
            task.deadlineDate != null && metric == StatMetric.follow);
    final label = task.occurrenceDate != null
        ? '仅改本次'
        : TaskStatistics.dayOf(task) == null
        ? '安排日期'
        : '重新安排';
    final info = [
      if (!review) _projectName(task.projectId),
      _when(task, metric),
      if (readonly) '只读',
    ].where((v) => v.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: QhSpacing.xs),
      child: Material(
        color: _palette.surface,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(QhRadii.md),
        child: ListTile(
          key: ValueKey((metric, task.id, task.occurrenceDate)),
          title: Text(task.title, maxLines: 3, overflow: TextOverflow.ellipsis),
          subtitle: Text(info),
          onTap: () => _inspect(task, metric),
          trailing: canArrange
              ? IconButton(
                  tooltip: label,
                  icon: const Icon(Symbols.edit_calendar_rounded),
                  onPressed: () => _reschedule(task),
                )
              : null,
        ),
      ),
    );
  }

  Future<void> _inspect(Task task, StatMetric metric) async {
    if (_readOnly(task)) {
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheet) => Consumer(
          builder: (context, ref, _) {
            final visible = ref
                .watch(taskControllerProvider)
                .tasks
                .where((r) => r.id == task.id)
                .firstOrNull;
            final same =
                visible != null &&
                visible.version == task.version &&
                visible.updatedAt == task.updatedAt;
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(QhSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      same ? task.title : '任务已变化',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (same) ...[
                      Text(_when(task, metric)),
                      if (task.note.isNotEmpty) SelectableText(task.note),
                      if (_projects[task.projectId]?.archived == true ||
                          _projects[visible.projectId]?.archived == true)
                        const Text('请先在管理的已归档清单中恢复清单'),
                    ],
                    TextButton(
                      onPressed: () => Navigator.pop(sheet),
                      child: const Text('关闭'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
      return;
    }
    final key = task.occurrenceDate;
    final generation = _generation;
    bool active() => mounted && generation == _generation;
    if (key != null) {
      await showTaskOccurrenceActions(
        context,
        taskId: task.id,
        occurrenceDate: key,
        reviewActive: active,
      );
    } else {
      await showTaskEditor(
        context,
        task.id,
        fromReview: true,
        reviewActive: active,
      );
    }
  }

  Future<DateTime?> _choose(Task task) async {
    final today = dateOnly(_now);
    final options = {
      '今天': today,
      '明天': addCalendarDays(today, 1),
      '下周一': addCalendarDays(today, 8 - today.weekday),
    };
    final selected = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            if (task.occurrenceDate != null)
              ListTile(title: Text('仅改本次 · ${_day(task.dueDate!)}')),
            for (final entry in options.entries)
              ListTile(
                title: Text(entry.key),
                trailing: Text(_day(entry.value)),
                onTap: () => Navigator.pop(sheet, entry.key),
              ),
            ListTile(
              title: const Text('指定日期'),
              onTap: () => Navigator.pop(sheet, '指定日期'),
            ),
            ListTile(
              title: const Text('取消'),
              onTap: () => Navigator.pop(sheet),
            ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return null;
    if (options.containsKey(selected)) return options[selected];
    final initial = task.dueDate ?? today;
    return showDatePicker(
      context: context,
      initialDate: initial.year < 2000 || initial.year > 2100 ? today : initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
  }

  Future<void> _reschedule(Task item) async {
    final before = _tasks[item.id];
    final generation = _generation;
    if (before == null || _readOnly(item)) return;
    final target = await _choose(item);
    if (!mounted || target == null || generation != _generation) return;
    final start = item.dueDate ?? item.endDate;
    if (target == start) return;
    final delta = start == null ? 0 : calendarDayDifference(start, target);
    final end = item.endDate == null
        ? target
        : addCalendarDays(item.endDate!, delta);
    final raw = before.repeatConfig['instances'];
    final entry = raw is Map ? raw[item.occurrenceDate] : null;
    final fixed =
        item.occurrenceDate == null ||
        entry is Map && entry.containsKey('deadlineDate');
    final deadline = item.deadlineDate == null
        ? null
        : addCalendarDays(item.deadlineDate!, fixed ? 0 : delta);
    if (deadline != null && end.isAfter(deadline)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('安排将超过截止日'),
          content: Text('调整后将在${_day(end)}结束，截止日为${_day(deadline)}。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('继续安排'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted || generation != _generation) return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_readOnly(item)) throw const FormatException('任务已变化，请刷新');
      final undo = ref
          .read(taskControllerProvider.notifier)
          .rescheduleReview(before, item.occurrenceDate, target);
      if (undo == null) return;
      showQhMessage(
        messenger,
        '已安排到 ${_day(target)}',
        actionLabel: '撤销',
        onAction: () {
          if (!mounted || generation != _generation) return;
          try {
            // While a new projection loads it has no index. Only the live
            // transaction can decide whether the undo is still valid.
            if (ref.read(taskControllerProvider.notifier).undoReview(undo)) {
              return;
            }
          } on Exception {
            // A remote edit wins over the expired undo action.
          }
          showQhMessage(messenger, '任务已变化，无法撤销');
        },
      );
    } on Exception {
      showQhMessage(messenger, '任务已变化或无法保存，请重新查看');
      ref.read(taskControllerProvider.notifier).refresh();
    }
  }
}

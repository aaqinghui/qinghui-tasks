// Each tap passes a filter, never a copied list. Bars, group progress and
// counts are derived from the same snapshot as the corresponding detail.
// The text alternative and large-font layout use the same actions as bars.
part of 'weekly_review_page.dart';

extension _StatisticsOverview on _WeeklyReviewPageState {
  Widget _block(Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: QhSpacing.sm),
    child: QhSectionCard(
      margin: EdgeInsets.zero,
      children: [
        Padding(padding: const EdgeInsets.all(QhSpacing.md), child: child),
      ],
    ),
  );

  Widget _empty(String message, {bool clear = false, bool leave = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: QhSpacing.xl),
        child: QhEmptyState(
          icon: Symbols.event_available_rounded,
          title: message,
          action: clear
              ? TextButton(
                  onPressed: () {
                    _resetFilters();
                    if (_detail != null) _back();
                  },
                  child: const Text('清除筛选'),
                )
              : leave
              ? TextButton(
                  onPressed: () =>
                      Navigator.of(context).popUntil((r) => r.isFirst),
                  child: const Text('返回任务页'),
                )
              : null,
        ),
      );

  List<Widget> _overview(TaskStatistics data, bool noTasks) {
    if (noTasks) return [_empty('还没有可统计的任务', leave: true)];
    if (data.complete && data.isEmpty && _filtered) {
      return [_empty('当前筛选没有结果', clear: true)];
    }
    final scheduled = data[StatMetric.scheduled];
    return [
      if (data.complete) ...[
        if (scheduled.isEmpty)
          _block(
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: Text('本期没有安排', style: _type.titleMedium)),
                Text('—', style: _type.headlineSmall),
              ],
            ),
          )
        else ...[
          _summary(data),
          _bars(data, StatMetric.scheduled),
          _groupPanel(data),
        ],
      ],
      QhSectionCard(
        margin: EdgeInsets.zero,
        children: [
          for (final metric in [
            StatMetric.created,
            if (data.activityComplete) StatMetric.finished,
            if (data.complete) StatMetric.repeated,
            if (data[StatMetric.unknownCreated].isNotEmpty)
              StatMetric.unknownCreated,
            if (data[StatMetric.unknownFinished].isNotEmpty)
              StatMetric.unknownFinished,
          ])
            ListTile(
              title: Text(metric.label),
              onTap: () => _open(_Selection(metric)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${data[metric].length}', style: _type.titleMedium),
                  const Icon(Symbols.chevron_right_rounded),
                ],
              ),
            ),
        ],
      ),
      if (data.activityComplete && data[StatMetric.finished].isNotEmpty) ...[
        const SizedBox(height: QhSpacing.sm),
        _bars(data, StatMetric.finished),
      ],
    ];
  }

  Color _color(StatMetric metric) => switch (metric) {
    StatMetric.done || StatMetric.finished => _palette.green,
    StatMetric.overdue => _palette.highRed,
    _ => _palette.primary,
  };
  Widget _summary(TaskStatistics data) {
    const states = [StatMetric.done, StatMetric.overdue, StatMetric.upcoming];
    final total = data[StatMetric.scheduled].length;
    Widget counter(StatMetric m) => InkWell(
      key: ValueKey('stat-${m.name}'),
      borderRadius: BorderRadius.circular(QhRadii.sm),
      onTap: () => _open(_Selection(m)),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: QhSpacing.xs,
          horizontal: QhSpacing.xxs,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Symbols.circle_rounded,
                  color: _color(m),
                  size: QhSpacing.sm,
                ),
                const SizedBox(width: QhSpacing.xxs),
                Expanded(
                  child: Text(
                    m == StatMetric.overdue
                        ? '已过期'
                        : m == StatMetric.upcoming
                        ? '今天及以后'
                        : m.label,
                    style: _type.bodyMedium,
                  ),
                ),
              ],
            ),
            Text(
              '${data[m].length}',
              style: _type.headlineSmall?.copyWith(
                color: m == StatMetric.overdue && data[m].isNotEmpty
                    ? _palette.highRed
                    : _palette.ink,
              ),
            ),
          ],
        ),
      ),
    );
    return _block(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _open(const _Selection(StatMetric.scheduled)),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('安排 $total 项', style: _type.titleLarge),
                Text(
                  '${data.percent}%',
                  style: _type.headlineSmall?.copyWith(color: _palette.primary),
                ),
              ],
            ),
          ),
          Text(
            '本期安排中已完成 ${data[StatMetric.done].length} / $total',
            style: _type.bodySmall?.copyWith(color: _palette.mutedStrong),
          ),
          const SizedBox(height: QhSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(QhRadii.pill),
            child: SizedBox(
              height: QhSpacing.xs,
              child: Row(
                children: [
                  for (final m in states)
                    if (data[m].isNotEmpty)
                      Expanded(
                        flex: data[m].length,
                        child: ColoredBox(
                          color: _color(m),
                          child: const SizedBox.expand(),
                        ),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: QhSpacing.xs),
          if (_large)
            for (final m in states) counter(m)
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final m in states) Expanded(child: counter(m))],
            ),
        ],
      ),
    );
  }

  Widget _bars(TaskStatistics data, StatMetric metric) {
    final schedule = metric == StatMetric.scheduled;
    final buckets = data.buckets;
    List<Task> itemsOf(StatisticsBucket bucket) =>
        schedule ? bucket.scheduled : bucket.finished;
    final maxCount = buckets.fold<int>(
      1,
      (n, b) => itemsOf(b).length > n ? itemsOf(b).length : n,
    );
    final title = schedule ? (data.period.month ? '每周安排' : '每日安排') : '普通任务完成趋势';
    final grow = _growCharts && !MediaQuery.disableAnimationsOf(context);
    Widget bar(int i) {
      final b = buckets[i].period, items = itemsOf(buckets[i]);
      final unavailable = !schedule && b.start.isAfter(data.now);
      final label = data.period.month
          ? b.last.day == b.start.day
                ? '${b.start.day}'
                : '${b.start.day}–${b.last.day}'
          : fullWeekdayLabel(b.start).replaceFirst('星期', '周');
      final counts = buckets[i].counts;
      final summary = unavailable
          ? '尚未到来'
          : schedule
          ? '安排 ${items.length} 项，完成 ${counts[StatMetric.done] ?? 0} 项，过期 ${counts[StatMetric.overdue] ?? 0} 项，今天及以后待办 ${counts[StatMetric.upcoming] ?? 0} 项'
          : '完成 ${items.length} 项';
      final selected = b.contains(data.now);
      void open() => _open(_Selection(metric, bucket: i));
      final id = '${metric.name}-$i';
      final returning =
          _returnBucket?.metric == metric && _returnBucket?.bucket == i;
      return Semantics(
        key: ValueKey('stat-bucket-$id'),
        button: !unavailable,
        label: '${_range(b)}，$summary',
        onTap: unavailable ? null : open,
        excludeSemantics: true,
        child: QhArrival(
          signal: returning ? _returnBucket?.signal : null,
          paintKey: ValueKey('stat-return-$id'),
          color: _palette.primary,
          radius: QhRadii.sm,
          child: QhLocalPress(
            onTap: unavailable ? null : open,
            radius: BorderRadius.circular(QhRadii.sm),
            builder: (pressure) => Container(
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.xxs,
                vertical: QhSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: selected ? _palette.primarySoft : null,
                borderRadius: BorderRadius.circular(QhRadii.sm),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    unavailable ? '—' : '${items.length}',
                    style: selected
                        ? _type.labelLarge?.copyWith(
                            color: Color.lerp(
                              _palette.primary,
                              _palette.ink,
                              .25,
                            ),
                          )
                        : _type.labelLarge,
                  ),
                  const SizedBox(height: QhSpacing.xxs),
                  if (items.isNotEmpty)
                    _BucketColumn(
                      key: ValueKey((
                        metric,
                        b.start,
                        b.next,
                        data.period.month,
                      )),
                      id: id,
                      index: i,
                      grow: grow,
                      pressure: pressure,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(QhRadii.sm),
                        child: Column(
                          children: [
                            for (final m in [
                              StatMetric.upcoming,
                              StatMetric.overdue,
                              StatMetric.done,
                              StatMetric.finished,
                            ])
                              if (counts[m] != null &&
                                  (schedule
                                      ? m != StatMetric.finished
                                      : m == StatMetric.finished))
                                Container(
                                  height:
                                      QhControl.calendarCellMinHeight *
                                      counts[m]! /
                                      maxCount,
                                  width: QhSpacing.xl,
                                  color: _color(m),
                                ),
                          ],
                        ),
                      ),
                    )
                  else
                    Container(
                      height: QhSpacing.xxs,
                      width: QhSpacing.xl,
                      color: _palette.line,
                    ),
                  const SizedBox(height: QhSpacing.xs),
                  Text(
                    label,
                    style: _type.labelMedium?.copyWith(
                      color: selected ? _palette.primary : _palette.mutedStrong,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return _block(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: _type.titleMedium),
          const SizedBox(height: QhSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final min = _large
                  ? QhControl.drawerShortcutLargeWidth
                  : data.period.month
                  ? QhControl.calendarStripHeight
                  : QhControl.taskCheckTouch;
              final width = constraints.maxWidth / buckets.length;
              final chart = Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < buckets.length; i++)
                    SizedBox(width: width < min ? min : width, child: bar(i)),
                ],
              );
              return width < min
                  ? SingleChildScrollView(
                      key: PageStorageKey((
                        'statistics-bars',
                        metric,
                        data.period.start,
                        data.period.month,
                        _generation,
                      )),
                      scrollDirection: Axis.horizontal,
                      child: chart,
                    )
                  : chart;
            },
          ),
        ],
      ),
    );
  }

  Widget _groupPanel(TaskStatistics data) {
    String name(String id) =>
        _categoryGroups ? _categoryName(id) : _projectName(id);
    final groups = _categoryGroups ? data.byCategory : data.byProject;
    final counts = _categoryGroups ? data.categoryDone : data.projectDone;
    final keys = groups.keys.toList()
      ..sort((a, b) {
        final n = groups[b]!.length - groups[a]!.length;
        final remaining = n - counts[b]! + counts[a]!;
        if (remaining != 0) return remaining;
        if (n != 0) return n;
        final label = name(a).compareTo(name(b));
        return label != 0 ? label : a.compareTo(b);
      });
    return _block(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('完成 / 安排', style: _type.titleMedium),
              QhSegmented(
                labels: const ['清单', '分类'],
                selectedIndex: _categoryGroups ? 1 : 0,
                width: _large ? QhControl.menuWidth : QhControl.boardModeWidth,
                onSelect: (i) => _update(() {
                  _categoryGroups = i == 1;
                  _expanded = false;
                }),
              ),
            ],
          ),
          for (final id in keys.take(_expanded ? keys.length : 5))
            InkWell(
              onTap: () => _open(
                _Selection(
                  StatMetric.scheduled,
                  category: _categoryGroups ? id : null,
                  project: _categoryGroups ? null : id,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: QhSpacing.sm),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(name(id), style: _type.bodyMedium),
                        ),
                        const SizedBox(width: QhSpacing.xs),
                        Text(
                          '${counts[id]} / ${groups[id]!.length}',
                          style: _type.labelLarge,
                        ),
                        const Icon(
                          Symbols.chevron_right_rounded,
                          size: QhSpacing.lg,
                        ),
                      ],
                    ),
                    const SizedBox(height: QhSpacing.xs),
                    LinearProgressIndicator(
                      value: counts[id]! / groups[id]!.length,
                      backgroundColor: _palette.line,
                      color: _palette.green,
                      borderRadius: BorderRadius.circular(QhRadii.pill),
                    ),
                  ],
                ),
              ),
            ),
          if (keys.length > 5)
            TextButton(
              onPressed: () => _update(() => _expanded = !_expanded),
              child: Text(_expanded ? '收起' : '查看全部'),
            ),
        ],
      ),
    );
  }
}

// Preserve the measured stack and all three count segments. The number,
// weekday and hit region stay put even while the bar grows or compresses.
class _BucketColumn extends StatelessWidget {
  const _BucketColumn({
    super.key,
    required this.id,
    required this.index,
    required this.grow,
    required this.pressure,
    required this.child,
  });
  final String id;
  final int index;
  final bool grow;
  final Animation<double> pressure;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: grow ? QhControl.statBarStart : 1.0, end: 1.0),
      duration: Duration(
        milliseconds: QhMotionMs.statBarMs + index * QhMotionMs.statBarStepMs,
      ),
      curve: Curves.easeOut,
      child: child,
      builder: (_, height, bar) => AnimatedBuilder(
        animation: pressure,
        child: bar,
        builder: (_, content) => Transform.scale(
          key: ValueKey('stat-bar-$id'),
          alignment: Alignment.bottomCenter,
          transformHitTests: false,
          scaleX: reduced
              ? 1
              : 1 - (1 - QhControl.statBarPressX) * pressure.value,
          scaleY: reduced
              ? 1
              : height * (1 - (1 - QhControl.statBarPressY) * pressure.value),
          child: content,
        ),
      ),
    );
  }
}

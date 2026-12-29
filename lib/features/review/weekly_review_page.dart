// Both the drawer and legacy weekly route use one scoped statistics query.
// Detail selectors are recomputed when source rows change, including while
// another route is visible. Route-local choices never mutate global filters.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/task_controller.dart';
import '../../application/organizer_controller.dart';
import '../../application/statistics_controller.dart';
import '../../application/sync_controller.dart';
import '../../application/s3_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/system_timezone.dart';
import '../../domain/services/task_statistics.dart';
import '../tasks/task_editor_sheet.dart';
import '../habits/habit_page.dart';

part 'statistics_overview.dart';
part 'statistics_rows.dart';

class WeeklyReviewPage extends ConsumerStatefulWidget {
  const WeeklyReviewPage({super.key, this.overview = false});
  final bool overview;
  @override
  ConsumerState<WeeklyReviewPage> createState() => _WeeklyReviewPageState();
}

class _Selection {
  const _Selection(this.metric, {this.bucket, this.project, this.category});
  final StatMetric metric;
  final int? bucket;
  final String? project, category;
  List<Task> apply(TaskStatistics data) {
    if (project != null) return data.byProject[project] ?? const [];
    if (category != null) return data.byCategory[category] ?? const [];
    if (bucket != null) {
      final group = data.buckets[bucket!];
      return metric == StatMetric.finished ? group.finished : group.scheduled;
    }
    return data[metric];
  }
}

class _WeeklyReviewPageState extends ConsumerState<WeeklyReviewPage>
    with WidgetsBindingObserver {
  late bool _review;
  bool _month = false, _categoryGroups = false, _expanded = false;
  // A local midnight is an instant, not a stable calendar key after travel.
  DateTime get _now => ref.read(statisticsClockProvider)();
  late String _anchorKey;
  late String _reviewKey;
  DateTime get _anchor => parseIsoDate(_anchorKey)!;
  set _anchor(DateTime day) => _anchorKey = isoDate(day);
  DateTime get _reviewDay => parseIsoDate(_reviewKey)!;
  set _reviewDay(DateTime day) => _reviewKey = isoDate(day);
  (String, Duration, String) _zone() => (
    systemTimezoneId(),
    DateTime.now().timeZoneOffset,
    DateTime.now().timeZoneName,
  );
  late (String, Duration, String) _loadedZone;
  String? _project, _category;
  _Selection? _detail;
  ({StatMetric metric, int bucket, QhArrivalSignal signal})? _returnBucket;
  bool _growCharts = false;
  int _generation = 0;
  late Map<String, TaskProject> _projects;
  late Map<String, TaskCategory> _categories;
  late Map<String, String> _names;
  late Map<String, Task> _tasks;
  late Set<String> _conflicts;

  StatisticsQuery get _query => (
    anchor: _review ? _reviewDay : _anchor,
    month: !_review && _month,
    project: _project,
    category: _category,
  );
  bool get _filtered => _project != null || _category != null;
  QhPalette get _palette => QhPalette.of(context);
  TextTheme get _type => Theme.of(context).textTheme;
  bool get _large =>
      MediaQuery.textScalerOf(context).scale(QhSpacing.md) >= QhSpacing.xl;
  @override
  void initState() {
    super.initState();
    _review = !widget.overview;
    _anchorKey = isoDate(_now);
    _reviewDay = _anchor;
    _loadedZone = _zone();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final zone = _zone();
      if (zone != _loadedZone) {
        _loadedZone = zone;
        ref.read(taskControllerProvider.notifier).refresh();
      }
      ref.invalidate(statisticsProvider(_query));
    }
  }

  void _update(VoidCallback change) => setState(change);
  void _resetFilters() => _update(() {
    _project = null;
    _category = null;
    _expanded = false;
  });
  void _open(_Selection choice) => _update(() {
    _returnBucket = null;
    _growCharts = false;
    _detail = choice;
  });
  void _back() {
    if (_detail != null) {
      _update(() {
        final selected = _detail!;
        _returnBucket = selected.bucket == null
            ? null
            : (
                metric: selected.metric,
                bucket: selected.bucket!,
                signal: QhArrivalSignal(),
              );
        _detail = null;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  void _clearSpace() {
    _generation++;
    _returnBucket = null;
    _growCharts = false;
    _detail = null;
    _category = null;
    _project = null;
    _expanded = false;
    _tasks = {};
    _names = {};
    _projects = {};
    _categories = {};
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      final here = ModalRoute.of(context);
      if (here?.isActive == true) {
        Navigator.of(context).popUntil((route) => route == here);
      }
    });
  }

  DateTime _weekInMonth() {
    final today = dateOnly(_now);
    final period = StatisticsPeriod.at(_anchor, month: true);
    return period.contains(today) ? today : period.last;
  }

  void _setReview(bool value) {
    if (_review == value) return;
    _update(() {
      if (value) _reviewDay = _month ? _weekInMonth() : _anchor;
      _returnBucket = null;
      _growCharts = false;
      _review = value;
    });
  }

  void _setMonth(bool value) {
    if (value == _month) return;
    _update(() {
      if (!value) _anchor = _weekInMonth();
      _month = value;
      _returnBucket = null;
      _growCharts = true;
      _expanded = false;
    });
  }

  void _shift(int n) => _update(() {
    if (_review) {
      _reviewDay = n == 0 ? dateOnly(_now) : addCalendarDays(_reviewDay, n * 7);
      return;
    }
    final previous = StatisticsPeriod.at(_anchor, month: _month);
    _anchor = n == 0
        ? dateOnly(_now)
        : _month
        ? DateTime(_anchor.year, _anchor.month + n)
        : addCalendarDays(_anchor, 7 * n);
    _returnBucket = null;
    _growCharts = !previous.contains(_anchor);
    _expanded = false;
  });

  String _day(DateTime date) => '${date.month}月${date.day}日';
  String _range(StatisticsPeriod p) {
    if (p.month) return '${p.start.year}年${p.start.month}月';
    final a = p.start, b = p.last;
    final year = a.year == _now.year && a.year == b.year ? '' : '${a.year}年';
    return '$year${_day(a)} – ${a.year != b.year ? '${b.year}年' : ''}${a.month == b.month ? '${b.day}日' : _day(b)}';
  }

  String _projectName(String id) => _names[id] ?? '归属未知';
  String _categoryName(String id) => _categories[id]?.name ?? '归属未知';

  void _directory(TaskStoreState store, OrganizerStoreState org) {
    _projects = {
      for (final p in [...store.projects, ...store.archivedProjects]) p.id: p,
    };
    _categories = {
      for (final c in store.categories)
        if (!c.deleted) c.id: c,
    };
    final folders = {for (final f in org.folders) f.id: f};
    final counts = <String, int>{};
    for (final p in _projects.values) {
      counts[p.name] = (counts[p.name] ?? 0) + 1;
    }
    _names = {};
    for (final p in _projects.values) {
      final path = [p.name];
      var id = p.folderId;
      final seen = <String>{};
      while (counts[p.name]! > 1 && id.isNotEmpty && seen.add(id)) {
        final f = folders[id];
        if (f == null) break;
        path.insert(0, f.name);
        id = f.parentId;
      }
      _names[p.id] = path.join(' / ') + (p.archived ? ' · 已归档' : '');
    }
  }

  Future<void> _filter(bool project) async {
    final values = project
        ? _names
        : {for (final c in _categories.values) c.id: c.name};
    final current = project ? _project : _category;
    final choices = <String, String>{'': project ? '全部清单' : '全部分类', ...values};
    final generation = _generation;
    final result = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final entry in choices.entries)
              ListTile(
                title: Text(entry.value),
                selected: entry.key == (current ?? ''),
                trailing: entry.key == (current ?? '')
                    ? const Icon(Symbols.check_rounded)
                    : null,
                onTap: () => Navigator.pop(sheet, entry.key),
              ),
          ],
        ),
      ),
    );
    if (!mounted || generation != _generation || result == null) return;
    _update(() {
      final id = result.isEmpty ? null : result;
      if (project) {
        _project = id;
      } else {
        _category = id;
      }
      _expanded = false;
    });
  }

  Widget _periodHeader(StatisticsPeriod period) {
    final month = period.month;
    final current = period.contains(_now);
    final picker = Row(
      children: [
        IconButton(
          tooltip: month ? '上个月' : '上一周',
          onPressed: () => _shift(-1),
          icon: const Icon(Symbols.chevron_left_rounded),
        ),
        Expanded(
          child: Text(
            _range(period),
            textAlign: TextAlign.center,
            style: _type.titleMedium,
          ),
        ),
        IconButton(
          tooltip: month ? '下个月' : '下一周',
          onPressed: () => _shift(1),
          icon: const Icon(Symbols.chevron_right_rounded),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: QhSpacing.xs,
          runSpacing: QhSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            QhSegmented(
              labels: const ['总览', '每周回顾'],
              selectedIndex: _review ? 1 : 0,
              onSelect: (i) => _setReview(i == 1),
              width: _large
                  ? MediaQuery.sizeOf(context).width - QhSpacing.xxl
                  : QhControl.menuWidth,
            ),
            if (!_review)
              QhSegmented(
                labels: const ['周', '月'],
                selectedIndex: _month ? 1 : 0,
                onSelect: (i) => _setMonth(i == 1),
                width: QhControl.minTouch * 2 + QhSpacing.xs,
              ),
          ],
        ),
        picker,
        Wrap(
          spacing: QhSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!current)
              TextButton(
                onPressed: () => _shift(0),
                child: Text(month ? '本月' : '本周'),
              ),
            ActionChip(
              label: Text(
                _project == null ? '全部清单' : _projectName(_project!),
                overflow: TextOverflow.ellipsis,
              ),
              avatar: const Icon(Symbols.folder_rounded),
              onPressed: () => _filter(true),
            ),
            ActionChip(
              label: Text(
                _category == null ? '全部分类' : _categoryName(_category!),
                overflow: TextOverflow.ellipsis,
              ),
              avatar: const Icon(Symbols.label_rounded),
              onPressed: () => _filter(false),
            ),
            if (_filtered)
              IconButton(
                tooltip: '清除筛选',
                onPressed: _resetFilters,
                icon: const Icon(Symbols.filter_alt_off_rounded),
              ),
          ],
        ),
        const SizedBox(height: QhSpacing.sm),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      syncControllerProvider.select(
        (s) => (s.serverUrl, s.workspaceId, s.email, s.authenticated),
      ),
      (a, b) {
        if (a != b) setState(_clearSpace);
      },
    );
    ref.listen(syncDestinationProvider.select((s) => s.lease), (a, b) {
      if (a != b) setState(_clearSpace);
    });
    ref.listen(qhDatabaseProvider, (a, b) {
      if (a != b) setState(_clearSpace);
    });
    final store = ref.watch(taskControllerProvider);
    _directory(store, ref.watch(organizerControllerProvider));

    _conflicts = {
      for (final c in ref.watch(syncControllerProvider).conflicts)
        if (c.entityType == 'task') c.entityId,
      for (final c in ref.watch(s3ControllerProvider).conflicts)
        if (c.key.$1 == 'task') c.key.$2,
      for (final c in ref.watch(webDavControllerProvider).conflicts)
        if (c.key.$1 == 'task') c.key.$2,
    };
    final query = _query;
    final source = statisticsProvider(query);
    final snapshot = ref.watch(source);
    final data = snapshot.isLoading || snapshot.hasError
        ? null
        : snapshot.value;
    _tasks = data?.sources ?? const {};
    final detail = _detail;
    final invalid =
        _project != null && !_projects.containsKey(_project) ||
        _category != null && !_categories.containsKey(_category);
    final period = StatisticsPeriod.at(query.anchor, month: query.month);
    final error = snapshot.hasError || data?.complete == false;
    // Consume only a real period change. A provider refresh and an ordinary
    // return to the overview must not replay the growth animation.
    if (_growCharts && data != null && !snapshot.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _growCharts = false;
      });
    }
    final rows = detail == null || data == null || invalid
        ? const <Task>[]
        : detail.apply(data);
    final content = <Widget>[
      if (detail == null)
        _periodHeader(period)
      else if (data != null &&
          !invalid &&
          (data.complete ||
              (data.activityComplete &&
                  {
                    StatMetric.finished,
                    StatMetric.unknownFinished,
                  }.contains(detail.metric)) ||
              detail.metric == StatMetric.created ||
              detail.metric == StatMetric.unknownCreated))
        Padding(
          padding: const EdgeInsets.only(bottom: QhSpacing.md),
          child: Text(
            _selectionTitle(detail, period, rows.length),
            style: _type.titleMedium,
          ),
        ),
      if (detail == null)
        HabitReview(first: period.start, end: period.last, month: period.month),
      if (invalid)
        _empty('筛选条件已失效', clear: true)
      else if (snapshot.isLoading)
        const LinearProgressIndicator()
      else ...[
        if (error)
          QhSectionCard(
            margin: EdgeInsets.zero,
            children: [
              ListTile(
                title: const Text('暂无法完整统计'),
                trailing: TextButton(
                  onPressed: () => ref.invalidate(source),
                  child: const Text('重试'),
                ),
              ),
            ],
          ),
        if (data != null && detail == null && !_review)
          ..._overview(data, store.tasks.isEmpty)
        else if (detail != null && rows.isEmpty && !error)
          _empty('这里没有日程'),
      ],
    ];
    return PopScope(
      canPop: detail == null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && mounted && _detail != null) _back();
      },
      child: Scaffold(
        backgroundColor: _palette.canvas,
        appBar: AppBar(
          leading: BackButton(onPressed: _back),
          title: Text(detail?.metric.label ?? '统计与回顾'),
          actions: [
            if (detail == null)
              IconButton(
                tooltip: '统计说明',
                onPressed: _explain,
                icon: const Icon(Symbols.info_rounded),
              ),
          ],
        ),
        body: SafeArea(
          child: CustomScrollView(
            key: PageStorageKey((
              'stats',
              _generation,
              detail ??
                  (_review
                      ? 'review'
                      : _month
                      ? 'month'
                      : 'week'),
            )),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  QhSpacing.sm,
                  QhSpacing.md,
                  0,
                ),
                sliver: SliverList.list(children: content),
              ),
              if (!invalid && data != null && detail == null && _review)
                ..._reviewSections(data),
              if (detail != null && rows.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
                  sliver: SliverList.builder(
                    itemCount: rows.length,
                    itemBuilder: (context, index) =>
                        _taskRow(rows[index], detail.metric),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: QhSpacing.xxl)),
            ],
          ),
        ),
      ),
    );
  }

  void _explain() {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('统计说明'),
        content: const SingleChildScrollView(
          child: Text(
            '安排按当前排期计算，跨天按结束日归属。改期后进度会随之改变。重复日程按每次安排计，整组关闭不算完成次数。\n\n本期安排中已过期只包含今天以前仍未完成的日程。截止日用于回顾，不单独增加安排数。\n\n新建任务按创建日计，重复系列只计一次。普通任务按记录的完成时刻计，重复日程只反映当前状态。外部订阅、已删除和放弃的任务不参与统计。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }
}

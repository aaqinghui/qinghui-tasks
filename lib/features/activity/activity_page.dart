// Timeline scopes share one query and one navigation path. Read only event
// metadata in the scrolling list. Fetch sensitive values on demand and
// recheck the repository when copying, previewing and applying a restore.
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinghui_tasks/design/material.dart';

import '../../application/task_controller.dart';
import '../../data/repositories/task_repository.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/services/local_date.dart';
import '../tasks/task_editor_sheet.dart';

part 'activity_compare.dart';
part 'activity_filters.dart';

/// Pushes above the existing sheet so back preserves local, unsaved edits.
Future<void> showActivityPage(
  BuildContext context, {
  String? taskId,
  String? projectId,
  String? originalDate,
  bool hasDraft = false,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => TaskActivityPage(
      taskId: taskId,
      projectId: projectId,
      originalDate: originalDate,
      hasDraft: hasDraft,
    ),
  ),
);

/// The container belongs to the app. The editor's WidgetRef expires on pop.
void showTextUndo(
  BuildContext context,
  WidgetRef ref,
  String? operation, {
  bool restored = false,
}) {
  if (operation == null) return;
  final container = ProviderScope.containerOf(context, listen: false);
  final original = ref.read(taskRepositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  final timer = Stopwatch()..start();
  final window = Duration(
    seconds: MediaQuery.accessibleNavigationOf(context) ? 30 : 10,
  );
  showQhMessage(
    messenger,
    restored ? '已恢复文字' : '已保存文字',
    textUndo: true,
    actionLabel: '撤销',
    duration: window,
    onAction: () {
      if (!messenger.mounted) return;
      final repo = container.read(taskRepositoryProvider);
      if (timer.elapsed > window || !identical(repo, original)) {
        showQhMessage(messenger, '撤销已过期，请查看任务动态');
        return;
      }
      try {
        repo.undoHistory(operation);
        container.read(taskControllerProvider.notifier).refresh();
        showQhMessage(messenger, '已撤销文字修改');
      } on TaskValidationException catch (e) {
        showQhMessage(messenger, e.message);
      } on Exception {
        showQhMessage(messenger, '撤销失败，请查看任务动态');
      }
    },
  );
}

const _descriptions = {
  'resolve': '处理了同步冲突',
  'create': '创建了任务',
  'title': '修改了标题',
  'note': '修改了描述',
  'url': '修改了链接',
  'complete': '完成了任务',
  'reopen': '重新打开了任务',
  'cancel': '放弃了任务',
  'schedule': '调整了日期或时间',
  'deadline': '调整了截止日',
  'priority': '调整了优先级',
  'pinned': '修改了置顶状态',
  'category': '调整了分类',
  'project': '移动了清单归属',
  'column': '移动了看板列',
  'parent': '修改了上级任务',
  'sort': '移动了任务位置',
  'labels': '修改了标签',
  'reminders': '调整了提醒',
  'repeat': '修改了重复规则',
  'skip': '跳过了本次',
  'unskip': '恢复了本次',
  'trash': '移入最近删除',
  'restore': '从最近删除还原了任务',
  'itemTitle': '修改了待办文字',
  'itemAdd': '添加了待办',
  'itemRemove': '移除了待办',
  'itemComplete': '完成了待办',
  'itemReopen': '重新打开了待办',
  'itemOrder': '调整了待办顺序',
  'projectCreate': '创建了清单',
  'projectName': '修改了清单名称',
  'archive': '归档了清单',
  'unarchive': '取消了清单归档',
  'projectComplete': '清单内任务已全部完成',
  'projectReopen': '清单又有未完成任务',
};
const _sources = {
  'manual': '手动',
  'assistant': 'AI 助手',
  'native': '通知或组件',
  'notification': '通知',
  'widget': '桌面组件',
  'cli': '命令行',
  'unknown': '来源未知',
};
String _time(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
String _action(TaskActivity e) {
  if (e.data['disputed'] == true) return '本机当时已完成 · 清单范围待核对';
  if (e.data['superseded'] == true) {
    return '未采用 · ${_descriptions[e.kind] ?? '历史修改'}';
  }
  if (e.kind == 'projectComplete' || e.kind == 'projectReopen') {
    return _descriptions[e.kind]!;
  }
  final actor = e.data['actorRef'] == 'self' ? '我' : '';
  final origin = switch (e.source) {
    'manual' || 'unknown' => '',
    'assistant' => '通过 AI 助手',
    _ => '通过${_sources[e.source] ?? '其他来源'}',
  };
  final action = e.data['undoOf'] != null
      ? (e.textEdit
            ? '撤销了文字修改'
            : e.kind == 'schedule'
            ? '撤销了改期'
            : e.kind == 'reopen' && e.data['from'] == 'cancelled'
            ? '撤销了放弃'
            : e.kind == 'reopen'
            ? '撤销了完成'
            : '撤销了操作')
      : e.data['restoreFrom'] != null
      ? '恢复了${_field(e)}'
      : _descriptions[e.kind] ?? '修改了任务';
  return '$actor$origin$action${e.source == 'unknown' ? ' · 来源未知' : ''}';
}

String _field(TaskActivity e) => switch (e.kind) {
  'note' => '描述',
  'title' => '标题',
  'itemTitle' => '待办文字',
  _ => '内容',
};

/// A standalone task, project or dataset timeline, paged by complete operations.
class TaskActivityPage extends ConsumerStatefulWidget {
  const TaskActivityPage({
    super.key,
    this.taskId,
    this.projectId,
    this.originalDate,
    this.hasDraft = false,
  });
  final String? taskId, projectId, originalDate;
  final bool hasDraft;
  @override
  ConsumerState<TaskActivityPage> createState() => _ActivityState();
}

class _ActivityState extends ConsumerState<TaskActivityPage> {
  final _scroll = ScrollController();
  final _groups = <List<TaskActivity>>[];
  var _more = false, _error = false, _allSeries = false;
  _Filters _filters = const _Filters();
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool _updates = false;
  void _load({bool append = false, TaskActivity? through}) {
    final repo = ref.read(taskRepositoryProvider);
    _error = false;
    try {
      final data = repo.activities(
        taskId: widget.taskId,
        projectId: widget.projectId ?? _filters.project,
        originalDate: _allSeries ? null : widget.originalDate,
        source: _filters.source,
        kinds: _filters.kinds,
        start: _filters.range?.start,
        end: _filters.end,
        cursor: append && _groups.isNotEmpty ? _groups.last.last : null,
        through: through,
      );
      if (!append) _groups.clear();
      final grouped = <String, List<TaskActivity>>{};
      for (final event in data) {
        (grouped[event.operation] ??= []).add(event);
      }
      _groups.addAll(grouped.values);
      _more = grouped.length == 30;
    } on Exception {
      _error = true;
    }
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      final hold =
          _groups.isNotEmpty &&
          (_groups.length > 30 || _scroll.hasClients && _scroll.offset > 0);
      final old = hold ? _groups.first.first : null;
      final pages = hold ? (_groups.length + 29) ~/ 30 : 1;
      _load();
      _updates =
          old != null &&
          _groups.isNotEmpty &&
          old.operation != _groups.first.first.operation;
      if (_updates) _load(through: old);
      for (var n = 1; n < pages && _more && !_error; n++) {
        _load(append: true, through: old);
      }
    });
  }

  void _reset() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _updates = false;
      _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(taskControllerProvider);
    final repo = ref.watch(taskRepositoryProvider);
    ref.listen(taskControllerProvider, (prev, next) {
      _reload();
    });
    final current = widget.taskId == null
        ? null
        : repo.findById(widget.taskId!);
    final palette = QhPalette.of(context);
    final title = widget.taskId != null
        ? '任务动态'
        : widget.projectId != null
        ? '清单动态'
        : '全部动态';
    final names = {
      for (final t in [...store.tasks, ...store.trash]) t.id: t.title,
    };
    final projects = {
      for (final p in [...store.projects, ...store.archivedProjects])
        p.id: p.name,
    };
    final label = widget.taskId != null
        ? current?.title
        : projects[widget.projectId];
    final now = DateTime.now();
    final fallback =
        current != null &&
        !current.purged &&
        !_filters.active &&
        widget.originalDate == null &&
        !(_groups.expand((g) => g).any((e) => e.kind == 'create')) &&
        !_more;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (_updates)
            IconButton(
              tooltip: '有新动态',
              icon: const Icon(Icons.vertical_align_top),
              onPressed: _reset,
            ),
          IconButton(
            tooltip: '筛选动态',
            icon: Icon(
              _filters.active ? Icons.filter_alt : Icons.filter_alt_outlined,
            ),
            onPressed: () async {
              final value = await _filterSheet(
                context,
                _filters,
                widget.taskId == null && widget.projectId == null
                    ? projects
                    : null,
              );
              if (mounted && value != null) {
                _filters = value;
                _reset();
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (label != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: QhSpacing.md,
                  vertical: QhSpacing.xs,
                ),
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            if (widget.originalDate != null)
              Wrap(
                alignment: WrapAlignment.center,
                spacing: QhSpacing.sm,
                children: [
                  ChoiceChip(
                    label: Text('仅本次 · ${widget.originalDate}'),
                    selected: !_allSeries,
                    onSelected: (_) {
                      _allSeries = false;
                      _reset();
                    },
                  ),
                  ChoiceChip(
                    label: const Text('整个系列'),
                    selected: _allSeries,
                    onSelected: (_) {
                      _allSeries = true;
                      _reset();
                    },
                  ),
                ],
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async => _reset(),
                child: ListView.builder(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(QhSpacing.md),
                  itemCount: _groups.length + 1,
                  itemBuilder: (context, index) {
                    if (index == _groups.length) {
                      return Column(
                        children: [
                          if (_error)
                            TextButton(
                              onPressed: _reload,
                              child: const Text('读取失败，重试'),
                            )
                          else if (_more)
                            TextButton(
                              onPressed: () =>
                                  setState(() => _load(append: true)),
                              child: const Text('加载更多'),
                            )
                          else if (fallback) ...[
                            ListTile(
                              title: Text(
                                current.createdAt.millisecondsSinceEpoch <= 0
                                    ? '创建时间未知'
                                    : '创建于 · 来源未知',
                              ),
                              subtitle:
                                  current.createdAt.millisecondsSinceEpoch <= 0
                                  ? null
                                  : Text(
                                      '${isoDate(current.createdAt)} ${_time(current.createdAt.toLocal())}',
                                    ),
                            ),
                            if (current.completed &&
                                current.completedAt != null &&
                                !current.repeats)
                              ListTile(
                                title: const Text('已完成'),
                                subtitle: Text(
                                  '${isoDate(current.completedAt!)} ${_time(current.completedAt!.toLocal())}',
                                ),
                              ),
                            const Text('部分早期记录不可用'),
                          ] else if (_groups.isEmpty &&
                              !_filters.active &&
                              widget.originalDate != null &&
                              current != null &&
                              current.completedOccurrences.contains(
                                widget.originalDate,
                              ))
                            const Text('已完成，时间未知')
                          else if (_groups.isEmpty)
                            Text(_filters.active ? '没有符合条件的动态' : '还没有操作记录'),
                          if (_filters.active)
                            TextButton(
                              onPressed: () {
                                _filters = const _Filters();
                                _reset();
                              },
                              child: const Text('清除筛选'),
                            ),
                        ],
                      );
                    }
                    final group = _groups[index];
                    final entry = group.first;
                    final day = isoDate(entry.committed);
                    final first =
                        index == 0 ||
                        isoDate(_groups[index - 1].first.committed) != day;
                    final last =
                        index + 1 == _groups.length ||
                        isoDate(_groups[index + 1].first.committed) != day;
                    final dayLabel = day == isoDate(now)
                        ? '今天'
                        : day ==
                              isoDate(
                                DateTime(now.year, now.month, now.day - 1),
                              )
                        ? '昨天'
                        : day;
                    const r = Radius.circular(QhRadii.lg);
                    final rows = [
                      for (final e in group) _eventTile(e, names, projects),
                    ];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (first)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: QhSpacing.sm,
                            ),
                            child: Text(
                              dayLabel,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                        Material(
                          color: palette.surface,
                          borderRadius: BorderRadius.vertical(
                            top: first ? r : Radius.zero,
                            bottom: last ? r : Radius.zero,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              if (group.length > 1)
                                ExpansionTile(
                                  key: PageStorageKey(entry.operation),
                                  title: Text('一次操作 · ${group.length} 项变化'),
                                  subtitle: Text(_time(entry.committed)),
                                  children: rows,
                                )
                              else
                                rows.single,
                              if (!last)
                                Divider(height: 1, color: palette.line),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _eventTile(
    TaskActivity e,
    Map<String, String> names,
    Map<String, String> projects,
  ) {
    final isComplete = const {
      'complete',
      'itemComplete',
      'projectComplete',
    }.contains(e.kind);
    final p = QhPalette.of(context);
    final repo = ref.read(taskRepositoryProvider);
    final info = <String>[];
    if (e.originalDate != null) info.add('原定 ${e.originalDate}');
    if (e.stepMarker != null) info.add('待办 · ${e.stepMarker}');
    if (e.kind == 'itemAdd' && e.data['to'] == true) {
      info.add('添加时已完成');
    }
    if (e.data['coverage'] == 'server') info.add('服务端记录时间');
    if (e.kind.startsWith('item') && !e.expired) {
      final row = repo.activities(eventId: e.id, includeText: true).firstOrNull;
      final text = row?.after ?? row?.before;
      info.add(text ?? '一项待办');
    }
    if (e.kind == 'project') {
      info.add(
        '${projects[e.data['projectBefore']] ?? '原清单'} → ${projects[e.data['projectAfter']] ?? '目标清单'}',
      );
    }
    if (e.taskId == null) info.add(projects[e.data['projectAfter']] ?? '清单');
    if (e.data['text'] == true && e.expired) info.add('历史文字已过期');
    final name = names[e.taskId];
    return ListTile(
      leading: Icon(
        isComplete
            ? Icons.check_circle_outline
            : e.source == 'assistant'
            ? Icons.auto_awesome_outlined
            : Icons.history,
        color: isComplete ? p.green : p.primary,
      ),
      title: Text(_action(e)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.taskId == null && name != null)
            TextButton(
              onPressed: () async {
                final task = repo.findById(e.taskId!, includeDeleted: false);
                if (task == null) {
                  showQhMessage(ScaffoldMessenger.of(context), '任务已移除，请查看最近删除');
                  return;
                }
                if (e.originalDate != null) {
                  await showTaskOccurrenceEditor(
                    context,
                    taskId: task.id,
                    occurrenceDate: e.originalDate!,
                  );
                } else {
                  await showTaskEditor(context, task.id);
                }
                _reload();
              },
              child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          if (info.isNotEmpty)
            Text(
              info.join(' · '),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          Text(
            '${isoDate(e.occurred) == isoDate(e.committed) ? '' : '${isoDate(e.occurred)} '}${_time(e.occurred)}${e.textEdit && !e.expired ? ' · 查看对比' : ''}',
          ),
        ],
      ),
      onTap: () async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) =>
                _ActivityDetail(id: e.id, hasDraft: widget.hasDraft),
          ),
        );
        _reload();
      },
    );
  }
}

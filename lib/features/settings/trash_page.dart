// Recently deleted page with restore, purge, multi-select and undo flows.
// Restore targets are validated against active projects before the atomic
// repository command; tombstone undo keeps deletions recoverable.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../../application/task_controller.dart';
import '../../data/repositories/task_repository.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/services/task_markdown.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';

class TrashPage extends ConsumerStatefulWidget {
  const TrashPage({super.key});

  @override
  ConsumerState<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends ConsumerState<TrashPage> {
  bool _selecting = false;
  final Set<String> _selected = {};
  bool _purgedOnce = false;
  int _visibleLimit = 50;
  Task? _restoreTarget;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_purgedOnce) return;
    _purgedOnce = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final retention = ref.read(appPreferencesProvider).trashRetentionDays;
      ref.read(taskControllerProvider.notifier).purgeExpiredTrash(retention);
    });
  }

  Future<void> _deleteOne(Task task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这条任务？'),
        content: Text('「${task.title}」将从最近删除中移除，之后无法恢复。'),
        actions: qhDialogActions(context, [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ]),
      ),
    );
    if (confirmed != true || !mounted) return;
    final purged = ref
        .read(taskControllerProvider.notifier)
        .purgeTasksFromTrash([task.id]);
    if (purged.isEmpty || !mounted) return;
    setState(() => _selected.remove(task.id));
    showQhMessage(
      ScaffoldMessenger.of(context),
      '已删除「${task.title}」',
      actionLabel: '撤销',
      onAction: () =>
          ref.read(taskControllerProvider.notifier).restorePurgedTasks(purged),
    );
  }

  Future<void> _deleteSelected() async {
    if (_selected.isEmpty) return;
    // The confirmation applies to the IDs it described, not a selection that
    // can change while another entry point refreshes the trash.
    final ids = _selected.toList(growable: false);
    final count = ids.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('删除选中的 $count 项任务？'),
        content: const Text('这些任务将从最近删除中移除，之后无法恢复。'),
        actions: qhDialogActions(context, [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('删除 $count 项'),
          ),
        ]),
      ),
    );
    if (confirmed != true || !mounted) return;
    final purged = ref
        .read(taskControllerProvider.notifier)
        .purgeTasksFromTrash(ids);
    if (purged.isEmpty || !mounted) return;
    setState(() {
      _selected.clear();
      _selecting = false;
    });
    showQhMessage(
      ScaffoldMessenger.of(context),
      '已删除 ${purged.length} 项任务',
      actionLabel: '撤销',
      onAction: () =>
          ref.read(taskControllerProvider.notifier).restorePurgedTasks(purged),
    );
  }

  void _requestRestore(Task task) {
    final projects = ref.read(taskControllerProvider).projects;
    final original = projects
        .where((project) => project.id == task.projectId && !project.archived)
        .firstOrNull;
    if (original == null) {
      setState(() => _restoreTarget = task);
      return;
    }
    _restoreTo(task, original.id);
  }

  void _restoreTo(Task task, String projectId) {
    try {
      ref
          .read(taskControllerProvider.notifier)
          .restoreFromTrash(task.id, projectId: projectId);
      final project = ref
          .read(taskControllerProvider)
          .projects
          .where((item) => item.id == projectId)
          .firstOrNull;
      if (!mounted) return;
      setState(() {
        _restoreTarget = null;
        _selected.remove(task.id);
      });
      showQhMessage(
        ScaffoldMessenger.of(context),
        '已恢复「${task.title}」到${project?.name ?? '收集箱'}',
      );
    } on TaskValidationException catch (error) {
      if (mounted) {
        showQhMessage(ScaffoldMessenger.of(context), error.message);
      }
    } catch (_) {
      if (mounted) {
        showQhMessage(ScaffoldMessenger.of(context), '无法恢复到该清单，请选择仍可用的清单。');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(taskControllerProvider.select((store) => store.trash), (
      _,
      next,
    ) {
      if (!_selecting) return;
      // Sync and other command surfaces can remove a row without this page.
      // Keep selection scoped to the current trash, not the visible page limit.
      final available = next.map((task) => task.id).toSet();
      setState(() {
        _selected.retainAll(available);
        if (available.isEmpty) _selecting = false;
      });
    });
    final store = ref.watch(taskControllerProvider);
    final trash = store.trash;
    final palette = QhPalette.of(context);
    final order = QhAppearanceScope.orderOf(context, 'trash');
    final visible = trash.take(_visibleLimit).toList(growable: false);
    return PopScope(
      canPop: !_selecting && _restoreTarget == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_selecting) {
          setState(() {
            _selecting = false;
            _selected.clear();
          });
        } else if (_restoreTarget != null) {
          setState(() => _restoreTarget = null);
        }
      },
      child: Scaffold(
        backgroundColor: palette.canvas,
        appBar: AppBar(
          leading: _selecting
              ? IconButton(
                  tooltip: '退出多选',
                  onPressed: () => setState(() {
                    _selecting = false;
                    _selected.clear();
                  }),
                  icon: const Icon(Symbols.close_rounded),
                )
              : BackButton(onPressed: () => Navigator.of(context).pop()),
          title: Text(_selecting ? '已选 ${_selected.length} 项' : '最近删除'),
          actions: [
            if (_selecting)
              TextButton(
                onPressed: trash.isEmpty
                    ? null
                    : () => setState(() {
                        if (_selected.length == trash.length) {
                          _selected.clear();
                        } else {
                          _selected
                            ..clear()
                            ..addAll(trash.map((task) => task.id));
                        }
                      }),
                child: Text(_selected.length == trash.length ? '取消全选' : '全选'),
              )
            else if (trash.isNotEmpty)
              TextButton(
                onPressed: () => setState(() {
                  _selecting = true;
                  _selected.clear();
                  _restoreTarget = null;
                }),
                child: const Text('多选'),
              ),
          ],
        ),
        body: trash.isEmpty
            ? Center(
                child: Text(
                  '没有最近删除的任务。',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  QhSpacing.xs,
                  QhSpacing.md,
                  QhSpacing.xxl,
                ),
                children: [
                  for (final slot in order) ...[
                    if (slot == 'items') ...[
                      for (var index = 0; index < visible.length; index++) ...[
                        if (index > 0) const SizedBox(height: QhSpacing.sm),
                        _taskCard(context, store, visible[index], palette),
                      ],
                      if (trash.length > _visibleLimit)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () =>
                                setState(() => _visibleLimit += 50),
                            child: const Text('显示更多'),
                          ),
                        ),
                    ],
                    if (slot == 'dest')
                      if (_restoreTarget case final target?)
                        Padding(
                          padding: const EdgeInsets.only(top: QhSpacing.sm),
                          child: _restorePicker(
                            context,
                            store,
                            target,
                            palette,
                          ),
                        ),
                  ],
                ],
              ),
        bottomNavigationBar: _selecting
            ? SafeArea(
                top: false,
                child: Material(
                  color: palette.surface,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.md,
                      QhSpacing.xs,
                      QhSpacing.md,
                      QhSpacing.sm,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _selected.isEmpty ? null : _deleteSelected,
                        child: Text('删除 ${_selected.length} 项'),
                      ),
                    ),
                  ),
                ),
              )
            : null,
      ),
    );
  }

  Widget _taskCard(
    BuildContext context,
    TaskStoreState store,
    Task task,
    QhPalette palette,
  ) {
    final checked = _selecting && _selected.contains(task.id);
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(QhRadii.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _selecting
            ? () => setState(() {
                if (checked) {
                  _selected.remove(task.id);
                } else {
                  _selected.add(task.id);
                }
              })
            : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.md,
            QhSpacing.sm,
            QhSpacing.sm,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_selecting) ...[
                    Icon(
                      checked
                          ? Symbols.check_box_rounded
                          : Symbols.check_box_outline_blank_rounded,
                      color: checked ? palette.primary : palette.mutedStrong,
                    ),
                    const SizedBox(width: QhSpacing.xs),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          task.title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _deletedLabel(store, task),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                        if (taskNoteSummary(task.note).isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              taskNoteSummary(task.note),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: palette.mutedStrong),
                            ),
                          ),
                        if (task.checklistItems.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              '待办 ${task.checklistItems.where((item) => item.completed).length}/${task.checklistItems.length}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: palette.mutedStrong),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (!_selecting)
                Row(
                  children: [
                    TextButton(
                      onPressed: () => _requestRestore(task),
                      child: const Text('恢复'),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => _deleteOne(task),
                      child: const Text('删除'),
                    ),
                  ],
                )
              else
                const SizedBox(height: QhSpacing.xs),
            ],
          ),
        ),
      ),
    );
  }

  Widget _restorePicker(
    BuildContext context,
    TaskStoreState store,
    Task task,
    QhPalette palette,
  ) {
    final projects = store.projects
        .where((project) => !project.archived)
        .toList(growable: false);
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(QhRadii.lg),
      child: Padding(
        padding: const EdgeInsets.all(QhSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('选择恢复到的清单', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 2),
            Text(
              task.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
            ),
            const SizedBox(height: QhSpacing.xs),
            for (final project in projects)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => _restoreTo(task, project.id),
                  child: Text(project.name),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _restoreTarget = null),
                child: const Text('取消'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _deletedLabel(TaskStoreState store, Task task) {
    final value = task.deletedAt?.toLocal();
    final project = store.project(task.projectId).name;
    if (value == null) return project;
    final minute = value.minute.toString().padLeft(2, '0');
    final hour = value.hour.toString().padLeft(2, '0');
    return '$project · ${isoDate(value)} $hour:$minute';
  }
}

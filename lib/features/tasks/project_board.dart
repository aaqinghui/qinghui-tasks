import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../domain/services/board.dart';
import '../../domain/services/local_date.dart';

class ProjectBoard extends ConsumerWidget {
  const ProjectBoard({
    super.key,
    required this.projectId,
    required this.tasks,
    required this.store,
    required this.today,
    required this.onOpen,
  });

  final String projectId;
  final List<Task> tasks;
  final TaskStoreState store;
  final DateTime today;
  final ValueChanged<Task> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final organizer = ref.watch(organizerControllerProvider);
    final columns = visibleBoardColumns(organizer.columnsFor(projectId));
    final groups = buildBoardGroups(tasks, columns);
    final palette = QhPalette.of(context);
    return ListView(
      key: PageStorageKey('project-board-$projectId'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.xs,
        QhSpacing.md,
        112,
      ),
      children: [
        for (final group in groups)
          _BoardColumn(
            group: group,
            columns: columns,
            store: store,
            today: today,
            palette: palette,
            onOpen: onOpen,
            onChooseColumn: (task) =>
                _chooseColumn(context, ref, task, columns, group.column.id),
          ),
      ],
    );
  }
}

class _BoardColumn extends StatelessWidget {
  const _BoardColumn({
    required this.group,
    required this.columns,
    required this.store,
    required this.today,
    required this.palette,
    required this.onOpen,
    required this.onChooseColumn,
  });

  final BoardGroup group;
  final List<BoardColumn> columns;
  final TaskStoreState store;
  final DateTime today;
  final QhPalette palette;
  final ValueChanged<Task> onOpen;
  final ValueChanged<Task> onChooseColumn;

  @override
  Widget build(BuildContext context) {
    final column = group.column;
    final color = column.id == 'completed'
        ? palette.green
        : column.id == 'abandoned'
        ? palette.mutedStrong
        : column.id.isEmpty
        ? palette.primary
        : colorFromHex(column.color, fallback: palette.primary);
    return Container(
      width: 276,
      margin: const EdgeInsets.only(right: QhSpacing.sm),
      decoration: BoxDecoration(
        color: palette.canvas,
        borderRadius: BorderRadius.circular(QhRadii.lg),
        border: Border.all(color: palette.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.sm,
              QhSpacing.sm,
              QhSpacing.xs,
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: QhSpacing.xs),
                Expanded(
                  child: Text(
                    column.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Text(
                  '${group.tasks.length}',
                  style: Theme.of(
                    context,
                  ).textTheme.labelMedium?.copyWith(color: palette.muted),
                ),
              ],
            ),
          ),
          Expanded(
            child: group.tasks.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(QhSpacing.md),
                    child: Text(
                      '暂无任务',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.xs,
                      0,
                      QhSpacing.xs,
                      QhSpacing.md,
                    ),
                    itemCount: group.tasks.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: QhSpacing.xs),
                    itemBuilder: (context, index) {
                      final task = group.tasks[index];
                      return _BoardTaskCard(
                        task: task,
                        store: store,
                        today: today,
                        palette: palette,
                        draggable: !group.sourceOnly,
                        onTap: () => onOpen(task),
                        onChoose: () => onChooseColumn(task),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _BoardTaskCard extends StatelessWidget {
  const _BoardTaskCard({
    required this.task,
    required this.store,
    required this.today,
    required this.palette,
    required this.draggable,
    required this.onTap,
    required this.onChoose,
  });

  final Task task;
  final TaskStoreState store;
  final DateTime today;
  final QhPalette palette;
  final bool draggable;
  final VoidCallback onTap;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final category = store.category(task.categoryId);
    final due = task.dueDate == null ? null : dateOnly(task.dueDate!);
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(QhRadii.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: draggable ? onChoose : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.sm,
            QhSpacing.xs,
            QhSpacing.xs,
            QhSpacing.xs,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        decoration: task.completed
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if (due != null || task.priority != TaskPriority.none) ...[
                      const SizedBox(height: QhSpacing.xs),
                      Wrap(
                        spacing: QhSpacing.xs,
                        runSpacing: QhSpacing.xxs,
                        children: [
                          if (due != null)
                            Text(
                              taskDateLabel(due, today),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color:
                                        due.isBefore(today) && !task.completed
                                        ? palette.highRed
                                        : palette.mutedStrong,
                                  ),
                            ),
                          if (task.priority != TaskPriority.none)
                            Text(
                              '${category.icon}${task.priority.label}',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: palette.mutedStrong),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (draggable)
                IconButton(
                  tooltip: '移动到其他列',
                  visualDensity: VisualDensity.compact,
                  onPressed: onChoose,
                  icon: const Icon(Symbols.more_horiz_rounded, size: 20),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _chooseColumn(
  BuildContext context,
  WidgetRef ref,
  Task task,
  List<BoardColumn> columns,
  String currentId,
) async {
  final current = taskBoardColumnId(task);
  final selected = await showModalBottomSheet<BoardColumn>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: QhSpacing.sm),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                QhSpacing.sm,
                QhSpacing.md,
                QhSpacing.xs,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '移动到列',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
              ),
            ),
            for (final column in columns)
              ListTile(
                leading: Icon(
                  column.id == current
                      ? Symbols.radio_button_checked_rounded
                      : Symbols.radio_button_unchecked_rounded,
                  color: column.id == current
                      ? QhPalette.of(sheetContext).primary
                      : null,
                ),
                title: Text(column.name),
                onTap: () => Navigator.of(sheetContext).pop(column),
              ),
          ],
        ),
      ),
    ),
  );
  if (selected == null || !context.mounted) return;
  if (selected.id == currentId) return;
  final now = DateTime.now();
  final Task updated;
  if (selected.id == 'completed') {
    updated = task.copyWith(
      status: TaskStatus.completed,
      completedAt: now,
      kanbanColumnId: '',
      updatedAt: now,
    );
  } else if (selected.id == 'abandoned') {
    updated = task.copyWith(
      status: TaskStatus.cancelled,
      completedAt: null,
      kanbanColumnId: '',
      updatedAt: now,
    );
  } else {
    updated = task.copyWith(
      status: TaskStatus.open,
      completedAt: null,
      kanbanColumnId: selected.id,
      updatedAt: now,
    );
  }
  final original = task;
  ref.read(taskControllerProvider.notifier).saveTask(updated);
  if (!context.mounted) return;
  showQhMessage(
    ScaffoldMessenger.of(context),
    '已移到「${selected.name}」',
    actionLabel: '撤销',
    onAction: () {
      ref
          .read(taskControllerProvider.notifier)
          .saveTask(original.copyWith(updatedAt: DateTime.now()));
    },
  );
}

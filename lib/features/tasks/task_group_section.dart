// Renders task sections and dispatches row, selection and manual reorder actions.
import 'package:flutter/semantics.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/navigation_controller.dart';
import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/material.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/manual_sort.dart';
import 'task_row.dart';

/// A task list section with optional completion feedback and manual ordering.
class TaskGroupSection extends StatelessWidget {
  const TaskGroupSection({
    super.key,
    required this.title,
    required this.dotColor,
    required this.tasks,
    required this.store,
    required this.organizer,
    required this.today,
    required this.tagNames,
    required this.onOpen,
    required this.onToggle,
    required this.onLongPress,
    this.onSkipTask,
    required this.completingKeys,
    required this.selecting,
    required this.selectedKeys,
    required this.onToggleSelection,
    this.groupDate,
    this.emptyText,
    this.actionLabel,
    this.onAction,
    this.expanded,
    this.onToggleExpanded,
    this.count,
    this.headerInCard = true,
    this.onReorder,
    this.onMoveRelative,
  });

  final String title;
  final Color dotColor;
  final List<Task> tasks;
  final TaskStoreState store;
  final OrganizerStoreState organizer;
  final DateTime today;
  final Map<String, String> tagNames;
  final ValueChanged<Task> onOpen;
  final ValueChanged<Task> onToggle;
  final ValueChanged<Task> onLongPress;
  final ValueChanged<Task>? onSkipTask;
  final Set<String> completingKeys;
  final bool selecting;
  final Set<String> selectedKeys;
  final ValueChanged<Task> onToggleSelection;
  final String? groupDate;
  final String? emptyText;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool? expanded;
  final VoidCallback? onToggleExpanded;
  final int? count;
  final bool headerInCard;
  final ValueChanged<List<String>>? onReorder;
  final void Function(Task task, Task target, bool before)? onMoveRelative;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final holdingRows = tasks.any(
      (task) => completingKeys.contains(taskSelectionKey(task)),
    );
    Widget rowFor(Task task, {bool handle = false, int? index}) {
      final row = TaskRow(
        key: ValueKey('task-row-${task.id}-${task.occurrenceDate ?? ''}'),
        task: task,
        category: store.category(task.categoryId),
        today: today,
        groupDate: groupDate,
        tagNames: tagNames,
        kanbanLabel: _kanbanLabel(organizer, task),
        kanbanColor: task.kanbanColumnId.isEmpty
            ? null
            : _kanbanColor(organizer, task),
        selecting: selecting,
        completing: completingKeys.contains(taskSelectionKey(task)),
        selected: selectedKeys.contains(taskSelectionKey(task)),
        onTap: () => selecting ? onToggleSelection(task) : onOpen(task),
        onToggle: () => selecting ? onToggleSelection(task) : onToggle(task),
        onLongPress: () =>
            selecting ? onToggleSelection(task) : onLongPress(task),
        onSkipInstance: task.occurrenceDate != null && onSkipTask != null
            ? () => onSkipTask!(task)
            : null,
        showDate: true,
      );
      if (!handle || holdingRows || index == null) return row;
      final canMoveUp = index > 0;
      final canMoveDown = index < tasks.length - 1;
      return Row(
        children: [
          Expanded(child: row),
          Semantics(
            button: true,
            label: '拖动排序',
            customSemanticsActions: {
              if (canMoveUp)
                const CustomSemanticsAction(label: '上移'): () =>
                    onMoveRelative?.call(task, tasks[index - 1], true),
              if (canMoveDown)
                const CustomSemanticsAction(label: '下移'): () =>
                    onMoveRelative?.call(task, tasks[index + 1], false),
            },
            child: ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 10, 12),
                child: Icon(
                  Symbols.drag_indicator_rounded,
                  size: 20,
                  color: palette.mutedStrong,
                ),
              ),
            ),
          ),
        ],
      );
    }

    final heading = QhGroupHeading(
      title: title,
      count: count ?? tasks.length,
      dotColor: dotColor,
      actionLabel: actionLabel,
      onAction: onAction,
      expanded: expanded,
      onToggle: onToggleExpanded,
    );
    Widget content;
    if (expanded == false) {
      content = const SizedBox.shrink();
    } else if (tasks.isEmpty) {
      content = Padding(
        padding: EdgeInsets.zero,
        child: Material(
          color: palette.surface,
          borderRadius: BorderRadius.circular(QhRadii.section),
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.editorDocument,
                vertical: 22,
              ),
              child: Text(
                emptyText ?? '当前没有待办任务',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
              ),
            ),
          ),
        ),
      );
    } else if (onReorder != null) {
      content = Padding(
        padding: EdgeInsets.zero,
        child: Material(
          color: palette.surface,
          borderRadius: BorderRadius.circular(QhRadii.section),
          clipBehavior: Clip.antiAlias,
          child: ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: tasks.length,
            onReorderItem: (oldIndex, newIndex) {
              // Retained rows are already complete in SQLite. Exclude the
              // visual order from write commands until they have moved out.
              if (holdingRows) return;
              var adjusted = newIndex.clamp(0, tasks.length - 1);
              if (adjusted == oldIndex) return;
              final moved = tasks[oldIndex];
              if (onMoveRelative != null) {
                final reordered = [...tasks]
                  ..removeAt(oldIndex)
                  ..insert(adjusted, moved);
                final group = manualTaskGroup(moved);
                Task? previous;
                Task? next;
                for (var index = adjusted - 1; index >= 0; index--) {
                  if (manualTaskGroup(reordered[index]) == group) {
                    previous = reordered[index];
                    break;
                  }
                }
                for (
                  var index = adjusted + 1;
                  index < reordered.length;
                  index++
                ) {
                  if (manualTaskGroup(reordered[index]) == group) {
                    next = reordered[index];
                    break;
                  }
                }
                if (previous != null) {
                  onMoveRelative!(moved, previous, false);
                } else if (next != null) {
                  onMoveRelative!(moved, next, true);
                }
                return;
              }
              final groupIds = tasks
                  .map((task) => task.id)
                  .toList(growable: true);
              final movedId = groupIds.removeAt(oldIndex);
              groupIds.insert(adjusted, movedId);
              onReorder!(groupIds);
            },
            itemBuilder: (context, index) => Column(
              key: ValueKey(
                'reorder-${tasks[index].id}-${tasks[index].occurrenceDate ?? ''}',
              ),
              mainAxisSize: MainAxisSize.min,
              children: [rowFor(tasks[index], handle: true, index: index)],
            ),
          ),
        ),
      );
    } else {
      content = QhSectionCard(
        margin: EdgeInsets.zero,
        showDividers: false,
        children: [for (final task in tasks) rowFor(task)],
      );
    }
    if (headerInCard) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
        child: Material(
          color: palette.surface,
          borderRadius: BorderRadius.circular(QhRadii.section),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [heading, if (expanded != false) content],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        if (expanded != false)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
            child: content,
          ),
      ],
    );
  }

  String _kanbanLabel(OrganizerStoreState organizer, Task task) {
    if (task.kanbanColumnId.isEmpty) return '';
    final columns = organizer.columnsFor(task.projectId);
    final column = columns
        .where((item) => item.id == task.kanbanColumnId)
        .firstOrNull;
    return column?.name ??
        switch (task.kanbanColumnId) {
          'doing' => '进行中',
          'short_term' => '短期',
          'long_term' => '长期',
          'completed' => '已完成',
          'abandoned' => '放弃',
          _ => task.kanbanColumnId,
        };
  }

  Color _kanbanColor(OrganizerStoreState organizer, Task task) {
    final columns = organizer.columnsFor(task.projectId);
    final column = columns
        .where((item) => item.id == task.kanbanColumnId)
        .firstOrNull;
    if (column != null && column.color.isNotEmpty) {
      return colorFromHex(column.color, fallback: QhColors.qinghuiPrimary);
    }
    return task.kanbanColumnId == 'abandoned'
        ? const Color(0xFF7F8C8D)
        : QhColors.qinghuiPrimary;
  }
}

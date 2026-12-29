// Renders task sections and dispatches row, selection and manual reorder actions.
import 'package:flutter/semantics.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/navigation_controller.dart';
import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/material.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/board.dart';
import '../../domain/services/manual_sort.dart';
import 'task_row.dart';
import 'task_transfer.dart';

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
    required this.transfers,
    this.completedHeader,
    this.incomingEmpty,
    this.recent,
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
  final Map<String, TaskTransfer> transfers;
  final String? recent;
  final GlobalKey? completedHeader;
  final Animation<double>? incomingEmpty;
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
    final radius =
        QhAppearanceScope.maybeOf(context)?.radiusFor('card') ??
        QhRadii.section;
    final holdingRows =
        expanded != false &&
        tasks.any((task) => completingKeys.contains(taskSelectionKey(task)));
    Task? neighborInGroup(int index, int step) {
      final group = manualTaskGroup(tasks[index]);
      for (
        var cursor = index + step;
        cursor >= 0 && cursor < tasks.length;
        cursor += step
      ) {
        final candidate = tasks[cursor];
        if (manualTaskGroup(candidate) == group) return candidate;
      }
      return null;
    }

    Widget rowFor(Task task, {bool handle = false, int? index}) {
      final id = taskSelectionKey(task);
      final transfer = transfers[id];
      final landing =
          transfer != null && task.completed == transfer.toCompleted;
      final atSource = !landing && completingKeys.contains(id);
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
        completing: !task.completed && atSource,
        restoring: task.completed && atSource,
        arrived: landing && task.completed && transfer.moving,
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
      // A settled row keeps its locator while manual sorting is available.
      final content = QhRowRule(
        visible: task != tasks.last && !atSource && !landing,
        start: QhSpacing.sm + QhControl.minTouch,
        end: QhSpacing.sm,
        child: transfer != null && (landing || atSource)
            ? transfer.slot(context, row, landing: landing)
            : row,
      );
      if (!handle || holdingRows || index == null) return content;
      final previous = neighborInGroup(index, -1);
      final next = neighborInGroup(index, 1);
      if (previous == null && next == null) return content;
      return Row(
        children: [
          Expanded(child: content),
          Semantics(
            button: true,
            label: '拖动排序',
            customSemanticsActions: {
              if (previous != null && onMoveRelative != null)
                const CustomSemanticsAction(label: '上移'): () =>
                    onMoveRelative!(task, previous, true),
              if (next != null && onMoveRelative != null)
                const CustomSemanticsAction(label: '下移'): () =>
                    onMoveRelative!(task, next, false),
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
      key: completedHeader,
      animateCount: true,
      countColor: completedHeader == null
          ? null
          : Color.lerp(palette.green, palette.ink, .34),
      recentTitle: completedHeader == null
          ? null
          : transfers[recent]?.task.title,
      title: title,
      count: count ?? tasks.length,
      dotColor: dotColor,
      actionLabel: actionLabel,
      onAction: onAction,
      expanded: expanded,
      onToggle: onToggleExpanded,
    );
    Widget emptyPanel() => Padding(
      padding: EdgeInsets.zero,
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(radius),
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
    Widget buildContent(BuildContext context) {
      if (tasks.isEmpty) {
        return emptyPanel();
      } else if (onReorder != null) {
        return Padding(
          padding: EdgeInsets.zero,
          child: Material(
            color: palette.surface,
            borderRadius: BorderRadius.circular(radius),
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
                final reordered = [...tasks]
                  ..removeAt(oldIndex)
                  ..insert(adjusted, moved);
                final group = manualTaskGroup(moved);
                if (onMoveRelative != null) {
                  // Match Android: only the row under the drop position can be
                  // the anchor, and only within the moved task's manual group.
                  final anchor = adjusted < oldIndex
                      ? reordered[adjusted + 1]
                      : reordered[adjusted - 1];
                  if (manualTaskGroup(anchor) == group) {
                    onMoveRelative!(moved, anchor, adjusted < oldIndex);
                  }
                  return;
                }
                final groupIds = [
                  for (final task in reordered)
                    if (manualTaskGroup(task) == group) task.id,
                ];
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
        return QhSectionCard(
          radius: radius,
          margin: EdgeInsets.zero,
          showDividers: false,
          children: [for (final task in tasks) rowFor(task)],
        );
      }
    }

    final content = expanded == null
        ? buildContent(context)
        : QhGroupReveal(
            expanded: expanded!,
            child: Builder(builder: buildContent),
          );
    if (headerInCard) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
        child: Material(
          color: palette.surface,
          borderRadius: BorderRadius.circular(radius),
          animationDuration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context)
                ? 0
                : QhMotionMs.standardMs,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading,
              content,
              if (incomingEmpty != null)
                SizeTransition(sizeFactor: incomingEmpty!, child: emptyPanel()),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
          child: content,
        ),
      ],
    );
  }

  /// Paint the real content of the moving row without a second hit target.
  static Widget flightRow(
    TaskTransfer move,
    TaskStoreState store,
    OrganizerStoreState organizer,
    DateTime today,
    Map<String, String> tagNames,
  ) {
    final task = move.task;
    return TaskRow(
      task: task,
      today: today,
      category: store.category(task.categoryId),
      tagNames: tagNames,
      kanbanLabel: _kanbanLabel(organizer, task),
      kanbanColor: task.kanbanColumnId.isEmpty
          ? null
          : _kanbanColor(organizer, task),
      flightCompleted: move.toCompleted,
      onTap: () {},
      onLongPress: null,
      onToggle: () {},
      onSkipInstance: task.occurrenceDate == null ? null : () {},
    );
  }

  static String _kanbanLabel(OrganizerStoreState organizer, Task task) {
    if (task.kanbanColumnId.isEmpty) return '';
    return resolveBoardColumnLabel(
      task.kanbanColumnId,
      organizer.columnsFor(task.projectId),
    );
  }

  static Color _kanbanColor(OrganizerStoreState organizer, Task task) {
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

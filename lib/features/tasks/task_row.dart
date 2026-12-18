import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';

class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.category,
    required this.today,
    required this.onTap,
    required this.onToggle,
    required this.onDelete,
    required this.onLongPress,
    this.showCategory = true,
    this.showDate = true,
  });

  final Task task;
  final TaskCategory category;
  final DateTime today;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback onDelete;
  final VoidCallback onLongPress;
  final bool showCategory;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    final schedule = _scheduleLabel();
    final hasMetadata = schedule != null || task.priority == TaskPriority.high;
    return Dismissible(
      key: ValueKey('task-${task.id}'),
      direction: task.completed
          ? DismissDirection.none
          : DismissDirection.endToStart,
      background: Container(
        color: palette.redSoft,
        padding: const EdgeInsets.only(right: QhSpacing.xl),
        alignment: Alignment.centerRight,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Symbols.delete_rounded, color: palette.highRed),
            const SizedBox(height: 2),
            Text(
              '删除',
              style: textTheme.labelMedium?.copyWith(color: palette.highRed),
            ),
          ],
        ),
      ),
      onDismissed: (_) => onDelete(),
      child: Semantics(
        customSemanticsActions: {
          const CustomSemanticsAction(label: '更多操作'): onLongPress,
          CustomSemanticsAction(label: task.completed ? '标记为未完成' : '标记为完成'):
              onToggle,
        },
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 10, 14, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  QhTaskCheckbox(
                    completed: task.completed,
                    onTap: onToggle,
                    semanticLabel: task.completed
                        ? '将“${task.title}”标记为未完成'
                        : '完成“${task.title}”',
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          task.title,
                          style: textTheme.titleMedium?.copyWith(
                            color: task.completed ? palette.muted : palette.ink,
                            decoration: task.completed
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                            decorationColor: palette.muted,
                          ),
                        ),
                        if (task.note.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            task.note,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyMedium?.copyWith(
                              color: task.completed
                                  ? palette.muted
                                  : palette.mutedStrong,
                              decoration: task.completed
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                            ),
                          ),
                        ],
                        if (!task.completed && hasMetadata) ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              if (showDate && schedule != null)
                                Text(
                                  schedule,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: _isOverdue()
                                        ? palette.highRed
                                        : palette.mutedStrong,
                                  ),
                                ),
                              if (showDate &&
                                  schedule != null &&
                                  task.priority == TaskPriority.high) ...[
                                const SizedBox(width: 6),
                                Container(
                                  width: 5,
                                  height: 5,
                                  transform: Matrix4.rotationZ(0.785398),
                                  decoration: BoxDecoration(
                                    color: palette.highRed,
                                    borderRadius: BorderRadius.circular(1),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '高',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: palette.highRed,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                              if (!showDate &&
                                  task.priority == TaskPriority.high) ...[
                                Icon(
                                  Symbols.flag_rounded,
                                  size: 15,
                                  color: palette.highRed,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '高',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: palette.highRed,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (showCategory) ...[
                    const SizedBox(width: QhSpacing.xs),
                    QhCategoryBadge(
                      label: category.name,
                      icon: category.icon,
                      color: colorFromHex(category.color),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _isOverdue() {
    final due = task.dueDate;
    if (task.completed || due == null) return false;
    final normalizedDue = dateOnly(due);
    final normalizedToday = dateOnly(today);
    if (normalizedDue.isBefore(normalizedToday)) return true;
    if (normalizedDue == normalizedToday && task.dueTimeMinutes != null) {
      final now = DateTime.now();
      final current = now.hour * 60 + now.minute;
      return task.dueTimeMinutes! < current;
    }
    return false;
  }

  String? _scheduleLabel() {
    final date = task.dueDate ?? task.endDate;
    if (date == null) return null;
    final label = taskDateLabel(date, today);
    final time = task.dueTimeMinutes ?? task.endTimeMinutes;
    return time == null ? label : '$label ${formatWallTime(time)}';
  }
}

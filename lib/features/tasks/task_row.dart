// Renders task and occurrence rows across task list surfaces.
// Visual completion and selection are temporary states; callers own writes.
// Keep row semantics and status colors aligned with Android QhTaskRow.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/semantics.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/services/task_markdown.dart';
import '../../domain/models/task.dart';
import '../../domain/services/interaction_rules.dart';
import '../../domain/services/local_date.dart';
import '../../platform/native_surfaces.dart';

class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.category,
    required this.today,
    required this.onTap,
    required this.onToggle,
    required this.onLongPress,
    this.onDelete,
    this.onSkipInstance,
    this.showCategory = true,
    this.showDate = true,
    this.groupDate,
    this.tagNames = const {},
    this.kanbanLabel = '',
    this.kanbanColor,
    this.onOpenLink,
    this.completing = false,
    this.selecting = false,
    this.selected = false,
  });

  final Task task;
  final TaskCategory category;
  final DateTime today;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback? onLongPress;
  final VoidCallback? onDelete;
  final VoidCallback? onSkipInstance;
  final bool showCategory;
  final bool showDate;
  final String? groupDate;
  final Map<String, String> tagNames;
  final String kanbanLabel;
  final Color? kanbanColor;
  final VoidCallback? onOpenLink;
  final bool completing;
  final bool selecting;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    final scheduleDate = task.dueDate ?? task.endDate;
    final schedule = _scheduleLabel();
    final showSchedule =
        showDate && schedule.isNotEmpty && !_hiddenByGroup(scheduleDate);
    final summary = taskNoteSummary(task.note);
    final checklist = task.checklistItems;
    final checklistCompleted = checklist.where((item) => item.completed).length;
    final firstTag = task.labels.isEmpty
        ? null
        : tagNames[task.labels.first] ?? task.labels.first;
    final moreTags = task.labels.length - 1;
    final hasMetadata =
        task.pinned ||
        showSchedule ||
        task.deadlineDate != null ||
        task.priority != TaskPriority.none ||
        task.reminders.isNotEmpty ||
        task.dueTimeMinutes != null ||
        task.endTimeMinutes != null ||
        task.repeats ||
        task.kanbanColumnId.isNotEmpty ||
        checklist.isNotEmpty ||
        firstTag != null ||
        task.url.trim().isNotEmpty;
    final muted = palette.mutedStrong;
    final completed = task.completed || completing;
    final row = Semantics(
      selected: selecting ? selected : null,
      customSemanticsActions: selecting || completing
          ? null
          : {
              const CustomSemanticsAction(label: '更多操作'): ?onLongPress,
              CustomSemanticsAction(label: task.completed ? '取消完成' : '完成'):
                  onToggle,
            },
      child: InkWell(
        // Keep the pressed overlay and the selected fill in the same hue.
        // InkWell still cancels the tap when scrolling wins the gesture.
        splashFactory: selecting ? NoSplash.splashFactory : null,
        highlightColor: selecting ? palette.primarySoft : null,
        onTap: completing ? null : onTap,
        onLongPress: completing ? null : onLongPress,
        borderRadius: BorderRadius.circular(QhRadii.input),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: QhMotionMs.quickMs),
          decoration: BoxDecoration(
            color: completing
                ? palette.greenSoft
                : selecting && selected
                ? palette.primarySoft
                : Colors.transparent,
            borderRadius: BorderRadius.circular(QhRadii.input),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: QhControl.taskRowMinHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  QhTaskCheckbox(
                    completed: selecting && !completing ? selected : completed,
                    busy: completing,
                    color: selecting ? palette.primary : null,
                    selectionMode: selecting,
                    onTap: onToggle,
                    semanticLabel: completing
                        ? '${QhInteractionRules.completionBusyLabel}：${task.title}'
                        : selecting
                        ? (selected ? '取消选择：${task.title}' : '选择：${task.title}')
                        : (task.completed
                              ? '取消完成：${task.title}'
                              : '完成：${task.title}'),
                  ),
                  if (task.parentId != null && task.parentId!.isNotEmpty) ...[
                    const SizedBox(width: 2),
                    Text(
                      '↳',
                      style: TextStyle(
                        color: palette.muted,
                        fontSize: QhType.bodyLargeSize,
                      ),
                    ),
                  ],
                  const SizedBox(width: 5),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          task.title,
                          maxLines: largeFont ? 4 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyLarge?.copyWith(
                            color: completed ? palette.muted : palette.ink,
                            fontWeight: FontWeight.w500,
                            decoration: completed
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                            decorationColor: palette.muted,
                          ),
                        ),
                        if (summary.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            summary,
                            maxLines: largeFont ? 3 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: completed ? palette.muted : muted,
                            ),
                          ),
                        ],
                        if (hasMetadata) ...[
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 7,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (task.pinned)
                                _MetadataIcon(
                                  Symbols.push_pin_rounded,
                                  semanticLabel: '已置顶',
                                  color: palette.primary,
                                  size: 12,
                                ),
                              if (showSchedule)
                                Text(
                                  schedule,
                                  maxLines: 1,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: _isOverdue() && !completed
                                        ? palette.highRed
                                        : muted,
                                  ),
                                ),
                              if (task.deadlineDate != null)
                                Text(
                                  '${_deadlineOverdue() ? '截止已过' : '截止'} '
                                  '${isoDate(task.deadlineDate!)}',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: _deadlineOverdue() && !completed
                                        ? palette.highRed
                                        : muted,
                                  ),
                                ),
                              if (task.priority != TaskPriority.none)
                                Text(
                                  '◆ ${task.priority.label}',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: switch (task.priority) {
                                      TaskPriority.high => palette.highRed,
                                      TaskPriority.medium => palette.amber,
                                      TaskPriority.low => palette.primary,
                                      TaskPriority.none => muted,
                                    },
                                  ),
                                ),
                              if (task.reminders.isNotEmpty ||
                                  task.dueTimeMinutes != null ||
                                  task.endTimeMinutes != null)
                                _MetadataIcon(
                                  Symbols.schedule_rounded,
                                  semanticLabel: '已设置时间',
                                  color: muted,
                                  size: 12,
                                ),
                              if (task.repeats)
                                _MetadataIcon(
                                  Symbols.repeat_rounded,
                                  semanticLabel: '重复任务',
                                  color: palette.primary,
                                  size: 12,
                                ),
                              if (kanbanLabel.isNotEmpty)
                                Text(
                                  kanbanLabel,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: kanbanColor ?? muted,
                                  ),
                                ),
                              if (checklist.isNotEmpty) ...[
                                _MetadataIcon(
                                  Symbols.checklist_rounded,
                                  semanticLabel: '检查项',
                                  color: muted,
                                  size: 12,
                                ),
                                Text(
                                  '$checklistCompleted/${checklist.length}',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: muted,
                                  ),
                                ),
                              ],
                              if (firstTag != null)
                                Text(
                                  '#$firstTag${moreTags > 0 ? ' +$moreTags' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: palette.primary,
                                  ),
                                ),
                              if (task.url.trim().isNotEmpty && !completing)
                                InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: onOpenLink ?? () => _showLink(context),
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: Icon(
                                      Symbols.link_rounded,
                                      size: 16,
                                      semanticLabel: '打开任务链接',
                                      color: palette.primary,
                                    ),
                                  ),
                                ),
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
                  if (onSkipInstance != null && !selecting && !completing)
                    QhMenuButton<String>(
                      tooltip: '重复任务操作',
                      padding: EdgeInsets.zero,
                      onSelected: (_) => onSkipInstance!(),
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'skip', child: Text('跳过本次')),
                      ],
                      icon: Icon(
                        Symbols.more_vert_rounded,
                        size: 20,
                        color: palette.mutedStrong,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(
        left: task.parentId != null && task.parentId!.isNotEmpty
            ? QhSpacing.lg
            : 0,
      ),
      child: row,
    );
  }

  bool _hiddenByGroup(DateTime? date) {
    if (date == null || groupDate == null || groupDate!.isEmpty) return false;
    if (isoDate(date) != groupDate) return false;
    final hasTime = task.dueTimeMinutes != null || task.endTimeMinutes != null;
    final spansDays =
        task.endDate != null && dateOnly(task.endDate!) != dateOnly(date);
    return !hasTime && !spansDays;
  }

  bool _isOverdue() {
    final due = task.dueDate ?? task.endDate;
    if (due == null) return false;
    final normalizedDue = dateOnly(due);
    final normalizedToday = dateOnly(today);
    if (normalizedDue.isBefore(normalizedToday)) return true;
    if (normalizedDue == normalizedToday && task.dueTimeMinutes != null) {
      final now = DateTime.now();
      return task.dueTimeMinutes! < now.hour * 60 + now.minute;
    }
    return false;
  }

  bool _deadlineOverdue() {
    final deadline = task.deadlineDate;
    return deadline != null && dateOnly(deadline).isBefore(dateOnly(today));
  }

  String _scheduleLabel() {
    final start = task.dueDate ?? task.endDate;
    if (start == null) return '';
    final startDate = dateOnly(start);
    final startTime = task.dueDate != null
        ? task.dueTimeMinutes
        : task.endTimeMinutes;
    var label = taskRowDateLabel(startDate, today);
    if (startTime != null) label = '$label ${formatWallTime(startTime)}';
    final end = task.endDate;
    if (end != null) {
      final endDate = dateOnly(end);
      if (endDate != startDate) {
        var endLabel = taskRowDateLabel(endDate, today);
        if (task.endTimeMinutes != null) {
          endLabel = '$endLabel ${formatWallTime(task.endTimeMinutes!)}';
        }
        return '$label – $endLabel';
      }
      if (task.endTimeMinutes != null &&
          task.endTimeMinutes != task.dueTimeMinutes) {
        return '$label–${formatWallTime(task.endTimeMinutes!)}';
      }
    }
    return label;
  }

  Future<void> _showLink(BuildContext context) async {
    final opened = await launchExternalUrl(task.url);
    if (opened || !context.mounted) return;
    showQhMessage(ScaffoldMessenger.of(context), '无法打开链接：${task.url.trim()}');
  }
}

class _MetadataIcon extends StatelessWidget {
  const _MetadataIcon(
    this.icon, {
    required this.semanticLabel,
    required this.color,
    required this.size,
  });

  final IconData icon;
  final String semanticLabel;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      child: Icon(icon, size: size, color: color),
    );
  }
}

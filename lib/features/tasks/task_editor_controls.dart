// Reusable task editor labels, date actions, schedule draft and tool buttons.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_editor_sheet.dart';

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: palette.mutedStrong),
        const SizedBox(width: 6),
        Text(title, style: Theme.of(context).textTheme.titleSmall),
      ],
    );
  }
}

class _DateAction extends StatelessWidget {
  const _DateAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 17),
      label: Text(label),
      onPressed: onTap,
    );
  }
}

class _DetailScheduleValue {
  const _DetailScheduleValue({
    required this.date,
    required this.dueTime,
    required this.endDate,
    required this.endTime,
    required this.reminders,
    required this.repeat,
  });

  final DateTime? date;
  final int? dueTime;
  final DateTime? endDate;
  final int? endTime;
  final List<TaskReminder> reminders;
  final TaskRepeatKind repeat;
}

class _DetailToolButton extends StatelessWidget {
  const _DetailToolButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.value = '',
    this.active = false,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;
  final String value;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final foreground = active ? palette.primary : palette.mutedStrong;
    return Tooltip(
      message: semanticLabel,
      child: InkWell(
        borderRadius: BorderRadius.circular(QhRadii.input),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: foreground,
                  semanticLabel: semanticLabel,
                ),
                if (value.isNotEmpty) ...[
                  const SizedBox(width: 5),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: active ? palette.primary : palette.mutedStrong,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

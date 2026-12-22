// Parent selection and project-scoped tag identity for task editors.
part of 'task_editor_sheet.dart';

List<String> _labelsForDestination(
  Iterable<String> labels,
  Iterable<TaskTag> tags,
  String projectId,
) {
  final destinationIds = {
    for (final tag in tags)
      if (tag.projectId == projectId && !tag.deleted) tag.id,
  };
  // Legacy labels stored by name are valid in their own list, not aliases for
  // a same-name tag in another list. Only exact destination IDs can carry over.
  return labels.where(destinationIds.contains).toList();
}

class _EditorParentField extends StatelessWidget {
  const _EditorParentField({
    required this.tasks,
    required this.taskId,
    required this.parentId,
    required this.onChanged,
  });

  final List<Task> tasks;
  final String? taskId;
  final String? parentId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final candidates = tasks.where(
      (task) =>
          task.id != taskId &&
          !task.deleted &&
          !task.purged &&
          (task.parentId?.isEmpty ?? true) &&
          !task.repeats &&
          task.occurrenceDate == null,
    );
    final current = parentId;
    final unavailable =
        current != null &&
        current.isNotEmpty &&
        !candidates.any((candidate) => candidate.id == current);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: QhSpacing.lg),
        _FieldLabel(title: '上级任务', icon: Symbols.account_tree_rounded),
        const SizedBox(height: QhSpacing.xs),
        DropdownButtonFormField<String>(
          // An invalid existing link stays in the draft until the user changes
          // it, but is never presented as an eligible option.
          initialValue: unavailable ? null : current ?? '',
          hint: unavailable ? const Text('上级任务不可用') : null,
          isExpanded: true,
          items: [
            const DropdownMenuItem(value: '', child: Text('无上级任务')),
            for (final task in candidates)
              DropdownMenuItem(
                value: task.id,
                child: Text(task.title, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) => onChanged(value == '' ? null : value),
        ),
      ],
    );
  }
}

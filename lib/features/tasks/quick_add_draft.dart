// Quick-add draft assembly and project-scoped label resolution.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'quick_add_sheet.dart';

extension _QuickAddDraft on _QuickAddSheetState {
  List<String> _resolveLabels(String projectId, Iterable<String> labels) {
    final organizer = ref.read(organizerControllerProvider);
    final tags = organizer.tags
        .where((tag) => tag.projectId == projectId && !tag.deleted)
        .toList();
    final notifier = ref.read(organizerControllerProvider.notifier);
    final result = <String>[];
    for (final raw in labels) {
      final value = raw.trim();
      if (value.isEmpty) continue;
      var tag = tags
          .where(
            (item) =>
                item.id == value ||
                item.name.toLowerCase() == value.toLowerCase(),
          )
          .firstOrNull;
      if (tag == null && isTagReference(value)) {
        if (!result.contains(value)) result.add(value);
        continue;
      }
      if (tag == null) {
        tag = notifier.saveTag(projectId: projectId, name: value);
        tags.add(tag);
      }
      if (!result.contains(tag.id)) result.add(tag.id);
    }
    return result;
  }

  TaskDraft _composeDraft({
    required String title,
    required String projectId,
    required String categoryId,
    required TaskPriority priority,
    required List<String> labels,
    required DateTime? dueDate,
    required int? dueTime,
    required int? reminder,
    bool resolveLabels = false,
  }) {
    final normalizedDate =
        dueDate ??
        ((dueTime != null ||
                reminder != null ||
                _endDate != null ||
                _endTimeMinutes != null)
            ? dateOnly(DateTime.now())
            : null);
    final repeatDate = _rule.kind == TaskRepeatKind.none
        ? normalizedDate
        : normalizedDate ?? dateOnly(DateTime.now());
    final rule = repeatDate == null
        ? _rule
        : _rule.moveAnchor(_selectedDate, repeatDate);
    return TaskDraft(
      title: title,
      note: _noteController.text,
      projectId: projectId,
      categoryId: categoryId,
      priority: priority,
      labels: resolveLabels ? _resolveLabels(projectId, labels) : labels,
      dueDate: repeatDate,
      dueTimeMinutes: dueTime,
      endDate: _endDate,
      endTimeMinutes: _endTimeMinutes,
      deadlineDate: null,
      checklistItems: List.of(_checklist),
      checkedAt: Map.of(_checkedAt),
      reminders: reminder == null || repeatDate == null
          ? const []
          : [TaskReminder(id: const Uuid().v4(), minuteOfDay: reminder)],
      repeatKind: _rule.kind,
      repeatInterval: rule.interval,
      repeatUntil: rule.effectiveUntil,
      repeatConfig: rule.config,
    );
  }
}

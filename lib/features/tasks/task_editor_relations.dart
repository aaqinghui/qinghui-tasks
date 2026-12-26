// Preserve tag identity when changing projects in either task editor.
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

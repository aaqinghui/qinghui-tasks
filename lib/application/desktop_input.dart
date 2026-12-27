// In-memory provenance for one quick entry, including the detailed editor.
// A prefilled tag never passes through name-based draft parsing. The final
// identity check and all tag/task/outbox writes share the repository transaction.
import '../data/repositories/task_repository.dart';
import '../domain/models/task.dart';
import '../domain/models/task_draft.dart';

/// Deliberately not serializable. Changing a tag here does not edit its card.
class DesktopInput {
  DesktopInput({
    required this.scope,
    required this.projectId,
    this.tagId,
    this.onSaved,
  });
  final String scope, projectId;
  String? tagId;
  String? _selectedIn;
  String get tagProject => _selectedIn ?? projectId;
  void chooseTag(String? id, String target) {
    tagId = id;
    _selectedIn = target;
  }

  final void Function(Task)? onSaved;

  /// Saves a synthetic or real quick entry without pre-committing user tags.
  Task commit(TaskRepository repo, TaskDraft draft, String currentScope) =>
      repo.runInTransaction(() {
        if (scope != currentScope) {
          throw const TaskValidationException('工作区已切换，请重新打开小组件');
        }
        final target = draft.projectId;
        if (!repo.listProjects().any((p) => p.id == target && !p.archived)) {
          throw const TaskValidationException('清单不可用，请重新选择');
        }
        final tags = repo
            .listTags(projectId: target)
            .where((t) => !t.deleted && t.projectId == target)
            .toList();
        final bound = tags.where((t) => t.id == tagId).firstOrNull;
        if (tagId != null && (bound == null || target != tagProject)) {
          throw const TaskValidationException('原标签已不可用，请重新选择或去掉标签');
        }
        final labels = <String>[if (bound != null) bound.name];
        for (final raw in draft.labels) {
          final name = raw.trim();
          if (name.isEmpty) continue;
          final tag =
              tags
                  .where(
                    (t) =>
                        t.id == name ||
                        t.name.toLowerCase() == name.toLowerCase(),
                  )
                  .firstOrNull ??
              repo.saveTag(projectId: target, name: name);
          if (!tags.contains(tag)) tags.add(tag);
          if (!labels.contains(tag.name)) labels.add(tag.name);
        }
        return repo.createTask(draft.withLabels(labels));
      });
}

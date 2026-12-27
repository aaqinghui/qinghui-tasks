// Keep local, remote and recoverable task relations bound to the same tag.
// Metadata replay only repairs SQLite references. It must not enqueue a second
// HTTP write, replace user fields, or turn a deleted task into an upsert.
part of 'task_repository.dart';

extension _TaskTagLinks on TaskRepository {
  Task _withoutDeletedTags(Task task) {
    if (task.labels.isEmpty && task.repeatConfig['instances'] is! Map) {
      return task;
    }
    final tombstones = <(String, String)>{};
    final names = <(String, String)>{};
    final live = <(String, String)>{};
    for (final tag in listTags(includeDeleted: true)) {
      final key = (tag.projectId, tag.name.toLowerCase());
      if (tag.deleted) {
        tombstones.add((tag.projectId, tag.id));
        names.add(key);
      } else {
        live.add(key);
      }
    }
    if (tombstones.isEmpty) return task;
    names.removeAll(live);
    return resolveTaskTags(
      task,
      (project, value) =>
          tombstones.contains((project, value)) ||
              names.contains((project, value.toLowerCase()))
          ? null
          : value,
    );
  }

  void _reconcileRemoteTag(
    String id,
    OrganizerDocument? previous,
    Map<String, dynamic> next,
  ) {
    final deleted = next['deleted'] == true;
    final project = previous?.data['projectId'] ?? next['projectId'];
    final name = previous?.data['name'] ?? next['name'];
    if (project is! String || name is! String || previous?.deleted == true) {
      return;
    }
    if (!deleted && (previous == null || name == next['name'])) return;
    _reconcileTag(id, project, name, deleted: deleted, local: false);
  }

  void _reconcileTag(
    String id,
    String project,
    String oldName, {
    required bool deleted,
    required bool local,
  }) {
    final name = oldName.toLowerCase();
    final reused = listTags(
      projectId: project,
    ).any((t) => t.id != id && t.name.toLowerCase() == name);
    String? resolve(String owner, String value) {
      if (owner != project) return value;
      if (value == id) return deleted ? null : id;
      if (!reused && value.toLowerCase() == name) return deleted ? null : id;
      return value;
    }

    // Include the trash and instances of series from other lists. Restrict
    // full task decoding to possible matches, especially for large workspaces.
    final rows = _db.select(
      """
     SELECT * FROM tasks WHERE purged_at IS NULL AND (
       (project_id=? AND id IN (SELECT task_id FROM task_tags))
       OR id IN (SELECT task_id FROM task_repeat_configs WHERE config_json LIKE '%"instances"%'))
   """,
      [project],
    );
    for (final task in _withRelations(rows)) {
      final updated = resolveTaskTags(task, resolve);
      if (identical(updated, task)) continue;
      if (local && !task.deleted) {
        _saveTask(updated);
        continue;
      }
      if (!identical(task.labels, updated.labels)) {
        _db.execute('DELETE FROM task_tags WHERE task_id=?', [task.id]);
        for (final label in updated.labels) {
          _db.execute('INSERT INTO task_tags(task_id,tag_name) VALUES(?,?)', [
            task.id,
            label,
          ]);
        }
      }
      if (!identical(task.repeatConfig, updated.repeatConfig)) {
        _db.execute(
          'UPDATE task_repeat_configs SET config_json=? WHERE task_id=?',
          [jsonEncode(updated.repeatConfig), task.id],
        );
        for (final day in _changedOccurrenceDates(task, updated)) {
          _bumpOccurrenceRevision(task.id, day);
        }
      }
    }
  }
}

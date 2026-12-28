// Protected commands for the review screen and the shared instance editor.
// Reread the aggregate inside the transaction; a stale occurrence key must
// never change the series or its replacement. Undo restores schedule fields only.
part of 'task_repository.dart';

/// Session-only witness of the before and after state of one schedule edit.
class ReviewChange {
  const ReviewChange._(this.before, this.after, this.original);
  final Task before, after;
  final String? original;
}

/// Review commands share ordinary task persistence, queueing and atomic undo.
extension TaskReviewCommands on TaskRepository {
  void _checkReviewProject(String projectId) {
    if (_db.select('SELECT 1 FROM projects WHERE id=? AND archived=0', [
      projectId,
    ]).isEmpty) {
      throw const TaskValidationException('请先恢复清单或确认任务归属');
    }
  }

  void _checkReviewCategory(String id) {
    if (_db.select(
      'SELECT 1 FROM categories WHERE id=? AND deleted_at IS NULL',
      [id],
    ).isEmpty) {
      throw const TaskValidationException('分类已变化，请重新确认');
    }
  }

  // S3 may commit on a different connection while an editor is open.
  // Read its conflict records, not the last UI snapshot or whole payload store.
  bool _s3ReviewConflict(String id) {
    for (final row in _db.select(
      "SELECT conflicts_json FROM s3_state WHERE conflicts_json!='[]'",
    )) {
      final conflicts = jsonDecode(row['conflicts_json'] as String) as List;
      for (final conflict in conflicts) {
        for (final entry in [
          conflict['local'],
          ...conflict['others'] as List,
        ]) {
          if (entry != null && entry['kind'] == 'task' && entry['id'] == id) {
            return true;
          }
        }
      }
    }
    return false;
  }

  Task _reviewTarget(
    Task expected,
    String? original, {
    bool editing = false,
    bool restoring = false,
  }) {
    final live = _requireTask(expected.id);
    const changed = TaskValidationException('任务已变化，请重新打开');
    if (live.deleted != restoring ||
        expected.deletedAt != live.deletedAt ||
        live.purged ||
        _s3ReviewConflict(live.id) ||
        live.hasUnsupportedRule ||
        _db.select(
          "SELECT 1 FROM sync_conflicts WHERE entity_type='task' AND entity_id=? LIMIT 1",
          [live.id],
        ).isNotEmpty) {
      throw changed;
    }
    _checkReviewProject(live.projectId);
    _checkReviewCategory(live.categoryId);
    // Compare business fields, not transport version or UTC receipt time.
    String signature(Task t) {
      final config = taskRepeatPayload(t);
      final instances = config?.remove('instances');
      return _canonicalJsonValue({
        'rule': config,
        'instance': original == null ? null : (instances as Map?)?[original],
        'day': t.dueDate?.toIso8601String(),
        'time': t.dueTimeMinutes,
        'end': t.endDate?.toIso8601String(),
        'endTime': t.endTimeMinutes,
        'deadline': t.deadlineDate?.toIso8601String(),
        'timezone': t.timezone,
        'project': t.projectId,
        'category': t.categoryId,
        'status': t.status.wireValue,
        'column': t.kanbanColumnId,
        if (editing)
          'definition': taskDefinitionKey(
            t.copyWith(repeatConfig: config ?? const {}),
          ),
      });
    }

    if (signature(live) != signature(expected)) throw changed;
    if (original == null) return live;
    final date = parseIsoDate(original);
    final item = date == null
        ? null
        : RecurrenceProjector.occurrenceAt(live, date);
    if (item == null || !live.repeats) throw changed;
    _checkReviewProject(item.projectId);
    _checkReviewCategory(item.categoryId);
    return item;
  }

  /// Save all selected fields and completion with a single mutation.
  Task saveReviewedOccurrence(
    Task opened,
    String original,
    Map<String, Object?> patch, {
    bool? completed,
  }) => runInTransaction(() {
    _reviewTarget(opened, original, editing: true);
    final project = patch['projectId'];
    if (project is String) _checkReviewProject(project);
    final category = patch['categoryId'];
    if (category is String) _checkReviewCategory(category);
    if (completed != null) {
      return _implSetOccurrenceCompleted(
        opened.id,
        original,
        completed,
        patch: patch,
      );
    }
    if (patch.isEmpty) return _requireTask(opened.id);
    return _writeOccurrenceOverride(opened.id, original, patch);
  });

  /// Preserve the editor's three-way merge and recheck the selected space.
  Task saveReviewedTask(
    Task opened,
    Task draft, {
    bool repeatEdited = false,
    String? original,
  }) => runInTransaction(() {
    _reviewTarget(opened, original);
    final live = _requireTask(opened.id);
    final merged = mergeTaskEditorChanges(
      opened: opened,
      draft: draft,
      latest: live,
      repeatEdited: repeatEdited,
      now: _clock().toUtc(),
    );
    _checkReviewProject(merged.projectId);
    _checkReviewCategory(merged.categoryId);
    if (taskEditorContentEquals(merged, live)) return live;
    final tags = listTags(projectId: merged.projectId);
    for (final label in merged.labels) {
      // A concurrent task update may arrive before its tag metadata.
      if (isTagReference(label)) continue;
      if (merged.projectId == opened.projectId &&
          opened.labels.contains(label)) {
        continue;
      }
      if (!tags.any(
        (tag) =>
            tag.id == label || tag.name.toLowerCase() == label.toLowerCase(),
      )) {
        saveTag(projectId: merged.projectId, name: label);
      }
    }
    return _saveTask(merged);
  });

  /// Confirming a dialog is not authorization to delete a changed series.
  Task trashReviewedTask(Task opened, {String? original}) => runInTransaction(
    () {
      _reviewTarget(opened, original, editing: true);
      final live = _requireTask(opened.id);
      // Native completion and S3 can change only the occurrence table.
      // The editor signature intentionally omits these per-day values.
      if (!taskEditorContentEquals(live, opened) ||
          live.completedOccurrences.length !=
              opened.completedOccurrences.length ||
          !live.completedOccurrences.containsAll(opened.completedOccurrences)) {
        throw const TaskValidationException('任务已变化，未删除');
      }
      return moveToTrash(opened.id);
    },
  );

  /// Undo only this deletion, in the same still-editable scope.
  Task restoreReviewedTask(Task deleted, {String? original}) =>
      runInTransaction(() {
        _reviewTarget(deleted, original, editing: true, restoring: true);
        return restoreFromTrash(deleted.id);
      });

  /// [opened] is the series row, [original] the stable original instance day.
  ReviewChange? rescheduleReview(
    Task opened,
    String? original,
    DateTime date,
  ) => runInTransaction(() {
    final item = _reviewTarget(opened, original);
    if (!item.isOpen || opened.repeats != (original != null)) {
      throw const TaskValidationException('任务状态已变化');
    }
    final saved = rescheduleTasksWithUndo([
      (id: opened.id, occurrenceDate: original),
    ], date);
    if (saved.changed == 0) return null;
    return ReviewChange._(
      saved.undo.single.before,
      _requireTask(opened.id),
      original,
    );
  });

  /// Restore only the date interval after validating the post-write target.
  bool undoReview(ReviewChange undo) => runInTransaction(() {
    final key = undo.original;
    _reviewTarget(undo.after, key);
    final current = _requireTask(undo.after.id);
    final before = undo.before;
    return undoTaskSchedule([
          TaskScheduleUndo(
            taskId: before.id,
            occurrenceDate: key,
            dueDate: before.dueDate,
            dueTimeMinutes: before.dueTimeMinutes,
            endDate: before.endDate,
            endTimeMinutes: before.endTimeMinutes,
            originalOccurrenceOverride: key == null
                ? null
                : _scheduleOverrideSnapshot(_occurrenceOverride(before, key)),
            afterOrganizationSignature: _organizationSignature(current),
          ),
        ]) ==
        1;
  });
}

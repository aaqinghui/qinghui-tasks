// Compare effective domain values at the write boundary, never SQL row churn.
// Occurrence edits are identified by original date even after a reschedule.
// Text is passed separately so it can age out without losing the action.
part of 'task_repository.dart';

extension _CaptureHistory on TaskRepository {
  void _captureTask(
    Task? before,
    Task next,
    String mutation, {
    bool recordSort = true,
  }) {
    if (next.purged) {
      _invalidateHistoryIO();
      _db.execute(
        '''INSERT OR REPLACE INTO task_history_pending_purge
        (task_id,purge_at,deadline) VALUES(?,?,?)''',
        [
          next.id,
          next.purgedAt!.millisecondsSinceEpoch,
          _clock().add(const Duration(seconds: 10)).millisecondsSinceEpoch,
        ],
      );
      return;
    }
    if (before?.purged == true) {
      _invalidateHistoryIO();
      _db.execute(
        'DELETE FROM task_history_pending_purge WHERE task_id=? AND purge_at=?',
        [next.id, before!.purgedAt!.millisecondsSinceEpoch],
      );
      return;
    }
    if (before == null) {
      _record(
        'create',
        mutation,
        taskId: next.id,
        projectAfter: next.projectId,
        after: next.title,
        version: next.version,
        to: next.dueDate == null
            ? null
            : isoDate(next.endDate ?? next.dueDate!),
      );
      for (final row in next.checklistItems.where((i) => i.completed)) {
        final stamp = _history.checkedAt[row.id];
        _record(
          stamp == null ? 'itemAdd' : 'itemComplete',
          mutation,
          taskId: next.id,
          projectAfter: next.projectId,
          item: row.id,
          after: row.title,
          at: stamp,
          to: true,
          version: next.version,
        );
      }
    } else {
      _diffHistory(before, next, mutation, recordSort: recordSort);
      final old = before.repeatConfig['instances'];
      final current = next.repeatConfig['instances'];
      final dates = {
        ..._changedOccurrenceDates(before, next),
        if (old is Map) ...old.keys.whereType<String>(),
        if (current is Map) ...current.keys.whereType<String>(),
      };
      for (final day in dates) {
        final date = parseIsoDate(day);
        if (date == null) continue;
        final a = old is Map ? old[day] : null,
            b = current is Map ? current[day] : null;
        if (_canonicalJson(a) == _canonicalJson(b) &&
            before.completedOccurrences.contains(day) ==
                next.completedOccurrences.contains(day)) {
          continue;
        }
        final left = RecurrenceProjector.occurrenceAt(before, date);
        final right = RecurrenceProjector.occurrenceAt(next, date);
        if (left != null && right != null) {
          _diffHistory(left, right, mutation, day: day);
        } else if (left != null || right != null) {
          _record(
            right == null ? 'skip' : 'unskip',
            mutation,
            taskId: next.id,
            day: day,
            projectBefore: left?.projectId,
            projectAfter: right?.projectId,
            version: next.version,
          );
        }
      }
    }
    final project = next.projectId;
    if (before != null &&
        before.projectId == project &&
        before.isOpen &&
        next.completed &&
        !next.deleted) {
      final stillOpen = _db.select(
        """SELECT 1 FROM tasks WHERE project_id=? AND status='open'
        AND deleted_at IS NULL AND purged_at IS NULL LIMIT 1""",
        [project],
      );
      if (stillOpen.isEmpty) {
        _record(
          'projectComplete',
          mutation,
          projectAfter: project,
          cause: mutation,
          members: _memberSignature(project),
        );
      }
    } else if (next.isOpen &&
        (before == null || !before.isOpen || before.projectId != project)) {
      final last = _db.select(
        """SELECT id,kind FROM task_history_events WHERE project_after=?
        AND kind IN ('projectComplete','projectReopen') ORDER BY rowid DESC LIMIT 1""",
        [project],
      );
      if (last.firstOrNull?['kind'] == 'projectComplete') {
        _record(
          'projectReopen',
          mutation,
          projectAfter: project,
          cause: last.single['id'] as String,
        );
      }
    }
  }

  void _diffHistory(
    Task old,
    Task next,
    String mutation, {
    String? day,
    bool recordSort = true,
  }) {
    void emit(
      String kind, {
      String? item,
      String? before,
      String? after,
      Object? from,
      Object? to,
      DateTime? at,
    }) {
      _record(
        kind,
        mutation,
        taskId: next.id,
        version: next.version,
        day: day,
        item: item,
        projectBefore: old.projectId,
        projectAfter: next.projectId,
        before: before,
        after: after,
        from: from,
        to: to,
        at: at,
      );
    }

    void text(String field, String a, String b, {String? item}) {
      if (a != b) emit(field, before: a, after: b, item: item);
    }

    void scalar(String field, Object? a, Object? b) {
      if (_canonicalJson(a) != _canonicalJson(b)) emit(field, from: a, to: b);
    }

    if (old.deleted != next.deleted) emit(next.deleted ? 'trash' : 'restore');
    text('title', old.title, next.title);
    text('note', old.note, next.note);
    text('url', old.url, next.url);
    if (old.status != next.status) {
      emit(
        next.completed
            ? 'complete'
            : next.status == TaskStatus.cancelled
            ? 'cancel'
            : 'reopen',
        from: old.status.wireValue,
        to: next.status.wireValue,
      );
    }
    String? date(DateTime? value) => value == null ? null : isoDate(value);
    List<Object?> schedule(Task t) => [
      date(t.dueDate),
      t.dueTimeMinutes,
      date(t.endDate),
      t.endTimeMinutes,
    ];
    scalar('schedule', schedule(old), schedule(next));
    scalar('deadline', date(old.deadlineDate), date(next.deadlineDate));
    scalar('priority', old.priority.wireValue, next.priority.wireValue);
    scalar('pinned', old.pinned, next.pinned);
    scalar('project', old.projectId, next.projectId);
    scalar('category', old.categoryId, next.categoryId);
    scalar('column', old.kanbanColumnId, next.kanbanColumnId);
    scalar('parent', old.parentId, next.parentId);
    if (recordSort) scalar('sort', old.sortOrder, next.sortOrder);
    text('labels', jsonEncode(old.labels), jsonEncode(next.labels));
    List<Object?> reminders(Task t) => [
      for (final r in t.reminders) [r.anchor, r.minuteOfDay],
    ];
    scalar('reminders', reminders(old), reminders(next));
    if (day == null) {
      String rule(Task t) => _canonicalJson([
        t.repeatKind.wireValue,
        t.repeatInterval,
        date(t.repeatUntil),
        Map.of(t.repeatConfig)..remove('instances'),
      ]);
      if (rule(old) != rule(next)) {
        emit(
          'repeat',
          from: {
            'kind': old.repeatKind.wireValue,
            'interval': old.repeatInterval,
            'until': date(old.repeatUntil),
          },
          to: {
            'kind': next.repeatKind.wireValue,
            'interval': next.repeatInterval,
            'until': date(next.repeatUntil),
          },
        );
      }
    }
    final left = {for (final row in old.checklistItems) row.id: row};
    final right = {for (final row in next.checklistItems) row.id: row};
    for (final id in {...left.keys, ...right.keys}) {
      final a = left[id], b = right[id];
      if (a == null || b == null) {
        final stamp = _history.checkedAt[id];
        emit(
          a == null ? 'itemAdd' : 'itemRemove',
          item: id,
          before: a?.title,
          after: b?.title,
          from: a?.completed,
          to: stamp != null && b?.completed == true ? false : b?.completed,
        );
        if (a == null && b != null && b.completed && stamp != null) {
          emit(
            'itemComplete',
            item: id,
            after: b.title,
            at: stamp,
            from: false,
            to: true,
          );
        }
        continue;
      }
      text('itemTitle', a.title, b.title, item: id);
      if (a.completed != b.completed) {
        emit(
          b.completed ? 'itemComplete' : 'itemReopen',
          item: id,
          after: b.title,
          at: _history.checkedAt[id],
          from: a.completed,
          to: b.completed,
        );
      }
    }
    if (_canonicalJson(left.keys.where(right.containsKey).toList()) !=
        _canonicalJson(right.keys.where(left.containsKey).toList())) {
      emit('itemOrder');
    }
  }
}

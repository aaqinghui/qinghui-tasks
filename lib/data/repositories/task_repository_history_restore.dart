// Restores one live text field. Never reuse an old Task as the write payload.
// Verify the event, its lifetime, target identity and head again at commit.
// A multi-field undo validates the whole group before changing any field.
part of 'task_repository.dart';

/// Immutable comparison bound to a particular database and field revision.
class HistoryPreview {
  HistoryPreview._(
    this._owner,
    this.event,
    this.current,
    this.target,
    this._head,
    this.useAfter,
  );
  final TaskRepository _owner;
  final TaskActivity event;
  final String current;
  final String target;
  final String? _head;
  final bool useAfter;
}

/// Preview and commit use the same resolver, including for original instances.
extension HistoryRestore on TaskRepository {
  /// Issues a short-lived action only for the transaction that just committed.
  String? lastTextOperation(String taskId) {
    if (_history.scope == null ||
        !identical(_history.scope, _database.lastCommittedScope)) {
      return null;
    }
    final rows = activities(operation: _history.operation);
    if (rows.isEmpty ||
        rows.any((r) => r.taskId != taskId && r.taskId != null) ||
        !rows.any((r) => r.textEdit)) {
      return null;
    }
    return _history.operation;
  }

  static const _changed = TaskValidationException('内容已更新，请重新对比');
  static const _unavailable = TaskValidationException('该版本已不可恢复');

  Task _historyTarget(TaskActivity event) {
    final id = event.taskId;
    if (id == null) throw _unavailable;
    final task = findById(id, includeDeleted: false);
    if (task == null ||
        event.data['superseded'] == true ||
        disputedHistoryTasks.contains(id)) {
      throw _unavailable;
    }
    final day = event.originalDate;
    if (day != null) {
      final generation = _baseline(
        id,
        series: true,
        expected: event.data['seriesGeneration'],
      );
      if (generation == null || generation != event.data['seriesGeneration']) {
        throw _unavailable;
      }
    }
    if (event.itemId != null) {
      final generation = _itemIdentity(
        id,
        day,
        event.itemId!,
        expected: event.data['itemGeneration'],
      );
      if (generation == null || event.data['itemGeneration'] != generation) {
        throw _unavailable;
      }
    }
    if (day == null) return task;
    final original = parseIsoDate(day);
    final occurrence = original == null
        ? null
        : RecurrenceProjector.occurrenceAt(task, original);
    if (occurrence == null) throw _unavailable;
    return occurrence;
  }

  /// Reads current content and the chosen side without mutating the task.
  HistoryPreview previewHistory(String eventId, {bool useAfter = false}) {
    final event = activities(eventId: eventId, includeText: true).firstOrNull;
    if (event == null || !event.textEdit || event.expired) throw _unavailable;
    final target = useAfter ? event.after : event.before;
    if (target == null) throw _unavailable;
    final task = _historyTarget(event);
    final current = switch (event.kind) {
      'title' => task.title,
      'note' => task.note,
      'itemTitle' =>
        task.checklistItems
            .where((i) => i.id == event.itemId)
            .firstOrNull
            ?.title,
      _ => null,
    };
    if (current == null) throw _unavailable;
    final head = _lineageTip(event.taskId!, event.originalDate, {
      event.kind,
    }, item: event.itemId);
    if (head == null) throw _unavailable;
    return HistoryPreview._(this, event, current, target, head, useAfter);
  }

  /// Commits a new edit only if the preview is still valid, even after ABA edits.
  Task restoreHistory(HistoryPreview preview) => withHistoryContext(() {
    if (!identical(preview._owner, this)) throw _changed;
    final fresh = previewHistory(preview.event.id, useAfter: preview.useAfter);
    if (preview.current != fresh.current ||
        preview.target != fresh.target ||
        preview._head != fresh._head) {
      throw _changed;
    }
    return _applyHistory([fresh]);
  }, restoredFrom: preview.event.id);

  /// Only a single original task or instance may be undone in a quick action.
  Task undoHistory(String operation) => withHistoryContext(() {
    final edits = activities(
      operation: operation,
    ).where((e) => e.textEdit).toList();
    if (edits.isEmpty ||
        edits.map((e) => (e.taskId, e.originalDate)).toSet().length != 1) {
      throw _unavailable;
    }
    final previews = <HistoryPreview>[];
    for (final edit in edits) {
      final p = previewHistory(edit.id);
      if (p._head != edit.id || p.current != p.event.after) throw _changed;
      previews.add(p);
    }
    return _applyHistory(previews);
  }, undoOf: operation);

  Task _applyHistory(List<HistoryPreview> previews) {
    final e = previews.first.event;
    final base = _historyTarget(e);
    var title = base.title, note = base.note;
    final items = base.checklistItems.toList();
    for (final p in previews) {
      if (p.target == p.current) continue;
      if (p.event.kind != 'note' &&
          (p.target.trim().isEmpty || p.target.trim() != p.target)) {
        throw _unavailable;
      }
      switch (p.event.kind) {
        case 'title':
          title = p.target;
        case 'note':
          note = p.target;
        case 'itemTitle':
          final i = items.indexWhere((item) => item.id == p.event.itemId);
          if (i < 0) throw _unavailable;
          items[i] = items[i].copyWith(title: p.target);
        default:
          throw _unavailable;
      }
    }
    if (previews.every((p) => p.current == p.target)) {
      return _requireTask(base.id);
    }
    if (e.originalDate == null) {
      return saveTask(
        base.copyWith(title: title, note: note, checklistItems: items),
      );
    }
    final series = _requireTask(base.id);
    return setOccurrenceOverride(base.id, e.originalDate!, {
      if (title != base.title) 'title': title == series.title ? null : title,
      if (note != base.note) 'note': note == series.note ? null : note,
      if (previews.any((p) => p.event.kind == 'itemTitle'))
        'checklistItems': [
          for (final item in items)
            {
              'id': item.id,
              'title': item.title,
              'completed': item.completed,
              'sortOrder': item.sortOrder,
            },
        ],
    });
  }
}

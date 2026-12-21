// Task organization commands move, schedule and rank rows without bypassing the task mutation path.
// Shares the repository connection, clock, and transaction owner.
// Public calls still enter through TaskRepository; do not fork a second write path.
part of 'task_repository.dart';

extension _TaskTaskOrganization on TaskRepository {
  Task _implSetPinned(String id, bool pinned) {
    final task = _requireTask(id);
    return saveTask(task.copyWith(pinned: pinned, updatedAt: _clock().toUtc()));
  }

  int _implMoveTasksToProject(Iterable<TaskTarget> targets, String projectId) {
    if (projectId != 'inbox') {
      final exists = _db.select(
        'SELECT 1 FROM projects WHERE id = ? AND archived = 0',
        [projectId],
      );
      if (exists.isEmpty) {
        throw const TaskValidationException('所选清单不存在或已归档');
      }
    }
    final unique = <String, TaskTarget>{};
    for (final target in targets) {
      unique['${target.id}|${target.occurrenceDate ?? ''}'] = target;
    }
    if (unique.isEmpty) return 0;
    return _database.transaction(() {
      var changed = 0;
      // Destination tags are matched by exact active ID like Android's
      // taskTagsForProject; legacy names can collide across projects and must
      // not keep a source tag alive as if it belonged to the destination.
      final allowedTagIds = {
        for (final tag in listTags(projectId: projectId))
          if (!tag.deleted) tag.id,
      };
      final allowedColumns = _allowedBoardColumnIds(projectId);
      List<String> filterLabels(Iterable<String> labels) =>
          labels.where(allowedTagIds.contains).toList(growable: false);

      Map<String, dynamic> sanitizeInheritedOverrides(Task task) {
        final rawConfig = task.repeatConfig;
        if (rawConfig.isEmpty) return rawConfig;
        final config = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(rawConfig)) as Map,
        );
        final rawInstances = config['instances'];
        if (rawInstances is! Map) return config;
        final instances = Map<String, dynamic>.from(
          jsonDecode(jsonEncode(rawInstances)) as Map,
        );
        for (final date in instances.keys.toList(growable: false)) {
          final rawState = instances[date];
          if (rawState is! Map) continue;
          final state = Map<String, dynamic>.from(rawState);
          if (state.containsKey('projectId')) continue;
          for (final key in const ['tagIds', 'tagNames']) {
            final rawTags = state[key];
            if (rawTags is List) {
              state[key] = filterLabels(rawTags.whereType<String>());
            }
          }
          final kanban = state['kanbanStatus'];
          if (state.containsKey('kanbanStatus') && kanban == null) {
            // Android sync stores explicit clear as JSON null, which Dart's
            // projector would inherit from the series; persist the explicit
            // empty-string clear only on inherited instances moved with it.
            state['kanbanStatus'] = '';
          } else if (kanban is String &&
              kanban.isNotEmpty &&
              !allowedColumns.contains(kanban)) {
            // Empty string is Dart's explicit clear; deleting the key would
            // inherit the moved series column instead of clearing it.
            state['kanbanStatus'] = '';
          }
          if (state.isEmpty) {
            instances.remove(date);
          } else {
            instances[date] = state;
          }
        }
        if (instances.isEmpty) {
          config.remove('instances');
        } else {
          config['instances'] = instances;
        }
        return config;
      }

      for (final target in unique.values) {
        final current = findById(target.id);
        if (current == null || current.deleted || current.purged) continue;
        final occurrence = target.occurrenceDate;
        if (occurrence != null && occurrence.isNotEmpty) {
          final originalDate = parseIsoDate(occurrence);
          if (originalDate == null) continue;
          final effective = RecurrenceProjector.occurrenceAt(
            current,
            originalDate,
          );
          if (effective == null) continue;
          if (effective.projectId == projectId) continue;
          final rawOverride = _occurrenceOverride(current, occurrence);
          final rawKanban = rawOverride['kanbanStatus'];
          // Android sync stores explicit clear as JSON null, which Dart's
          // projector would inherit from the series; map a stored null only on
          // the moved instance to the explicit empty-string clear. Projection
          // also collapses terminal columns into status and blanks
          // kanbanColumnId, so reuse the stored string to keep abandonment or
          // completion from being cleared.
          final effectiveKanban =
              rawOverride.containsKey('kanbanStatus') && rawKanban == null
              ? ''
              : rawKanban is String
              ? rawKanban
              : effective.status == TaskStatus.cancelled
              ? 'abandoned'
              : effective.kanbanColumnId;
          final nextKanban = allowedColumns.contains(effectiveKanban)
              ? effectiveKanban
              : '';
          setOccurrenceOverride(target.id, occurrence, {
            'projectId': projectId,
            'tagIds': filterLabels(effective.labels),
            'kanbanStatus': nextKanban,
          });
        } else {
          if (current.projectId == projectId) continue;
          // Only columns defined by the destination board stay valid; stale
          // source columns fall back to the unassigned todo lane.
          _saveTask(
            current.copyWith(
              projectId: projectId,
              labels: filterLabels(current.labels),
              kanbanColumnId: allowedColumns.contains(current.kanbanColumnId)
                  ? current.kanbanColumnId
                  : '',
              sortOrder: 0,
              repeatConfig: sanitizeInheritedOverrides(current),
              updatedAt: _clock().toUtc(),
            ),
          );
        }
        changed++;
      }
      return changed;
    });
  }

  Set<String> _allowedBoardColumnIds(String projectId) {
    final columns = <String>{};
    final documents = listOrganizerDocuments('boardColumns');
    final document = documents
        .where((item) => item.id == projectId)
        .firstOrNull;
    final raw = document?.data['columns'];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map && item['id'] is String) {
          final id = item['id'] as String;
          if (id.isNotEmpty) columns.add(id);
        }
      }
    }
    if (columns.isEmpty) {
      columns.addAll(const ['doing', 'short_term', 'long_term']);
    }
    columns.addAll(const ['completed', 'abandoned']);
    return columns;
  }

  int _implRescheduleTasks(
    Iterable<TaskRescheduleTarget> targets,
    DateTime date,
  ) {
    return rescheduleTasksWithUndo(targets, date).changed;
  }

  ({int changed, List<TaskScheduleUndo> undo}) _implRescheduleTasksWithUndo(
    Iterable<TaskRescheduleTarget> targets,
    DateTime date,
  ) {
    final target = dateOnly(date);
    final targetIso = isoDate(target);
    final unique = <String, TaskRescheduleTarget>{};
    for (final item in targets) {
      unique['${item.id}|${item.occurrenceDate ?? ''}'] = item;
    }
    if (unique.isEmpty) return (changed: 0, undo: const []);
    return _database.transaction(() {
      var changed = 0;
      final undo = <TaskScheduleUndo>[];
      for (final item in unique.values) {
        final current = findById(item.id);
        if (current == null || current.deleted || current.purged) continue;
        final occurrence = item.occurrenceDate;
        if (occurrence != null && occurrence.isNotEmpty) {
          final originalDate = parseIsoDate(occurrence);
          if (originalDate == null) continue;
          final effective = RecurrenceProjector.occurrenceAt(
            current,
            originalDate,
          );
          if (effective == null) continue;
          final currentStartRaw = effective.dueDate ?? effective.endDate;
          final currentStart = currentStartRaw == null
              ? null
              : dateOnly(currentStartRaw);
          if (currentStart != null && currentStart == target) continue;
          final shiftDays = currentStart == null
              ? 0
              : calendarDayDifference(currentStart, target);
          var nextEnd = effective.endDate == null
              ? null
              : addCalendarDays(dateOnly(effective.endDate!), shiftDays);
          if (nextEnd != null && nextEnd.isBefore(target)) nextEnd = target;
          final rawState = _occurrenceOverride(current, occurrence);
          final beforeDate = rawState['date'];
          final beforeEnd = rawState['endDate'];
          // Null removes a key in setOccurrenceOverride. Omitting endDate when
          // the instance has no end (explicitly cleared or series has none)
          // keeps an explicit clear override from re-inheriting the series
          // end date while leaving an inherited absence untouched.
          final patch = <String, Object?>{'date': targetIso};
          if (nextEnd != null) patch['endDate'] = isoDate(nextEnd);
          final updated = setOccurrenceOverride(item.id, occurrence, patch);
          undo.add(
            TaskScheduleUndo(
              taskId: item.id,
              occurrenceDate: occurrence,
              dueTimeMinutes: effective.dueTimeMinutes,
              endTimeMinutes: effective.endTimeMinutes,
              hadDateOverride: rawState.containsKey('date'),
              originalDateOverride: beforeDate,
              hadEndDateOverride: rawState.containsKey('endDate'),
              originalEndDateOverride: beforeEnd,
              originalOccurrenceOverride: _scheduleOverrideSnapshot(rawState),
              afterOrganizationSignature: _organizationSignature(updated),
            ),
          );
        } else {
          final currentStart = current.dueDate ?? current.endDate;
          if (currentStart != null && isoDate(currentStart) == targetIso) {
            continue;
          }
          final start = currentStart == null ? null : dateOnly(currentStart);
          final shiftDays = start == null
              ? 0
              : calendarDayDifference(start, target);
          var nextEnd = current.endDate == null
              ? null
              : addCalendarDays(dateOnly(current.endDate!), shiftDays);
          if (nextEnd != null && nextEnd.isBefore(target)) nextEnd = target;
          final beforeDue = current.dueDate;
          final beforeEnd = current.endDate;
          final updated = _saveTask(
            current.copyWith(
              dueDate: target,
              endDate: nextEnd,
              updatedAt: _clock().toUtc(),
            ),
          );
          undo.add(
            TaskScheduleUndo(
              taskId: item.id,
              dueDate: beforeDue,
              dueTimeMinutes: current.dueTimeMinutes,
              endDate: beforeEnd,
              endTimeMinutes: current.endTimeMinutes,
              afterOrganizationSignature: _organizationSignature(updated),
            ),
          );
        }
        changed++;
      }
      return (changed: changed, undo: undo);
    });
  }

  int _implUndoTaskSchedule(List<TaskScheduleUndo> undo) {
    if (undo.isEmpty) return 0;
    var restored = 0;
    _database.transaction(() {
      for (final entry in undo.reversed) {
        final current = findById(entry.taskId);
        if (current == null || current.deleted || current.purged) continue;
        if (_organizationSignature(current) !=
            entry.afterOrganizationSignature) {
          continue;
        }
        final occurrence = entry.occurrenceDate;
        if (occurrence != null && occurrence.isNotEmpty) {
          if (!current.repeats) continue;
          final original = entry.originalOccurrenceOverride;
          final patch = <String, Object?>{
            for (final key in _scheduleOverrideFields)
              key: original == null
                  ? (key == 'date'
                        ? (entry.hadDateOverride
                              ? entry.originalDateOverride
                              : null)
                        : key == 'endDate'
                        ? (entry.hadEndDateOverride
                              ? entry.originalEndDateOverride
                              : null)
                        : null)
                  : original[key],
          };
          // Snapshot fields that explicitly stored null (for example Android's
          // cleared endDate) must stay null instead of being treated as delete
          // commands and reverting to the series value.
          _writeOccurrenceOverride(
            current.id,
            occurrence,
            patch,
            preserveNullKeys: {
              if (original != null)
                for (final key in _scheduleOverrideFields)
                  if (original.containsKey(key) && original[key] == null) key,
            },
          );
        } else {
          _saveTask(
            current.copyWith(
              dueDate: entry.dueDate,
              dueTimeMinutes: entry.dueTimeMinutes,
              endDate: entry.endDate,
              endTimeMinutes: entry.endTimeMinutes,
              updatedAt: _clock().toUtc(),
            ),
          );
        }
        restored++;
      }
    });
    return restored;
  }

  Map<String, dynamic> _occurrenceOverride(Task task, String occurrenceDate) {
    final instances = task.repeatConfig['instances'];
    if (instances is! Map) return const {};
    final raw = instances[occurrenceDate];
    return raw is Map ? Map<String, dynamic>.from(raw) : const {};
  }

  void _implReorderTasks(Iterable<String> orderedIds) {
    final ids = <String>[];
    for (final id in orderedIds) {
      if (id.isNotEmpty && !ids.contains(id)) ids.add(id);
    }
    if (ids.isEmpty) return;
    _database.transaction(() {
      final first = _requireTask(ids.first);
      if (first.deleted || first.purged) {
        throw const TaskValidationException('不能在已删除任务之间排序');
      }
      final group = manualTaskGroup(first);
      for (final id in ids) {
        final task = _requireTask(id);
        if (task.deleted || task.purged) {
          throw const TaskValidationException('不能在已删除任务之间排序');
        }
        if (task.projectId != first.projectId) {
          throw const TaskValidationException('只能在同一个清单内排序');
        }
        if (manualTaskGroup(task) != group) {
          throw const TaskValidationException('不能跨越手动排序分组排序');
        }
      }
      var order = QhControlPolicy.stateManualGap;
      for (final id in ids) {
        final task = findById(id);
        if (task == null) continue;
        _saveTask(task.copyWith(sortOrder: order, updatedAt: _clock().toUtc()));
        order += QhControlPolicy.stateManualGap;
      }
    });
  }

  Task _implMoveTaskRelative(
    String taskId,
    String targetId, {
    required bool before,
  }) {
    return _database.transaction(() {
      final moved = _requireTask(taskId);
      if (taskId == targetId) return moved;
      final target = _requireTask(targetId);
      if (moved.deleted || moved.purged || target.deleted || target.purged) {
        throw const TaskValidationException('不能在已删除任务之间排序');
      }
      if (moved.projectId != target.projectId) {
        throw const TaskValidationException('只能在同一个清单内排序');
      }
      if (manualTaskGroup(moved) != manualTaskGroup(target)) {
        throw const TaskValidationException('任务分组已变化，请重新拖动');
      }
      final changes = _planManualMove(
        siblings: _manualSiblings(moved),
        taskId: taskId,
        anchorId: targetId,
        before: before,
      );
      for (final change in changes) {
        _saveTask(change.task.copyWith(sortOrder: change.order));
      }
      return findById(moved.id) ?? moved;
    });
  }

  List<({Task task, int order})> _planManualMove({
    required List<Task> siblings,
    required String taskId,
    required String anchorId,
    required bool before,
  }) {
    final movedIndex = siblings.indexWhere((task) => task.id == taskId);
    if (movedIndex < 0) {
      throw const TaskValidationException('任务分组已变化，请重新拖动');
    }
    if (taskId == anchorId) return const [];
    final moved = siblings[movedIndex];
    final ordered = [...siblings]..removeAt(movedIndex);
    final anchorIndex = ordered.indexWhere((task) => task.id == anchorId);
    if (anchorIndex < 0) {
      throw const TaskValidationException('任务分组已变化，请重新拖动');
    }
    final insertion = before ? anchorIndex : anchorIndex + 1;
    ordered.insert(insertion, moved);
    var unchanged = true;
    for (var index = 0; index < ordered.length; index++) {
      if (ordered[index].id != siblings[index].id) {
        unchanged = false;
        break;
      }
    }
    if (unchanged) return const [];
    final position = _rankBetween(
      insertion > 0 ? ordered[insertion - 1] : null,
      insertion + 1 < ordered.length ? ordered[insertion + 1] : null,
    );
    if (position != null) {
      return moved.sortOrder == position
          ? const []
          : [(task: moved, order: position)];
    }
    final changes = <({Task task, int order})>[];
    for (var index = 0; index < ordered.length; index++) {
      final order = (index + 1) * QhControlPolicy.stateManualGap;
      if (order > _maxTaskSortOrder) {
        throw const TaskValidationException('任务数量超出手动排序范围');
      }
      final task = ordered[index];
      if (task.sortOrder != order) changes.add((task: task, order: order));
    }
    return changes;
  }

  void _implReorderTaskGroup(Iterable<String> orderedIds) {
    final ids = <String>[];
    for (final id in orderedIds) {
      if (id.isNotEmpty && !ids.contains(id)) ids.add(id);
    }
    if (ids.length < 2) return;
    _database.transaction(() {
      final first = _requireTask(ids.first);
      if (first.deleted || first.purged) {
        throw const TaskValidationException('不能在已删除任务之间排序');
      }
      final group = manualTaskGroup(first);
      for (final id in ids) {
        final task = _requireTask(id);
        if (task.deleted || task.purged) {
          throw const TaskValidationException('不能在已删除任务之间排序');
        }
        if (task.projectId != first.projectId) {
          throw const TaskValidationException('只能在同一个清单内排序');
        }
        if (manualTaskGroup(task) != group) {
          throw const TaskValidationException('不能跨越手动排序分组排序');
        }
      }
      final currentIds = _manualSiblings(
        first,
      ).map((task) => task.id).toList(growable: false);
      if (!ids.every(currentIds.contains)) {
        throw const TaskValidationException('排序任务已发生变化，请重试');
      }
      for (var index = ids.length - 2; index >= 0; index--) {
        final leftId = ids[index];
        final rightId = ids[index + 1];
        final current = _manualSiblings(
          first,
        ).map((task) => task.id).toList(growable: false);
        final leftIndex = current.indexOf(leftId);
        final rightIndex = current.indexOf(rightId);
        if (leftIndex < 0 || rightIndex < 0) {
          throw const TaskValidationException('排序任务已发生变化，请重试');
        }
        if (leftIndex > rightIndex) {
          moveTaskRelative(leftId, rightId, before: true);
        }
      }
    });
  }

  List<Task> _manualSiblings(Task seed) {
    final rows = _db.select(
      'SELECT * FROM tasks WHERE deleted_at IS NULL AND purged_at IS NULL '
      'AND project_id = ?',
      [seed.projectId],
    );
    final group = manualTaskGroup(seed);
    final tasks = _withRelations(
      rows,
    ).where((task) => manualTaskGroup(task) == group).toList();
    tasks.sort(compareManualSiblings);
    return tasks;
  }

  int? _rankBetween(Task? previous, Task? next) {
    if (previous != null && previous.sortOrder == 0) return null;
    final previousOrder = previous?.sortOrder ?? 0;
    final lower = previousOrder < 0 ? 0 : previousOrder;
    final nextOrder = next?.sortOrder;
    final upper = nextOrder == null || nextOrder == 0 ? null : nextOrder;
    if (upper == null) {
      final candidate = lower + QhControlPolicy.stateManualGap;
      final capped = candidate > _maxTaskSortOrder
          ? _maxTaskSortOrder
          : candidate;
      return capped > lower ? capped : null;
    }
    final candidate = lower + (upper - lower) ~/ 2;
    return candidate > lower && candidate < upper ? candidate : null;
  }
}

const int _maxTaskSortOrder = 9007199254740991;

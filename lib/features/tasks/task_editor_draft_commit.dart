// Draft prompt controls, label resolution and conflict-checked task saves.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_editor_sheet.dart';

extension _TaskEditorDraftCommit on _TaskEditorSheetState {
  Future<String?> _promptText({
    required String title,
    required String hint,
  }) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _addLabel() async {
    final value = await _promptText(title: '添加标签', hint: '标签名称');
    if (value == null || value.isEmpty) return;
    if (_labels.any((label) => label.toLowerCase() == value.toLowerCase())) {
      return;
    }
    _updateState(() {
      _labels = [..._labels, value];
      _dirty = true;
    });
  }

  List<String> _persistedLabels() {
    final organizer = ref.read(organizerControllerProvider);
    final tags = organizer.tags
        .where((tag) => tag.projectId == _projectId && !tag.deleted)
        .toList();
    final notifier = ref.read(organizerControllerProvider.notifier);
    final result = <String>[];
    for (final raw in _labels) {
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
        final known = ref
            .read(taskRepositoryProvider)
            .findOrganizerDocument('tag', value, includeDeleted: true);
        if (known == null && !result.contains(value)) result.add(value);
        continue;
      }
      if (tag == null && !widget.fromReview) {
        tag = notifier.saveTag(projectId: _projectId, name: value);
        tags.add(tag);
      }
      if (!result.any((item) => item.toLowerCase() == value.toLowerCase())) {
        result.add(value);
      }
    }
    return result;
  }

  void _save() async {
    final verify = widget.authorizeCopy;
    if (verify != null) {
      if (_verifyingCopy) return;
      _verifyingCopy = true;
      final allowed = await verify();
      _verifyingCopy = false;
      if (!mounted) return;
      if (!allowed || widget.reviewActive?.call() == false) {
        Navigator.of(context).pop();
        return;
      }
    }
    final task = _task;
    if (widget.reviewActive?.call() == false) {
      _updateState(() => _error = '任务或工作区已变化，请重新打开');
      return;
    }
    if (widget.taskId != null && task == null) {
      _updateState(() => _error = '任务已移除，当前修改尚未保存');
      return;
    }
    if (_titleController.text.trim().isEmpty) {
      _updateState(() => _error = '任务标题不能为空');
      return;
    }
    if (_dueDate != null &&
        (_repeatUntil?.isBefore(_dueDate!) ?? false) &&
        (_openedTask == null ||
            !_TaskEditorSheetState._sameDate(_dueDate, _openedTask?.dueDate) ||
            _repeatEdited(_openedTask!))) {
      _updateState(() => _error = '重复结束日期不能早于任务日期');
      return;
    }
    try {
      final repeatConfig = _resolvedRepeatConfig();
      final desktop = widget.desktopInput;
      final persistedLabels = desktop == null ? _persistedLabels() : _labels;
      if (task == null) {
        final dueDate =
            _dueDate ??
            (_repeatKind == TaskRepeatKind.none
                ? null
                : dateOnly(DateTime.now()));
        final newDraft = TaskDraft(
          timezone: widget.initialDraft?.timezone,
          scheduleReminderEnabled: _scheduleAlarm,
          title: _titleController.text,
          note: _noteController.text,
          projectId: _projectId,
          categoryId: _categoryId,
          parentId: _parentId,
          priority: _priority,
          pinned: _pinned,
          dueDate: dueDate,
          dueTimeMinutes: _dueTimeMinutes,
          endDate: _endDate,
          endTimeMinutes: _endTimeMinutes,
          deadlineDate: _deadlineDate,
          kanbanColumnId: _kanbanColumnId,
          labels: persistedLabels,
          checklistItems: _checklist,
          checkedAt: Map.of(_checkedAt),
          reminders: _reminders,
          url: _originalUrl,
          repeatKind: _repeatKind,
          repeatInterval: _repeatInterval,
          repeatConfig: repeatConfig,
          repeatUntil:
              _repeatKind != TaskRepeatKind.none && _repeatEndType == 'date'
              ? _repeatUntil ?? dueDate
              : null,
        );
        if (desktop == null) {
          final created = ref
              .read(taskControllerProvider.notifier)
              .createTask(newDraft);
          widget.onCopied?.call(created);
        } else {
          desktop.submit(ref, newDraft);
        }
        Navigator.of(context).pop(true);
        return;
      }
      final updateStatus = widget.occurrenceDate == null;
      if (!updateStatus) {
        ref
            .read(taskControllerProvider.notifier)
            .saveTask(
              task.copyWith(
                title: _titleController.text,
                note: _noteController.text,
                url: _originalUrl,
                projectId: _projectId,
                categoryId: _categoryId,
                parentId: _parentId,
                priority: _priority,
                pinned: _pinned,
                dueDate: _dueDate,
                dueTimeMinutes: _dueTimeMinutes,
                endDate: _endDate,
                endTimeMinutes: _endTimeMinutes,
                deadlineDate: _deadlineDate,
                kanbanColumnId: _kanbanColumnId,
                labels: persistedLabels,
                checklistItems: _checklist,
                scheduleReminderEnabled: _scheduleAlarm,
                reminders: _reminders,
                repeatKind: _repeatKind,
                repeatInterval: _repeatInterval,
                repeatUntil:
                    _repeatKind != TaskRepeatKind.none &&
                        _repeatEndType == 'date'
                    ? _repeatUntil ?? _dueDate
                    : null,
                repeatConfig: repeatConfig,
                status: task.status,
                completedAt: task.completedAt,
                updatedAt: DateTime.now(),
              ),
            );
        Navigator.of(context).pop(true);
        return;
      }
      final opened = _openedTask ?? task;
      final draftRepeatUntil =
          _repeatKind != TaskRepeatKind.none && _repeatEndType == 'date'
          ? _repeatUntil ?? _dueDate
          : null;
      final now = DateTime.now().toUtc();
      final draft = task.copyWith(
        title: _titleController.text.trim(),
        note: _noteController.text,
        url: _originalUrl,
        projectId: _projectId,
        categoryId: _categoryId,
        parentId: _parentId,
        priority: _priority,
        pinned: _pinned,
        dueDate: _dueDate,
        dueTimeMinutes: _dueTimeMinutes,
        endDate: _endDate,
        endTimeMinutes: _endTimeMinutes,
        deadlineDate: _deadlineDate,
        kanbanColumnId: _kanbanColumnId == 'abandoned' ? '' : _kanbanColumnId,
        labels: persistedLabels,
        checklistItems: _checklist,
        scheduleReminderEnabled: _scheduleAlarm,
        reminders: _reminders,
        repeatKind: _repeatKind,
        repeatInterval: _repeatInterval,
        repeatUntil: draftRepeatUntil,
        repeatConfig: repeatConfig,
        status: _completed
            ? TaskStatus.completed
            : _kanbanColumnId == 'abandoned'
            ? TaskStatus.cancelled
            : TaskStatus.open,
        completedAt: _completed ? task.completedAt ?? now : null,
        updatedAt: now,
      );
      final repo = ref.read(taskRepositoryProvider);
      if (widget.fromReview) {
        repo.withHistoryContext(
          () => repo.saveReviewedTask(
            opened,
            draft,
            repeatEdited: _repeatEdited(opened),
            original: widget.reviewOriginal,
          ),
          checkedAt: _checkedAt,
        );
        final operation = repo.lastTextOperation(task.id);
        ref.read(taskControllerProvider.notifier).refresh();
        ref.read(organizerControllerProvider.notifier).refresh();
        showTextUndo(context, ref, operation);
        Navigator.of(context).pop(true);
        return;
      }
      final saved = repo.withHistoryContext(() {
        final latest = repo.findById(task.id, includeDeleted: false);
        if (latest == null) {
          throw const TaskValidationException('任务已移除，当前修改尚未保存');
        }
        final merged = mergeTaskEditorChanges(
          opened: opened,
          draft: draft,
          latest: latest,
          repeatEdited: _repeatEdited(opened),
          now: now,
        );
        if (taskEditorContentEquals(merged, latest)) return null;
        return repo.saveTask(merged);
      }, checkedAt: _checkedAt);
      if (saved != null) {
        final operation = repo.lastTextOperation(saved.id);
        ref.read(taskControllerProvider.notifier).refresh();
        showTextUndo(context, ref, operation);
      }
      Navigator.of(context).pop(true);
    } on Exception catch (error) {
      _updateState(() => _error = error.toString());
    }
  }
}

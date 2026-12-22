// Task advanced properties layout and control wiring.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_editor_sheet.dart';

extension _TaskEditorAdvancedView on _TaskEditorSheetState {
  Widget _buildAdvancedView(BuildContext context) {
    final palette = QhPalette.of(context);
    final state = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final task = _task ?? _openedTask;
    final media = MediaQuery.of(context);
    final height = media.size.height;
    final viewInsets = media.viewInsets;
    final fullHeight = widget.taskId != null;
    final statusTop =
        (ModalRoute.of(context) as _TaskDetailRoute?)?.statusTop ?? 0.0;
    final topGap = fullHeight ? 0.0 : height * 0.06;
    final topPadding = math.max(0.0, statusTop - topGap);
    if (widget.taskId != null && task == null) {
      return const SizedBox.shrink();
    }
    final instanceEntries = _repeatKind == TaskRepeatKind.none
        ? <(String, Map<String, dynamic>)>[]
        : _instanceEntries;
    final projectOptions =
        state.projects.any((project) => project.id == _projectId)
        ? state.projects
        : [state.project(_projectId), ...state.projects];
    final projectTags = organizer.tags
        .where((tag) => tag.projectId == _projectId && !tag.deleted)
        .toList(growable: false);
    final tagNames = {for (final tag in projectTags) tag.id: tag.name};
    return Padding(
      padding: EdgeInsets.only(
        left: media.padding.left,
        right: media.padding.right,
      ),
      child: AnimatedPadding(
        duration: const Duration(milliseconds: QhMotionMs.quickMs),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: SizedBox(
          height: fullHeight ? height : height * 0.94,
          child: PopScope(
            canPop: !_dirty && !_showAdvanced,
            onPopInvokedWithResult: (didPop, result) async {
              if (didPop) return;
              if (_showAdvanced) {
                _updateState(() => _showAdvanced = false);
                return;
              }
              final shouldPop = await _handleBack();
              if (shouldPop && context.mounted) Navigator.of(context).pop();
            },
            child: Material(
              color: palette.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(QhRadii.sheet),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: EdgeInsets.only(top: topPadding),
                child: SafeArea(
                  top: false,
                  left: false,
                  right: false,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          QhSpacing.xs,
                          QhSpacing.xs,
                          QhSpacing.xs,
                          0,
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: '返回编辑',
                              onPressed: () =>
                                  _updateState(() => _showAdvanced = false),
                              icon: const Icon(Symbols.arrow_back_rounded),
                            ),
                            Expanded(
                              child: Text(
                                widget.occurrenceDate != null
                                    ? '本次任务属性'
                                    : '任务属性',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            TextButton(
                              onPressed: _save,
                              child: const Text('保存'),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(
                            QhSpacing.md,
                            QhSpacing.xs,
                            QhSpacing.md,
                            QhSpacing.xxl,
                          ),
                          children: [
                            if (widget.occurrenceDate != null) ...[
                              Container(
                                padding: const EdgeInsets.all(QhSpacing.sm),
                                decoration: BoxDecoration(
                                  color: palette.primarySoft,
                                  borderRadius: BorderRadius.circular(
                                    QhRadii.md,
                                  ),
                                ),
                                child: Text(
                                  '正在编辑整个重复系列；本次实例日期为 '
                                  '${widget.occurrenceDate}。',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(color: palette.primary),
                                ),
                              ),
                              const SizedBox(height: QhSpacing.sm),
                            ],
                            _FieldLabel(
                              title: '安排',
                              icon: Symbols.event_note_rounded,
                            ),
                            const SizedBox(height: QhSpacing.xs),
                            Wrap(
                              spacing: QhSpacing.xs,
                              runSpacing: QhSpacing.xs,
                              children: [
                                _DateAction(
                                  icon: Symbols.calendar_today_rounded,
                                  label: _dueDate == null
                                      ? '设置日期'
                                      : taskDateLabel(
                                          _dueDate!,
                                          DateTime.now(),
                                        ),
                                  onTap: _pickDate,
                                ),
                                _DateAction(
                                  icon: Symbols.schedule_rounded,
                                  label: _dueTimeMinutes == null
                                      ? '设置时间'
                                      : formatWallTime(_dueTimeMinutes!),
                                  onTap:
                                      _dueTimeMinutes == null &&
                                          _dueDate == null
                                      ? () async {
                                          await _pickDate();
                                          if (_dueDate != null) {
                                            await _pickTime();
                                          }
                                        }
                                      : _pickTime,
                                ),
                                _DateAction(
                                  icon: Symbols.event_rounded,
                                  label: _endDate == null
                                      ? '结束日期'
                                      : '结束 ${taskDateLabel(_endDate!, DateTime.now())}',
                                  onTap: _pickEndDate,
                                ),
                                _DateAction(
                                  icon: Symbols.schedule_rounded,
                                  label: _endTimeMinutes == null
                                      ? '结束时间'
                                      : formatWallTime(_endTimeMinutes!),
                                  onTap: _pickEndTime,
                                ),
                                if (_endDate != null || _endTimeMinutes != null)
                                  ActionChip(
                                    avatar: const Icon(
                                      Symbols.close_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('清除结束'),
                                    onPressed: () {
                                      _updateState(() {
                                        _endDate = null;
                                        _endTimeMinutes = null;
                                        _dirty = true;
                                      });
                                    },
                                  ),
                                _DateAction(
                                  icon: Symbols.flag_rounded,
                                  label: _deadlineDate == null
                                      ? '截止日'
                                      : '截止 ${taskDateLabel(_deadlineDate!, DateTime.now())}',
                                  onTap: _pickDeadlineDate,
                                ),
                                if (_deadlineDate != null)
                                  ActionChip(
                                    avatar: const Icon(
                                      Symbols.close_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('清除截止日'),
                                    onPressed: () {
                                      _updateState(() {
                                        _deadlineDate = null;
                                        _dirty = true;
                                      });
                                    },
                                  ),
                                if (_dueDate != null || _dueTimeMinutes != null)
                                  ActionChip(
                                    avatar: const Icon(
                                      Symbols.close_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('清除'),
                                    onPressed: () {
                                      _updateState(() {
                                        _dueDate = null;
                                        _dueTimeMinutes = null;
                                        _endDate = null;
                                        _endTimeMinutes = null;
                                        _dirty = true;
                                      });
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: QhSpacing.lg),
                            _FieldLabel(
                              title: '提醒',
                              icon: Symbols.notifications_rounded,
                            ),
                            const SizedBox(height: QhSpacing.xs),
                            Wrap(
                              spacing: QhSpacing.xs,
                              runSpacing: QhSpacing.xs,
                              children: [
                                for (
                                  var index = 0;
                                  index < _reminders.length;
                                  index++
                                )
                                  InputChip(
                                    avatar: const Icon(
                                      Symbols.alarm_rounded,
                                      size: 18,
                                    ),
                                    label: Text(
                                      formatWallTime(
                                        _reminders[index].minuteOfDay,
                                      ),
                                    ),
                                    onDeleted: () {
                                      _updateState(() {
                                        _reminders = [
                                          ..._reminders.sublist(0, index),
                                          ..._reminders.sublist(index + 1),
                                        ];
                                        _dirty = true;
                                      });
                                    },
                                  ),
                                ActionChip(
                                  avatar: const Icon(
                                    Symbols.add_alarm_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('添加提醒'),
                                  onPressed: _addReminder,
                                ),
                              ],
                            ),
                            if (_dueDate == null)
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: QhSpacing.xs,
                                ),
                                child: Text(
                                  '提醒需要任务日期；设置日期后才会登记到系统。',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: QhPalette.of(
                                          context,
                                        ).mutedStrong,
                                      ),
                                ),
                              ),
                            ..._advancedRepeatFields(
                              context,
                              palette,
                              instanceEntries,
                            ),
                            const SizedBox(height: QhSpacing.lg),
                            _FieldLabel(
                              title: '优先级',
                              icon: Symbols.flag_rounded,
                            ),
                            const SizedBox(height: QhSpacing.xs),
                            Wrap(
                              spacing: QhSpacing.xs,
                              runSpacing: QhSpacing.xs,
                              children: TaskPriority.values
                                  .map(
                                    (priority) => ChoiceChip(
                                      label: Text(priority.label),
                                      selected: _priority == priority,
                                      onSelected: (_) {
                                        _updateState(() {
                                          _priority = priority;
                                          _dirty = true;
                                        });
                                      },
                                    ),
                                  )
                                  .toList(growable: false),
                            ),
                            const SizedBox(height: QhSpacing.lg),
                            _FieldLabel(
                              title: '分类',
                              icon: Symbols.sell_rounded,
                            ),
                            const SizedBox(height: QhSpacing.xs),
                            Wrap(
                              spacing: QhSpacing.xs,
                              runSpacing: QhSpacing.xs,
                              children: state.categories
                                  .map(
                                    (category) => ChoiceChip(
                                      avatar: Text(category.icon),
                                      label: Text(category.name),
                                      selected: _categoryId == category.id,
                                      onSelected: (_) {
                                        _updateState(() {
                                          _categoryId = category.id;
                                          _dirty = true;
                                        });
                                      },
                                    ),
                                  )
                                  .toList(growable: false),
                            ),
                            _EditorParentField(
                              tasks: state.tasks,
                              taskId: widget.taskId,
                              parentId: _parentId,
                              onChanged: (value) => _updateState(() {
                                _parentId = value;
                                _dirty = true;
                              }),
                            ),
                            const SizedBox(height: QhSpacing.lg),
                            _FieldLabel(
                              title: '清单',
                              icon: Symbols.inbox_rounded,
                            ),
                            const SizedBox(height: QhSpacing.xs),
                            DropdownButtonFormField<String>(
                              initialValue: _projectId,
                              isExpanded: true,
                              items: projectOptions
                                  .map(
                                    (project) => DropdownMenuItem(
                                      value: project.id,
                                      child: Text(project.name),
                                    ),
                                  )
                                  .toList(growable: false),
                              onChanged: (value) {
                                if (value == null || value == _projectId) {
                                  return;
                                }
                                _changeProject(value);
                              },
                            ),
                            if (_kanbanColumnId.isNotEmpty ||
                                (_openedTask?.kanbanColumnId.isNotEmpty ??
                                    false))
                              _EditorBoardColumn(
                                columns: organizer.columnsFor(_projectId),
                                value: _kanbanColumnId,
                                onChanged: (value) => _updateState(() {
                                  _kanbanColumnId = value;
                                  _dirty = true;
                                }),
                              ),
                            const SizedBox(height: QhSpacing.lg),
                            _FieldLabel(title: '标签', icon: Symbols.tag_rounded),
                            const SizedBox(height: QhSpacing.xs),
                            Wrap(
                              spacing: QhSpacing.xs,
                              runSpacing: QhSpacing.xs,
                              children: [
                                ..._labels.map(
                                  (label) => InputChip(
                                    label: Text('#${tagNames[label] ?? label}'),
                                    onDeleted: () {
                                      _updateState(() {
                                        _labels = _labels
                                            .where((item) => item != label)
                                            .toList();
                                        _dirty = true;
                                      });
                                    },
                                  ),
                                ),
                                ActionChip(
                                  avatar: const Icon(
                                    Symbols.add_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('添加标签'),
                                  onPressed: _addLabel,
                                ),
                                for (final tag in projectTags)
                                  if (!_labels.contains(tag.id) &&
                                      !_labels.any(
                                        (label) =>
                                            label.toLowerCase() ==
                                            tag.name.toLowerCase(),
                                      ))
                                    ActionChip(
                                      avatar: Icon(
                                        Symbols.tag_rounded,
                                        size: 16,
                                        color: colorFromHex(tag.color),
                                      ),
                                      label: Text('#${tag.name}'),
                                      onPressed: () {
                                        _updateState(() {
                                          _labels = [..._labels, tag.id];
                                          _dirty = true;
                                        });
                                      },
                                    ),
                              ],
                            ),
                            const SizedBox(height: QhSpacing.lg),
                            _FieldLabel(
                              title: '子步骤',
                              icon: Symbols.checklist_rounded,
                            ),
                            const SizedBox(height: QhSpacing.xs),
                            ..._checklist.map(
                              (item) => CheckboxListTile(
                                value: item.completed,
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                title: Text(item.title),
                                secondary: IconButton(
                                  tooltip: '移除子步骤',
                                  onPressed: () {
                                    _updateState(() {
                                      _checklist = _checklist
                                          .where((value) => value.id != item.id)
                                          .toList();
                                      _dirty = true;
                                    });
                                  },
                                  icon: const Icon(
                                    Symbols.close_rounded,
                                    size: 18,
                                  ),
                                ),
                                onChanged: (value) {
                                  _updateState(() {
                                    _checklist = _checklist
                                        .map(
                                          (current) => current.id == item.id
                                              ? current.copyWith(
                                                  completed: value ?? false,
                                                  sortOrder: current.sortOrder,
                                                )
                                              : current,
                                        )
                                        .toList();
                                    _dirty = true;
                                  });
                                },
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: _addChecklistItem,
                                icon: const Icon(Symbols.add_rounded, size: 18),
                                label: const Text('添加子步骤'),
                              ),
                            ),
                            const SizedBox(height: QhSpacing.lg),
                            _FieldLabel(
                              title: '链接',
                              icon: Symbols.link_rounded,
                            ),
                            const SizedBox(height: QhSpacing.xs),
                            TextField(
                              controller: _urlController,
                              keyboardType: TextInputType.url,
                              decoration: const InputDecoration(
                                hintText: 'https://',
                              ),
                              onChanged: (_) => _markDirty(),
                            ),
                            const SizedBox(height: QhSpacing.lg),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('置顶任务'),
                              value: _pinned,
                              onChanged: (value) {
                                _updateState(() {
                                  _pinned = value;
                                  _dirty = true;
                                });
                              },
                            ),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: QhSpacing.sm,
                                ),
                                child: Text(
                                  _error!,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: palette.highRed),
                                ),
                              ),
                            if (widget.taskId != null) ...[
                              const SizedBox(height: QhSpacing.xl),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: palette.highRed,
                                  side: BorderSide(color: palette.redSoft),
                                ),
                                onPressed: widget.occurrenceDate != null
                                    ? _skipOccurrence
                                    : _delete,
                                icon: const Icon(
                                  Symbols.delete_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  widget.occurrenceDate != null
                                      ? '跳过本次'
                                      : (task?.repeats ?? false)
                                      ? '删除重复系列'
                                      : '删除任务',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

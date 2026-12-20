// Task detail header, text document and tool strip.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_editor_sheet.dart';

extension _TaskEditorDocument on _TaskEditorSheetState {
  Widget _buildDetailHeader(
    BuildContext context, {
    required Task? task,
    required List<TaskProject> projectOptions,
  }) {
    final palette = QhPalette.of(context);
    final project = projectOptions.firstWhere(
      (item) => item.id == _projectId,
      orElse: () =>
          const TaskProject(id: 'inbox', name: '收集箱', color: '#4772FA'),
    );
    final priorityColor = switch (_priority) {
      TaskPriority.high => palette.highRed,
      TaskPriority.medium => palette.amber,
      TaskPriority.low => palette.primary,
      TaskPriority.none => palette.mutedStrong,
    };
    final destructiveLabel = task?.repeats == true ? '删除重复系列' : '删除任务';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: QhSpacing.xxs),
      child: Row(
        children: [
          IconButton(
            tooltip: _mode == _DetailMode.edit ? '返回编辑' : '关闭任务详情',
            onPressed: _handleSheetBack,
            icon: Icon(Symbols.arrow_back_rounded, color: palette.mutedStrong),
          ),
          Flexible(
            child: QhMenuButton<String>(
              tooltip: '选择清单',
              padding: const EdgeInsets.symmetric(horizontal: QhSpacing.xs),
              onSelected: (value) {
                if (value == _projectId) return;
                _changeProject(value);
              },
              itemBuilder: (context) => [
                for (final item in projectOptions)
                  PopupMenuItem(
                    value: item.id,
                    child: Row(
                      children: [
                        Expanded(child: Text(item.name)),
                        if (item.id == _projectId)
                          Icon(
                            Symbols.check_rounded,
                            size: 18,
                            color: palette.primary,
                          ),
                      ],
                    ),
                  ),
              ],
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Symbols.folder_open_rounded,
                      size: 16,
                      color: palette.mutedStrong,
                    ),
                    const SizedBox(width: QhSpacing.xs),
                    Flexible(
                      child: Text(
                        project.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: QhSpacing.xxs),
                    Icon(
                      Symbols.keyboard_arrow_down_rounded,
                      size: 16,
                      color: palette.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          QhMenuButton<TaskPriority>(
            tooltip: '优先级 ${_priority.label}',
            onSelected: (value) => _updateState(() {
              _priority = value;
              _dirty = true;
            }),
            itemBuilder: (context) => [
              for (final item in TaskPriority.values)
                PopupMenuItem(
                  value: item,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          item == TaskPriority.none ? '无优先级' : item.label,
                        ),
                      ),
                      if (item == _priority)
                        Icon(
                          Symbols.check_rounded,
                          size: 18,
                          color: palette.primary,
                        ),
                    ],
                  ),
                ),
            ],
            icon: Icon(Symbols.flag_rounded, color: priorityColor),
          ),
          QhMenuButton<_EditorMoreAction>(
            tooltip: '更多设置',
            onSelected: (action) {
              if (action == _EditorMoreAction.advanced) {
                if (_mode == _DetailMode.peek) {
                  _changeDetailMode(_DetailMode.read);
                }
                _updateState(() => _showAdvanced = true);
              } else if (widget.occurrenceDate != null) {
                _skipOccurrence();
              } else {
                _delete();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: _EditorMoreAction.advanced,
                child: Text('更多属性'),
              ),
              if (task != null)
                PopupMenuItem(
                  value: _EditorMoreAction.delete,
                  child: Text(
                    destructiveLabel,
                    style: TextStyle(color: palette.highRed),
                  ),
                ),
            ],
            icon: const Icon(Symbols.more_vert_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailDocument(
    BuildContext context, {
    required Task? task,
    required Map<String, String> tagNames,
  }) {
    final palette = QhPalette.of(context);
    final editing = _mode == _DetailMode.edit;
    final titleText = _titleController.text.trim();
    final noteText = _noteController.text.trim();
    final titleField = editing
        ? TextField(
            key: const ValueKey('task-editor-title'),
            controller: _titleController,
            focusNode: _titleFocus,
            maxLines: 4,
            minLines: 1,
            style: Theme.of(context).textTheme.titleLarge,
            decoration: const InputDecoration(
              hintText: '准备做什么？',
              filled: false,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: QhSpacing.xs),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
            onChanged: (_) => _updateState(() => _dirty = true),
          )
        : InkWell(
            onTap: () => _enterEdit(title: true),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: QhSpacing.xs),
              child: Text(
                titleText.isEmpty ? '准备做什么？' : titleText,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: titleText.isEmpty ? palette.mutedStrong : palette.ink,
                ),
              ),
            ),
          );
    final noteField = editing
        ? TextField(
            key: const ValueKey('task-editor-note'),
            controller: _noteController,
            focusNode: _noteFocus,
            minLines: 2,
            maxLines: 6,
            style: Theme.of(context).textTheme.bodyLarge,
            decoration: const InputDecoration(
              hintText: '描述',
              filled: false,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: QhSpacing.xs),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
            onChanged: (_) => _updateState(() => _dirty = true),
          )
        : InkWell(
            onTap: () => _enterEdit(title: false),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: QhSpacing.xs),
              child: Text(
                noteText.isEmpty ? '添加描述' : noteText,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: noteText.isEmpty ? palette.mutedStrong : palette.ink,
                ),
              ),
            ),
          );
    final checklistRows = <Widget>[
      for (final item in _checklist)
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Checkbox(
              value: item.completed,
              onChanged: (value) => _updateState(() {
                _checklist = [
                  for (final current in _checklist)
                    current.id == item.id
                        ? current.copyWith(completed: value ?? false)
                        : current,
                ];
                _dirty = true;
              }),
            ),
            Expanded(
              child: editing
                  ? TextFormField(
                      key: ValueKey('editor-checklist-${item.id}'),
                      initialValue: item.title,
                      decoration: const InputDecoration(
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          vertical: QhSpacing.xs,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                      onChanged: (value) {
                        _updateState(() {
                          _checklist = [
                            for (final current in _checklist)
                              current.id == item.id
                                  ? current.copyWith(title: value)
                                  : current,
                          ];
                          _dirty = true;
                        });
                      },
                    )
                  : Text(
                      item.title,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: item.completed ? palette.muted : palette.ink,
                        decoration: item.completed
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
            ),
            if (editing)
              IconButton(
                tooltip: '移除待办',
                visualDensity: VisualDensity.compact,
                onPressed: () => _updateState(() {
                  _checklist = _checklist
                      .where((current) => current.id != item.id)
                      .toList();
                  _dirty = true;
                }),
                icon: Icon(
                  Symbols.close_rounded,
                  size: 18,
                  color: palette.mutedStrong,
                ),
              ),
          ],
        ),
    ];
    final tagsRow = _labels.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: QhSpacing.xs),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final label in _labels)
                  editing
                      ? InputChip(
                          label: Text('#${tagNames[label] ?? label}'),
                          selected: true,
                          showCheckmark: false,
                          backgroundColor: palette.primarySoft,
                          selectedColor: palette.primarySoft,
                          side: BorderSide.none,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(QhRadii.chip),
                          ),
                          labelStyle: Theme.of(
                            context,
                          ).textTheme.bodyMedium?.copyWith(color: palette.ink),
                          onDeleted: () => _updateState(() {
                            _labels = _labels
                                .where((item) => item != label)
                                .toList();
                            _dirty = true;
                          }),
                        )
                      : ActionChip(
                          label: Text('#${tagNames[label] ?? label}'),
                          backgroundColor: palette.primarySoft,
                          side: BorderSide.none,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(QhRadii.chip),
                          ),
                          labelStyle: Theme.of(
                            context,
                          ).textTheme.bodyMedium?.copyWith(color: palette.ink),
                          onPressed: _showTagPicker,
                        ),
              ],
            ),
          );
    final order = QhAppearanceScope.orderOf(context, 'editor');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.occurrenceDate != null && editing)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: QhSpacing.xs),
            padding: const EdgeInsets.all(QhSpacing.sm),
            decoration: BoxDecoration(
              color: palette.primarySoft,
              borderRadius: BorderRadius.circular(QhRadii.md),
            ),
            child: Text(
              '正在编辑整个重复系列；本次实例日期为 ${widget.occurrenceDate}。',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: palette.primary),
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: titleField),
            if (task != null && widget.occurrenceDate == null)
              Semantics(
                label: '标记完成',
                child: Checkbox(
                  value: _completed,
                  onChanged: (value) => _updateState(() {
                    _completed = value ?? false;
                    _dirty = true;
                  }),
                ),
              ),
          ],
        ),
        noteField,
        for (final slot in order) ...[
          if (slot == 'checklist') ...checklistRows,
          if (slot == 'tags' && tagsRow != null) tagsRow,
        ],
      ],
    );
  }

  Widget _buildDetailTools(BuildContext context) {
    final scheduleValue = _scheduleToolLabel();
    final buttons = <String, Widget>{
      'schedule': _DetailToolButton(
        icon: Symbols.calendar_month_rounded,
        semanticLabel: scheduleValue.isEmpty ? '日期与时间' : '日期与时间：$scheduleValue',
        value: scheduleValue.isEmpty ? '日期与时间' : scheduleValue,
        active: scheduleValue.isNotEmpty,
        onTap: _showScheduleSheet,
      ),
      'checklist': _DetailToolButton(
        icon: Symbols.checklist_rounded,
        semanticLabel: '添加待办',
        value: _checklist.isEmpty ? '' : '${_checklist.length}',
        active: _checklist.isNotEmpty,
        onTap: _showChecklistSheet,
      ),
      'tags': _DetailToolButton(
        icon: Symbols.sell_rounded,
        semanticLabel: '选择标签',
        active: _labels.isNotEmpty,
        onTap: _showTagPicker,
      ),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(QhSpacing.md, 0, QhSpacing.md, 0),
      child: Wrap(
        spacing: QhSpacing.xxs,
        runSpacing: QhSpacing.xxs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final slot in QhAppearanceScope.orderOf(context, 'editor'))
            ?buttons[slot],
        ],
      ),
    );
  }

  String _scheduleToolLabel() {
    final date = _dueDate;
    final time = _dueTimeMinutes;
    if (date == null) return time == null ? '' : formatWallTime(time);
    var label = taskRowDateLabel(date, DateTime.now());
    if (time != null) label = '$label ${formatWallTime(time)}';
    if (_endDate != null) {
      label = '$label–${taskRowDateLabel(_endDate!, DateTime.now())}';
      if (_endTimeMinutes != null) {
        label = '$label ${formatWallTime(_endTimeMinutes!)}';
      }
    }
    return label;
  }
}

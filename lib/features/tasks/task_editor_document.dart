// Task detail header, text document and tool strip.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_editor_sheet.dart';

enum _HeaderMenu { project, priority, more }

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
    final priorityColor = qhPriorityColor(_priority, palette);
    final destructiveLabel = widget.occurrenceDate != null
        ? '跳过本次'
        : task?.repeats == true
        ? '删除重复系列'
        : '删除任务';
    final bottom = QhAppearanceScope.layoutOf(context, 'menupos') == 'bottom';
    final current = _headerMenu;
    void changePriority(TaskPriority value) => _updateState(() {
      _priority = value;
      _dirty = true;
    });
    final store = ref.watch(taskControllerProvider);
    // A collapsed editor only shows the first two entries without scrolling.
    // Keep existing inbox actions visible when introducing the board shortcut.
    final newInboxEntry = _projectId == 'inbox' && _kanbanColumnId.isEmpty;
    final actions = <_EditorMoreAction, String>{
      _EditorMoreAction.category: '分类 · ${store.category(_categoryId).name}',
      if (widget.occurrenceDate == null && !newInboxEntry)
        _EditorMoreAction.board: '移到列',
      if (_repeatKind != TaskRepeatKind.none) _EditorMoreAction.repeat: '重复例外',
      _EditorMoreAction.pin: _pinned ? '取消置顶' : '置顶任务',
      if (widget.occurrenceDate == null && newInboxEntry)
        _EditorMoreAction.board: '移到列',
      if (task != null) _EditorMoreAction.activity: '任务动态',
      if (widget.onMatrixReason != null)
        _EditorMoreAction.matrixReason: '为什么在这里',
      if (task != null) _EditorMoreAction.delete: destructiveLabel,
    };
    Future<void> more(_EditorMoreAction action) async {
      if (!mounted) return;
      switch (action) {
        case _EditorMoreAction.matrixReason:
          widget.onMatrixReason?.call();
        case _EditorMoreAction.category:
          final next = await showChoiceSheet(
            context,
            title: '分类',
            selected: _categoryId,
            choices: {for (final c in store.categories) c.id: c.name},
            leading: (id) =>
                Text(store.categories.firstWhere((c) => c.id == id).icon),
          );
          if (mounted && next != null && next != _categoryId) {
            _updateState(() {
              _categoryId = next;
              _dirty = true;
            });
          }
        case _EditorMoreAction.board:
          final columns = visibleBoardColumns(
            ref.read(organizerControllerProvider).columnsFor(_projectId),
          );
          final selected = _completed ? 'completed' : _kanbanColumnId;
          final next = await showChoiceSheet(
            context,
            title: task?.repeats == true ? '移动整个系列' : '移到列',
            selected: selected,
            choices: {
              for (final c in columns)
                if (task != null ||
                    (c.id != 'completed' && c.id != 'abandoned'))
                  c.id: c.name,
            },
          );
          if (!mounted || next == null || next == selected) return;
          _updateState(() {
            _completed = next == 'completed';
            _kanbanColumnId = _completed ? '' : next;
            _dirty = true;
          });
        case _EditorMoreAction.repeat:
          final result = await showScheduleRepeatSheet(
            context,
            _rule,
            _dueDate ?? dateOnly(DateTime.now()),
          );
          if (!mounted || result == null || identical(result, _rule)) return;
          _updateState(() {
            _rule = result;
            _excludeDates = result.exclusions;
            _dirty = true;
          });
        case _EditorMoreAction.pin:
          _updateState(() {
            _pinned = !_pinned;
            _dirty = true;
          });
        case _EditorMoreAction.activity:
          if (task == null) return;
          await showActivityPage(
            context,
            taskId: task.id,
            originalDate: widget.occurrenceDate,
            hasDraft: _dirty,
          );
          if (!mounted || _dirty) return;
          final latest = ref
              .read(taskRepositoryProvider)
              .findById(task.id, includeDeleted: false);
          if (latest == null || latest.version == task.version) return;
          _updateState(() {
            _titleController.text = latest.title;
            _noteController.text = latest.note;
            _checklist = List.of(latest.checklistItems);
            _openedTask = _openedTask?.copyWith(
              title: latest.title,
              note: latest.note,
              checklistItems: latest.checklistItems,
            );
          });
        case _EditorMoreAction.delete:
          if (widget.occurrenceDate != null) {
            await _skipOccurrence();
          } else {
            await _delete();
          }
      }
    }

    void toggle(_HeaderMenu item) {
      if (_headerController.isOpen && current == item) {
        _headerController.close();
        return;
      }
      final anchor = _headerAnchorKey.currentContext?.findRenderObject();
      if (anchor is RenderBox && anchor.hasSize) {
        final overlay = Overlay.maybeOf(context);
        final media = MediaQuery.of(overlay?.context ?? context);
        final rowBottom = anchor
            .localToGlobal(Offset(0, anchor.size.height))
            .dy;
        _headerMenuMaxHeight = math.max(
          0,
          media.size.height -
              media.viewInsets.bottom -
              media.padding.bottom -
              rowBottom -
              QhSpacing.sm,
        );
      }
      _updateState(() => _headerMenu = item);
      if (!_headerController.isOpen) _headerController.open();
    }

    final projectLabel = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Symbols.folder_open_rounded,
          size: QhSpacing.md,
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
          current == _HeaderMenu.project
              ? Symbols.keyboard_arrow_up_rounded
              : Symbols.keyboard_arrow_down_rounded,
          size: QhSpacing.md,
          color: palette.muted,
        ),
      ],
    );
    final flag = Icon(Symbols.flag_rounded, color: priorityColor);
    const dots = Icon(Symbols.more_vert_rounded);
    String priorityLabel(TaskPriority item) =>
        item == TaskPriority.none ? '无优先级' : item.label;
    final check = Icon(
      Symbols.check_rounded,
      color: palette.primary,
      size: QhSpacing.editorDocument,
    );
    final danger = Text(
      destructiveLabel,
      style: TextStyle(color: palette.highRed),
    );
    final row = Padding(
      key: _headerAnchorKey,
      padding: const EdgeInsets.symmetric(horizontal: QhSpacing.xxs),
      child: Row(
        children: [
          IconButton(
            tooltip: _mode == _DetailMode.edit ? '返回编辑' : '关闭任务详情',
            onPressed: _handleSheetBack,
            icon: Icon(Symbols.arrow_back_rounded, color: palette.mutedStrong),
          ),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: bottom
                  ? QhMenuButton<String>(
                      tooltip: '选择清单',
                      onSelected: _changeProject,
                      itemBuilder: (_) => [
                        for (final item in projectOptions)
                          PopupMenuItem(
                            value: item.id,
                            child: Row(
                              children: [
                                Expanded(child: Text(item.name)),
                                if (item.id == _projectId) check,
                              ],
                            ),
                          ),
                      ],
                      child: projectLabel,
                    )
                  : Tooltip(
                      message: '选择清单',
                      child: TextButton(
                        focusNode: _headerFocus[_HeaderMenu.project],
                        onPressed: () => toggle(_HeaderMenu.project),
                        child: projectLabel,
                      ),
                    ),
            ),
          ),
          if (bottom) ...[
            QhMenuButton<TaskPriority>(
              tooltip: '优先级 ${_priority.label}',
              icon: flag,
              onSelected: changePriority,
              itemBuilder: (_) => [
                for (final item in TaskPriority.values)
                  PopupMenuItem(
                    value: item,
                    child: Row(
                      children: [
                        priorityFlag(context, item),
                        const SizedBox(width: QhSpacing.xs),
                        Expanded(child: Text(priorityLabel(item))),
                        if (item == _priority) check,
                      ],
                    ),
                  ),
              ],
            ),
            QhMenuButton<_EditorMoreAction>(
              tooltip: '更多设置',
              icon: dots,
              onSelected: more,
              itemBuilder: (_) => [
                for (final entry in actions.entries)
                  PopupMenuItem(
                    value: entry.key,
                    child: entry.key == _EditorMoreAction.delete
                        ? danger
                        : Text(entry.value),
                  ),
              ],
            ),
          ] else ...[
            IconButton(
              tooltip: '优先级 ${_priority.label}',
              icon: flag,
              focusNode: _headerFocus[_HeaderMenu.priority],
              onPressed: () => toggle(_HeaderMenu.priority),
            ),
            IconButton(
              tooltip: '更多设置',
              icon: dots,
              focusNode: _headerFocus[_HeaderMenu.more],
              onPressed: () => toggle(_HeaderMenu.more),
            ),
          ],
        ],
      ),
    );
    if (bottom) return row;
    // One anchor keeps the entire trigger strip interactive while consuming
    // outside taps. Replacing the menu contents needs no route pop or delay.
    return MenuAnchor(
      controller: _headerController,
      consumeOutsideTap: true,
      style: MenuStyle(
        alignment: current == _HeaderMenu.project
            ? AlignmentDirectional.bottomStart
            : AlignmentDirectional.bottomEnd,
        maximumSize: WidgetStatePropertyAll(
          Size(
            QhControl.menuMaxWidth,
            math.min(
              QhControl.menuMaxWidth,
              _headerMenuMaxHeight ?? QhControl.menuMaxWidth,
            ),
          ),
        ),
      ),
      onClose: () {
        final previous = _headerMenu;
        if (!mounted) return;
        _updateState(() => _headerMenu = null);
        if (FocusManager.instance.highlightMode ==
            FocusHighlightMode.traditional) {
          _headerFocus[previous]?.requestFocus();
        }
      },
      menuChildren: [
        if (current == _HeaderMenu.project)
          for (final item in projectOptions)
            MenuItemButton(
              onPressed: () => _changeProject(item.id),
              trailingIcon: item.id == _projectId ? check : null,
              child: Text(
                item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            )
        else if (current == _HeaderMenu.priority)
          for (final item in TaskPriority.values)
            MenuItemButton(
              onPressed: () => changePriority(item),
              trailingIcon: item == _priority ? check : null,
              leadingIcon: priorityFlag(context, item),
              child: Text(priorityLabel(item)),
            )
        else if (current == _HeaderMenu.more)
          for (final entry in actions.entries)
            MenuItemButton(
              onPressed: () => more(entry.key),
              child: entry.key == _EditorMoreAction.delete
                  ? danger
                  : Text(entry.value),
            ),
      ],
      child: row,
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
    final noteText = _noteController.text;
    final document = editing || noteText.trim().isEmpty
        ? null
        : _readNote(noteText);
    final emptyDescription =
        document == null ||
        (_checklist.isEmpty &&
            document.blocks.every((b) => b['kind'] == 'checklist'));
    final titleField = editing
        ? TextField(
            key: const ValueKey('task-editor-title'),
            controller: _titleController,
            focusNode: _titleFocus,
            // The document owns vertical scrolling for both fields and the
            // checklist. A line cap would create a second, shorter viewport.
            maxLines: null,
            scrollPhysics: const NeverScrollableScrollPhysics(),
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
    final checklistRows = <Widget>[
      for (final item in _checklist)
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            QhDraftCheck(
              key: ValueKey(item.id),
              value: item.completed,
              semanticLabel: item.title,
              onChanged: (value) => _updateState(() {
                _checkedAt[item.id] = DateTime.now();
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
                      style: qhDraftTextStyle(context, item.completed),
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
    final noteField = editing
        ? TextField(
            key: const ValueKey('task-editor-note'),
            controller: _noteController,
            focusNode: _noteFocus,
            minLines: 2,
            maxLines: null,
            scrollPhysics: const NeverScrollableScrollPhysics(),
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
        : emptyDescription
        ? InkWell(
            onTap: () => _enterEdit(title: false),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: QhSpacing.xs),
              child: Text(
                '添加描述',
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(color: palette.mutedStrong),
              ),
            ),
          )
        : TaskNoteBody(
            source: noteText,
            document: document,
            checklist: checklistRows,
            onEdit: (offset) {
              _noteController.selection = TextSelection.collapsed(
                offset: offset,
              );
              _enterEdit(title: false);
            },
          );
    bool expired(String label) =>
        widget.desktopInput?.isSelection(label) == true &&
        !tagNames.containsKey(label);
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
                          deleteButtonTooltipMessage: expired(label)
                              ? '移除失效标签'
                              : null,
                          label: Text(
                            expired(label)
                                ? '标签已失效'
                                : '#${tagNames[label] ?? (isTagReference(label) ? '标签待同步' : label)}',
                          ),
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
                            if (expired(label)) _error = null;
                            _labels = _labels
                                .where((item) => item != label)
                                .toList();
                            _dirty = true;
                          }),
                        )
                      : ActionChip(
                          label: Text(
                            '#${tagNames[label] ?? (isTagReference(label) ? '标签待同步' : label)}',
                          ),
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
                child: QhDraftCheck(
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
          if (slot == 'checklist' && document?.placement == null)
            ...checklistRows,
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
          if (_dueTimeMinutes != null || _endTimeMinutes != null)
            Semantics(
              toggled: _scheduleAlarm,
              child: _DetailToolButton(
                icon: _scheduleAlarm
                    ? Symbols.notifications_rounded
                    : Symbols.notifications_off_rounded,
                semanticLabel: '按排程提醒',
                active: _scheduleAlarm,
                onTap: () => _updateState(() {
                  _scheduleAlarm = !_scheduleAlarm;
                  _dirty = true;
                }),
              ),
            ),
        ],
      ),
    );
  }

  String _scheduleToolLabel() => taskScheduleLabel(
    _dueDate,
    _dueTimeMinutes,
    _endDate,
    _endTimeMinutes,
    DateTime.now(),
  );
}

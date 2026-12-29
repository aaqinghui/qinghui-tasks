// Single-occurrence editing, completion and skip actions.
// The original recurrence date remains the command target after rescheduling.
// The series form and controller keep ownership of the shared task aggregate.
part of 'task_editor_sheet.dart';

Future<void> showTaskOccurrenceEditor(
  BuildContext context, {
  required String taskId,
  required String occurrenceDate,
  VoidCallback? onMatrixReason,
  bool Function()? reviewActive,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _TaskOccurrenceEditorSheet(
      taskId: taskId,
      occurrenceDate: occurrenceDate,
      onMatrixReason: onMatrixReason,
      reviewActive: reviewActive,
    ),
  );
}

Map<String, dynamic> _occurrenceState(Task task, String occurrenceDate) {
  final instances = task.repeatConfig['instances'];
  if (instances is! Map) return const {};
  final raw = instances[occurrenceDate];
  return raw is Map ? Map<String, dynamic>.from(raw) : const {};
}

class _TaskOccurrenceEditorSheet extends ConsumerStatefulWidget {
  const _TaskOccurrenceEditorSheet({
    required this.taskId,
    required this.occurrenceDate,
    this.onMatrixReason,
    this.reviewActive,
  });

  final String taskId;
  final String occurrenceDate;
  final VoidCallback? onMatrixReason;
  final bool Function()? reviewActive;

  @override
  ConsumerState<_TaskOccurrenceEditorSheet> createState() =>
      _TaskOccurrenceEditorSheetState();
}

class _TaskOccurrenceEditorSheetState
    extends ConsumerState<_TaskOccurrenceEditorSheet> {
  final _titleController = TextEditingController();
  final _noteController = TextEditingController();
  final _urlController = TextEditingController();
  DateTime? _date;
  DateTime? _endDate;
  int? _timeMinutes;
  int? _endTimeMinutes;
  TaskPriority _priority = TaskPriority.none;
  String _categoryId = 'life';
  String _projectId = 'inbox';
  List<String> _labels = [];
  List<TaskChecklistItem> _checklist = [];
  final _checkedAt = <String, DateTime>{};
  List<TaskReminder> _reminders = [];
  bool _completed = false;
  bool _scheduleAlarm = true;
  Task? _baseTask;
  Task? _occurrence;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _loadSavedOccurrence();
  }

  void _loadSavedOccurrence() {
    final task = ref
        .read(taskControllerProvider)
        .tasks
        .where((item) => item.id == widget.taskId)
        .firstOrNull;
    _baseTask = task;
    if (task == null) return;
    final occurrenceDate = parseIsoDate(widget.occurrenceDate);
    if (occurrenceDate == null) return;
    final occurrence = RecurrenceProjector.occurrenceAt(task, occurrenceDate);
    _occurrence = occurrence;
    if (occurrence == null) return;
    _titleController.text = occurrence.title;
    _noteController.text = occurrence.note;
    _urlController.text = occurrence.url;
    _date = occurrence.dueDate ?? occurrenceDate;
    _timeMinutes = occurrence.dueTimeMinutes;
    _endDate = occurrence.endDate;
    _endTimeMinutes = occurrence.endTimeMinutes;
    _priority = occurrence.priority;
    _categoryId = occurrence.categoryId;
    _projectId = occurrence.projectId;
    _labels = List.of(occurrence.labels);
    _checklist = List.of(occurrence.checklistItems);
    _reminders = List.of(occurrence.reminders);
    _completed = occurrence.completed;
    _scheduleAlarm = occurrence.scheduleReminderEnabled;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _scheduleOccurrence() async {
    final value = await showTaskDateTimeSheet(
      context,
      TaskSchedule(
        date: _date,
        dueTime: _timeMinutes,
        endDate: _endDate,
        endTime: _endTimeMinutes,
        reminders: _reminders,
      ),
      allowRepeat: false,
    );
    if (!mounted || value == null) return;
    setState(() {
      _date = value.date ?? parseIsoDate(widget.occurrenceDate);
      _timeMinutes = value.dueTime;
      _endDate = value.endDate;
      _endTimeMinutes = value.endTime;
      _reminders = value.reminders;
    });
  }

  void _save() {
    final task = _baseTask;
    final occurrence = _occurrence;
    if (task == null || occurrence == null) return;
    final title = _titleController.text.trim();
    if (title.isEmpty) return;
    final originalDate = parseIsoDate(widget.occurrenceDate)!;
    final date = _date ?? originalDate;
    final selectedDate = isoDate(date);
    final state = _occurrenceState(task, widget.occurrenceDate);
    final patch = <String, Object?>{};
    final note = _noteController.text;
    final url = _urlController.text.trim();
    if (title != occurrence.title) patch['title'] = title;
    if (note != occurrence.note) patch['note'] = note;
    if (url != occurrence.url) patch['url'] = url;
    if (selectedDate == widget.occurrenceDate) {
      if (state.containsKey('date')) patch['date'] = null;
    } else if (selectedDate != isoDate(occurrence.dueDate ?? originalDate)) {
      patch['date'] = selectedDate;
    }
    if (_timeMinutes != occurrence.dueTimeMinutes) {
      patch['time'] = _timeMinutes == null ? '' : formatWallTime(_timeMinutes!);
      if (state.containsKey('dueTime')) patch['dueTime'] = null;
    }
    final endDateChanged =
        (_endDate == null) != (occurrence.endDate == null) ||
        (_endDate != null &&
            occurrence.endDate != null &&
            isoDate(_endDate!) != isoDate(occurrence.endDate!));
    if (endDateChanged) {
      patch['endDate'] = _endDate == null ? '' : isoDate(_endDate!);
    }
    if (_endTimeMinutes != occurrence.endTimeMinutes) {
      patch['endTime'] = _endTimeMinutes == null
          ? ''
          : formatWallTime(_endTimeMinutes!);
    }
    if (_priority != occurrence.priority) {
      patch['priority'] = _priority.wireValue;
    }
    if (_categoryId != occurrence.categoryId) {
      patch['categoryId'] = _categoryId;
    }
    if (_projectId != occurrence.projectId) {
      patch['projectId'] = _projectId;
    }
    if (_labels.length != occurrence.labels.length ||
        !_labels.every(occurrence.labels.contains)) {
      patch['tagIds'] = List<String>.of(_labels);
    }
    if (_checklistChanged(occurrence.checklistItems)) {
      patch['checklistItems'] = [
        for (final item in _checklist)
          {
            'id': item.id,
            'title': item.title,
            'completed': item.completed,
            'sortOrder': item.sortOrder,
          },
      ];
    }
    if (_scheduleAlarm != occurrence.scheduleReminderEnabled) {
      patch['scheduleReminderEnabled'] =
          _scheduleAlarm == task.scheduleReminderEnabled
          ? null
          : _scheduleAlarm;
    }
    if (_remindersChanged(occurrence.reminders)) {
      patch['reminderTimes'] = [
        for (final item in _reminders) formatWallTime(item.minuteOfDay),
      ];
    }
    _commit(
      task,
      patch,
      completed: _completed == occurrence.completed ? null : _completed,
    );
  }

  void _commit(Task task, Map<String, Object?> patch, {bool? completed}) {
    try {
      if (widget.reviewActive?.call() == false) {
        throw const FormatException('任务或工作区已变化');
      }
      final repo = ref.read(taskRepositoryProvider);
      repo.withHistoryContext(
        () => repo.saveReviewedOccurrence(
          task,
          widget.occurrenceDate,
          patch,
          completed: completed,
        ),
        checkedAt: _checkedAt,
      );
      final op = repo.lastTextOperation(widget.taskId);
      ref.read(taskControllerProvider.notifier).refresh();
      showTextUndo(context, ref, op);
      Navigator.of(context).pop();
    } on Exception catch (error) {
      setState(() => _saveError = error.toString());
    }
  }

  String? _saveError;

  bool _checklistChanged(List<TaskChecklistItem> original) {
    if (original.length != _checklist.length) return true;
    for (var index = 0; index < original.length; index++) {
      final left = original[index];
      final right = _checklist[index];
      if (left.id != right.id ||
          left.title != right.title ||
          left.completed != right.completed) {
        return true;
      }
    }
    return false;
  }

  bool _remindersChanged(List<TaskReminder> original) {
    if (original.length != _reminders.length) return true;
    for (var index = 0; index < original.length; index++) {
      if (original[index].minuteOfDay != _reminders[index].minuteOfDay) {
        return true;
      }
    }
    return false;
  }

  Future<String?> _promptText(String title, String hint) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (text) => Navigator.of(dialogContext).pop(text.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _addChecklistItem() async {
    final value = await _promptText('添加待办', '步骤内容');
    if (value == null || value.isEmpty || !mounted) return;
    setState(() {
      _checklist = [
        ..._checklist,
        TaskChecklistItem(
          id: const Uuid().v4(),
          title: value,
          sortOrder: _checklist.length,
        ),
      ];
    });
  }

  Future<void> _addReminder() async {
    final initial = (_timeMinutes ?? 9 * 60) - 10 < 0
        ? 0
        : (_timeMinutes ?? 9 * 60) - 10;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    final minutes = picked.hour * 60 + picked.minute;
    if (_reminders.any((item) => item.minuteOfDay == minutes)) return;
    setState(() {
      _reminders = [
        ..._reminders,
        TaskReminder(id: const Uuid().v4(), minuteOfDay: minutes),
      ];
    });
  }

  void _changeProject(String value) {
    if (value == _projectId) return;
    setState(() {
      _projectId = value;
      _labels = _labelsForDestination(
        _labels,
        ref.read(organizerControllerProvider).tags,
        value,
      );
    });
  }

  Future<void> _skipOccurrence() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('跳过本次？'),
        content: const Text('这只会跳过当前日期的一次重复任务，其他日期不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('跳过本次'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _commit(_baseTask!, {'deleted': true});
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final store = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final task = _baseTask;
    final occurrence = _occurrence;
    final today = dateOnly(DateTime.now());
    final screenHeight = MediaQuery.sizeOf(context).height;
    if (task == null ||
        occurrence == null ||
        !store.tasks.any((t) => t.id == widget.taskId)) {
      return Material(
        color: palette.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(QhSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '任务或本次实例已不存在',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: QhSpacing.md),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('关闭'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final projectOptions =
        store.projects.any((project) => project.id == _projectId)
        ? store.projects
        : [store.project(_projectId), ...store.projects];
    final projectTags = organizer.tags
        .where((tag) => tag.projectId == _projectId && !tag.deleted)
        .toList(growable: false);
    final tagNames = {for (final tag in projectTags) tag.id: tag.name};
    return AnimatedPadding(
      duration: const Duration(milliseconds: QhMotionMs.quickMs),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Material(
        color: palette.surface,
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: screenHeight * 0.92),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.lg,
                      QhSpacing.md,
                      QhSpacing.lg,
                      QhSpacing.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '修改本次实例',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            if (widget.onMatrixReason != null)
                              IconButton(
                                onPressed: widget.onMatrixReason,
                                tooltip: '为什么在这里',
                                icon: const Icon(Symbols.info_rounded),
                              ),
                            IconButton(
                              tooltip: '本次动态',
                              icon: const Icon(Symbols.history_rounded),
                              onPressed: () async {
                                final o = _occurrence;
                                if (o == null) return;
                                final dirty =
                                    _titleController.text != o.title ||
                                    _noteController.text != o.note ||
                                    _urlController.text != o.url ||
                                    _completed != o.completed ||
                                    _scheduleAlarm !=
                                        o.scheduleReminderEnabled ||
                                    _checklistChanged(o.checklistItems) ||
                                    _date != o.dueDate ||
                                    _endDate != o.endDate ||
                                    _timeMinutes != o.dueTimeMinutes ||
                                    _endTimeMinutes != o.endTimeMinutes ||
                                    _priority != o.priority ||
                                    _categoryId != o.categoryId ||
                                    _projectId != o.projectId ||
                                    !const ListEquality<String>().equals(
                                      _labels,
                                      o.labels,
                                    ) ||
                                    _remindersChanged(o.reminders);
                                await showActivityPage(
                                  context,
                                  taskId: widget.taskId,
                                  originalDate: widget.occurrenceDate,
                                  hasDraft: dirty,
                                );
                                if (!mounted || dirty) return;
                                final updated = ref
                                    .read(taskRepositoryProvider)
                                    .findById(widget.taskId);
                                if (updated?.version != _baseTask?.version) {
                                  setState(_loadSavedOccurrence);
                                }
                              },
                            ),
                            IconButton(
                              tooltip: '关闭',
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(Symbols.close_rounded),
                            ),
                          ],
                        ),
                        Text(
                          '只影响 ${widget.occurrenceDate} 这一天',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                        const SizedBox(height: QhSpacing.md),
                        TextField(
                          controller: _titleController,
                          decoration: const InputDecoration(hintText: '任务标题'),
                        ),
                        const SizedBox(height: QhSpacing.sm),
                        TextField(
                          controller: _noteController,

                          minLines: 2,
                          maxLines: 4,
                          decoration: const InputDecoration(hintText: '本次备注'),
                        ),
                        const SizedBox(height: QhSpacing.sm),
                        TextField(
                          controller: _urlController,
                          keyboardType: TextInputType.url,
                          decoration: const InputDecoration(
                            hintText: 'https://',
                          ),
                        ),
                        const SizedBox(height: QhSpacing.md),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('日期与时间'),
                          subtitle: Text(
                            [
                              if (_date != null)
                                taskRowDateLabel(_date!, today),
                              if (_timeMinutes != null)
                                formatWallTime(_timeMinutes!),
                              if (_endDate != null)
                                '– ${taskRowDateLabel(_endDate!, today)}',
                              if (_endTimeMinutes != null)
                                formatWallTime(_endTimeMinutes!),
                            ].join(' '),
                          ),
                          trailing: ChoiceChip(
                            label: const Text('全天'),
                            selected:
                                _timeMinutes == null && _endTimeMinutes == null,
                            onSelected: (_) => setState(() {
                              _timeMinutes = null;
                              _endTimeMinutes = null;
                            }),
                          ),
                          onTap: _scheduleOccurrence,
                        ),
                        QhSwitchTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('本次已完成'),
                          value: _completed,
                          onChanged: (value) =>
                              setState(() => _completed = value),
                        ),
                        const SizedBox(height: QhSpacing.xs),
                        Text(
                          '优先级',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: QhSpacing.xs),
                        Wrap(
                          spacing: QhSpacing.xs,
                          runSpacing: QhSpacing.xs,
                          children: [
                            for (final priority in TaskPriority.values)
                              ChoiceChip(
                                avatar: priorityFlag(context, priority),
                                showCheckmark: false,
                                label: Text(priority.label),
                                selected: _priority == priority,
                                onSelected: (_) =>
                                    setState(() => _priority = priority),
                              ),
                          ],
                        ),
                        const SizedBox(height: QhSpacing.md),
                        Text(
                          '分类',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: QhSpacing.xs),
                        Wrap(
                          spacing: QhSpacing.xs,
                          runSpacing: QhSpacing.xs,
                          children: [
                            for (final category in store.categories)
                              ChoiceChip(
                                avatar: Text(category.icon),
                                label: Text(category.name),
                                selected: _categoryId == category.id,
                                onSelected: (_) =>
                                    setState(() => _categoryId = category.id),
                              ),
                          ],
                        ),
                        const SizedBox(height: QhSpacing.md),
                        QhChoiceField(
                          label: '清单',
                          value: _projectId,
                          choices: {
                            for (final p in projectOptions) p.id: p.name,
                          },
                          onChanged: _changeProject,
                          shortMenu: false,
                        ),
                        const SizedBox(height: QhSpacing.xs),
                        Text(
                          '标签',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: QhSpacing.xs),
                        Wrap(
                          spacing: QhSpacing.xs,
                          runSpacing: QhSpacing.xs,
                          children: [
                            for (final label in _labels)
                              InputChip(
                                label: Text('#${tagNames[label] ?? label}'),
                                onDeleted: () => setState(() {
                                  _labels = _labels
                                      .where((item) => item != label)
                                      .toList();
                                }),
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
                                  onPressed: () => setState(() {
                                    _labels = [..._labels, tag.id];
                                  }),
                                ),
                          ],
                        ),
                        const SizedBox(height: QhSpacing.md),
                        Text(
                          '待办',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: QhSpacing.xs),
                        for (final item in _checklist)
                          Row(
                            children: [
                              QhDraftCheck(
                                key: ValueKey(item.id),
                                value: item.completed,
                                semanticLabel: item.title,
                                onChanged: (value) => setState(() {
                                  _checkedAt[item.id] = DateTime.now();
                                  _checklist = [
                                    for (final current in _checklist)
                                      current.id == item.id
                                          ? current.copyWith(
                                              completed: value ?? false,
                                            )
                                          : current,
                                  ];
                                }),
                              ),
                              Expanded(
                                child: TextFormField(
                                  initialValue: item.title,
                                  style: qhDraftTextStyle(
                                    context,
                                    item.completed,
                                  ),
                                  decoration: const InputDecoration(
                                    filled: false,
                                    isDense: true,
                                    border: InputBorder.none,
                                  ),
                                  onChanged: (value) => setState(() {
                                    _checkedAt[item.id] = DateTime.now();
                                    _checklist = [
                                      for (final current in _checklist)
                                        current.id == item.id
                                            ? current.copyWith(title: value)
                                            : current,
                                    ];
                                  }),
                                ),
                              ),
                              IconButton(
                                tooltip: '移除待办',
                                onPressed: () => setState(() {
                                  _checklist = _checklist
                                      .where((current) => current.id != item.id)
                                      .toList();
                                }),
                                icon: const Icon(
                                  Symbols.close_rounded,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _addChecklistItem,
                            icon: const Icon(Symbols.add_rounded, size: 18),
                            label: const Text('添加待办'),
                          ),
                        ),
                        const SizedBox(height: QhSpacing.md),
                        if (_timeMinutes != null || _endTimeMinutes != null)
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('按排程提醒'),
                            value: _scheduleAlarm,
                            onChanged: (enabled) =>
                                setState(() => _scheduleAlarm = enabled),
                          ),
                        Text(
                          '提醒',
                          style: Theme.of(context).textTheme.titleSmall,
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
                                  formatWallTime(_reminders[index].minuteOfDay),
                                ),
                                onDeleted: () => setState(() {
                                  _reminders = [
                                    ..._reminders.sublist(0, index),
                                    ..._reminders.sublist(index + 1),
                                  ];
                                }),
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
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    QhSpacing.lg,
                    QhSpacing.xs,
                    QhSpacing.lg,
                    QhSpacing.md,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_saveError != null)
                        Text(
                          _saveError!,
                          style: TextStyle(color: palette.highRed),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      Wrap(
                        spacing: QhSpacing.sm,
                        children: [
                          OutlinedButton(
                            onPressed: _skipOccurrence,
                            child: const Text('跳过本次'),
                          ),
                          FilledButton(
                            onPressed: _save,
                            child: const Text('保存本次修改'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

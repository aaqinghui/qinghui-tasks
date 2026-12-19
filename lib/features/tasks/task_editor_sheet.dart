// Task detail/read/edit sheets and repeating-occurrence editor.
// Saves perform field-level three-way merges against the latest row so edits
// from another entry are preserved; checklists, reminders and tags are saved
// through TaskController with merge conflicts surfaced to the user.
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:uuid/uuid.dart';

import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../domain/models/task_draft.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/lunar_calendar.dart';
import '../../domain/services/recurrence.dart';
import '../../domain/services/repeat_config_editor.dart';
import '../../domain/services/task_editor_merge.dart';

Future<bool?> showTaskEditor(
  BuildContext context,
  String? taskId, {
  String? occurrenceDate,
  DateTime? initialDate,
  int? initialDueTimeMinutes,
  String? initialProjectId,
  String initialTitle = '',
  String initialNote = '',
  TaskDraft? initialDraft,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.28),
    builder: (_) => TaskEditorSheet(
      taskId: taskId,
      occurrenceDate: occurrenceDate,
      initialDate: initialDate,
      initialDueTimeMinutes: initialDueTimeMinutes,
      initialProjectId: initialProjectId,
      initialTitle: initialTitle,
      initialNote: initialNote,
      initialDraft: initialDraft,
    ),
  );
}

Future<void> showTaskEntry(BuildContext context, Task task) async {
  final occurrenceDate = task.occurrenceDate;
  if (occurrenceDate != null && occurrenceDate.isNotEmpty) {
    await showTaskOccurrenceActions(
      context,
      taskId: task.id,
      occurrenceDate: occurrenceDate,
    );
    return;
  }
  await showTaskEditor(context, task.id);
}

Future<void> showTaskOccurrenceActions(
  BuildContext context, {
  required String taskId,
  required String occurrenceDate,
}) async {
  final choice = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('编辑重复任务'),
      content: const Text('只修改这一次，还是修改整个重复系列？'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop('edit_occurrence'),
          child: const Text('只修改本次'),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).pop('edit'),
              child: const Text('修改整个系列'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
          ],
        ),
      ],
    ),
  );
  if (!context.mounted || choice == null) return;
  if (choice == 'edit') {
    await showTaskEditor(context, taskId);
    return;
  }
  if (choice == 'edit_occurrence') {
    await showTaskOccurrenceEditor(
      context,
      taskId: taskId,
      occurrenceDate: occurrenceDate,
    );
  }
}

Future<void> showTaskOccurrenceEditor(
  BuildContext context, {
  required String taskId,
  required String occurrenceDate,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _TaskOccurrenceEditorSheet(
      taskId: taskId,
      occurrenceDate: occurrenceDate,
    ),
  );
}

Map<String, dynamic> _occurrenceState(Task task, String occurrenceDate) {
  final instances = task.repeatConfig['instances'];
  if (instances is! Map) return const {};
  final raw = instances[occurrenceDate];
  return raw is Map ? Map<String, dynamic>.from(raw) : const {};
}

bool _occurrenceSkipped(Map<String, dynamic> state) {
  return state['deleted'] == true ||
      (state.containsKey('date') && state['date'] == null);
}

class _TaskOccurrenceEditorSheet extends ConsumerStatefulWidget {
  const _TaskOccurrenceEditorSheet({
    required this.taskId,
    required this.occurrenceDate,
  });

  final String taskId;
  final String occurrenceDate;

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
  List<TaskReminder> _reminders = [];
  bool _completed = false;
  Task? _baseTask;
  Task? _occurrence;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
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
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final initial = _date ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _date = dateOnly(picked);
        if (_endDate != null && _endDate!.isBefore(_date!)) {
          _endDate = _date;
        }
      });
    }
  }

  Future<void> _pickTime() async {
    final initial =
        _timeMinutes ?? TimeOfDay.now().hour * 60 + TimeOfDay.now().minute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _timeMinutes = picked.hour * 60 + picked.minute);
    }
  }

  Future<void> _pickEndDate() async {
    final today = dateOnly(DateTime.now());
    final first = _date ?? today;
    final initial = _endDate ?? first;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: first,
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _date ??= first;
        _endDate = dateOnly(picked);
        if (_endDate!.isBefore(_date!)) _endDate = _date;
      });
    }
  }

  Future<void> _pickEndTime() async {
    final initial =
        _endTimeMinutes ??
        _timeMinutes ??
        TimeOfDay.now().hour * 60 + TimeOfDay.now().minute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _date ??= dateOnly(DateTime.now());
        _endDate ??= _date;
        _endTimeMinutes = picked.hour * 60 + picked.minute;
      });
    }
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
    final note = _noteController.text.trim();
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
    }
    if (state.containsKey('dueTime')) patch['dueTime'] = null;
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
    if (_remindersChanged(occurrence.reminders)) {
      patch['reminderTimes'] = [
        for (final item in _reminders) formatWallTime(item.minuteOfDay),
      ];
    }
    if (patch.isNotEmpty) {
      ref
          .read(taskControllerProvider.notifier)
          .setOccurrenceOverride(widget.taskId, widget.occurrenceDate, patch);
    }
    if (_completed != occurrence.completed) {
      ref
          .read(taskControllerProvider.notifier)
          .setOccurrenceCompleted(
            widget.taskId,
            widget.occurrenceDate,
            _completed,
          );
    }
    Navigator.of(context).pop();
  }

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
      final validTags = ref
          .read(organizerControllerProvider)
          .tags
          .where((tag) => tag.projectId == value && !tag.deleted)
          .expand((tag) => [tag.id, tag.name.toLowerCase()])
          .toSet();
      _labels = _labels
          .where(
            (label) =>
                validTags.contains(label) ||
                validTags.contains(label.toLowerCase()),
          )
          .toList();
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
    ref.read(taskControllerProvider.notifier).setOccurrenceOverride(
      widget.taskId,
      widget.occurrenceDate,
      {'deleted': true},
    );
    Navigator.of(context).pop();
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
    if (task == null || occurrence == null) {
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
                      IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Symbols.close_rounded),
                      ),
                    ],
                  ),
                  Text(
                    '只影响 ${widget.occurrenceDate} 这一天',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: palette.mutedStrong,
                    ),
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
                    decoration: const InputDecoration(hintText: 'https://'),
                  ),
                  const SizedBox(height: QhSpacing.md),
                  Text('日期与时间', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: QhSpacing.xs),
                  Wrap(
                    spacing: QhSpacing.xs,
                    runSpacing: QhSpacing.xs,
                    children: [
                      ActionChip(
                        avatar: const Icon(
                          Symbols.calendar_today_rounded,
                          size: 18,
                        ),
                        label: Text(
                          _date == null
                              ? '选择日期'
                              : taskRowDateLabel(_date!, today),
                        ),
                        onPressed: _pickDate,
                      ),
                      ActionChip(
                        avatar: const Icon(Symbols.event_rounded, size: 18),
                        label: Text(
                          _endDate == null
                              ? '结束日期'
                              : taskRowDateLabel(_endDate!, today),
                        ),
                        onPressed: _pickEndDate,
                      ),
                      ActionChip(
                        avatar: const Icon(Symbols.schedule_rounded, size: 18),
                        label: Text(
                          _timeMinutes == null
                              ? '选择时间'
                              : formatWallTime(_timeMinutes!),
                        ),
                        onPressed: _pickTime,
                      ),
                      ActionChip(
                        avatar: const Icon(Symbols.schedule_rounded, size: 18),
                        label: Text(
                          _endTimeMinutes == null
                              ? '结束时间'
                              : formatWallTime(_endTimeMinutes!),
                        ),
                        onPressed: _pickEndTime,
                      ),
                      ChoiceChip(
                        label: const Text('全天'),
                        selected:
                            _timeMinutes == null && _endTimeMinutes == null,
                        onSelected: (_) => setState(() {
                          _timeMinutes = null;
                          _endTimeMinutes = null;
                        }),
                      ),
                      if (_endDate != null || _endTimeMinutes != null)
                        ActionChip(
                          avatar: const Icon(Symbols.close_rounded, size: 16),
                          label: const Text('清除结束'),
                          onPressed: () => setState(() {
                            _endDate = null;
                            _endTimeMinutes = null;
                          }),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('本次已完成'),
                    value: _completed,
                    onChanged: (value) => setState(() => _completed = value),
                  ),
                  const SizedBox(height: QhSpacing.xs),
                  Text('优先级', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: QhSpacing.xs),
                  Wrap(
                    spacing: QhSpacing.xs,
                    runSpacing: QhSpacing.xs,
                    children: [
                      for (final priority in TaskPriority.values)
                        ChoiceChip(
                          label: Text(priority.label),
                          selected: _priority == priority,
                          onSelected: (_) =>
                              setState(() => _priority = priority),
                        ),
                    ],
                  ),
                  const SizedBox(height: QhSpacing.md),
                  Text('分类', style: Theme.of(context).textTheme.titleSmall),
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
                  Text('清单', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: QhSpacing.xs),
                  DropdownButtonFormField<String>(
                    initialValue: _projectId,
                    isExpanded: true,
                    items: [
                      for (final project in projectOptions)
                        DropdownMenuItem(
                          value: project.id,
                          child: Text(project.name),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) _changeProject(value);
                    },
                  ),
                  const SizedBox(height: QhSpacing.md),
                  Text('标签', style: Theme.of(context).textTheme.titleSmall),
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
                                  label.toLowerCase() == tag.name.toLowerCase(),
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
                  Text('待办', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: QhSpacing.xs),
                  for (final item in _checklist)
                    Row(
                      children: [
                        Checkbox(
                          value: item.completed,
                          onChanged: (value) => setState(() {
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
                            decoration: const InputDecoration(
                              filled: false,
                              isDense: true,
                              border: InputBorder.none,
                            ),
                            onChanged: (value) => setState(() {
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
                          icon: const Icon(Symbols.close_rounded, size: 18),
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
                  Text('提醒', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: QhSpacing.xs),
                  Wrap(
                    spacing: QhSpacing.xs,
                    runSpacing: QhSpacing.xs,
                    children: [
                      for (var index = 0; index < _reminders.length; index++)
                        InputChip(
                          avatar: const Icon(Symbols.alarm_rounded, size: 18),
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
                        avatar: const Icon(Symbols.add_alarm_rounded, size: 18),
                        label: const Text('添加提醒'),
                        onPressed: _addReminder,
                      ),
                    ],
                  ),
                  const SizedBox(height: QhSpacing.lg),
                  Row(
                    children: [
                      OutlinedButton(
                        onPressed: _skipOccurrence,
                        child: const Text('跳过本次'),
                      ),
                      const SizedBox(width: QhSpacing.sm),
                      Expanded(
                        child: FilledButton(
                          onPressed: _save,
                          child: const Text('保存本次修改'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _DetailMode { peek, read, edit }

enum _EditorMoreAction { advanced, delete }

class TaskEditorSheet extends ConsumerStatefulWidget {
  const TaskEditorSheet({
    super.key,
    required this.taskId,
    this.occurrenceDate,
    this.initialDate,
    this.initialDueTimeMinutes,
    this.initialProjectId,
    this.initialTitle = '',
    this.initialNote = '',
    this.initialDraft,
  });

  final String? taskId;
  final String? occurrenceDate;
  final DateTime? initialDate;
  final int? initialDueTimeMinutes;
  final String? initialProjectId;
  final String initialTitle;
  final String initialNote;
  final TaskDraft? initialDraft;

  @override
  ConsumerState<TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends ConsumerState<TaskEditorSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _noteController;
  late final TextEditingController _urlController;
  final _titleFocus = FocusNode();
  final _noteFocus = FocusNode();
  late String _projectId;
  late String _categoryId;
  late TaskPriority _priority;
  late bool _pinned;
  String? _parentId;
  DateTime? _dueDate;
  int? _dueTimeMinutes;
  DateTime? _endDate;
  int? _endTimeMinutes;
  DateTime? _deadlineDate;
  String _kanbanColumnId = '';
  TaskRepeatKind _repeatKind = TaskRepeatKind.none;
  int _repeatInterval = 1;
  DateTime? _repeatUntil;
  String _repeatEndType = 'never';
  int _repeatEndCount = 1;
  Set<int> _repeatWeekDays = const {};
  List<String> _excludeDates = const [];
  Map<String, dynamic> _repeatConfig = const {};
  late List<String> _labels;
  late List<TaskChecklistItem> _checklist;
  late List<TaskReminder> _reminders;
  String? _error;
  Task? _openedTask;
  bool _initialized = false;
  bool _dirty = false;
  bool _completed = false;
  bool _showAdvanced = false;
  _DetailMode _mode = _DetailMode.edit;
  double? _dragHeight;
  double _dragMin = 216;
  double _dragMax = 658;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final store = ref.read(taskControllerProvider);
    final task = widget.taskId == null
        ? null
        : store.tasks.where((item) => item.id == widget.taskId).firstOrNull;
    if (task == null) {
      final draft = widget.initialDraft;
      _titleController = TextEditingController(
        text: draft?.title ?? widget.initialTitle,
      );
      _noteController = TextEditingController(
        text: draft?.note ?? widget.initialNote,
      );
      _urlController = TextEditingController(text: draft?.url ?? '');
      _projectId = draft?.projectId ?? widget.initialProjectId ?? 'inbox';
      _categoryId =
          draft?.categoryId ?? store.categories.firstOrNull?.id ?? 'life';
      _priority = draft?.priority ?? TaskPriority.none;
      _pinned = draft?.pinned ?? false;
      _parentId = draft?.parentId;
      _dueDate =
          draft?.dueDate ??
          (widget.initialDate == null ? null : dateOnly(widget.initialDate!));
      _dueTimeMinutes = draft?.dueTimeMinutes ?? widget.initialDueTimeMinutes;
      _endDate = draft?.endDate;
      _endTimeMinutes = draft?.endTimeMinutes;
      _deadlineDate = draft?.deadlineDate;
      _kanbanColumnId = draft?.kanbanColumnId ?? '';
      _repeatKind = draft?.repeatKind ?? TaskRepeatKind.none;
      _repeatInterval = draft?.repeatInterval ?? 1;
      _repeatUntil = draft?.repeatUntil;
      _repeatConfig = draft == null
          ? const {}
          : Map<String, dynamic>.from(draft.repeatConfig);
      _repeatEndType =
          _repeatConfig['endType'] as String? ??
          (_repeatUntil != null ? 'date' : 'never');
      _repeatEndCount = _repeatConfig['endCount'] is num
          ? (_repeatConfig['endCount'] as num).toInt().clamp(1, 9999)
          : 1;
      _repeatWeekDays = {
        if (_repeatConfig['weekDays'] is List)
          for (final value
              in (_repeatConfig['weekDays'] as List).whereType<num>())
            if (value.toInt() >= 0 && value.toInt() <= 6) value.toInt(),
      };
      _excludeDates = [
        if (_repeatConfig['excludeDates'] is List)
          for (final value
              in (_repeatConfig['excludeDates'] as List).whereType<String>())
            if (value.isNotEmpty) value,
      ];
      _labels = List.of(draft?.labels ?? const []);
      _checklist = List.of(draft?.checklistItems ?? const []);
      _reminders = List.of(draft?.reminders ?? const []);
      _mode = _DetailMode.edit;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.taskId == null) {
          _titleFocus.requestFocus();
        }
      });
    } else {
      _openedTask = task;
      _titleController = TextEditingController(text: task.title);
      _noteController = TextEditingController(text: task.note);
      _urlController = TextEditingController(text: task.url);
      _projectId = task.projectId;
      _categoryId = task.categoryId;
      _priority = task.priority;
      _pinned = task.pinned;
      _parentId = task.parentId;
      _dueDate = task.dueDate;
      _dueTimeMinutes = task.dueTimeMinutes;
      _endDate = task.endDate;
      _endTimeMinutes = task.endTimeMinutes;
      _deadlineDate = task.deadlineDate;
      _kanbanColumnId = task.kanbanColumnId;
      _repeatKind = task.repeatKind;
      _repeatInterval = task.repeatInterval;
      _repeatUntil = task.repeatUntil;
      _repeatConfig = Map<String, dynamic>.from(task.repeatConfig);
      _repeatEndType =
          _repeatConfig['endType'] as String? ??
          (task.repeatUntil != null ? 'date' : 'never');
      _repeatEndCount = _repeatConfig['endCount'] is num
          ? (_repeatConfig['endCount'] as num).toInt().clamp(1, 9999)
          : 1;
      _repeatWeekDays = {
        if (_repeatConfig['weekDays'] is List)
          for (final value
              in (_repeatConfig['weekDays'] as List).whereType<num>())
            if (value.toInt() >= 0 && value.toInt() <= 6) value.toInt(),
      };
      _excludeDates = [
        if (_repeatConfig['excludeDates'] is List)
          for (final value
              in (_repeatConfig['excludeDates'] as List).whereType<String>())
            if (value.isNotEmpty) value,
      ];
      _labels = List.of(task.labels);
      _checklist = List.of(task.checklistItems);
      _reminders = List.of(task.reminders);
      _completed = task.completed;
      _mode = _DetailMode.peek;
    }
    _initialized = true;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    _urlController.dispose();
    _titleFocus.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  Task? get _task {
    final taskId = widget.taskId;
    if (taskId == null) return null;
    return ref
        .read(taskControllerProvider)
        .tasks
        .where((item) => item.id == taskId)
        .firstOrNull;
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  void _changeProject(String value) {
    if (value == _projectId) return;
    setState(() {
      _projectId = value;
      final validTags = ref
          .read(organizerControllerProvider)
          .tags
          .where((tag) => tag.projectId == value && !tag.deleted)
          .expand((tag) => [tag.id, tag.name.toLowerCase()])
          .toSet();
      _labels = _labels
          .where(
            (label) =>
                validTags.contains(label) ||
                validTags.contains(label.toLowerCase()),
          )
          .toList();
      _kanbanColumnId = '';
      _dirty = true;
    });
  }

  List<(String, Map<String, dynamic>)> get _instanceEntries {
    final raw = _repeatConfig['instances'];
    if (raw is! Map) return const [];
    final entries = <(String, Map<String, dynamic>)>[];
    for (final entry in raw.entries) {
      if (entry.value is! Map) continue;
      entries.add((
        entry.key.toString(),
        Map<String, dynamic>.from(entry.value as Map),
      ));
    }
    entries.sort((left, right) => left.$1.compareTo(right.$1));
    return entries;
  }

  void _updateInstanceOverride(String date, {required bool skipped}) {
    final taskId = widget.taskId;
    if (taskId == null) return;
    final current = _instanceEntries
        .where((entry) => entry.$1 == date)
        .map((entry) => entry.$2)
        .firstOrNull;
    if (current == null) return;
    final patch = <String, Object?>{};
    if (skipped) {
      patch['deleted'] = null;
      if (current.containsKey('date') && current['date'] == null) {
        patch['date'] = null;
      }
    } else {
      for (final key in current.keys) {
        if (key != 'completed') patch[key] = null;
      }
    }
    if (patch.isEmpty) return;
    final updated = ref
        .read(taskControllerProvider.notifier)
        .setOccurrenceOverride(taskId, date, patch);
    if (!mounted) return;
    setState(() {
      _repeatConfig = Map<String, dynamic>.from(updated.repeatConfig);
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _dueDate = dateOnly(picked);
        _dirty = true;
      });
    }
  }

  Future<void> _pickTime() async {
    final initial =
        _dueTimeMinutes ?? TimeOfDay.now().hour * 60 + TimeOfDay.now().minute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _dueTimeMinutes = picked.hour * 60 + picked.minute;
        _dirty = true;
      });
    }
  }

  Future<void> _pickEndDate() async {
    final today = dateOnly(DateTime.now());
    final first = _dueDate ?? today;
    final initial = _endDate ?? first;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: first,
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _dueDate ??= first;
        _endDate = dateOnly(picked);
        if (_endDate!.isBefore(_dueDate!)) _endDate = _dueDate;
        _dirty = true;
      });
    }
  }

  Future<void> _pickEndTime() async {
    final initial =
        _endTimeMinutes ??
        _dueTimeMinutes ??
        TimeOfDay.now().hour * 60 + TimeOfDay.now().minute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _dueDate ??= dateOnly(DateTime.now());
        _endDate ??= _dueDate;
        _endTimeMinutes = picked.hour * 60 + picked.minute;
        _dirty = true;
      });
    }
  }

  Future<void> _pickDeadlineDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadlineDate ?? _dueDate ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _deadlineDate = dateOnly(picked);
        _dirty = true;
      });
    }
  }

  Future<void> _pickRepeatUntil() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _repeatUntil ?? _dueDate ?? now,
      firstDate: _dueDate ?? now,
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      final date = dateOnly(picked);
      setState(() {
        _repeatUntil = date;
        _repeatEndType = 'date';
        _repeatConfig = {
          ..._repeatConfig,
          'endType': 'date',
          'endDate': isoDate(date),
        }..remove('endCount');
        _dirty = true;
      });
    }
  }

  Future<void> _pickExcludeDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? DateTime.now(),
      firstDate: _dueDate ?? DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    final value = isoDate(dateOnly(picked));
    if (_excludeDates.contains(value)) return;
    setState(() {
      _excludeDates = [..._excludeDates, value]..sort();
      _dirty = true;
    });
  }

  void _selectRepeatKind(TaskRepeatKind repeat) {
    if (repeat == _repeatKind) return;
    setState(() {
      _repeatKind = repeat;
      if (repeat != TaskRepeatKind.none && _dueDate == null) {
        _dueDate = dateOnly(DateTime.now());
      }
      if (repeat == TaskRepeatKind.none) {
        _repeatUntil = null;
        _repeatEndType = 'never';
        _repeatEndCount = 1;
        _repeatWeekDays = const {};
        _repeatConfig = const {};
      } else {
        final anchor = _dueDate ?? dateOnly(DateTime.now());
        final config = Map<String, dynamic>.from(_repeatConfig)
          ..['enabled'] = true
          ..['type'] = repeat.wireValue;
        _clearRepeatKindFields(config);
        if (repeat == TaskRepeatKind.weekly) {
          if (_repeatWeekDays.isEmpty) {
            _repeatWeekDays = {anchor.weekday % 7};
          }
          config['weekDays'] = _repeatWeekDays.toList()..sort();
        } else if (repeat == TaskRepeatKind.custom &&
            _repeatWeekDays.isNotEmpty) {
          config['weekDays'] = _repeatWeekDays.toList()..sort();
        }
        if (repeat == TaskRepeatKind.ebbinghaus) {
          config['ebbinghausPattern'] = const [1, 2, 4, 7, 15];
          config['interval'] ??= 15;
        }
        if (repeat == TaskRepeatKind.monthly) {
          config['monthDays'] = [anchor.day];
        }
        if (repeat == TaskRepeatKind.yearly) {
          config['months'] = [anchor.month];
          config['monthDays'] = [anchor.day];
          config['monthlyRepeatMode'] = 'date';
        }
        if (repeat == TaskRepeatKind.yearlyLunar) {
          final lunar = LunarCalendar.fromSolar(anchor);
          if (lunar != null) {
            config['lunarMonth'] = lunar.month;
            config['lunarDay'] = lunar.day;
            config['lunarLeap'] = lunar.isLeapMonth;
          }
        }
        _repeatConfig = config;
      }
      _dirty = true;
    });
  }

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
    setState(() {
      _labels = [..._labels, value];
      _dirty = true;
    });
  }

  Future<void> _addChecklistItem() async {
    final value = await _promptText(title: '添加子步骤', hint: '步骤内容');
    if (value == null || value.isEmpty) return;
    setState(() {
      _checklist = [
        ..._checklist,
        TaskChecklistItem(
          id: const Uuid().v4(),
          title: value,
          sortOrder: _checklist.length,
        ),
      ];
      _dirty = true;
    });
  }

  Future<void> _addReminder() async {
    if (_dueDate == null) {
      setState(() => _error = '请先设置任务日期，再添加提醒');
      return;
    }
    final initial = ((_dueTimeMinutes ?? 9 * 60) - 10).clamp(0, 1439);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    final minutes = picked.hour * 60 + picked.minute;
    if (_reminders.any(
      (item) => item.minuteOfDay == minutes && item.anchor == 'scheduled',
    )) {
      return;
    }
    setState(() {
      _reminders = [
        ..._reminders,
        TaskReminder(
          id: const Uuid().v4(),
          minuteOfDay: minutes,
          anchor: 'scheduled',
        ),
      ];
      _error = null;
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
      if (tag == null) {
        tag = notifier.saveTag(projectId: _projectId, name: value);
        tags.add(tag);
      }
      if (!result.any((item) => item.toLowerCase() == value.toLowerCase())) {
        result.add(value);
      }
    }
    return result;
  }

  void _save() {
    final task = _task;
    if (widget.taskId != null && task == null) {
      setState(() => _error = '任务已移除，当前修改尚未保存');
      return;
    }
    if (_titleController.text.trim().isEmpty) {
      setState(() => _error = '任务标题不能为空');
      return;
    }
    try {
      final repeatConfig = _resolvedRepeatConfig();
      final persistedLabels = _persistedLabels();
      if (task == null) {
        final dueDate =
            _dueDate ??
            (_repeatKind == TaskRepeatKind.none
                ? null
                : dateOnly(DateTime.now()));
        ref
            .read(taskControllerProvider.notifier)
            .createTask(
              TaskDraft(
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
                reminders: _reminders,
                url: _urlController.text,
                repeatKind: _repeatKind,
                repeatInterval: _repeatInterval,
                repeatConfig: repeatConfig,
                repeatUntil:
                    _repeatKind != TaskRepeatKind.none &&
                        _repeatEndType == 'date'
                    ? _repeatUntil ?? dueDate
                    : null,
              ),
            );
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
                url: _urlController.text,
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
        note: _noteController.text.trim(),
        url: _urlController.text.trim(),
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
        reminders: _reminders,
        repeatKind: _repeatKind,
        repeatInterval: _repeatInterval,
        repeatUntil: draftRepeatUntil,
        repeatConfig: repeatConfig,
        status: _completed ? TaskStatus.completed : TaskStatus.open,
        completedAt: _completed ? task.completedAt ?? now : null,
        updatedAt: now,
      );
      final merged = mergeTaskEditorChanges(
        opened: opened,
        draft: draft,
        latest: task,
        repeatEdited: _repeatEdited(opened),
        now: now,
      );
      if (!taskEditorContentEquals(merged, task)) {
        ref.read(taskControllerProvider.notifier).saveTask(merged);
      }
      Navigator.of(context).pop(true);
    } on Exception catch (error) {
      setState(() => _error = error.toString());
    }
  }

  static const _deepEquality = DeepCollectionEquality();

  bool _repeatEdited(Task opened) {
    if (_repeatKind != opened.repeatKind ||
        _repeatInterval != opened.repeatInterval ||
        !_sameDate(_repeatUntil, opened.repeatUntil) ||
        !_deepEquality.equals(_repeatConfig, opened.repeatConfig)) {
      return true;
    }
    final rawExcluded = opened.repeatConfig['excludeDates'];
    final openedExcluded = rawExcluded is List
        ? rawExcluded.whereType<String>().toSet()
        : const <String>{};
    final currentExcluded = _excludeDates.toSet();
    return currentExcluded.length != openedExcluded.length ||
        !currentExcluded.containsAll(openedExcluded);
  }

  static bool _sameDate(DateTime? left, DateTime? right) {
    if (left == null) return right == null;
    if (right == null) return false;
    return isoDate(left) == isoDate(right);
  }

  Map<String, dynamic> _resolvedRepeatConfig() {
    return resolveRepeatEditorConfig(
      kind: _repeatKind,
      repeatInterval: _repeatInterval,
      config: _repeatConfig,
      dueDate: _dueDate,
      endType: _repeatEndType,
      repeatUntil: _repeatUntil,
      endCount: _repeatEndCount,
      weekDays: _repeatWeekDays,
      excludeDates: _excludeDates,
    );
  }

  static void _clearRepeatKindFields(Map<String, dynamic> config) {
    clearRepeatEditorKindFields(config);
  }

  Future<void> _delete() async {
    final taskId = widget.taskId;
    if (taskId == null) return;
    final task = _task;
    if (task == null) {
      setState(() => _error = '任务已移除，无法继续操作');
      return;
    }
    final repeatingSeries = task.repeats;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(repeatingSeries ? '删除重复系列？' : '删除任务？'),
        content: Text(
          repeatingSeries
              ? '这会删除整个重复系列，其他日期也不会再出现。'
              : '删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。',
        ),
        actions: qhDialogActions(context, [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ]),
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    ref.read(taskControllerProvider.notifier).moveToTrash(taskId);
    Navigator.of(context).pop(true);
    showQhMessage(
      messenger,
      repeatingSeries ? '已删除重复系列' : '已删除任务',
      actionLabel: '撤销',
      onAction: () {
        ref.read(taskControllerProvider.notifier).restoreFromTrash(taskId);
      },
    );
  }

  Future<void> _skipOccurrence() async {
    final taskId = widget.taskId;
    final occurrence = widget.occurrenceDate;
    if (taskId == null || occurrence == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('跳过本次？'),
        content: const Text('这只会跳过当前日期的一次重复任务，其他日期不受影响。'),
        actions: qhDialogActions(context, [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('跳过本次'),
          ),
        ]),
      ),
    );
    if (confirmed != true || !mounted) return;
    ref.read(taskControllerProvider.notifier).setOccurrenceOverride(
      taskId,
      occurrence,
      const {'deleted': true},
    );
    Navigator.of(context).pop(true);
  }

  Future<bool> _handleBack() async {
    if (!_dirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('放弃未保存的修改？'),
        content: const Text('当前编辑内容还没有保存，保存或放弃后再关闭。'),
        actions: qhDialogActions(context, [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('继续编辑'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: QhPalette.of(context).highRed,
            ),
            child: const Text('放弃修改'),
          ),
        ]),
      ),
    );
    return discard ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final state = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final task = _task ?? _openedTask;
    if (widget.taskId != null && task == null) {
      return const SizedBox.shrink();
    }
    if (_showAdvanced) {
      return _buildAdvancedView(context);
    }
    final screenHeight = MediaQuery.sizeOf(context).height;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final projectTags = organizer.tags
        .where((tag) => tag.projectId == _projectId && !tag.deleted)
        .toList(growable: false);
    final tagNames = {for (final tag in projectTags) tag.id: tag.name};
    final projectOptions =
        state.projects.any((project) => project.id == _projectId)
        ? state.projects
        : [state.project(_projectId), ...state.projects];
    final peekContentHeight =
        QhControl.taskRowMinHeight * 4 +
        QhSpacing.xl +
        _checklist.length * QhControl.minTouch +
        (_labels.isNotEmpty ? QhControl.minTouch : 0);
    final peekMax = math.min(
      QhControl.taskDetailPeekMaxHeight,
      screenHeight * 0.78,
    );
    final peekHeight = peekContentHeight
        .clamp(QhControl.taskDetailPeekMinHeight, peekMax)
        .toDouble();
    final available = screenHeight - viewInsets.bottom;
    final availableMax = (available - 12)
        .clamp(QhControl.taskDetailPeekMinHeight, screenHeight)
        .toDouble();
    final readHeight = availableMax;
    final editHeight = availableMax;
    final targetHeight = switch (_mode) {
      _DetailMode.peek => peekHeight,
      _DetailMode.read => readHeight,
      _DetailMode.edit => editHeight,
    };
    final height = (_dragHeight ?? targetHeight)
        .clamp(peekHeight * 0.78, readHeight)
        .toDouble();
    _dragMin = peekHeight * 0.78;
    _dragMax = _mode == _DetailMode.edit ? editHeight : readHeight;
    final editing = _mode == _DetailMode.edit;
    final showSave = widget.taskId == null || editing || _dirty;
    final actionsAtTop =
        QhAppearanceScope.layoutOf(context, 'actions', page: 'editor') == 'top';
    final saveButton = Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.editorDocument,
        QhSpacing.xs,
        QhSpacing.editorDocument,
        QhSpacing.sm,
      ),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          key: const ValueKey('task-editor-save'),
          onPressed: _save,
          child: const Text('保存任务'),
        ),
      ),
    );

    void handleDragStart(DragStartDetails _) {
      setState(() {
        _dragHeight = targetHeight;
        _dragMin = peekHeight * 0.78;
        _dragMax = editing ? editHeight : readHeight;
      });
    }

    void handleDragUpdate(DragUpdateDetails details) {
      if (_dragHeight == null) return;
      setState(() {
        _dragHeight = (_dragHeight! - details.delta.dy).clamp(
          _dragMin,
          _dragMax,
        );
      });
    }

    void handleDragEnd(DragEndDetails details) {
      final current = _dragHeight ?? targetHeight;
      final velocity = details.primaryVelocity ?? 0;
      final midpoint = (peekHeight + readHeight) / 2;
      final wasPeek = _mode == _DetailMode.peek;
      setState(() => _dragHeight = null);
      if (wasPeek) {
        if (velocity < -350 || current > midpoint) {
          setState(() => _mode = _DetailMode.read);
        } else if (velocity > 350) {
          _handleSheetBack();
        }
      }
    }

    Widget dragRegion(Widget child) {
      if (_mode != _DetailMode.peek) return child;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: handleDragStart,
        onVerticalDragUpdate: handleDragUpdate,
        onVerticalDragEnd: handleDragEnd,
        onVerticalDragCancel: () => setState(() => _dragHeight = null),
        child: child,
      );
    }

    return AnimatedPadding(
      duration: const Duration(milliseconds: QhMotionMs.quickMs),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: PopScope(
        canPop: !_dirty && !editing,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _handleSheetBack();
        },
        child: Align(
          alignment: Alignment.bottomCenter,
          child: AnimatedContainer(
            duration: _dragHeight == null
                ? const Duration(milliseconds: QhMotionMs.emphasizedMs)
                : Duration.zero,
            curve: Curves.easeOutCubic,
            height: height,
            width: double.infinity,
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(QhRadii.sheet),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  dragRegion(
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_mode == _DetailMode.peek)
                          Semantics(
                            button: true,
                            label: '全屏查看',
                            child: InkWell(
                              onTap: () =>
                                  setState(() => _mode = _DetailMode.read),
                              child: SizedBox(
                                height: 22,
                                width: double.infinity,
                                child: Center(
                                  child: Container(
                                    width: 36,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: palette.line,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        _buildDetailHeader(
                          context,
                          task: task,
                          projectOptions: projectOptions,
                        ),
                      ],
                    ),
                  ),
                  if (showSave && actionsAtTop) saveButton,
                  Expanded(
                    child: SingleChildScrollView(
                      key: const ValueKey('editor-document'),
                      physics: _mode == _DetailMode.peek
                          ? const NeverScrollableScrollPhysics()
                          : const ClampingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        QhSpacing.editorDocument,
                        QhSpacing.xxs,
                        QhSpacing.editorDocument,
                        QhSpacing.xs,
                      ),
                      child: _buildDetailDocument(
                        context,
                        task: task,
                        tagNames: tagNames,
                      ),
                    ),
                  ),
                  _buildDetailTools(context),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: QhSpacing.editorDocument,
                      ),
                      child: Text(
                        _error!,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: palette.highRed),
                      ),
                    ),
                  if (showSave && !actionsAtTop) saveButton,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleSheetBack() async {
    if (_showAdvanced) {
      setState(() => _showAdvanced = false);
      return;
    }
    FocusScope.of(context).unfocus();
    if (_mode == _DetailMode.edit) {
      if (widget.taskId != null && !_dirty) {
        setState(() => _mode = _DetailMode.peek);
        return;
      }
      if (widget.taskId == null && !_dirty) {
        Navigator.of(context).pop();
        return;
      }
    }
    final shouldPop = await _handleBack();
    if (shouldPop && mounted) Navigator.of(context).pop();
  }

  void _enterEdit({required bool title}) {
    FocusScope.of(context).unfocus();
    setState(() => _mode = _DetailMode.edit);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      (title ? _titleFocus : _noteFocus).requestFocus();
    });
  }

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
            onSelected: (value) => setState(() {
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
                setState(() {
                  if (_mode == _DetailMode.peek) _mode = _DetailMode.read;
                  _showAdvanced = true;
                });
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
            onChanged: (_) => setState(() => _dirty = true),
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
            onChanged: (_) => setState(() => _dirty = true),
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
              onChanged: (value) => setState(() {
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
                        setState(() {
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
                onPressed: () => setState(() {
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
                          onDeleted: () => setState(() {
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
                  onChanged: (value) => setState(() {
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

  Future<void> _showScheduleSheet() async {
    var date = _dueDate;
    var endDate = _endDate;
    var time = _dueTimeMinutes;
    var endTime = _endTimeMinutes;
    var reminders = List<TaskReminder>.of(_reminders);
    var repeat = _repeatKind;
    final today = dateOnly(DateTime.now());
    final result = await showModalBottomSheet<_DetailScheduleValue>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final palette = QhPalette.of(context);
          Future<void> pickDate() async {
            final picked = await showDatePicker(
              context: context,
              initialDate: date ?? today,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (picked != null) {
              setSheetState(() {
                date = dateOnly(picked);
                if (endDate != null && endDate!.isBefore(date!)) {
                  endDate = date;
                }
              });
            }
          }

          Future<void> pickEndDate() async {
            final first = date ?? today;
            final picked = await showDatePicker(
              context: context,
              initialDate: endDate == null || endDate!.isBefore(first)
                  ? first
                  : endDate!,
              firstDate: first,
              lastDate: DateTime(2100),
            );
            if (picked != null) {
              setSheetState(() {
                date ??= first;
                endDate = dateOnly(picked);
              });
            }
          }

          Future<int?> pickTime(int initial) async {
            final picked = await showTimePicker(
              context: context,
              initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(alwaysUse24HourFormat: true),
                child: child!,
              ),
            );
            return picked == null ? null : picked.hour * 60 + picked.minute;
          }

          return Material(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(QhRadii.sheet),
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.lg,
                  QhSpacing.xs,
                  QhSpacing.lg,
                  QhSpacing.md,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: QhSpacing.sm),
                        decoration: BoxDecoration(
                          color: palette.line,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Text(
                      '日期与时间',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: QhSpacing.sm),
                    Wrap(
                      spacing: QhSpacing.xs,
                      runSpacing: QhSpacing.xs,
                      children: [
                        ChoiceChip(
                          label: const Text('今天'),
                          selected: date == today,
                          onSelected: (_) => setSheetState(() => date = today),
                        ),
                        ChoiceChip(
                          label: const Text('明天'),
                          selected: date == addCalendarDays(today, 1),
                          onSelected: (_) => setSheetState(
                            () => date = addCalendarDays(today, 1),
                          ),
                        ),
                        ActionChip(
                          avatar: const Icon(
                            Symbols.calendar_today_rounded,
                            size: 18,
                          ),
                          label: Text(
                            date == null
                                ? '选择日期'
                                : taskRowDateLabel(date!, today),
                          ),
                          onPressed: pickDate,
                        ),
                        if (date != null)
                          ActionChip(
                            avatar: const Icon(Symbols.close_rounded, size: 16),
                            label: const Text('清除日期'),
                            onPressed: () => setSheetState(() {
                              date = null;
                              endDate = null;
                              time = null;
                              endTime = null;
                            }),
                          ),
                        ActionChip(
                          avatar: const Icon(Symbols.event_rounded, size: 18),
                          label: Text(
                            endDate == null
                                ? '结束日期'
                                : taskRowDateLabel(endDate!, today),
                          ),
                          onPressed: pickEndDate,
                        ),
                        if (endDate != null)
                          ActionChip(
                            avatar: const Icon(Symbols.close_rounded, size: 16),
                            label: const Text('清除结束'),
                            onPressed: () => setSheetState(() {
                              endDate = null;
                              endTime = null;
                            }),
                          ),
                      ],
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Symbols.schedule_rounded),
                      title: const Text('时间'),
                      subtitle: Text(
                        time == null ? '全天' : formatWallTime(time!),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () => setSheetState(() {
                              time = null;
                              endTime = null;
                            }),
                            child: const Text('全天'),
                          ),
                          TextButton(
                            onPressed: () async {
                              final picked = await pickTime(time ?? 9 * 60);
                              if (picked != null) {
                                setSheetState(() => time = picked);
                              }
                            },
                            child: const Text('选择时间'),
                          ),
                        ],
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Symbols.event_rounded),
                      title: const Text('结束时间'),
                      subtitle: Text(
                        endTime == null ? '未设置' : formatWallTime(endTime!),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (endTime != null)
                            TextButton(
                              onPressed: () =>
                                  setSheetState(() => endTime = null),
                              child: const Text('清除'),
                            ),
                          TextButton(
                            onPressed: () async {
                              final picked = await pickTime(
                                endTime ?? time ?? 10 * 60,
                              );
                              if (picked != null) {
                                setSheetState(() {
                                  date ??= today;
                                  endDate ??= date;
                                  endTime = picked;
                                });
                              }
                            },
                            child: const Text('选择时间'),
                          ),
                        ],
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Symbols.notifications_rounded),
                      title: const Text('提醒'),
                      subtitle: Text(
                        reminders.isEmpty
                            ? '不提醒'
                            : reminders
                                  .map(
                                    (item) => formatWallTime(item.minuteOfDay),
                                  )
                                  .join('、'),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: reminders.isEmpty
                                ? null
                                : () => setSheetState(() => reminders = []),
                            child: const Text('清除'),
                          ),
                          TextButton(
                            onPressed: () async {
                              final picked = await pickTime(
                                (time ?? 9 * 60) - 10,
                              );
                              if (picked == null) return;
                              setSheetState(() {
                                date ??= today;
                                reminders = [
                                  ...reminders,
                                  TaskReminder(
                                    id: const Uuid().v4(),
                                    minuteOfDay: picked,
                                  ),
                                ];
                              });
                            },
                            child: const Text('添加'),
                          ),
                        ],
                      ),
                    ),
                    Text('重复', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: QhSpacing.xs),
                    Wrap(
                      spacing: QhSpacing.xs,
                      runSpacing: QhSpacing.xs,
                      children: [
                        for (final kind in TaskRepeatKind.values)
                          ChoiceChip(
                            label: Text(kind.label),
                            selected: repeat == kind,
                            onSelected: (_) =>
                                setSheetState(() => repeat = kind),
                          ),
                      ],
                    ),
                    const SizedBox(height: QhSpacing.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('取消'),
                        ),
                        const SizedBox(width: QhSpacing.xs),
                        FilledButton(
                          onPressed: () {
                            if (date == null &&
                                (time != null ||
                                    endDate != null ||
                                    endTime != null ||
                                    reminders.isNotEmpty ||
                                    repeat != TaskRepeatKind.none)) {
                              date = today;
                            }
                            if (endDate != null &&
                                (date == null || endDate!.isBefore(date!))) {
                              endDate = date;
                            }
                            Navigator.of(context).pop(
                              _DetailScheduleValue(
                                date: date,
                                dueTime: time,
                                endDate: endDate,
                                endTime: endTime,
                                reminders: reminders,
                                repeat: repeat,
                              ),
                            );
                          },
                          child: const Text('应用'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    final repeatChanged = result.repeat != _repeatKind;
    setState(() {
      _dueDate = result.date;
      _endDate = result.endDate;
      _dueTimeMinutes = result.dueTime;
      _endTimeMinutes = result.endTime;
      _reminders = result.reminders;
      _dirty = true;
      _error = null;
    });
    if (repeatChanged) _selectRepeatKind(result.repeat);
  }

  Future<void> _showChecklistSheet() async {
    var items = List<TaskChecklistItem>.of(_checklist);
    final addController = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final palette = QhPalette.of(context);
          void addItem() {
            final value = addController.text.trim();
            if (value.isEmpty) return;
            setSheetState(() {
              items = [
                ...items,
                TaskChecklistItem(
                  id: const Uuid().v4(),
                  title: value,
                  sortOrder: items.length,
                ),
              ];
              addController.clear();
            });
          }

          return Material(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(QhRadii.sheet),
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  QhSpacing.lg,
                  QhSpacing.xs,
                  QhSpacing.lg,
                  QhSpacing.md + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: QhSpacing.sm),
                        decoration: BoxDecoration(
                          color: palette.line,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '待办',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _checklist = items;
                              _dirty = true;
                            });
                            Navigator.of(context).pop();
                          },
                          child: const Text('完成'),
                        ),
                      ],
                    ),
                    if (items.isNotEmpty)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 260),
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (var index = 0; index < items.length; index++)
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                value: items[index].completed,
                                title: Text(items[index].title),
                                secondary: IconButton(
                                  tooltip: '移除待办',
                                  onPressed: () => setSheetState(() {
                                    items = [
                                      ...items.sublist(0, index),
                                      ...items.sublist(index + 1),
                                    ];
                                  }),
                                  icon: const Icon(
                                    Symbols.close_rounded,
                                    size: 18,
                                  ),
                                ),
                                onChanged: (value) => setSheetState(() {
                                  items = [
                                    for (var i = 0; i < items.length; i++)
                                      i == index
                                          ? items[i].copyWith(
                                              completed: value ?? false,
                                            )
                                          : items[i],
                                  ];
                                }),
                              ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: addController,
                            decoration: const InputDecoration(
                              hintText: '添加待办步骤',
                            ),
                            onSubmitted: (_) => addItem(),
                          ),
                        ),
                        const SizedBox(width: QhSpacing.xs),
                        IconButton.filled(
                          tooltip: '添加待办',
                          onPressed: addItem,
                          icon: const Icon(Symbols.add_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    addController.dispose();
  }

  Future<void> _showTagPicker() async {
    final organizer = ref.read(organizerControllerProvider);
    final projectTags = organizer.tags
        .where((tag) => tag.projectId == _projectId && !tag.deleted)
        .toList(growable: false);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final palette = QhPalette.of(context);
          bool selected(TaskTag tag) {
            return _labels.contains(tag.id) ||
                _labels.any(
                  (label) => label.toLowerCase() == tag.name.toLowerCase(),
                );
          }

          return Material(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(QhRadii.sheet),
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.lg,
                  QhSpacing.xs,
                  QhSpacing.lg,
                  QhSpacing.md,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: QhSpacing.sm),
                        decoration: BoxDecoration(
                          color: palette.line,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '选择标签',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('完成'),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: QhSpacing.xs,
                      runSpacing: QhSpacing.xs,
                      children: [
                        for (final tag in projectTags)
                          FilterChip(
                            label: Text('#${tag.name}'),
                            selected: selected(tag),
                            onSelected: (value) {
                              setSheetState(() {
                                if (value) {
                                  _labels = [
                                    ..._labels.where(
                                      (label) =>
                                          label != tag.id &&
                                          label.toLowerCase() !=
                                              tag.name.toLowerCase(),
                                    ),
                                    tag.id,
                                  ];
                                } else {
                                  _labels = _labels
                                      .where(
                                        (label) =>
                                            label != tag.id &&
                                            label.toLowerCase() !=
                                                tag.name.toLowerCase(),
                                      )
                                      .toList();
                                }
                                _dirty = true;
                              });
                            },
                          ),
                        ActionChip(
                          avatar: const Icon(Symbols.add_rounded, size: 16),
                          label: const Text('新建标签'),
                          onPressed: () async {
                            await _addLabel();
                            if (mounted) setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildAdvancedView(BuildContext context) {
    final palette = QhPalette.of(context);
    final state = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final task = _task ?? _openedTask;
    final height = MediaQuery.sizeOf(context).height;
    final viewInsets = MediaQuery.viewInsetsOf(context);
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
    return AnimatedPadding(
      duration: const Duration(milliseconds: QhMotionMs.quickMs),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SizedBox(
        height: height * 0.94,
        child: PopScope(
          canPop: !_dirty && !_showAdvanced,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop) return;
            if (_showAdvanced) {
              setState(() => _showAdvanced = false);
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
                        onPressed: () => setState(() => _showAdvanced = false),
                        icon: const Icon(Symbols.arrow_back_rounded),
                      ),
                      Expanded(
                        child: Text(
                          widget.occurrenceDate != null ? '本次任务属性' : '任务属性',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      TextButton(onPressed: _save, child: const Text('保存')),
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
                            borderRadius: BorderRadius.circular(QhRadii.md),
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
                                : taskDateLabel(_dueDate!, DateTime.now()),
                            onTap: _pickDate,
                          ),
                          _DateAction(
                            icon: Symbols.schedule_rounded,
                            label: _dueTimeMinutes == null
                                ? '设置时间'
                                : formatWallTime(_dueTimeMinutes!),
                            onTap: _dueTimeMinutes == null && _dueDate == null
                                ? () async {
                                    await _pickDate();
                                    if (_dueDate != null) await _pickTime();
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
                                setState(() {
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
                                setState(() {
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
                                setState(() {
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
                                formatWallTime(_reminders[index].minuteOfDay),
                              ),
                              onDeleted: () {
                                setState(() {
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
                          padding: const EdgeInsets.only(top: QhSpacing.xs),
                          child: Text(
                            '提醒需要任务日期；设置日期后才会登记到系统。',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: QhPalette.of(context).mutedStrong,
                                ),
                          ),
                        ),
                      const SizedBox(height: QhSpacing.lg),
                      _FieldLabel(title: '重复', icon: Symbols.repeat_rounded),
                      const SizedBox(height: QhSpacing.xs),
                      Wrap(
                        spacing: QhSpacing.xs,
                        runSpacing: QhSpacing.xs,
                        children: [
                          for (final repeat in TaskRepeatKind.values)
                            ChoiceChip(
                              label: Text(repeat.label),
                              selected: _repeatKind == repeat,
                              onSelected: (_) => _selectRepeatKind(repeat),
                            ),
                        ],
                      ),
                      if (_repeatKind == TaskRepeatKind.yearlyLunar &&
                          _dueDate != null)
                        Padding(
                          padding: const EdgeInsets.only(top: QhSpacing.xs),
                          child: Builder(
                            builder: (context) {
                              final lunar = LunarCalendar.fromSolar(_dueDate!);
                              if (lunar == null) return const SizedBox.shrink();
                              return Text(
                                '${LunarCalendar.repeatLabel(lunar.month, lunar.day, isLeapMonth: lunar.isLeapMonth)}；修改任务日期可同步调整',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: QhPalette.of(context).mutedStrong,
                                    ),
                              );
                            },
                          ),
                        ),
                      if (_repeatKind != TaskRepeatKind.none) ...[
                        const SizedBox(height: QhSpacing.xs),
                        Row(
                          children: [
                            Text(
                              _repeatKind == TaskRepeatKind.ebbinghaus
                                  ? '之后每'
                                  : '间隔',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(width: QhSpacing.xs),
                            SizedBox(
                              width: 76,
                              child: TextFormField(
                                initialValue:
                                    _repeatKind == TaskRepeatKind.ebbinghaus &&
                                        _repeatConfig['interval'] is int
                                    ? '${_repeatConfig['interval']}'
                                    : '$_repeatInterval',
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  suffixText:
                                      _repeatKind == TaskRepeatKind.ebbinghaus
                                      ? '天'
                                      : null,
                                ),
                                onChanged: (value) {
                                  final parsed = int.tryParse(value);
                                  if (parsed == null ||
                                      parsed < 1 ||
                                      parsed > 99) {
                                    return;
                                  }
                                  setState(() {
                                    _repeatInterval = parsed;
                                    if (_repeatKind ==
                                        TaskRepeatKind.ebbinghaus) {
                                      _repeatConfig = {
                                        ..._repeatConfig,
                                        'interval': parsed,
                                      };
                                    }
                                    _dirty = true;
                                  });
                                },
                              ),
                            ),
                          ],
                        ),
                        if (_repeatKind == TaskRepeatKind.weekly ||
                            _repeatKind == TaskRepeatKind.custom) ...[
                          const SizedBox(height: QhSpacing.sm),
                          Text(
                            '星期',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: QhSpacing.xs),
                          Wrap(
                            spacing: QhSpacing.xs,
                            runSpacing: QhSpacing.xs,
                            children: [
                              for (var day = 0; day < 7; day++)
                                FilterChip(
                                  label: Text(
                                    '周${const ['日', '一', '二', '三', '四', '五', '六'][day]}',
                                  ),
                                  selected: _repeatWeekDays.contains(day),
                                  onSelected: (selected) {
                                    final next = {..._repeatWeekDays};
                                    if (selected) {
                                      next.add(day);
                                    } else if (next.length > 1) {
                                      next.remove(day);
                                    }
                                    setState(() {
                                      _repeatWeekDays = next;
                                      _repeatConfig = {
                                        ..._repeatConfig,
                                        'weekDays': next.toList()..sort(),
                                      };
                                      _dirty = true;
                                    });
                                  },
                                ),
                            ],
                          ),
                        ],
                        if (_repeatKind == TaskRepeatKind.ebbinghaus)
                          Padding(
                            padding: const EdgeInsets.only(top: QhSpacing.xs),
                            child: Text(
                              '从任务日期起按 1、2、4、7、15 天复习；最后一次复习后按上方间隔继续。',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: palette.mutedStrong),
                            ),
                          ),
                        const SizedBox(height: QhSpacing.sm),
                        Text(
                          '结束条件',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: QhSpacing.xs),
                        Wrap(
                          spacing: QhSpacing.xs,
                          runSpacing: QhSpacing.xs,
                          children: [
                            for (final entry in const [
                              ('never', '永不结束'),
                              ('date', '指定日期'),
                              ('count', '重复次数'),
                            ])
                              ChoiceChip(
                                label: Text(entry.$2),
                                selected: _repeatEndType == entry.$1,
                                onSelected: (_) => setState(() {
                                  _repeatEndType = entry.$1;
                                  if (entry.$1 == 'never') {
                                    _repeatUntil = null;
                                    _repeatConfig =
                                        {..._repeatConfig, 'endType': 'never'}
                                          ..remove('endDate')
                                          ..remove('endCount');
                                  } else if (entry.$1 == 'date') {
                                    _repeatUntil ??= _dueDate;
                                    if (_repeatUntil != null) {
                                      _repeatConfig = {
                                        ..._repeatConfig,
                                        'endType': 'date',
                                        'endDate': isoDate(_repeatUntil!),
                                      }..remove('endCount');
                                    }
                                  } else {
                                    _repeatConfig = {
                                      ..._repeatConfig,
                                      'endType': 'count',
                                      'endCount': _repeatEndCount,
                                    }..remove('endDate');
                                  }
                                  _dirty = true;
                                }),
                              ),
                          ],
                        ),
                        if (_repeatEndType == 'date') ...[
                          const SizedBox(height: QhSpacing.xs),
                          OutlinedButton(
                            onPressed: _pickRepeatUntil,
                            child: Text(
                              _repeatUntil == null
                                  ? '选择结束日期'
                                  : '至 ${_repeatUntil!.year}年${_repeatUntil!.month}月${_repeatUntil!.day}日',
                            ),
                          ),
                        ],
                        if (_repeatEndType == 'count') ...[
                          const SizedBox(height: QhSpacing.xs),
                          Row(
                            children: [
                              Text(
                                '共',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(width: QhSpacing.xs),
                              SizedBox(
                                width: 88,
                                child: TextFormField(
                                  initialValue: '$_repeatEndCount',
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    suffixText: '次',
                                  ),
                                  onChanged: (value) {
                                    final parsed = int.tryParse(value);
                                    if (parsed == null ||
                                        parsed < 1 ||
                                        parsed > 9999) {
                                      return;
                                    }
                                    setState(() {
                                      _repeatEndCount = parsed;
                                      _repeatConfig = {
                                        ..._repeatConfig,
                                        'endCount': parsed,
                                      };
                                      _dirty = true;
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: QhSpacing.sm),
                        Wrap(
                          spacing: QhSpacing.xs,
                          runSpacing: QhSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final date in _excludeDates)
                              InputChip(
                                label: Text('排除 $date'),
                                onDeleted: () => setState(() {
                                  _excludeDates = _excludeDates
                                      .where((item) => item != date)
                                      .toList();
                                  _dirty = true;
                                }),
                              ),
                            ActionChip(
                              avatar: const Icon(
                                Symbols.event_busy_rounded,
                                size: 16,
                              ),
                              label: const Text('排除日期'),
                              onPressed: _pickExcludeDate,
                            ),
                          ],
                        ),
                        if (instanceEntries.isNotEmpty) ...[
                          const SizedBox(height: QhSpacing.sm),
                          Text(
                            '单次调整',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: QhSpacing.xs),
                          Container(
                            decoration: BoxDecoration(
                              color: palette.surface,
                              borderRadius: BorderRadius.circular(QhRadii.md),
                              border: Border.all(color: palette.line),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                for (
                                  var index = 0;
                                  index < instanceEntries.length;
                                  index++
                                ) ...[
                                  if (index > 0)
                                    Divider(height: 1, color: palette.line),
                                  Builder(
                                    builder: (context) {
                                      final date = instanceEntries[index].$1;
                                      final skipped = _occurrenceSkipped(
                                        instanceEntries[index].$2,
                                      );
                                      return ListTile(
                                        dense: true,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: QhSpacing.sm,
                                            ),
                                        leading: Icon(
                                          skipped
                                              ? Symbols.block_rounded
                                              : Symbols.edit_calendar_rounded,
                                          size: 20,
                                          color: skipped
                                              ? palette.highRed
                                              : palette.primary,
                                        ),
                                        title: Text(
                                          skipped ? '已跳过 $date' : '已调整 $date',
                                        ),
                                        trailing: TextButton(
                                          onPressed: () =>
                                              _updateInstanceOverride(
                                                date,
                                                skipped: skipped,
                                              ),
                                          child: Text(
                                            skipped ? '恢复本次' : '清除调整',
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: QhSpacing.lg),
                      _FieldLabel(title: '优先级', icon: Symbols.flag_rounded),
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
                                  setState(() {
                                    _priority = priority;
                                    _dirty = true;
                                  });
                                },
                              ),
                            )
                            .toList(growable: false),
                      ),
                      const SizedBox(height: QhSpacing.lg),
                      _FieldLabel(title: '分类', icon: Symbols.sell_rounded),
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
                                  setState(() {
                                    _categoryId = category.id;
                                    _dirty = true;
                                  });
                                },
                              ),
                            )
                            .toList(growable: false),
                      ),
                      const SizedBox(height: QhSpacing.lg),
                      _FieldLabel(
                        title: '上级任务',
                        icon: Symbols.account_tree_rounded,
                      ),
                      const SizedBox(height: QhSpacing.xs),
                      Builder(
                        builder: (context) {
                          final candidates = state.tasks
                              .where(
                                (item) =>
                                    item.id != widget.taskId &&
                                    !item.deleted &&
                                    !item.purged &&
                                    item.parentId == null &&
                                    item.repeatKind == TaskRepeatKind.none,
                              )
                              .toList();
                          if (_parentId != null &&
                              !candidates.any((item) => item.id == _parentId)) {
                            final currentParent = state.tasks
                                .where((item) => item.id == _parentId)
                                .firstOrNull;
                            if (currentParent != null) {
                              candidates.add(currentParent);
                            }
                          }
                          return DropdownButtonFormField<String>(
                            initialValue:
                                _parentId != null &&
                                    candidates.any(
                                      (item) => item.id == _parentId,
                                    )
                                ? _parentId
                                : '',
                            isExpanded: true,
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('无上级任务'),
                              ),
                              for (final candidate in candidates)
                                DropdownMenuItem(
                                  value: candidate.id,
                                  child: Text(
                                    candidate.title,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (value) {
                              setState(() {
                                _parentId = value == null || value.isEmpty
                                    ? null
                                    : value;
                                _dirty = true;
                              });
                            },
                          );
                        },
                      ),
                      const SizedBox(height: QhSpacing.lg),
                      _FieldLabel(title: '清单', icon: Symbols.inbox_rounded),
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
                          if (value == null || value == _projectId) return;
                          _changeProject(value);
                        },
                      ),
                      const SizedBox(height: QhSpacing.lg),
                      _FieldLabel(
                        title: '看板列',
                        icon: Symbols.view_kanban_rounded,
                      ),
                      const SizedBox(height: QhSpacing.xs),
                      Wrap(
                        spacing: QhSpacing.xs,
                        runSpacing: QhSpacing.xs,
                        children: [
                          ChoiceChip(
                            label: const Text('默认'),
                            selected: _kanbanColumnId.isEmpty,
                            onSelected: (_) => setState(() {
                              _kanbanColumnId = '';
                              _dirty = true;
                            }),
                          ),
                          for (final column in organizer.columnsFor(_projectId))
                            if (column.id != 'completed' &&
                                column.id != 'abandoned')
                              ChoiceChip(
                                label: Text(column.name),
                                selected: _kanbanColumnId == column.id,
                                onSelected: (_) => setState(() {
                                  _kanbanColumnId = column.id;
                                  _dirty = true;
                                }),
                              ),
                        ],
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
                                setState(() {
                                  _labels = _labels
                                      .where((item) => item != label)
                                      .toList();
                                  _dirty = true;
                                });
                              },
                            ),
                          ),
                          ActionChip(
                            avatar: const Icon(Symbols.add_rounded, size: 16),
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
                                  setState(() {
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
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(item.title),
                          secondary: IconButton(
                            tooltip: '移除子步骤',
                            onPressed: () {
                              setState(() {
                                _checklist = _checklist
                                    .where((value) => value.id != item.id)
                                    .toList();
                                _dirty = true;
                              });
                            },
                            icon: const Icon(Symbols.close_rounded, size: 18),
                          ),
                          onChanged: (value) {
                            setState(() {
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
                      _FieldLabel(title: '链接', icon: Symbols.link_rounded),
                      const SizedBox(height: QhSpacing.xs),
                      TextField(
                        controller: _urlController,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(hintText: 'https://'),
                        onChanged: (_) => _markDirty(),
                      ),
                      const SizedBox(height: QhSpacing.lg),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('置顶任务'),
                        value: _pinned,
                        onChanged: (value) {
                          setState(() {
                            _pinned = value;
                            _dirty = true;
                          });
                        },
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: QhSpacing.sm),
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
                          icon: const Icon(Symbols.delete_rounded, size: 18),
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
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Row(
      children: [
        Icon(icon, size: 18, color: palette.mutedStrong),
        const SizedBox(width: 6),
        Text(title, style: Theme.of(context).textTheme.titleSmall),
      ],
    );
  }
}

class _DateAction extends StatelessWidget {
  const _DateAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 17),
      label: Text(label),
      onPressed: onTap,
    );
  }
}

class _DetailScheduleValue {
  const _DetailScheduleValue({
    required this.date,
    required this.dueTime,
    required this.endDate,
    required this.endTime,
    required this.reminders,
    required this.repeat,
  });

  final DateTime? date;
  final int? dueTime;
  final DateTime? endDate;
  final int? endTime;
  final List<TaskReminder> reminders;
  final TaskRepeatKind repeat;
}

class _DetailToolButton extends StatelessWidget {
  const _DetailToolButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.value = '',
    this.active = false,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;
  final String value;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final foreground = active ? palette.primary : palette.mutedStrong;
    return Tooltip(
      message: semanticLabel,
      child: InkWell(
        borderRadius: BorderRadius.circular(QhRadii.input),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: foreground,
                  semanticLabel: semanticLabel,
                ),
                if (value.isNotEmpty) ...[
                  const SizedBox(width: 5),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: active ? palette.primary : palette.mutedStrong,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

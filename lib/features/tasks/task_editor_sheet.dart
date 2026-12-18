import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:uuid/uuid.dart';

import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/lunar_calendar.dart';

Future<bool?> showTaskEditor(
  BuildContext context,
  String taskId, {
  String? occurrenceDate,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) =>
        TaskEditorSheet(taskId: taskId, occurrenceDate: occurrenceDate),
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
  final choice = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    builder: (context) =>
        _TaskOccurrenceSheet(taskId: taskId, occurrenceDate: occurrenceDate),
  );
  if (!context.mounted || choice == null) return;
  if (choice == 'edit') {
    await showTaskEditor(context, taskId, occurrenceDate: occurrenceDate);
    return;
  }
  if (choice == 'edit_occurrence') {
    await showTaskOccurrenceEditor(
      context,
      taskId: taskId,
      occurrenceDate: occurrenceDate,
    );
    return;
  }
  final task = ProviderScope.containerOf(context, listen: false)
      .read(taskControllerProvider)
      .tasks
      .where((item) => item.id == taskId)
      .firstOrNull;
  if (task == null) return;
  final controller = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(taskControllerProvider.notifier);
  switch (choice) {
    case 'skip':
      controller.setOccurrenceOverride(taskId, occurrenceDate, const {
        'deleted': true,
      });
      return;
    case 'restore_skip':
      controller.setOccurrenceOverride(taskId, occurrenceDate, {
        'deleted': null,
        'date': occurrenceDate,
      });
      return;
    case 'complete':
    case 'reopen':
      controller.setOccurrenceCompleted(
        taskId,
        occurrenceDate,
        choice == 'complete',
      );
      return;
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

int? _parseClockMinutes(Object? value) {
  if (value is! String || value.isEmpty) return null;
  final parts = value.split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return hour * 60 + minute;
}

class _TaskOccurrenceSheet extends ConsumerWidget {
  const _TaskOccurrenceSheet({
    required this.taskId,
    required this.occurrenceDate,
  });

  final String taskId;
  final String occurrenceDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final task = ref
        .watch(taskControllerProvider)
        .tasks
        .where((item) => item.id == taskId)
        .firstOrNull;
    final palette = QhPalette.of(context);
    final state = task == null
        ? const <String, dynamic>{}
        : _occurrenceState(task, occurrenceDate);
    final skipped = _occurrenceSkipped(state);
    final completed =
        task != null &&
        (task.completed || task.completedOccurrences.contains(occurrenceDate));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.lg,
          QhSpacing.md,
          QhSpacing.lg,
          QhSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              task?.title ?? '重复任务',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: QhSpacing.xs),
            Text(
              '实例日期 $occurrenceDate',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
            ),
            const SizedBox(height: QhSpacing.md),
            if (task != null && !task.completed && !skipped)
              ListTile(
                leading: Icon(
                  completed
                      ? Symbols.undo_rounded
                      : Symbols.check_circle_rounded,
                  color: palette.green,
                ),
                title: Text(completed ? '恢复本次' : '完成本次'),
                onTap: () => Navigator.of(
                  context,
                ).pop(completed ? 'reopen' : 'complete'),
              ),
            if (task != null && !skipped)
              ListTile(
                leading: Icon(
                  Symbols.edit_calendar_rounded,
                  color: palette.primary,
                ),
                title: const Text('修改本次'),
                subtitle: const Text('仅调整这一天的标题、日期或时间'),
                onTap: () => Navigator.of(context).pop('edit_occurrence'),
              ),
            if (task != null)
              ListTile(
                leading: Icon(
                  skipped ? Symbols.restore_rounded : Symbols.block_rounded,
                  color: skipped ? palette.primary : palette.highRed,
                ),
                title: Text(skipped ? '恢复本次' : '跳过本次'),
                subtitle: Text(skipped ? '重新纳入这个日期' : '系列保留，这一天不再出现'),
                onTap: () => Navigator.of(
                  context,
                ).pop(skipped ? 'restore_skip' : 'skip'),
              ),
            ListTile(
              leading: Icon(
                Symbols.edit_calendar_rounded,
                color: palette.primary,
              ),
              title: const Text('编辑整个重复系列'),
              subtitle: const Text('修改会作用于全部重复日期'),
              onTap: () => Navigator.of(context).pop('edit'),
            ),
            ListTile(
              leading: Icon(Symbols.close_rounded, color: palette.mutedStrong),
              title: const Text('取消'),
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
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
  DateTime? _date;
  int? _timeMinutes;
  int? _baseTimeMinutes;
  bool _hasTimeOverride = false;
  Task? _task;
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
    _task = task;
    if (task == null) return;
    final state = _occurrenceState(task, widget.occurrenceDate);
    _titleController.text = state['title'] as String? ?? task.title;
    _noteController.text = state['note'] as String? ?? task.note;
    _date =
        parseIsoDate(state['date'] as String?) ??
        DateTime.parse(widget.occurrenceDate);
    _baseTimeMinutes = task.dueTimeMinutes;
    _hasTimeOverride =
        state.containsKey('time') || state.containsKey('dueTime');
    _timeMinutes = _hasTimeOverride
        ? (_parseClockMinutes(state['time']) ??
              _parseClockMinutes(state['dueTime']))
        : task.dueTimeMinutes;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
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
    if (picked != null) setState(() => _date = dateOnly(picked));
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
      setState(() {
        _timeMinutes = picked.hour * 60 + picked.minute;
        _hasTimeOverride = true;
      });
    }
  }

  void _save() {
    final task = _task;
    if (task == null) return;
    final title = _titleController.text.trim();
    if (title.isEmpty) return;
    final date = _date ?? DateTime.parse(widget.occurrenceDate);
    final selectedDate = isoDate(date);
    final selectedTime = _timeMinutes == null
        ? ''
        : formatWallTime(_timeMinutes!);
    final baseTime = _baseTimeMinutes == null
        ? ''
        : formatWallTime(_baseTimeMinutes!);
    final String? timeOverride;
    if (!_hasTimeOverride || selectedTime == baseTime) {
      timeOverride = null;
    } else {
      timeOverride = selectedTime;
    }
    final state = _occurrenceState(task, widget.occurrenceDate);
    final patch = <String, Object?>{
      'title': title == task.title ? null : title,
      'note': _noteController.text.trim() == task.note
          ? null
          : _noteController.text.trim(),
      'date': selectedDate == widget.occurrenceDate ? null : selectedDate,
      'time': timeOverride,
      if (state.containsKey('dueTime')) 'dueTime': null,
    };
    ref
        .read(taskControllerProvider.notifier)
        .setOccurrenceOverride(widget.taskId, widget.occurrenceDate, patch);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final task = _task;
    return AnimatedPadding(
      duration: const Duration(milliseconds: QhMotionMs.quickMs),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Material(
        color: palette.surface,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.lg,
              QhSpacing.md,
              QhSpacing.lg,
              QhSpacing.lg,
            ),
            child: task == null
                ? const Text('任务已不存在')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '修改本次实例',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: QhSpacing.xs),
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
                      const SizedBox(height: QhSpacing.md),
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
                              _date == null ? '选择日期' : isoDate(_date!),
                            ),
                            onPressed: _pickDate,
                          ),
                          ActionChip(
                            avatar: const Icon(
                              Symbols.schedule_rounded,
                              size: 18,
                            ),
                            label: Text(
                              _timeMinutes == null
                                  ? '选择时间'
                                  : formatWallTime(_timeMinutes!),
                            ),
                            onPressed: _pickTime,
                          ),
                          ChoiceChip(
                            label: const Text('全天'),
                            selected: _hasTimeOverride && _timeMinutes == null,
                            onSelected: (_) => setState(() {
                              _timeMinutes = null;
                              _hasTimeOverride = true;
                            }),
                          ),
                          ChoiceChip(
                            label: const Text('沿用系列'),
                            selected: !_hasTimeOverride,
                            onSelected: (_) => setState(() {
                              _timeMinutes = _baseTimeMinutes;
                              _hasTimeOverride = false;
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: QhSpacing.lg),
                      FilledButton(
                        onPressed: _save,
                        child: const Text('保存本次修改'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class TaskEditorSheet extends ConsumerStatefulWidget {
  const TaskEditorSheet({super.key, required this.taskId, this.occurrenceDate});

  final String taskId;
  final String? occurrenceDate;

  @override
  ConsumerState<TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends ConsumerState<TaskEditorSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _noteController;
  late final TextEditingController _urlController;
  late String _projectId;
  late String _categoryId;
  late TaskPriority _priority;
  late bool _pinned;
  String? _parentId;
  DateTime? _dueDate;
  int? _dueTimeMinutes;
  DateTime? _deadlineDate;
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
  bool _initialized = false;
  bool _dirty = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final task = ref
        .read(taskControllerProvider)
        .tasks
        .where((item) => item.id == widget.taskId)
        .firstOrNull;
    if (task == null) {
      _titleController = TextEditingController();
      _noteController = TextEditingController();
      _urlController = TextEditingController();
      _projectId = 'inbox';
      _categoryId = 'life';
      _priority = TaskPriority.none;
      _pinned = false;
      _parentId = null;
      _labels = [];
      _checklist = [];
      _reminders = [];
    } else {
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
      _deadlineDate = task.deadlineDate;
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
    }
    _initialized = true;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Task? get _task {
    return ref
        .read(taskControllerProvider)
        .tasks
        .where((item) => item.id == widget.taskId)
        .firstOrNull;
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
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
    final current = _instanceEntries
        .where((entry) => entry.$1 == date)
        .map((entry) => entry.$2)
        .firstOrNull;
    if (current == null) return;
    final patch = <String, Object?>{};
    if (skipped) {
      patch['deleted'] = null;
      patch['date'] = null;
    } else {
      for (final key in current.keys) {
        if (key != 'completed') patch[key] = null;
      }
    }
    if (patch.isEmpty) return;
    final updated = ref
        .read(taskControllerProvider.notifier)
        .setOccurrenceOverride(widget.taskId, date, patch);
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
        if (repeat == TaskRepeatKind.weekly ||
            repeat == TaskRepeatKind.custom) {
          if (_repeatWeekDays.isEmpty) {
            _repeatWeekDays = {anchor.weekday % 7};
          }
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

  void _save() {
    final task = _task;
    if (task == null) {
      Navigator.of(context).pop(false);
      return;
    }
    if (_titleController.text.trim().isEmpty) {
      setState(() => _error = '任务标题不能为空');
      return;
    }
    try {
      final repeatConfig = _resolvedRepeatConfig();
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
              deadlineDate: _deadlineDate,
              labels: _labels,
              checklistItems: _checklist,
              reminders: _reminders,
              repeatKind: _repeatKind,
              repeatInterval: _repeatInterval,
              repeatUntil:
                  _repeatKind != TaskRepeatKind.none && _repeatEndType == 'date'
                  ? _repeatUntil ?? _dueDate
                  : null,
              repeatConfig: repeatConfig,
              updatedAt: DateTime.now(),
            ),
          );
      Navigator.of(context).pop(true);
    } on Exception catch (error) {
      setState(() => _error = error.toString());
    }
  }

  Map<String, dynamic> _resolvedRepeatConfig() {
    if (_repeatKind == TaskRepeatKind.none) return const {};
    final config = Map<String, dynamic>.from(_repeatConfig)
      ..['enabled'] = true
      ..['type'] = _repeatKind.wireValue
      ..['interval'] = _repeatKind == TaskRepeatKind.ebbinghaus
          ? (_repeatConfig['interval'] is int ? _repeatConfig['interval'] : 15)
          : _repeatInterval;
    final anchor = _dueDate ?? dateOnly(DateTime.now());
    config['endType'] = _repeatEndType;
    if (_repeatEndType == 'date') {
      final end = _repeatUntil ?? anchor;
      config['endDate'] = isoDate(end);
      config.remove('endCount');
    } else if (_repeatEndType == 'count') {
      config['endCount'] = _repeatEndCount;
      config.remove('endDate');
    } else {
      config.remove('endDate');
      config.remove('endCount');
    }
    if (_excludeDates.isEmpty) {
      config.remove('excludeDates');
    } else {
      final sorted = [..._excludeDates]..sort();
      config['excludeDates'] = sorted;
    }
    if (_repeatKind == TaskRepeatKind.weekly ||
        _repeatKind == TaskRepeatKind.custom) {
      config['weekDays'] =
          (_repeatWeekDays.isEmpty ? {anchor.weekday % 7} : _repeatWeekDays)
              .toList()
            ..sort();
    }
    if (_repeatKind == TaskRepeatKind.monthly) {
      config['monthDays'] ??= [anchor.day];
    }
    if (_repeatKind == TaskRepeatKind.yearly) {
      config['months'] = [anchor.month];
      config['monthDays'] = [anchor.day];
    }
    if (_repeatKind == TaskRepeatKind.yearlyLunar) {
      final lunar = LunarCalendar.fromSolar(anchor);
      if (lunar != null) {
        config['lunarMonth'] = lunar.month;
        config['lunarDay'] = lunar.day;
        config['lunarLeap'] = lunar.isLeapMonth;
      }
    }
    if (_repeatKind == TaskRepeatKind.ebbinghaus) {
      config['ebbinghausPattern'] ??= const [1, 2, 4, 7, 15];
    }
    return config;
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除任务'),
        content: const Text('任务将移到最近删除，可以恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    ref.read(taskControllerProvider.notifier).moveToTrash(widget.taskId);
    Navigator.of(context).pop(true);
  }

  Future<bool> _handleBack() async {
    if (!_dirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('放弃修改？'),
        content: const Text('尚未保存的任务修改会丢失。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('继续编辑'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('放弃'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final state = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final task = _task;
    final height = MediaQuery.sizeOf(context).height;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    if (task == null) {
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
          canPop: !_dirty,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop) return;
            final shouldPop = await _handleBack();
            if (shouldPop && context.mounted) Navigator.of(context).pop();
          },
          child: Material(
            color: palette.surface,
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
                        tooltip: '关闭',
                        onPressed: () async {
                          final shouldPop = await _handleBack();
                          if (shouldPop && context.mounted) {
                            Navigator.of(context).pop();
                          }
                        },
                        icon: const Icon(Symbols.close_rounded),
                      ),
                      Expanded(
                        child: Text(
                          '编辑任务',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      TextButton(
                        key: const ValueKey('task-editor-save'),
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
                      TextField(
                        key: const ValueKey('task-editor-title'),
                        controller: _titleController,
                        autofocus: false,
                        style: Theme.of(context).textTheme.titleLarge,
                        decoration: const InputDecoration(hintText: '任务标题'),
                        onChanged: (_) => _markDirty(),
                      ),
                      const SizedBox(height: QhSpacing.sm),
                      TextField(
                        controller: _noteController,
                        minLines: 2,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          hintText: '添加描述',
                          alignLabelWithHint: true,
                        ),
                        onChanged: (_) => _markDirty(),
                      ),
                      const SizedBox(height: QhSpacing.lg),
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
                        if (_repeatKind == TaskRepeatKind.custom) ...[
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
                        title: '父任务',
                        icon: Symbols.account_tree_rounded,
                      ),
                      const SizedBox(height: QhSpacing.xs),
                      DropdownButtonFormField<String>(
                        initialValue: _parentId ?? '',
                        isExpanded: true,
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('无父任务'),
                          ),
                          for (final candidate in state.tasks.where(
                            (item) =>
                                item.id != widget.taskId &&
                                !item.deleted &&
                                !item.purged,
                          ))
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
                          setState(() {
                            _projectId = value;
                            _dirty = true;
                          });
                        },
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
                      const SizedBox(height: QhSpacing.xl),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.highRed,
                          side: BorderSide(color: palette.redSoft),
                        ),
                        onPressed: _delete,
                        icon: const Icon(Symbols.delete_rounded, size: 18),
                        label: const Text('删除任务'),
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

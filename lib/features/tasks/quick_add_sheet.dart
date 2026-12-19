// Quick-add sheet for parsed text, context defaults and detailed editor handoff.
// Source context (date/project/category/tags) is inherited explicitly; new tag
// metadata is persisted before task creation and drafts survive handoff.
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
import '../../domain/services/quick_add_parser.dart';
import 'task_editor_sheet.dart';

Future<bool?> showQuickAddSheet(
  BuildContext context, {
  String initialText = '',
  TaskDraft? initialDraft,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    builder: (_) =>
        QuickAddSheet(initialText: initialText, initialDraft: initialDraft),
  );
}

class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key, this.initialText = '', this.initialDraft});

  final String initialText;
  final TaskDraft? initialDraft;

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  late final TextEditingController _controller;
  final _noteController = TextEditingController();
  final _focusNode = FocusNode();
  DateTime? _selectedDate;
  DateTime? _endDate;
  int? _dueTimeMinutes;
  int? _endTimeMinutes;
  int? _reminderMinutes;
  String? _projectId;
  String? _categoryId;
  TaskPriority _priority = TaskPriority.none;
  TaskRepeatKind _repeatKind = TaskRepeatKind.none;
  final Set<String> _labels = {};
  List<TaskChecklistItem> _checklist = const [];
  bool _manualDate = false;
  bool _manualTime = false;
  bool _manualReminder = false;
  bool _manualPriority = false;
  bool _manualProject = false;
  bool _manualTags = false;
  bool _allowPop = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
    final draft = widget.initialDraft;
    if (draft != null) {
      _selectedDate = draft.dueDate;
      _endDate = draft.endDate;
      _dueTimeMinutes = draft.dueTimeMinutes;
      _endTimeMinutes = draft.endTimeMinutes;
      _reminderMinutes = draft.reminders.isEmpty
          ? null
          : draft.reminders.first.minuteOfDay;
      _projectId = draft.projectId;
      _categoryId = draft.categoryId;
      _priority = draft.priority;
      _manualPriority = draft.priority != TaskPriority.none;
      _repeatKind = draft.repeatKind;
      _labels.addAll(draft.labels);
      _checklist = List.of(draft.checklistItems);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _noteController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  bool get _dirty {
    return _controller.text.trim().isNotEmpty ||
        _noteController.text.trim().isNotEmpty ||
        _selectedDate != null ||
        _endDate != null ||
        _dueTimeMinutes != null ||
        _endTimeMinutes != null ||
        _reminderMinutes != null ||
        _manualPriority ||
        _manualProject ||
        _manualTags ||
        _labels.isNotEmpty ||
        _checklist.isNotEmpty ||
        _repeatKind != TaskRepeatKind.none;
  }

  Future<void> _requestDismiss() async {
    if (!_dirty) {
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('放弃未保存的修改？'),
        content: const Text('当前编辑内容还没有保存，关闭后会丢失。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('继续编辑'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('放弃修改'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    }
  }

  Future<void> _openSchedule({
    required DateTime today,
    required DateTime? date,
    required DateTime? endDate,
    required int? dueTime,
    required int? endTime,
    required int? reminder,
  }) async {
    final result = await showModalBottomSheet<_QuickScheduleValue>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (_) => _QuickScheduleSheet(
        initialDate: date,
        initialEndDate: endDate,
        initialDueTime: dueTime,
        initialEndTime: endTime,
        initialReminder: reminder,
        initialRepeat: _repeatKind,
        today: today,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _manualDate = true;
      _manualTime = true;
      _manualReminder = true;
      _selectedDate = result.clear ? null : result.date;
      _endDate = result.clear ? null : result.endDate;
      _dueTimeMinutes = result.clear ? null : result.dueTime;
      _endTimeMinutes = result.clear ? null : result.endTime;
      _reminderMinutes = result.clear ? null : result.reminder;
      _repeatKind = result.clear ? TaskRepeatKind.none : result.repeat;
      _error = null;
    });
  }

  Future<void> _openChecklistSheet() async {
    final result = await showModalBottomSheet<List<TaskChecklistItem>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (_) => _QuickChecklistSheet(items: _checklist),
    );
    if (result != null && mounted) {
      setState(() => _checklist = result);
    }
  }

  Future<void> _createTag(
    BuildContext context,
    String projectId,
    List<TaskTag> tags,
  ) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('新建标签'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: '标签名称'),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('创建并选中'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    final existing = tags
        .where((tag) => tag.name.toLowerCase() == name.toLowerCase())
        .firstOrNull;
    if (existing == null) {
      ref
          .read(organizerControllerProvider.notifier)
          .saveTag(projectId: projectId, name: name);
    }
    setState(() {
      _manualTags = true;
      _labels.add(name);
    });
  }

  void _submit({
    required QuickAddResult parsed,
    required DateTime? dueDate,
    required int? dueTime,
    required int? reminder,
    required TaskPriority priority,
    required String projectId,
    required String categoryId,
    required List<String> labels,
  }) {
    if (parsed.title.trim().isEmpty) return;
    final draft = _composeDraft(
      title: parsed.title,
      projectId: projectId,
      categoryId: categoryId,
      priority: priority,
      labels: labels,
      dueDate: dueDate,
      dueTime: dueTime,
      reminder: reminder,
      resolveLabels: true,
    );
    try {
      ref.read(taskControllerProvider.notifier).createTask(draft);
      setState(() {
        _allowPop = true;
        _error = null;
      });
      Navigator.of(context).pop(true);
    } on Exception catch (error) {
      setState(() => _error = error.toString());
    }
  }

  List<String> _resolveLabels(String projectId, Iterable<String> labels) {
    final organizer = ref.read(organizerControllerProvider);
    final tags = organizer.tags
        .where((tag) => tag.projectId == projectId && !tag.deleted)
        .toList();
    final notifier = ref.read(organizerControllerProvider.notifier);
    final result = <String>[];
    for (final raw in labels) {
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
        tag = notifier.saveTag(projectId: projectId, name: value);
        tags.add(tag);
      }
      if (!result.any((item) => item.toLowerCase() == value.toLowerCase())) {
        result.add(value);
      }
    }
    return result;
  }

  TaskDraft _composeDraft({
    required String title,
    required String projectId,
    required String categoryId,
    required TaskPriority priority,
    required List<String> labels,
    required DateTime? dueDate,
    required int? dueTime,
    required int? reminder,
    bool resolveLabels = false,
  }) {
    final normalizedDate =
        dueDate ??
        ((dueTime != null ||
                reminder != null ||
                _endDate != null ||
                _endTimeMinutes != null)
            ? dateOnly(DateTime.now())
            : null);
    final repeatDate = _repeatKind == TaskRepeatKind.none
        ? normalizedDate
        : normalizedDate ?? dateOnly(DateTime.now());
    final repeatConfig =
        _repeatKind == TaskRepeatKind.custom ||
            _repeatKind == TaskRepeatKind.weekly
        ? <String, dynamic>{
            'weekDays': [repeatDate!.weekday % 7],
          }
        : const <String, dynamic>{};
    return TaskDraft(
      title: title,
      note: _noteController.text.trim(),
      projectId: projectId,
      categoryId: categoryId,
      priority: priority,
      labels: resolveLabels ? _resolveLabels(projectId, labels) : labels,
      dueDate: repeatDate,
      dueTimeMinutes: dueTime,
      endDate: _endDate,
      endTimeMinutes: _endTimeMinutes,
      deadlineDate: null,
      checklistItems: List.of(_checklist),
      reminders: reminder == null || repeatDate == null
          ? const []
          : [TaskReminder(id: const Uuid().v4(), minuteOfDay: reminder)],
      repeatKind: _repeatKind,
      repeatInterval: 1,
      repeatConfig: repeatConfig,
    );
  }

  void _openDetailedSettings() {
    final store = ref.read(taskControllerProvider);
    final today = dateOnly(DateTime.now());
    final parsed = QuickAddParser.parse(_controller.text, today: today);
    final parsedProject = _manualProject
        ? null
        : store.projects
              .where(
                (project) =>
                    project.name.toLowerCase() ==
                    (parsed.projectName ?? '').toLowerCase(),
              )
              .firstOrNull;
    final project = parsedProject ?? store.project(_projectId ?? 'inbox');
    final effectiveDate = _manualDate
        ? _selectedDate
        : parsed.dueDate ?? _selectedDate;
    final effectiveTime = _manualTime
        ? _dueTimeMinutes
        : parsed.dueTimeMinutes ?? _dueTimeMinutes;
    final effectiveReminder = _manualReminder
        ? _reminderMinutes
        : parsed.reminderTimeMinutes ?? _reminderMinutes;
    final effectivePriority =
        (_manualPriority ? null : parsed.priority) ?? _priority;
    final categoryId =
        _categoryId ?? store.categories.firstOrNull?.id ?? 'life';
    final effectiveLabels = <String>[];
    final parsedLabels = _manualTags ? const <String>[] : parsed.labels;
    for (final label in [..._labels, ...parsedLabels]) {
      if (!effectiveLabels.any(
        (value) => value.toLowerCase() == label.toLowerCase(),
      )) {
        effectiveLabels.add(label);
      }
    }
    final rawText = _controller.text.trim();
    final title = parsed.title.trim().isEmpty ? rawText : parsed.title.trim();
    final draft = _composeDraft(
      title: title,
      projectId: project.id,
      categoryId: categoryId,
      priority: effectivePriority,
      labels: effectiveLabels,
      dueDate: effectiveDate,
      dueTime: effectiveTime,
      reminder: effectiveReminder,
    );
    final hostContext = Navigator.of(context, rootNavigator: true).context;
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (hostContext.mounted) {
        showTaskEditor(hostContext, null, initialDraft: draft);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    final store = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final today = dateOnly(DateTime.now());
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    final wideAction =
        QhAppearanceScope.layoutOf(context, 'quick') == 'wide' || largeFont;
    final parsed = QuickAddParser.parse(_controller.text, today: today);
    final parsedProject = _manualProject
        ? null
        : store.projects
              .where(
                (project) =>
                    project.name.toLowerCase() ==
                    (parsed.projectName ?? '').toLowerCase(),
              )
              .firstOrNull;
    final project = parsedProject ?? store.project(_projectId ?? 'inbox');
    final effectiveDate = _manualDate
        ? _selectedDate
        : parsed.dueDate ?? _selectedDate;
    final effectiveTime = _manualTime
        ? _dueTimeMinutes
        : parsed.dueTimeMinutes ?? _dueTimeMinutes;
    final effectiveReminder = _manualReminder
        ? _reminderMinutes
        : parsed.reminderTimeMinutes ?? _reminderMinutes;
    final parsedPriority = _manualPriority ? null : parsed.priority;
    final effectivePriority = parsedPriority ?? _priority;
    final categoryId =
        _categoryId ?? store.categories.firstOrNull?.id ?? 'life';
    final projectTags = organizer.tags
        .where((tag) => tag.projectId == project.id && !tag.deleted)
        .toList(growable: false);
    final manualLabels = _labels.toList(growable: false);
    final parsedLabels = _manualTags ? const <String>[] : parsed.labels;
    final effectiveLabels = <String>[];
    for (final label in [...manualLabels, ...parsedLabels]) {
      if (!effectiveLabels.any(
        (value) => value.toLowerCase() == label.toLowerCase(),
      )) {
        effectiveLabels.add(label);
      }
    }
    final recognition = <String>[];
    if (!_manualDate && parsed.dueDate != null) {
      recognition.add(todayDisplayLabel(parsed.dueDate!));
    }
    if (!_manualTime && parsed.dueTimeMinutes != null) {
      recognition.add('${formatWallTime(parsed.dueTimeMinutes!)} 日程');
    }
    if (!_manualDate && !_manualTime && !_manualReminder) {
      final times = <int>{?effectiveReminder, ?effectiveTime}.toList();
      if (times.isNotEmpty) {
        recognition.add('提醒 ${times.map(formatWallTime).join('、')}');
      }
    }
    if (parsed.advanceIgnored) recognition.add('跨天提前提醒未启用');
    if (parsedPriority != null) {
      recognition.add('${parsedPriority.label}优先级');
    }
    if (!_manualProject && parsed.projectName != null) {
      recognition.add(
        parsedProject == null
            ? '@${parsed.projectName} 未找到'
            : '@${parsedProject.name}',
      );
    }
    for (final label in parsed.labels) {
      final exists = projectTags.any(
        (tag) => tag.name.toLowerCase() == label.toLowerCase(),
      );
      recognition.add(exists ? '#$label' : '#$label 新标签');
    }
    final scheduleValue = _scheduleValue(effectiveDate, effectiveTime, today);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final maxHeight = largeFont ? 740.0 : QhControl.quickAddMaxHeight;

    return PopScope(
      canPop: !_dirty || _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestDismiss();
      },
      child: AnimatedPadding(
        duration: const Duration(milliseconds: QhMotionMs.quickMs),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: Material(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(QhRadii.sheet),
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.lg,
                  QhSpacing.xxs,
                  QhSpacing.lg,
                  QhSpacing.sm,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.symmetric(
                          vertical: QhSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: palette.line,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    TextField(
                      key: const ValueKey('quick-add-input'),
                      controller: _controller,
                      focusNode: _focusNode,
                      autofocus: false,
                      minLines: 1,
                      maxLines: largeFont ? 4 : 1,
                      maxLength: 200,
                      style: textTheme.titleMedium?.copyWith(
                        fontSize: 17,
                        height: 23 / 17,
                      ),
                      decoration: InputDecoration(
                        hintText: '准备做什么？',
                        counterText: '',
                        filled: false,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: QhSpacing.xs,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                      onChanged: (_) => setState(() => _error = null),
                    ),
                    if (recognition.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(
                          left: 2,
                          bottom: QhSpacing.xs,
                        ),
                        child: Text(
                          '识别为 ${recognition.join(' · ')}',
                          key: const ValueKey('quick-add-recognition'),
                          style: textTheme.labelMedium?.copyWith(
                            color: palette.primary,
                          ),
                        ),
                      ),
                    TextField(
                      key: const ValueKey('quick-add-description'),
                      controller: _noteController,
                      minLines: 2,
                      maxLines: 3,
                      maxLength: 1000,
                      style: textTheme.bodyMedium,
                      decoration: InputDecoration(
                        hintText: '描述',
                        counterText: '',
                        filled: false,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: QhSpacing.xs,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    Wrap(
                      spacing: 2,
                      runSpacing: QhSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _QuickToolButton(
                          icon: Symbols.calendar_month_rounded,
                          semanticLabel: scheduleValue.isEmpty
                              ? '设置日期和时间'
                              : '日程：$scheduleValue',
                          value: scheduleValue,
                          active: scheduleValue.isNotEmpty,
                          onTap: () => _openSchedule(
                            today: today,
                            date: effectiveDate,
                            endDate: _endDate,
                            dueTime: effectiveTime,
                            endTime: _endTimeMinutes,
                            reminder: effectiveReminder,
                          ),
                        ),
                        QhMenuButton<TaskPriority>(
                          tooltip:
                              '优先级，${effectivePriority == TaskPriority.none ? '未设置' : effectivePriority.label}',
                          onSelected: (value) => setState(() {
                            _priority = value;
                            _manualPriority = true;
                          }),
                          itemBuilder: (context) => [
                            for (final option in TaskPriority.values)
                              PopupMenuItem(
                                value: option,
                                child: Text(
                                  option == TaskPriority.none
                                      ? '无优先级'
                                      : '${option.label}优先级',
                                ),
                              ),
                          ],
                          child: _QuickToolIcon(
                            icon: Symbols.flag_rounded,
                            color: _priorityColor(effectivePriority, palette),
                            active: effectivePriority != TaskPriority.none,
                          ),
                        ),
                        QhMenuButton<String>(
                          tooltip: '标签',
                          onSelected: (value) {
                            if (value == '__new__') {
                              _createTag(context, project.id, projectTags);
                              return;
                            }
                            setState(() {
                              _manualTags = true;
                              _labels.addAll(effectiveLabels);
                              if (_labels.contains(value) &&
                                  effectiveLabels.contains(value)) {
                                _labels.remove(value);
                              } else {
                                _labels.add(value);
                              }
                            });
                          },
                          itemBuilder: (context) => [
                            if (projectTags.isEmpty)
                              const PopupMenuItem(
                                enabled: false,
                                child: Text('暂无标签'),
                              ),
                            for (final tag in projectTags)
                              PopupMenuItem(
                                value: tag.name,
                                child: Text(
                                  '${effectiveLabels.contains(tag.name) ? '✓ ' : ''}#${tag.name}',
                                ),
                              ),
                            const PopupMenuItem(
                              value: '__new__',
                              child: Text('＋ 新建标签'),
                            ),
                          ],
                          child: _QuickToolIcon(
                            icon: Symbols.sell_rounded,
                            active: effectiveLabels.isNotEmpty,
                          ),
                        ),
                        QhMenuButton<String>(
                          tooltip: '清单，${project.name}',
                          onSelected: (value) => setState(() {
                            _projectId = value;
                            _manualProject = true;
                            final nextTags = organizer.tags
                                .where(
                                  (tag) =>
                                      tag.projectId == value && !tag.deleted,
                                )
                                .map((tag) => tag.name.toLowerCase())
                                .toSet();
                            _labels.removeWhere(
                              (label) =>
                                  !nextTags.contains(label.toLowerCase()),
                            );
                          }),
                          itemBuilder: (context) => [
                            for (final item in store.projects)
                              PopupMenuItem(
                                value: item.id,
                                child: Text(item.name),
                              ),
                          ],
                          child: _QuickToolIcon(
                            icon: Symbols.folder_open_rounded,
                            active: project.id != 'inbox',
                          ),
                        ),
                        _QuickToolButton(
                          icon: Symbols.checklist_rounded,
                          semanticLabel: _checklist.isEmpty
                              ? '添加待办'
                              : '待办，${_checklist.length}项',
                          value: _checklist.isEmpty
                              ? ''
                              : '${_checklist.length}',
                          active: _checklist.isNotEmpty,
                          onTap: _openChecklistSheet,
                        ),
                        QhMenuButton<String>(
                          tooltip: '更多属性',
                          onSelected: (value) {
                            if (value == '__details__') {
                              _openDetailedSettings();
                            } else {
                              setState(() => _categoryId = value);
                            }
                          },
                          itemBuilder: (context) => [
                            for (final category in store.categories)
                              PopupMenuItem(
                                value: category.id,
                                child: Text(
                                  '${category.id == categoryId ? '✓ ' : ''}分类：${category.name}',
                                ),
                              ),
                            const PopupMenuDivider(),
                            const PopupMenuItem(
                              value: '__details__',
                              child: Text('详细设置'),
                            ),
                          ],
                          child: const _QuickToolIcon(
                            icon: Symbols.more_vert_rounded,
                          ),
                        ),
                      ],
                    ),
                    if (_checklist.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: QhSpacing.xxs),
                        child: Text(
                          '待办 ${_checklist.where((item) => item.completed).length}/${_checklist.length}',
                          style: textTheme.labelMedium?.copyWith(
                            color: palette.mutedStrong,
                          ),
                        ),
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: QhSpacing.xs),
                        child: Text(
                          _error!,
                          style: textTheme.bodySmall?.copyWith(
                            color: palette.highRed,
                          ),
                        ),
                      ),
                    const SizedBox(height: QhSpacing.xs),
                    Align(
                      alignment: wideAction
                          ? Alignment.center
                          : Alignment.centerRight,
                      child: SizedBox(
                        width: wideAction ? double.infinity : null,
                        child: FilledButton(
                          key: const ValueKey('quick-add-submit'),
                          onPressed: parsed.title.trim().isEmpty
                              ? null
                              : () => _submit(
                                  parsed: parsed,
                                  dueDate: effectiveDate,
                                  dueTime: effectiveTime,
                                  reminder: effectiveReminder,
                                  priority: effectivePriority,
                                  projectId: project.id,
                                  categoryId: categoryId,
                                  labels: effectiveLabels,
                                ),
                          child: const Text('添加任务'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color _priorityColor(TaskPriority priority, QhPalette palette) {
    return switch (priority) {
      TaskPriority.high => palette.highRed,
      TaskPriority.medium => palette.amber,
      TaskPriority.low => palette.primary,
      TaskPriority.none => palette.mutedStrong,
    };
  }

  String _scheduleValue(DateTime? date, int? time, DateTime today) {
    if (date == null) return '';
    var label = taskRowDateLabel(date, today);
    if (time != null) label = '$label ${formatWallTime(time)}';
    if (_endDate != null) {
      label = '$label–${taskRowDateLabel(_endDate!, today)}';
      if (_endTimeMinutes != null) {
        label = '$label ${formatWallTime(_endTimeMinutes!)}';
      }
    }
    return label;
  }
}

class _QuickToolButton extends StatelessWidget {
  const _QuickToolButton({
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
    final color = active ? palette.primary : palette.mutedStrong;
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
                  color: color,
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

class _QuickToolIcon extends StatelessWidget {
  const _QuickToolIcon({required this.icon, this.active = false, this.color});

  final IconData icon;
  final bool active;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final resolved = color ?? (active ? palette.primary : palette.mutedStrong);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
        child: Icon(icon, size: 22, color: resolved),
      ),
    );
  }
}

class _QuickScheduleValue {
  const _QuickScheduleValue({
    required this.date,
    required this.endDate,
    required this.dueTime,
    required this.endTime,
    required this.reminder,
    required this.repeat,
    this.clear = false,
  });

  final DateTime? date;
  final DateTime? endDate;
  final int? dueTime;
  final int? endTime;
  final int? reminder;
  final TaskRepeatKind repeat;
  final bool clear;
}

class _QuickScheduleSheet extends StatefulWidget {
  const _QuickScheduleSheet({
    required this.initialDate,
    required this.initialEndDate,
    required this.initialDueTime,
    required this.initialEndTime,
    required this.initialReminder,
    required this.initialRepeat,
    required this.today,
  });

  final DateTime? initialDate;
  final DateTime? initialEndDate;
  final int? initialDueTime;
  final int? initialEndTime;
  final int? initialReminder;
  final TaskRepeatKind initialRepeat;
  final DateTime today;

  @override
  State<_QuickScheduleSheet> createState() => _QuickScheduleSheetState();
}

class _QuickScheduleSheetState extends State<_QuickScheduleSheet> {
  late DateTime? _date;
  late DateTime? _endDate;
  late int? _dueTime;
  late int? _endTime;
  late int? _reminder;
  late TaskRepeatKind _repeat;

  @override
  void initState() {
    super.initState();
    _date = widget.initialDate;
    _endDate = widget.initialEndDate;
    _dueTime = widget.initialDueTime;
    _endTime = widget.initialEndTime;
    _reminder = widget.initialReminder;
    _repeat = widget.initialRepeat;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? widget.today,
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

  Future<void> _pickEndDate() async {
    final first = _date ?? widget.today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate == null || _endDate!.isBefore(first)
          ? first
          : _endDate!,
      firstDate: first,
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _date ??= first;
        _endDate = dateOnly(picked);
      });
    }
  }

  Future<void> _pickEndTime() async {
    final initial = _endTime ?? _dueTime ?? 10 * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      _date ??= widget.today;
      _endDate ??= _date;
      _endTime = picked.hour * 60 + picked.minute;
    });
  }

  Future<void> _pickTime({required bool reminder}) async {
    final initial =
        (reminder ? _reminder : _dueTime) ?? (reminder ? 9 * 60 : 9 * 60);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      final minutes = picked.hour * 60 + picked.minute;
      if (reminder) {
        _reminder = minutes;
      } else {
        _dueTime = minutes;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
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
              Text('日期与时间', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: QhSpacing.sm),
              Wrap(
                spacing: QhSpacing.xs,
                runSpacing: QhSpacing.xs,
                children: [
                  ChoiceChip(
                    label: const Text('今天'),
                    selected: _date == widget.today,
                    onSelected: (_) => setState(() => _date = widget.today),
                  ),
                  ChoiceChip(
                    label: const Text('明天'),
                    selected: _date == addCalendarDays(widget.today, 1),
                    onSelected: (_) => setState(
                      () => _date = addCalendarDays(widget.today, 1),
                    ),
                  ),
                  ActionChip(
                    avatar: const Icon(
                      Symbols.calendar_today_rounded,
                      size: 18,
                    ),
                    label: Text(
                      _date == null
                          ? '选择日期'
                          : taskRowDateLabel(_date!, widget.today),
                    ),
                    onPressed: _pickDate,
                  ),
                  if (_date != null)
                    ActionChip(
                      avatar: const Icon(Symbols.close_rounded, size: 16),
                      label: const Text('清除日期'),
                      onPressed: () => setState(() {
                        _date = null;
                        _endDate = null;
                        _dueTime = null;
                        _endTime = null;
                      }),
                    ),
                  ActionChip(
                    avatar: const Icon(Symbols.event_rounded, size: 18),
                    label: Text(
                      _endDate == null
                          ? '结束日期'
                          : taskRowDateLabel(_endDate!, widget.today),
                    ),
                    onPressed: _pickEndDate,
                  ),
                  if (_endDate != null)
                    ActionChip(
                      avatar: const Icon(Symbols.close_rounded, size: 16),
                      label: const Text('清除结束'),
                      onPressed: () => setState(() {
                        _endDate = null;
                        _endTime = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: QhSpacing.sm),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Symbols.schedule_rounded),
                title: const Text('时间'),
                subtitle: Text(
                  _dueTime == null ? '全天' : formatWallTime(_dueTime!),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () => setState(() {
                        _dueTime = null;
                        _endTime = null;
                      }),
                      child: const Text('全天'),
                    ),
                    TextButton(
                      onPressed: () => _pickTime(reminder: false),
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
                  _endTime == null ? '未设置' : formatWallTime(_endTime!),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_endTime != null)
                      TextButton(
                        onPressed: () => setState(() => _endTime = null),
                        child: const Text('清除'),
                      ),
                    TextButton(
                      onPressed: _pickEndTime,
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
                  _reminder == null ? '不提醒' : formatWallTime(_reminder!),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () => setState(() => _reminder = null),
                      child: const Text('不提醒'),
                    ),
                    TextButton(
                      onPressed: () => _pickTime(reminder: true),
                      child: const Text('选择时间'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: QhSpacing.xs),
              Text('重复', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: QhSpacing.xs),
              Wrap(
                spacing: QhSpacing.xs,
                runSpacing: QhSpacing.xs,
                children: [
                  for (final kind in TaskRepeatKind.values)
                    ChoiceChip(
                      label: Text(kind.label),
                      selected: _repeat == kind,
                      onSelected: (_) => setState(() => _repeat = kind),
                    ),
                ],
              ),
              const SizedBox(height: QhSpacing.md),
              Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(
                      const _QuickScheduleValue(
                        date: null,
                        endDate: null,
                        dueTime: null,
                        endTime: null,
                        reminder: null,
                        repeat: TaskRepeatKind.none,
                        clear: true,
                      ),
                    ),
                    child: const Text('清除全部'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: QhSpacing.xs),
                  FilledButton(
                    onPressed: () {
                      var date = _date;
                      if (date == null &&
                          (_dueTime != null ||
                              _endDate != null ||
                              _endTime != null ||
                              _reminder != null)) {
                        date = widget.today;
                      }
                      var endDate = _endDate;
                      if (endDate != null &&
                          (date == null || endDate.isBefore(date))) {
                        endDate = date;
                      }
                      Navigator.of(context).pop(
                        _QuickScheduleValue(
                          date: date,
                          endDate: endDate,
                          dueTime: _dueTime,
                          endTime: _endTime,
                          reminder: _reminder,
                          repeat: _repeat,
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
  }
}

class _QuickChecklistSheet extends StatefulWidget {
  const _QuickChecklistSheet({required this.items});

  final List<TaskChecklistItem> items;

  @override
  State<_QuickChecklistSheet> createState() => _QuickChecklistSheetState();
}

class _QuickChecklistSheetState extends State<_QuickChecklistSheet> {
  late List<TaskChecklistItem> _items;
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.items);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add() {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    setState(() {
      _items = [
        ..._items,
        TaskChecklistItem(
          id: const Uuid().v4(),
          title: value,
          sortOrder: _items.length,
        ),
      ];
      _controller.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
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
                  if (_items.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(() => _items = []),
                      child: const Text('清空'),
                    ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(_items),
                    child: const Text('完成'),
                  ),
                ],
              ),
              if (_items.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (var index = 0; index < _items.length; index++)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _items[index].completed,
                          title: TextFormField(
                            key: ValueKey(
                              'quick-checklist-${_items[index].id}',
                            ),
                            initialValue: _items[index].title,
                            decoration: const InputDecoration(
                              filled: false,
                              isDense: true,
                              border: InputBorder.none,
                            ),
                            onChanged: (value) => setState(() {
                              _items = [
                                for (var i = 0; i < _items.length; i++)
                                  i == index
                                      ? _items[i].copyWith(title: value)
                                      : _items[i],
                              ];
                            }),
                          ),
                          secondary: IconButton(
                            tooltip: '移除待办',
                            onPressed: () => setState(() {
                              _items = [
                                ..._items.sublist(0, index),
                                ..._items.sublist(index + 1),
                              ];
                            }),
                            icon: const Icon(Symbols.close_rounded, size: 18),
                          ),
                          onChanged: (value) => setState(() {
                            _items = [
                              for (var i = 0; i < _items.length; i++)
                                i == index
                                    ? _items[i].copyWith(
                                        completed: value ?? false,
                                      )
                                    : _items[i],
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
                      controller: _controller,
                      decoration: const InputDecoration(hintText: '添加待办步骤'),
                      onSubmitted: (_) => _add(),
                    ),
                  ),
                  const SizedBox(width: QhSpacing.xs),
                  IconButton.filled(
                    tooltip: '添加待办',
                    onPressed: _add,
                    icon: const Icon(Symbols.add_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

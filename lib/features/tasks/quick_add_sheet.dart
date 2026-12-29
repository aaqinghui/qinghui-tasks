// Quick-add sheet for parsed text, context defaults and detailed editor handoff.
// Source context (date/project/category/tags) is inherited explicitly; new tag
// metadata is persisted before task creation and drafts survive handoff.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:uuid/uuid.dart';

import '../../application/organizer_controller.dart';
import '../../application/desktop_controller.dart';
import '../../application/desktop_input.dart';
import '../desktop/input_tag.dart';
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
import '../../domain/services/tag_references.dart';
import '../../domain/services/schedule_repeat.dart';
import 'task_date_time_sheet.dart';
import 'task_editor_sheet.dart';

part 'quick_checklist_sheet.dart';

part 'quick_add_controls.dart';
part 'quick_add_draft.dart';

Future<bool?> showQuickAddSheet(
  BuildContext context, {
  String initialText = '',
  TaskDraft? initialDraft,
  DesktopInput? desktopInput,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    sheetAnimationStyle: qhSheetMotion(context),
    useSafeArea: true,
    showDragHandle: false,
    builder: (_) => QhAppearancePage(
      page: 'today',
      child: QuickAddSheet(
        initialText: initialText,
        initialDraft: initialDraft,
        desktopInput: desktopInput,
      ),
    ),
  );
}

class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({
    super.key,
    this.initialText = '',
    this.initialDraft,
    this.desktopInput,
  });

  final String initialText;
  final TaskDraft? initialDraft;
  final DesktopInput? desktopInput;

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
  ScheduleRepeat _rule = const ScheduleRepeat();
  final Set<String> _labels = {};
  List<TaskChecklistItem> _checklist = const [];
  final _checkedAt = <String, DateTime>{};
  bool _manualDate = false;
  bool _manualTime = false;
  bool _manualReminder = false;
  bool _manualPriority = false;
  bool _manualProject = false;
  bool _manualTags = false;
  bool _allowPop = false;
  bool get _composing =>
      !_controller.value.composing.isCollapsed ||
      !_noteController.value.composing.isCollapsed;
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
      _rule = ScheduleRepeat(
        kind: draft.repeatKind,
        interval: draft.repeatInterval,
        until: draft.repeatUntil,
        config: draft.repeatConfig,
      );
      _noteController.text = draft.note;
      _labels.addAll(draft.labels);
      _checklist = List.of(draft.checklistItems);
      _checkedAt.addAll(draft.checkedAt);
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
        _rule.kind != TaskRepeatKind.none;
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
    required DateTime? date,
    required DateTime? endDate,
    required int? dueTime,
    required int? endTime,
    required int? reminder,
  }) async {
    final result = await showTaskDateTimeSheet(
      context,
      TaskSchedule(
        date: date,
        dueTime: dueTime,
        endDate: endDate,
        endTime: endTime,
        reminders: [
          if (reminder != null)
            TaskReminder(id: const Uuid().v4(), minuteOfDay: reminder),
        ],
        repeat: _rule,
      ),
      singleReminder: true,
    );
    if (result == null || !mounted) return;
    setState(() {
      _manualDate = true;
      _manualTime = true;
      _manualReminder = true;
      _selectedDate = result.date;
      _endDate = result.endDate;
      _dueTimeMinutes = result.dueTime;
      _endTimeMinutes = result.endTime;
      _reminderMinutes = result.reminders.firstOrNull?.minuteOfDay;
      _rule = result.repeat;
      _error = null;
    });
  }

  Future<void> _openChecklistSheet() async {
    final stamps = Map.of(_checkedAt);
    final result = await showQuickChecklistSheet(
      context,
      items: _checklist,
      checkedAt: stamps,
    );
    if (result != null && mounted) {
      setState(() {
        _checklist = result;
        _checkedAt
          ..clear()
          ..addAll(stamps);
      });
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
    if (existing == null && widget.desktopInput == null) {
      ref
          .read(organizerControllerProvider.notifier)
          .saveTag(projectId: projectId, name: name);
    }
    setState(() {
      _manualTags = true;
      _labels.add(
        existing == null
            ? name
            : widget.desktopInput?.selectLabel(existing.id, projectId) ?? name,
      );
    });
  }

  bool _submit({
    required QuickAddResult parsed,
    required DateTime? dueDate,
    required int? dueTime,
    required int? reminder,
    required TaskPriority priority,
    required String projectId,
    required String categoryId,
    required List<String> labels,
  }) {
    if (_allowPop || parsed.title.trim().isEmpty || _composing) return false;
    try {
      final draft = _composeDraft(
        title: parsed.title,
        projectId: projectId,
        categoryId: categoryId,
        priority: priority,
        labels: labels,
        dueDate: dueDate,
        dueTime: dueTime,
        reminder: reminder,
        resolveLabels: widget.desktopInput == null,
      );
      final desktop = widget.desktopInput;
      if (desktop == null) {
        ref.read(taskControllerProvider.notifier).createTask(draft);
      } else {
        desktop.submit(ref, draft);
      }
      setState(() {
        _allowPop = true;
        _error = null;
      });
      Navigator.of(context).pop(true);
      return true;
    } on Exception catch (error) {
      setState(() => _error = error.toString());
      return false;
    }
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
    final project =
        parsedProject ??
        (widget.desktopInput != null &&
                _projectId != null &&
                !store.projects.any((p) => p.id == _projectId)
            ? TaskProject(id: _projectId!, name: '清单不可用', color: '')
            : store.project(_projectId ?? 'inbox'));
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
    final desktopInput = widget.desktopInput;
    final hostContext = Navigator.of(context, rootNavigator: true).context;
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (hostContext.mounted) {
        showTaskEditor(
          hostContext,
          null,
          initialDraft: draft,
          desktopInput: desktopInput,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.desktopInput != null) {
      ref.watch(desktopControllerProvider.select((value) => value.scope));
      if (widget.desktopInput!.scope !=
          ref.read(desktopControllerProvider.notifier).scope) {
        return Material(
          child: SafeArea(
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('工作区已切换，关闭录入'),
            ),
          ),
        );
      }
    }
    final palette = QhPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    final store = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final today = dateOnly(DateTime.now());
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    final wideAction =
        QhAppearanceScope.layoutOf(context, 'quick', page: 'today') == 'wide' ||
        largeFont;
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
    final project =
        parsedProject ??
        (widget.desktopInput != null &&
                _projectId != null &&
                !store.projects.any((p) => p.id == _projectId)
            ? TaskProject(id: _projectId!, name: '清单不可用', color: '')
            : store.project(_projectId ?? 'inbox'));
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
    final desktop = widget.desktopInput;
    String choiceKey(TaskTag tag) => desktop == null ? tag.name : tag.id;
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
    final scheduleValue = taskScheduleLabel(
      effectiveDate,
      effectiveTime,
      _endDate,
      _endTimeMinutes,
      today,
    );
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
                padding: const EdgeInsets.only(
                  top: QhSpacing.xxs,
                  bottom: QhSpacing.sm,
                ),
                child: _QuickContent(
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
                    QhInputFocus(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                        ],
                      ),
                    ),
                    QhToolStrip(
                      key: const ValueKey('quick-add-tools'),
                      inset: QhSpacing.lg,
                      children: [
                        QhToolButton(
                          icon: Symbols.calendar_month_rounded,
                          semanticLabel: scheduleValue.isEmpty
                              ? '设置日期和时间'
                              : '日程：$scheduleValue',
                          active: scheduleValue.isNotEmpty,
                          onTap: () => _openSchedule(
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
                                child: Row(
                                  children: [
                                    priorityFlag(context, option),
                                    const SizedBox(width: QhSpacing.xs),
                                    Expanded(
                                      child: Text(
                                        option == TaskPriority.none
                                            ? '无优先级'
                                            : '${option.label}优先级',
                                      ),
                                    ),
                                    Visibility(
                                      visible: option == effectivePriority,
                                      maintainSize: true,
                                      maintainState: true,
                                      maintainAnimation: true,
                                      child: const Icon(Symbols.check_rounded),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          child: QhToolIcon(
                            icon: Symbols.flag_rounded,
                            showMarker: false,
                            color: qhPriorityColor(effectivePriority, palette),
                            active: effectivePriority != TaskPriority.none,
                          ),
                        ),
                        _QuickChoices(
                          label: '标签',
                          choices: {
                            for (final tag in projectTags)
                              choiceKey(tag): '#${tag.name}',
                          },
                          isSelected: (key) =>
                              effectiveLabels.contains(key) ||
                              projectTags.any(
                                (t) =>
                                    choiceKey(t) == key &&
                                    effectiveLabels.contains(t.name),
                              ),
                          more: ('__new__', '＋ 新建标签'),
                          tooltip: '标签',
                          onSelected: (value) {
                            if (value == '__new__') {
                              _createTag(context, project.id, projectTags);
                              return;
                            }
                            setState(() {
                              _manualTags = true;
                              _labels.addAll(effectiveLabels);
                              final tag = projectTags
                                  .where((t) => choiceKey(t) == value)
                                  .firstOrNull;
                              if (tag == null) return;
                              if (_labels.contains(value) ||
                                  _labels.contains(tag.name)) {
                                _labels.remove(value);
                                _labels.remove(tag.name);
                              } else {
                                _labels.add(
                                  desktop?.selectLabel(tag.id, project.id) ??
                                      tag.name,
                                );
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
                                value: choiceKey(tag),
                                child: Text(
                                  '${effectiveLabels.contains(choiceKey(tag)) || effectiveLabels.contains(tag.name) ? '✓ ' : ''}#${tag.name}',
                                ),
                              ),
                            const PopupMenuItem(
                              value: '__new__',
                              child: Text('＋ 新建标签'),
                            ),
                          ],
                          child: QhToolIcon(
                            icon: Symbols.sell_rounded,
                            active: effectiveLabels.isNotEmpty,
                          ),
                        ),
                        _QuickChoices(
                          label: '清单',
                          choices: {
                            for (final item in store.projects)
                              item.id: item.name,
                          },
                          isSelected: (id) => id == project.id,
                          tooltip: '清单，${project.name}',
                          onSelected: (value) => setState(() {
                            _projectId = value;
                            _manualProject = true;
                            final nextTags = organizer.tags
                                .where(
                                  (tag) =>
                                      tag.projectId == value && !tag.deleted,
                                )
                                .map((tag) => choiceKey(tag).toLowerCase())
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
                          child: QhToolIcon(
                            icon: Symbols.folder_open_rounded,
                            active: project.id != 'inbox',
                          ),
                        ),
                        QhToolButton(
                          icon: Symbols.checklist_rounded,
                          semanticLabel: _checklist.isEmpty
                              ? '添加待办'
                              : '待办，${_checklist.length}项',
                          active: _checklist.isNotEmpty,
                          onTap: _openChecklistSheet,
                        ),
                        _QuickChoices(
                          label: '分类',
                          choices: {
                            for (final c in store.categories) c.id: c.name,
                          },
                          isSelected: (id) => id == categoryId,
                          more: ('__details__', '详细设置'),
                          tooltip: '更多操作',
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
                          child: QhToolIcon(
                            active: _categoryId != null,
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
                    if (desktop != null)
                      for (final value in manualLabels)
                        if (desktop.isSelection(value) &&
                            !projectTags.any((tag) => tag.id == value))
                          Align(
                            alignment: Alignment.centerLeft,
                            child: InputChip(
                              label: const Text('标签已失效'),
                              deleteButtonTooltipMessage: '移除失效标签',
                              onDeleted: () => setState(() {
                                _labels.remove(value);
                                _error = null;
                              }),
                            ),
                          ),
                    if (widget.desktopInput?.tagId != null)
                      DesktopTagChip(
                        input: widget.desktopInput!,
                        projectId: project.id,
                        onChanged: () => setState(() => _error = null),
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
                      key: const ValueKey('quick-add-action-slot'),
                      alignment: wideAction
                          ? Alignment.center
                          : Alignment.centerRight,
                      child: SizedBox(
                        width: wideAction ? double.infinity : null,
                        child: ListenableBuilder(
                          listenable: Listenable.merge([
                            _controller,
                            _noteController,
                          ]),
                          builder: (context, _) => QhButtonAction(
                            resetKey: (_controller.text, _noteController.text),
                            onPressed: parsed.title.trim().isEmpty || _composing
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
                            builder: (press, content, phase) => FilledButton(
                              key: const ValueKey('quick-add-submit'),
                              onPressed: press,
                              style: qhResultStyle(context, phase),
                              child: content,
                            ),
                            child: const Text('添加任务'),
                          ),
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
}

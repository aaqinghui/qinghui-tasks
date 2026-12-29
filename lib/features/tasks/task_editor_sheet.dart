// Task detail/read/edit sheets and repeating-occurrence editor.
// Saves perform field-level three-way merges against the latest row so edits
// from another entry are preserved; checklists, reminders and tags are saved
// through TaskController with merge conflicts surfaced to the user.
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/rendering.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:uuid/uuid.dart';

import '../../application/organizer_controller.dart';
import '../../application/desktop_controller.dart';
import '../../application/desktop_input.dart';
import '../desktop/input_tag.dart';
import '../../application/task_controller.dart';
import '../../data/repositories/task_repository.dart';
import '../activity/activity_page.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../domain/models/task_draft.dart';
import '../../domain/services/board.dart';
import '../../domain/services/interaction_rules.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/schedule_repeat.dart';
import '../../domain/services/recurrence.dart';
import '../../domain/services/repeat_config_editor.dart';
import '../../domain/services/task_editor_merge.dart';
import '../../domain/services/task_markdown.dart';
import '../../domain/services/tag_references.dart';

import 'task_note_markdown.dart';
import 'schedule_repeat_sheet.dart';
import 'task_date_time_sheet.dart';

part 'task_detail_route.dart';
part 'task_editor_relations.dart';
part 'task_occurrence_editor_sheet.dart';

part 'task_editor_controls.dart';
part 'task_editor_delete_actions.dart';
part 'task_editor_document.dart';
part 'task_editor_draft_commit.dart';
part 'task_editor_schedule_picker.dart';
part 'task_editor_secondary_pickers.dart';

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
  Future<bool> Function()? authorizeCopy,
  ValueChanged<Task>? onCopied,
  Widget Function(Widget)? protectCopy,
  bool fromReview = false,
  String? reviewOriginal,
  bool Function()? reviewActive,
  VoidCallback? onMatrixReason,
  DesktopInput? desktopInput,
}) {
  // The modal route can call its builder for every IME inset. Its inputs
  // stay fixed for this opening; the editor still watches live task state.
  final editor = QhAppearancePage(
    page: 'editor',
    child: TaskEditorSheet(
      taskId: taskId,
      occurrenceDate: occurrenceDate,
      initialDate: initialDate,
      initialDueTimeMinutes: initialDueTimeMinutes,
      initialProjectId: initialProjectId,
      initialTitle: initialTitle,
      initialNote: initialNote,
      fromReview: fromReview,
      reviewOriginal: reviewOriginal,
      reviewActive: reviewActive,
      initialDraft: initialDraft,
      onMatrixReason: onMatrixReason,
      desktopInput: desktopInput,
      authorizeCopy: authorizeCopy,
      onCopied: onCopied,
    ),
  );
  return Navigator.of(context).push(
    _TaskDetailRoute(
      context: context,
      canExpand: taskId != null,
      builder: (_) => protectCopy?.call(editor) ?? editor,
    ),
  );
}

Future<void> showTaskEntry(
  BuildContext context,
  Task task, {
  VoidCallback? onMatrixReason,
}) async {
  final occurrenceDate = task.occurrenceDate;
  if (occurrenceDate != null && occurrenceDate.isNotEmpty) {
    await showTaskOccurrenceActions(
      context,
      taskId: task.id,
      onMatrixReason: onMatrixReason,
      occurrenceDate: occurrenceDate,
    );
    return;
  }
  await showTaskEditor(context, task.id, onMatrixReason: onMatrixReason);
}

Future<void> showTaskOccurrenceActions(
  BuildContext context, {
  required String taskId,
  required String occurrenceDate,
  VoidCallback? onMatrixReason,
  bool Function()? reviewActive,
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
  if (!context.mounted || choice == null || reviewActive?.call() == false) {
    return;
  }
  if (choice == 'edit') {
    await showTaskEditor(
      context,
      taskId,
      fromReview: reviewActive != null,
      reviewOriginal: reviewActive == null ? null : occurrenceDate,
      reviewActive: reviewActive,
      onMatrixReason: onMatrixReason,
    );
    return;
  }
  if (choice == 'edit_occurrence') {
    await showTaskOccurrenceEditor(
      context,
      taskId: taskId,
      occurrenceDate: occurrenceDate,
      reviewActive: reviewActive,
      onMatrixReason: onMatrixReason,
    );
  }
}

enum _DetailMode { peek, read, edit }

enum _EditorMoreAction {
  category,
  board,
  repeat,
  pin,
  activity,
  matrixReason,
  delete,
}

class TaskEditorSheet extends ConsumerStatefulWidget {
  const TaskEditorSheet({
    super.key,
    required this.taskId,
    this.onMatrixReason,
    this.fromReview = false,
    this.reviewOriginal,
    this.reviewActive,
    this.occurrenceDate,
    this.initialDate,
    this.initialDueTimeMinutes,
    this.initialProjectId,
    this.initialTitle = '',
    this.initialNote = '',
    this.initialDraft,
    this.desktopInput,
    this.authorizeCopy,
    this.onCopied,
  });

  final String? taskId;
  final VoidCallback? onMatrixReason;
  final bool fromReview;
  final String? reviewOriginal;
  final bool Function()? reviewActive;
  final String? occurrenceDate;
  final DateTime? initialDate;
  final int? initialDueTimeMinutes;
  final String? initialProjectId;
  final String initialTitle;
  final String initialNote;
  final TaskDraft? initialDraft;
  final DesktopInput? desktopInput;
  final Future<bool> Function()? authorizeCopy;
  final ValueChanged<Task>? onCopied;

  @override
  ConsumerState<TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends ConsumerState<TaskEditorSheet> {
  void _updateState(VoidCallback change) => setState(change);

  late final TextEditingController _titleController;
  late final TextEditingController _noteController;
  late final String _originalUrl;
  final _titleFocus = FocusNode();
  final _noteFocus = FocusNode();
  String? _readingSource;
  TaskMarkdown? _readingDocument;

  // Expansion and IME frames rebuild the sheet without changing its source.
  TaskMarkdown _readNote(String source) {
    if (_readingSource != source) {
      _readingDocument = TaskMarkdown.parse(source);
      _readingSource = source;
    }
    return _readingDocument!;
  }

  final _headerController = MenuController();
  final _headerAnchorKey = GlobalKey();
  _HeaderMenu? _headerMenu;
  double? _headerMenuMaxHeight;
  final _headerFocus = {
    for (final item in _HeaderMenu.values) item: FocusNode(),
  };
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
  ScheduleRepeat _rule = const ScheduleRepeat();
  TaskRepeatKind get _repeatKind => _rule.kind;
  int get _repeatInterval => _rule.interval;
  DateTime? get _repeatUntil => _rule.effectiveUntil;
  Map<String, dynamic> get _repeatConfig => _rule.config;
  String get _repeatEndType =>
      _repeatConfig['endType'] as String? ??
      (_repeatUntil != null ? 'date' : 'never');
  List<String> _excludeDates = const [];
  late List<String> _labels;
  late List<TaskChecklistItem> _checklist;
  final _checkedAt = <String, DateTime>{};
  late List<TaskReminder> _reminders;
  bool _scheduleAlarm = true;
  String? _error;
  Task? _openedTask;
  bool _initialized = false;
  bool _dirty = false;
  bool _verifyingCopy = false;
  bool _completed = false;
  double _peekHeight = 0;
  _DetailMode _mode = _DetailMode.edit;

  AnimationController get _expansion =>
      (ModalRoute.of(context)! as _TaskDetailRoute).expansion;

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
      _originalUrl = draft?.url ?? '';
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
      _rule = draft == null
          ? const ScheduleRepeat()
          : ScheduleRepeat(
              kind: draft.repeatKind,
              interval: draft.repeatInterval,
              until: draft.repeatUntil,
              config: draft.repeatConfig,
            );
      _excludeDates = _rule.exclusions;
      _labels = List.of(draft?.labels ?? const []);
      _checklist = List.of(draft?.checklistItems ?? const []);
      if (draft != null) _checkedAt.addAll(draft.checkedAt);
      _scheduleAlarm = draft?.scheduleReminderEnabled ?? true;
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
      _originalUrl = task.url;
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
      _kanbanColumnId = task.status == TaskStatus.cancelled
          ? 'abandoned'
          : task.kanbanColumnId;
      _rule = ScheduleRepeat(
        kind: task.repeatKind,
        interval: task.repeatInterval,
        until: task.repeatUntil,
        config: task.repeatConfig,
      );
      _excludeDates = _rule.exclusions;
      _labels = List.of(task.labels);
      _checklist = List.of(task.checklistItems);
      _scheduleAlarm = task.scheduleReminderEnabled;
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
    _titleFocus.dispose();
    _noteFocus.dispose();
    for (final node in _headerFocus.values) {
      node.dispose();
    }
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

  void _changeProject(String value) {
    if (value == _projectId) return;
    setState(() {
      _projectId = value;
      _labels = _labelsForDestination(
        _labels,
        ref.read(organizerControllerProvider).tags,
        value,
      );
      _kanbanColumnId = '';
      _dirty = true;
    });
  }

  static const _deepEquality = DeepCollectionEquality();

  bool _repeatEdited(Task opened) {
    if (_repeatKind != opened.repeatKind ||
        _repeatInterval != opened.repeatInterval ||
        !_sameDate(_rule.until, opened.repeatUntil) ||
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
      endCount: int.tryParse(_repeatConfig['endCount'].toString()) ?? 1,
      weekDays: _rule.weekdays,
      excludeDates: _excludeDates,
    );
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
    final state = ref.watch(taskControllerProvider);
    final organizer = ref.watch(organizerControllerProvider);
    final task = _task ?? _openedTask;
    if (widget.fromReview &&
        (_task == null ||
            !state.projects.any((p) => p.id == task?.projectId))) {
      return Material(
        child: SafeArea(
          child: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('任务已移除或归档，返回统计'),
            ),
          ),
        ),
      );
    }
    if (widget.taskId != null && task == null) {
      return const SizedBox.shrink();
    }
    final route = ModalRoute.of(context) as _TaskDetailRoute?;
    final canExpand = widget.taskId != null;
    final projectTags = organizer.tags
        .where((tag) => tag.projectId == _projectId && !tag.deleted)
        .toList(growable: false);
    final tagNames = {for (final tag in projectTags) tag.id: tag.name};
    final projectOptions =
        state.projects.any((project) => project.id == _projectId)
        ? state.projects
        : [state.project(_projectId), ...state.projects];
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

    // Only the surrounding geometry changes with the IME or drag progress.
    // Reuse these subtrees until the task, draft or appearance changes.
    final header = _buildDetailHeader(
      context,
      task: task,
      projectOptions: projectOptions,
    );
    final tools = _buildDetailTools(context);
    final document = SingleChildScrollView(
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
      child: _buildDetailDocument(context, task: task, tagNames: tagNames),
    );
    return _DetailViewport(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewportHeight = constraints.maxHeight;
          final statusTop =
              route?.statusTop ?? MediaQuery.viewPaddingOf(context).top;
          final compactCap = QhInteractionRules.taskDetailCompactCap(
            viewportHeight,
            statusTop,
            canExpand,
          );
          final minPeek = canExpand
              ? math.min(QhControl.taskDetailPeekMinHeight, compactCap)
              : 0.0;

          double effectivePeek() {
            if (_peekHeight <= 0) return minPeek;
            return _peekHeight.clamp(minPeek, compactCap);
          }

          double effectiveTravel() =>
              math.max(0.0, viewportHeight - effectivePeek());

          void handleDragUpdate(DragUpdateDetails details) {
            final travel = effectiveTravel();
            if (travel == 0) return;
            _expansion.value = (_expansion.value - details.delta.dy / travel)
                .clamp(0.0, 1.0);
          }

          void handleDragEnd(DragEndDetails details) {
            final velocity = details.primaryVelocity ?? 0;
            final travel = effectiveTravel();
            final threshold = math.min(36.0, travel / 2);
            final open =
                velocity <= -360 ||
                (velocity < 360 && _expansion.value * travel >= threshold);
            if (open) {
              _changeDetailMode(_DetailMode.read);
            } else {
              _settleExpansion(0);
            }
          }

          Widget dragRegion(Widget child) {
            if (!canExpand || _mode != _DetailMode.peek) return child;
            return _DetailDragRegion(
              onStart: _expansion.stop,
              onUpdate: handleDragUpdate,
              onEnd: handleDragEnd,
              onCancel: () => _settleExpansion(0),
              child: child,
            );
          }

          return PopScope(
            canPop: !_dirty && _headerMenu == null,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              _handleSheetBack();
            },
            child: Align(
              heightFactor: 1,
              alignment: Alignment.bottomCenter,
              child: AnimatedBuilder(
                animation: _expansion,
                builder: (context, _) {
                  final measuredPeek = effectivePeek();
                  final travel = math.max(0.0, viewportHeight - measuredPeek);
                  final progress = canExpand ? _expansion.value : 0.0;
                  final expanded = canExpand && _mode != _DetailMode.peek;
                  final explicit = expanded || progress != 0;
                  final visualProgress = progress.clamp(0.0, 1.0);
                  // IME insets may arrive before the first expansion frame.
                  // Interpolate in the current viewport so the sheet never
                  // subtracts the keyboard height from a stale travel distance.
                  final sheetHeight = measuredPeek + travel * visualProgress;
                  final handle = progress >= 1
                      ? const SizedBox.shrink()
                      : canExpand
                      ? Semantics(
                          button: true,
                          label: '全屏查看',
                          child: InkWell(
                            onTap: () {
                              if (_mode == _DetailMode.peek) {
                                _changeDetailMode(_DetailMode.read);
                              } else {
                                _settleExpansion(1);
                              }
                            },
                            child: SizedBox(
                              height: 32 * (1 - visualProgress),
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
                        )
                      : SizedBox(
                          height: 14,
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
                        );
                  final surface = Container(
                    key: const ValueKey('task-detail-sheet'),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(
                          QhRadii.sheet * (1 - visualProgress),
                        ),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: EdgeInsets.only(top: statusTop * visualProgress),
                      child: SafeArea(
                        top: false,
                        left: false,
                        right: false,
                        child: Column(
                          mainAxisSize: explicit
                              ? MainAxisSize.max
                              : MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [handle, header],
                            ),
                            if (showSave && actionsAtTop) saveButton,
                            Flexible(
                              fit: explicit ? FlexFit.tight : FlexFit.loose,
                              child: document,
                            ),
                            tools,
                            if (widget.desktopInput?.tagId != null)
                              DesktopTagChip(
                                input: widget.desktopInput!,
                                projectId: _projectId,
                                onChanged: () =>
                                    _updateState(() => _error = null),
                              ),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: QhSpacing.editorDocument,
                                ),
                                child: Text(
                                  _error!,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: palette.highRed),
                                ),
                              ),
                            if (showSave && !actionsAtTop) saveButton,
                          ],
                        ),
                      ),
                    ),
                  );
                  return _SizeReporter(
                    onSizeChanged: (size) {
                      if (!explicit) {
                        _peekHeight = size.height;
                      }
                    },
                    child: SizedBox(
                      height: explicit ? sheetHeight : null,
                      child: ConstrainedBox(
                        constraints: explicit
                            ? const BoxConstraints()
                            : BoxConstraints(
                                minHeight: minPeek,
                                maxHeight: compactCap,
                              ),
                        child: dragRegion(surface),
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  void _settleExpansion(double target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _expansion.value = target;
      return;
    }
    _expansion.animateTo(
      target,
      duration: const Duration(milliseconds: QhMotionMs.emphasizedMs),
      curve: Curves.easeOutCubic,
    );
  }

  void _changeDetailMode(_DetailMode mode) {
    setState(() => _mode = mode);
    _settleExpansion(mode == _DetailMode.peek ? 0 : 1);
  }

  Future<void> _handleSheetBack() async {
    if (_headerController.isOpen) {
      _headerController.close();
      return;
    }
    FocusScope.of(context).unfocus();
    final shouldPop = await _handleBack();
    if (shouldPop && mounted) Navigator.of(context).pop();
  }

  void _enterEdit({required bool title}) {
    FocusScope.of(context).unfocus();
    _changeDetailMode(_DetailMode.edit);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      (title ? _titleFocus : _noteFocus).requestFocus();
    });
  }
}

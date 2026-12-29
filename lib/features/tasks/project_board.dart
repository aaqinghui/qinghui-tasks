// Project board view grouped by kanban columns with drag and menu moves.
// Repeating occurrences use repository atomic move commands and undo snapshots;
// unknown or collapsed columns remain reachable without gesture-only actions.
import 'dart:async';
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/organizer_controller.dart';
import '../../application/task_action_scope.dart';
import '../../application/sync_controller.dart';
import '../../application/task_controller.dart';
import '../../data/repositories/task_repository.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/organizer.dart';
import '../../domain/models/task.dart';
import '../../domain/services/board.dart';
import '../../domain/services/interaction_rules.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/recurrence.dart';
import 'task_row.dart';
import 'completion_feedback.dart';
import '../../application/navigation_controller.dart';

part 'project_board_motion.dart';

enum _RepeatScope { series, occurrence }

class ProjectBoard extends ConsumerStatefulWidget {
  const ProjectBoard({
    super.key,
    required this.projectId,
    required this.tasks,
    required this.store,
    required this.today,
    required this.onOpen,
  });

  final String projectId;
  final List<Task> tasks;
  final TaskStoreState store;
  final DateTime today;
  final ValueChanged<Task> onOpen;

  @override
  ConsumerState<ProjectBoard> createState() => _ProjectBoardState();
}

class _ProjectBoardState extends ConsumerState<ProjectBoard>
    with TickerProviderStateMixin, _BoardFeedback {
  bool _busy = false;
  Offset? _dropAt;
  final _completing = <String, ({Task task, Timer timer})>{};
  @override
  void didUpdateWidget(ProjectBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectId != widget.projectId) {
      _clearMoves();
      for (final hold in _completing.values) {
        hold.timer.cancel();
      }
      _completing.clear();
    }
  }

  @override
  void dispose() {
    _clearMoves();
    for (final hold in _completing.values) {
      hold.timer.cancel();
    }
    super.dispose();
  }

  void _reportMove(
    TaskActionScope scope,
    Task task,
    Task card,
    String columnId,
    List<BoardColumn> columns,
    ScaffoldMessengerState messenger,
    bool Function() undo,
  ) {
    final id = taskSelectionKey(card);
    // A single occurrence selected from its series must never animate
    // the unrelated master card, even when both share the same task ID.
    final source = taskBoardColumnId(task);
    _placeCard(task, source, columnId, drop: _dropAt);
    final completed = columnId == 'completed';
    if (completed) {
      completionHaptic(context);
      if (!MediaQuery.disableAnimationsOf(context)) {
        _completing.remove(id)?.timer.cancel();
        setState(
          () => _completing[id] = (
            task: card,
            timer: Timer(
              const Duration(milliseconds: QhMotionMs.emphasizedMs),
              () {
                if (mounted) setState(() => _completing.remove(id));
              },
            ),
          ),
        );
      }
    }
    final suffix = task.occurrenceDate == null
        ? ''
        : ' · ${task.occurrenceDate}';
    showCompletion(
      context,
      completed
          ? '已完成「${task.title}」$suffix'
          : '已移到「${_columnLabel(columnId, columns)}」',
      undo: () {
        if (!scope.current) {
          if (messenger.mounted) showQhMessage(messenger, '当前工作区已切换，无法撤销');
          return;
        }
        if (mounted) setState(() => _completing.remove(id)?.timer.cancel());
        if (undo() && mounted) {
          _placeCard(task, columnId, source);
        }
      },
    );
  }

  String _effectiveColumn(Task task) {
    if (task.completed) return 'completed';
    if (task.status == TaskStatus.cancelled) return 'abandoned';
    return task.kanbanColumnId;
  }

  String _columnLabel(String columnId, List<BoardColumn> columns) =>
      resolveBoardColumnLabel(columnId, columns);

  Future<void> _runExclusive(
    Task task,
    Future<void> Function(TaskActionScope, Task) action, {
    Offset? dropAt,
  }) async {
    if (_busy) return;
    final scope = TaskActionScope(
      ProviderScope.containerOf(context, listen: false),
    );
    final before = scope.repository.findById(task.id);
    if (before == null ||
        before.deleted ||
        before.purged ||
        before.version != task.version ||
        before.createdAt != task.createdAt ||
        before.updatedAt != task.updatedAt) {
      showQhMessage(ScaffoldMessenger.of(context), '卡片已更新，请重新选择');
      return;
    }
    setState(() => _busy = true);
    _dropAt = dropAt;
    try {
      await action(scope, before);
    } finally {
      _dropAt = null;
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(Task task, List<BoardColumn> columns) {
    final target = task.completed ? '' : 'completed';
    return _runExclusive(
      task,
      (scope, before) => _moveTaskLocked(task, target, columns, scope, before),
    );
  }

  Future<void> _chooseColumn(Task task, List<BoardColumn> columns) {
    return _runExclusive(task, (scope, before) async {
      final currentId = taskBoardColumnId(task);
      final selected = await showModalBottomSheet<BoardColumn>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        sheetAnimationStyle: qhSheetMotion(context),
        builder: (sheetContext) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: QhSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    QhSpacing.md,
                    QhSpacing.sm,
                    QhSpacing.md,
                    QhSpacing.xs,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '移动到列',
                      style: Theme.of(sheetContext).textTheme.titleLarge,
                    ),
                  ),
                ),
                for (final column in columns)
                  ListTile(
                    leading: Icon(
                      column.id == currentId
                          ? Symbols.radio_button_checked_rounded
                          : Symbols.radio_button_unchecked_rounded,
                      color: column.id == currentId
                          ? QhPalette.of(sheetContext).primary
                          : null,
                    ),
                    title: Text(column.name),
                    onTap: () => Navigator.of(sheetContext).pop(column),
                  ),
              ],
            ),
          ),
        ),
      );
      if (selected == null || selected.id == currentId || !mounted) return;
      await _moveTaskLocked(task, selected.id, columns, scope, before);
    });
  }

  Future<void> _moveTaskLocked(
    Task task,
    String columnId,
    List<BoardColumn> columns,
    TaskActionScope session,
    Task before,
  ) async {
    bool valid() {
      if (!mounted) return false;
      if (session.current && session.repository.taskStillMatches(before)) {
        return true;
      }
      showQhMessage(ScaffoldMessenger.of(context), '卡片或工作区已更新，请重新选择');
      return false;
    }

    if (!valid()) return;
    String? date = task.occurrenceDate;
    if (date == null && task.repeats) {
      final choice = await _askRepeatScope();
      if (choice == null || !valid()) return;
      if (choice == _RepeatScope.occurrence) {
        final picked = await _pickOccurrenceDate(task);
        if (picked == null || !valid()) return;
        date = isoDate(picked);
      }
    }
    if (date == null) {
      await _applyWholeSeries(before, columnId, columns, session);
    } else {
      await _applyOccurrence(task, date, columnId, columns, session, before);
    }
  }

  Future<_RepeatScope?> _askRepeatScope() {
    return showDialog<_RepeatScope>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('移动重复任务'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(_RepeatScope.occurrence),
              child: const Text('选择本次实例'),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(_RepeatScope.series),
              child: const Text('整个系列'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }

  Future<DateTime?> _pickOccurrenceDate(Task task) async {
    final anchor = task.dueDate == null
        ? dateOnly(widget.today)
        : dateOnly(task.dueDate!);
    final repeatUntil = task.repeatUntil == null
        ? null
        : dateOnly(task.repeatUntil!);
    final configEnd = task.repeatConfig['endType'] == 'date'
        ? parseIsoDate(task.repeatConfig['endDate'] as String?)
        : null;
    final configuredUntil = switch ((repeatUntil, configEnd)) {
      (final a?, final b?) => a.isBefore(b) ? a : b,
      (final a?, null) => a,
      (null, final b?) => b,
      _ => null,
    };
    final lastDate =
        configuredUntil != null && !configuredUntil.isBefore(anchor)
        ? configuredUntil
        : DateTime(2100, 12, 31);
    var initialDate = dateOnly(DateTime.now());
    if (initialDate.isBefore(anchor)) initialDate = anchor;
    if (initialDate.isAfter(lastDate)) initialDate = lastDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: anchor,
      lastDate: lastDate,
      helpText: '选择重复实例的原日期',
    );
    return picked == null ? null : dateOnly(picked);
  }

  Future<void> _applyWholeSeries(
    Task before,
    String columnId,
    List<BoardColumn> columns,
    TaskActionScope scope,
  ) async {
    final container = scope.container;
    final messenger = ScaffoldMessenger.of(context);
    final projectId = widget.projectId;
    final Task updated;
    try {
      updated = container
          .read(taskControllerProvider.notifier)
          .moveTaskToColumn(
            before.id,
            columnId,
            projectId: projectId,
            expected: before,
          );
    } on TaskValidationException catch (error) {
      showQhMessage(messenger, error.message);
      return;
    } catch (_) {
      showQhMessage(messenger, '卡片移动失败');
      return;
    }
    if (updated.version == before.version) return;
    if (!mounted) return;
    final historyRepository = container.read(taskRepositoryProvider);
    final operation = historyRepository.committedActivityOperation;
    _reportMove(scope, before, before, columnId, columns, messenger, () {
      try {
        historyRepository.asHistoryUndo(
          () => container
              .read(taskControllerProvider.notifier)
              .restoreTaskBoardMove(
                before.id,
                projectId: projectId,
                expected: updated,
                expectedStatus: updated.status,
                expectedKanbanColumnId: updated.kanbanColumnId,
                status: before.status,
                completedAt: before.completedAt,
                kanbanColumnId: before.kanbanColumnId,
              ),
          operation: operation,
        );
        return true;
      } on TaskValidationException catch (error) {
        showQhMessage(messenger, error.message);
      } catch (_) {
        showQhMessage(messenger, '撤销失败');
      }
      return false;
    });
  }

  Future<void> _applyOccurrence(
    Task task,
    String originalDate,
    String columnId,
    List<BoardColumn> columns,
    TaskActionScope scope,
    Task current,
  ) async {
    final container = scope.container;
    final messenger = ScaffoldMessenger.of(context);
    final projectId = widget.projectId;
    if (current.deleted || current.purged) {
      showQhMessage(messenger, '任务已不可用');
      return;
    }
    final parsedDate = parseIsoDate(originalDate);
    if (parsedDate == null) return;
    final occurrence = RecurrenceProjector.occurrenceAt(current, parsedDate);
    if (occurrence == null || occurrence.projectId != projectId) {
      showQhMessage(messenger, '这一天没有可移动的重复实例');
      return;
    }
    final beforeColumn = _effectiveColumn(occurrence);
    if (beforeColumn == columnId) return;
    Map<String, Object?> beforeBoardFields() {
      final rawInstances = current.repeatConfig['instances'];
      if (rawInstances is! Map) return const {};
      final rawState = rawInstances[originalDate];
      if (rawState is! Map) return const {};
      return {
        for (final key in const ['kanbanStatus', 'completed', 'completedTime'])
          if (rawState.containsKey(key)) key: rawState[key],
      };
    }

    final savedFields = beforeBoardFields();
    final wasInCompletionTable = current.completedOccurrences.contains(
      originalDate,
    );
    final Task updated;
    try {
      updated = scope.commands.moveOccurrenceToColumn(
        current.id,
        originalDate,
        columnId,
        expected: current,
        projectId: projectId,
      );
    } on TaskValidationException catch (error) {
      showQhMessage(messenger, error.message);
      return;
    } catch (_) {
      showQhMessage(messenger, '卡片移动失败');
      return;
    }
    if (!mounted) return;
    final historyRepository = container.read(taskRepositoryProvider);
    final operation = historyRepository.committedActivityOperation;
    _reportMove(scope, occurrence, task, columnId, columns, messenger, () {
      try {
        historyRepository.asHistoryUndo(
          () => container
              .read(taskControllerProvider.notifier)
              .restoreOccurrenceBoardMove(
                current.id,
                originalDate,
                expected: updated,
                projectId: projectId,
                overrideFields: savedFields,
                inCompletionTable: wasInCompletionTable,
              ),
          operation: operation,
        );
        return true;
      } on TaskValidationException catch (error) {
        showQhMessage(messenger, error.message);
      } catch (_) {
        showQhMessage(messenger, '撤销失败');
      }
      return false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final organizer = ref.watch(organizerControllerProvider);
    final columns = visibleBoardColumns(organizer.columnsFor(widget.projectId));
    final groups = buildBoardGroups(
      widget.tasks.map(
        (task) => task.completed
            ? _completing[taskSelectionKey(task)]?.task ?? task
            : task,
      ),
      columns,
    );
    final palette = QhPalette.of(context);
    final tagNames = {
      for (final tag in organizer.tags)
        if (!tag.deleted) tag.id: tag.name,
    };
    final sections =
        MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4 ||
        QhAppearanceScope.layoutOf(context, 'board') == 'sections';
    final sync = ref.watch(syncControllerProvider);
    final boardSync = ref
        .read(taskRepositoryProvider)
        .boardColumnsSyncStatus(widget.projectId);
    final children = [
      for (final group in groups)
        _BoardColumn(
          group: group,
          wrapCard: _wrapCard,
          completing: _completing.keys.toSet(),
          vertical: sections,
          store: widget.store,
          today: widget.today,
          tagNames: tagNames,
          palette: palette,
          onOpen: widget.onOpen,
          onToggle: (task) => _toggle(task, columns),
          onChooseColumn: (task) => _chooseColumn(task, columns),
          onDropTask: (task, offset) => _runExclusive(
            task,
            (scope, before) =>
                _moveTaskLocked(task, group.column.id, columns, scope, before),
            dropAt: task.repeats ? null : offset,
          ),
        ),
    ];
    final list = ListView(
      key: PageStorageKey(('project-board', widget.projectId, sections)),
      scrollDirection: sections ? Axis.vertical : Axis.horizontal,
      padding: EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.xs,
        QhSpacing.md,
        sections ? QhControl.boardTailInset : QhSpacing.xs,
      ),
      children: children,
    );
    final board = _boardWithFeedback(list, groups, tagNames, sections);
    if (boardSync.conflictId == null && !boardSync.pending) return board;
    return Column(
      children: [
        _BoardSyncStatus(
          pending: boardSync.pending,
          conflictId: boardSync.conflictId,
          error: sync.error,
          onSync: () =>
              ref.read(syncControllerProvider.notifier).pullToRefresh(),
          onResolve: (useServer) {
            final conflictId = boardSync.conflictId;
            if (conflictId == null) return;
            final notifier = ref.read(syncControllerProvider.notifier);
            if (useServer) {
              notifier.resolveConflictWithServer(conflictId);
            } else {
              notifier.resolveConflictKeepingLocal(conflictId);
            }
          },
        ),
        Expanded(child: board),
      ],
    );
  }
}

class _BoardSyncStatus extends StatelessWidget {
  const _BoardSyncStatus({
    required this.pending,
    required this.conflictId,
    required this.error,
    required this.onSync,
    required this.onResolve,
  });

  final bool pending;
  final int? conflictId;
  final String error;
  final VoidCallback onSync;
  final ValueChanged<bool> onResolve;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final conflict = conflictId != null;
    final failed = !conflict && pending && error.trim().isNotEmpty;
    final message = conflict
        ? '看板列有同步冲突'
        : failed
        ? '看板列同步失败：${error.trim()}'
        : '看板列等待同步';
    return Material(
      color: conflict || failed ? palette.redSoft : palette.primarySoft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.md,
          QhSpacing.xs,
          QhSpacing.sm,
          QhSpacing.xs,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: conflict || failed ? palette.highRed : palette.ink,
                ),
              ),
            ),
            if (conflict) ...[
              TextButton(
                onPressed: () => onResolve(false),
                child: const Text('保留本机'),
              ),
              TextButton(
                onPressed: () => onResolve(true),
                child: const Text('使用服务器'),
              ),
            ] else
              TextButton(
                onPressed: onSync,
                child: Text(failed ? '重试' : '立即同步'),
              ),
          ],
        ),
      ),
    );
  }
}

class _BoardColumn extends StatelessWidget {
  const _BoardColumn({
    required this.group,
    required this.wrapCard,
    required this.completing,
    required this.vertical,
    required this.store,
    required this.today,
    required this.tagNames,
    required this.palette,
    required this.onOpen,
    required this.onToggle,
    required this.onChooseColumn,
    required this.onDropTask,
  });

  final BoardGroup group;
  final Set<String> completing;
  final bool vertical;
  final TaskStoreState store;
  final DateTime today;
  final Map<String, String> tagNames;
  final QhPalette palette;
  final ValueChanged<Task> onOpen;
  final ValueChanged<Task> onToggle;
  final ValueChanged<Task> onChooseColumn;
  final Widget Function(Task, Widget) wrapCard;
  final void Function(Task, Offset) onDropTask;

  Widget _card(BuildContext context, Task task) {
    final card = _BoardTaskCard(
      task: task,
      store: store,
      today: today,
      tagNames: tagNames,
      palette: palette,
      busy: completing.contains(taskSelectionKey(task)),
      onTap: () => onOpen(task),
      onToggle: () => onToggle(task),
      onChoose: () => onChooseColumn(task),
    );
    if (card.busy) return wrapCard(task, IgnorePointer(child: card));
    return wrapCard(
      task,
      LongPressDraggable<Task>(
        data: task,
        delay: const Duration(milliseconds: QhMotionMs.boardHoldMs),
        feedback: Material(
          key: ValueKey('board-lift-${taskSelectionKey(task)}'),
          elevation: QhControl.boardDragElevation,
          borderRadius: BorderRadius.circular(QhRadii.lg),
          color: Colors.transparent,
          child: SizedBox(
            width: QhControl.boardColumnWidth - QhSpacing.xs * 2,
            child: Opacity(
              opacity: 0.92,
              child: _BoardTaskCard(
                task: task,
                store: store,
                today: today,
                tagNames: tagNames,
                palette: palette,
                busy: false,
                onTap: () {},
                onToggle: () {},
                onChoose: () {},
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: card),
        child: card,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final column = group.column;
    final accent =
        column.color.isNotEmpty &&
            colorFromHex(column.color) != QhColors.qinghuiPrimary
        ? colorFromHex(column.color)
        : switch (column.id) {
            '' => palette.mutedStrong,
            'doing' => palette.primary,
            'short_term' => palette.amber,
            'long_term' => palette.violet,
            'completed' => palette.green,
            'abandoned' => palette.highRed,
            _ => colorFromHex(column.color, fallback: palette.primary),
          };
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.xs,
        QhSpacing.xs,
        QhSpacing.xs,
        QhSpacing.xxs,
      ),
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            child: const SizedBox.square(dimension: QhControl.boardIndicator),
          ),
          const SizedBox(width: QhSpacing.xs),
          Expanded(
            child: Text(
              column.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          AnimatedSwitcher(
            duration: Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context)
                  ? 0
                  : QhMotionMs.standardMs,
            ),
            layoutBuilder: (current, previous) => current!,
            transitionBuilder: (child, a) => ScaleTransition(
              scale: Tween(
                begin: QhControl.groupCountStart,
                end: 1.0,
              ).chain(CurveTween(curve: Curves.easeOutBack)).animate(a),
              child: child,
            ),
            child: Text(
              '${group.tasks.length} 项',
              key: ValueKey(group.tasks.length),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Color.lerp(palette.ink, accent, .44),
              ),
            ),
          ),
        ],
      ),
    );
    final empty = Padding(
      padding: const EdgeInsets.all(QhSpacing.md),
      child: Text(
        '暂无任务',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
      ),
    );
    final Widget body;
    if (vertical) {
      body = group.tasks.isEmpty
          ? empty
          : Padding(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.xs,
                QhSpacing.xs,
                QhSpacing.xs,
                QhSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < group.tasks.length; index++) ...[
                    if (index > 0) const SizedBox(height: QhSpacing.xs),
                    _card(context, group.tasks[index]),
                  ],
                ],
              ),
            );
    } else {
      body = Expanded(
        child: group.tasks.isEmpty
            ? empty
            : ListView.separated(
                // PageStorage uses the ancestor key chain. Without a column
                // key this vertical list restores the board's horizontal offset.
                key: PageStorageKey(('board-column', column.id)),
                primary: false,
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.xs,
                  QhSpacing.xs,
                  QhSpacing.xs,
                  QhControl.boardTailInset,
                ),
                itemCount: group.tasks.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: QhSpacing.xs),
                itemBuilder: (context, index) =>
                    _card(context, group.tasks[index]),
              ),
      );
    }
    return DragTarget<Task>(
      onWillAcceptWithDetails: (details) =>
          !group.sourceOnly && taskBoardColumnId(details.data) != column.id,
      onAcceptWithDetails: (details) =>
          onDropTask(details.data, details.offset),
      builder: (context, candidates, rejected) {
        final highlighted = candidates.isNotEmpty;
        return Container(
          key: ValueKey('board-surface-${column.id}'),
          width: vertical ? double.infinity : QhControl.boardColumnWidth,
          margin: vertical
              ? const EdgeInsets.only(bottom: QhSpacing.xs)
              : const EdgeInsets.only(right: QhSpacing.xs),
          decoration: BoxDecoration(
            color: highlighted
                ? palette.primarySoft
                : Color.alphaBlend(
                    accent.withValues(alpha: .10),
                    palette.canvas,
                  ),
            borderRadius: BorderRadius.circular(QhRadii.lg),
          ),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              Column(
                mainAxisSize: vertical ? MainAxisSize.min : MainAxisSize.max,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [header, body],
              ),
              if (highlighted)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      key: ValueKey('board-receive-${column.id}'),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(QhRadii.lg),
                        border: Border.all(
                          color: palette.primary,
                          width: QhControl.boardTargetStroke,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _BoardTaskCard extends StatelessWidget {
  const _BoardTaskCard({
    required this.task,
    required this.store,
    required this.today,
    required this.tagNames,
    required this.palette,
    required this.busy,
    required this.onTap,
    required this.onToggle,
    required this.onChoose,
  });

  final Task task;
  final TaskStoreState store;
  final DateTime today;
  final Map<String, String> tagNames;
  final QhPalette palette;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(QhRadii.lg),
      clipBehavior: Clip.antiAlias,
      child: TaskRow(
        task: task,
        category: store.category(task.categoryId),
        today: today,
        tagNames: tagNames,
        showCategory: false,
        onTap: onTap,
        onToggle: onToggle,
        onLongPress: null,
        onMoveColumn: onChoose,
        completing: busy,
      ),
    );
  }
}

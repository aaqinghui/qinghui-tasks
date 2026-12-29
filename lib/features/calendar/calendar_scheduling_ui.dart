// Calendar timeline scheduling controls, slot picker and overlap confirmation.
// The widgets only collect user intent; repository writes and undo stay in
// TaskController through calendar_scheduling.dart conflict projections.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/task_action_scope.dart';
import '../../data/database/sync_ledger.dart';

import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/calendar_scheduling.dart';
import '../../domain/services/local_date.dart';

/// In addition to the account, invalidate a pending command when the same
/// SQLite database is rebound to a different destination or generation.
class CalendarActionScope extends TaskActionScope {
  CalendarActionScope(super.container) {
    _lease = repository.ledger.lease;
  }
  late final SyncLease _lease;

  @override
  bool get current => super.current && repository.ledger.lease == _lease;
}

/// Session and source snapshot belonging to the actual pointer-down task.
class CalendarScheduleDrag {
  CalendarScheduleDrag(this.task);
  final Task task;
  late TaskActionScope scope;
}

/// A drag is only accepted by the data space in which the gesture began.
typedef ScheduleDrop =
    Future<void> Function(CalendarScheduleDrag drag, DateTime day, int minutes);

Widget calendarScheduleDraggable(
  BuildContext context,
  Task task,
  Widget child,
) {
  final drag = CalendarScheduleDrag(task);
  return LongPressDraggable<CalendarScheduleDrag>(
    data: drag,
    maxSimultaneousDrags: 1,
    dragAnchorStrategy: pointerDragAnchorStrategy,
    onDragStarted: () => drag.scope = CalendarActionScope(
      ProviderScope.containerOf(context, listen: false),
    ),
    feedback: CalendarScheduleDragFeedback(title: task.title),
    childWhenDragging: Opacity(opacity: .35, child: child),
    child: child,
  );
}

/// Result returned by the scheduling slot picker.
class CalendarSchedulePickerResult {
  const CalendarSchedulePickerResult({
    required this.start,
    required this.durationMinutes,
  });

  final DateTime start;
  final int durationMinutes;
}

/// Opens the Android-equivalent date, start time and duration picker.
Future<CalendarSchedulePickerResult?> showCalendarSchedulePicker(
  BuildContext context, {
  required Task task,
  required DateTime initialStart,
  required int initialDuration,
}) {
  return showDialog<CalendarSchedulePickerResult>(
    context: context,
    builder: (_) => _CalendarSchedulePickerDialog(
      task: task,
      initialStart: initialStart,
      initialDuration: initialDuration,
    ),
  );
}

/// Shows overlapping tasks and returns `true` only when the user accepts.
Future<bool?> showCalendarScheduleConflictDialog(
  BuildContext context, {
  required CalendarScheduleWindow proposed,
  required List<CalendarScheduleConflict> conflicts,
}) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final palette = QhPalette.of(dialogContext);
      return AlertDialog(
        title: const Text('时段重叠'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 300),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(proposed.label, style: TextStyle(color: palette.ink)),
                const SizedBox(height: QhSpacing.sm),
                for (final conflict in conflicts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: QhSpacing.xs),
                    child: Text(
                      '${conflict.task.title} · ${conflict.window.label}',
                      style: TextStyle(color: palette.mutedStrong),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('继续安排'),
          ),
        ],
      );
    },
  );
}

/// Toolbar and horizontal queue for unscheduled tasks and schedule adjustment.
class CalendarSchedulingControls extends StatefulWidget {
  const CalendarSchedulingControls({
    super.key,
    required this.unscheduled,
    required this.adjusting,
    required this.onChoose,
    required this.onAdjustChanged,
  });

  final List<Task> unscheduled;
  final bool adjusting;
  final ValueChanged<Task> onChoose;
  final ValueChanged<bool> onAdjustChanged;

  @override
  State<CalendarSchedulingControls> createState() =>
      _CalendarSchedulingControlsState();
}

class _CalendarSchedulingControlsState
    extends State<CalendarSchedulingControls> {
  bool _showWaiting = false;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return ColoredBox(
      color: palette.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.xs,
              QhSpacing.xxs,
              QhSpacing.xs,
              QhSpacing.xxs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('calendar-waiting-toggle'),
                    onPressed: () =>
                        setState(() => _showWaiting = !_showWaiting),
                    child: Text(_showWaiting ? '收起待安排' : '待安排'),
                  ),
                ),
                const SizedBox(width: QhSpacing.xs),
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('calendar-adjust-toggle'),
                    onPressed: () => widget.onAdjustChanged(!widget.adjusting),
                    child: Text(widget.adjusting ? '完成调整' : '调整排期'),
                  ),
                ),
              ],
            ),
          ),
          if (_showWaiting)
            if (widget.unscheduled.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: QhSpacing.sm,
                  vertical: QhSpacing.xs,
                ),
                child: Text(
                  '没有待安排的任务',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
                ),
              )
            else
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: QhSpacing.xs,
                    vertical: QhSpacing.xxs,
                  ),
                  itemCount: widget.unscheduled.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: QhSpacing.xs),
                  itemBuilder: (context, index) {
                    final task = widget.unscheduled[index];
                    final chip = ActionChip(
                      key: ValueKey('waiting-task-${task.id}'),
                      label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 180),
                        child: Text(
                          task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      onPressed: () => widget.onChoose(task),
                    );
                    return calendarScheduleDraggable(context, task, chip);
                  },
                ),
              ),
          if (widget.adjusting)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.sm,
                0,
                QhSpacing.sm,
                QhSpacing.xs,
              ),
              child: Text(
                '点任务选择时段，也可以长按拖动。',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
              ),
            ),
        ],
      ),
    );
  }
}

/// Floating label shown while dragging a task onto the timeline.
class CalendarScheduleDragFeedback extends StatelessWidget {
  const CalendarScheduleDragFeedback({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Material(
      color: palette.surface,
      elevation: 4,
      borderRadius: BorderRadius.circular(QhRadii.sm),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 180),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: QhSpacing.sm,
            vertical: QhSpacing.xs,
          ),
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: palette.primary),
          ),
        ),
      ),
    );
  }
}

class _CalendarSchedulePickerDialog extends StatefulWidget {
  const _CalendarSchedulePickerDialog({
    required this.task,
    required this.initialStart,
    required this.initialDuration,
  });

  final Task task;
  final DateTime initialStart;
  final int initialDuration;

  @override
  State<_CalendarSchedulePickerDialog> createState() =>
      _CalendarSchedulePickerDialogState();
}

class _CalendarSchedulePickerDialogState
    extends State<_CalendarSchedulePickerDialog> {
  late DateTime _date;
  late int _minutes;
  late final TextEditingController _durationController;
  String? _durationError;

  @override
  void initState() {
    super.initState();
    _date = dateOnly(widget.initialStart);
    _minutes = widget.initialStart.hour * 60 + widget.initialStart.minute;
    _durationController = TextEditingController(
      text: widget.initialDuration.toString(),
    );
  }

  @override
  void dispose() {
    _durationController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _date = dateOnly(picked));
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _minutes ~/ 60, minute: _minutes % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _minutes = picked.hour * 60 + picked.minute);
    }
  }

  int? get _duration {
    final parsed = int.tryParse(_durationController.text.trim());
    if (parsed == null || parsed < 1 || parsed > 100000) return null;
    return parsed;
  }

  void _save() {
    final duration = _duration;
    if (duration == null) {
      setState(() => _durationError = '请输入 1 到 100000 分钟');
      return;
    }
    Navigator.of(context).pop(
      CalendarSchedulePickerResult(
        start: DateTime(
          _date.year,
          _date.month,
          _date.day,
          _minutes ~/ 60,
          _minutes % 60,
        ),
        durationMinutes: duration,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return AlertDialog(
      title: const Text('选择排期时段'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.task.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (widget.task.occurrenceDate != null) ...[
                const SizedBox(height: QhSpacing.xxs),
                Text(
                  '仅安排本次重复任务',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
                ),
              ],
              const SizedBox(height: QhSpacing.md),
              OutlinedButton.icon(
                key: const ValueKey('schedule-date-button'),
                onPressed: _pickDate,
                icon: const Icon(Symbols.calendar_month_rounded),
                label: Text('日期 ${isoDate(_date)}'),
              ),
              const SizedBox(height: QhSpacing.xs),
              OutlinedButton.icon(
                key: const ValueKey('schedule-time-button'),
                onPressed: _pickTime,
                icon: const Icon(Symbols.schedule_rounded),
                label: Text('开始 ${formatWallTime(_minutes)}'),
              ),
              const SizedBox(height: QhSpacing.sm),
              TextField(
                key: const ValueKey('schedule-duration'),
                controller: _durationController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: '时长（分钟）',
                  errorText: _durationError,
                ),
                onChanged: (_) {
                  if (_durationError != null) {
                    setState(() => _durationError = null);
                  }
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          key: const ValueKey('schedule-save'),
          onPressed: _save,
          child: const Text('保存排期'),
        ),
      ],
    );
  }
}

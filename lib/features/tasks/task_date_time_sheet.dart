// Shared single-date and ranged schedule draft for all editor entry points.
// Changes remain local until confirmation. An empty value clears the schedule;
// dismissing the sheet returns null and preserves the parent draft.
import 'dart:math' as math;
import 'package:qinghui_tasks/design/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:uuid/uuid.dart';

import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/interaction_rules.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/reminder_planner.dart';
import '../../domain/services/schedule_repeat.dart';
import 'schedule_repeat_sheet.dart';
import 'schedule_time_range_dialog.dart';

String taskScheduleLabel(
  DateTime? date,
  int? time,
  DateTime? endDate,
  int? endTime,
  DateTime today,
) {
  if (date == null) return time == null ? '' : formatWallTime(time);
  var label = taskRowDateLabel(date, today);
  if (endDate != null && !DateUtils.isSameDay(date, endDate)) {
    label += '–${taskRowDateLabel(endDate, today)}';
  }
  if (time != null) {
    label += '，${formatWallTime(time)}';
    if (endTime != null) label += '–${formatWallTime(endTime)}';
  } else if (endDate != null) {
    label += '，全天';
  }
  return label;
}

class TaskSchedule {
  const TaskSchedule({
    this.date,
    this.deadline,
    this.endDate,
    this.dueTime,
    this.endTime,
    this.reminders = const [],
    this.repeat = const ScheduleRepeat(),
  });

  final DateTime? date;
  final DateTime? deadline;
  final DateTime? endDate;
  final int? dueTime;
  final int? endTime;
  final List<TaskReminder> reminders;
  final ScheduleRepeat repeat;
}

Future<TaskSchedule?> showTaskDateTimeSheet(
  BuildContext context,
  TaskSchedule initial, {
  bool allowRepeat = true,
  bool singleReminder = false,
  bool allowDeadline = false,
}) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<TaskSchedule>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    sheetAnimationStyle: qhSheetMotion(context),
    showDragHandle: false,
    clipBehavior: Clip.antiAlias,
    isDismissible: false,
    builder: (_) => QhAppearancePage(
      page: 'date',
      child: _DateTimeSheet(
        initial,
        allowRepeat,
        singleReminder,
        allowDeadline,
      ),
    ),
  );
}

class _DateTimeSheet extends StatefulWidget {
  const _DateTimeSheet(
    this.initial,
    this.allowRepeat,
    this.singleReminder,
    this.allowDeadline,
  );

  final TaskSchedule initial;
  final bool allowRepeat;
  final bool singleReminder;
  final bool allowDeadline;

  @override
  State<_DateTimeSheet> createState() => _DateTimeSheetState();
}

class _DateTimeSheetState extends State<_DateTimeSheet> {
  final today = dateOnly(DateTime.now());
  late DateTime start;
  DateTime? deadline;
  bool _pickedDay = false;
  late DateTime end;
  late bool range;
  late bool _rangeInitialized;
  late bool allDay;
  late int? pointTime;
  late int from;
  late int until;
  late ScheduleRepeat repeat;
  late final List<TaskReminder> reminders;

  @override
  void initState() {
    super.initState();
    final value = widget.initial;
    deadline = value.deadline;
    start = dateOnly(value.date ?? today);
    end = dateOnly(value.endDate ?? start);
    range = value.endDate != null || value.endTime != null;
    _rangeInitialized = range;
    allDay = range && value.dueTime == null && value.endTime == null;
    pointTime = value.dueTime;
    from = pointTime ?? 9 * 60;
    until = value.endTime ?? (from + 60) % Duration.minutesPerDay;
    if (range &&
        !allDay &&
        value.endTime == null &&
        until <= from &&
        end == start) {
      end = addCalendarDays(start, 1);
    }
    repeat = value.repeat;
    reminders = List.of(value.reminders);
  }

  int get days => calendarDayDifference(start, end);
  int get minutes => days * Duration.minutesPerDay + until - from;
  bool get valid =>
      !range ||
      QhInteractionRules.scheduleRangeAllowed(
        isoDate(start),
        formatWallTime(from),
        isoDate(end),
        formatWallTime(until),
        allDay,
      );
  bool get invalidEnd => repeat.effectiveUntil?.isBefore(start) ?? false;

  Future<void> _pickRepeat() async {
    final next = await showScheduleRepeatSheet(context, repeat, start);
    if (next != null && mounted) setState(() => repeat = next);
  }

  Future<void> _pickRange() async {
    final pair = await showScheduleRangeDialog(context, from, until, days);
    if (pair == null || !mounted) return;
    setState(() {
      from = pair.$1;
      pointTime = from;
      until = pair.$2;
    });
  }

  void _selectMode(Set<bool> selection) {
    setState(() {
      range = selection.single;
      if (range && !_rangeInitialized) {
        _rangeInitialized = true;
        from = pointTime ?? 9 * 60;
        until = (from + 60) % Duration.minutesPerDay;
        end = until <= from ? addCalendarDays(start, 1) : start;
      }
    });
  }

  void _selectStart(DateTime date) {
    setState(() {
      end = parseIsoDate(
        QhInteractionRules.scheduleEndAfterStart(
          isoDate(start),
          isoDate(end),
          isoDate(date),
        ),
      )!;
      repeat = repeat.moveAnchor(start, date);
      _pickedDay = true;
      start = date;
    });
  }

  Future<void> _pickDay(bool last) async {
    final current = last ? end : start;
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(current.year < 1900 ? current.year : 1900),
      lastDate: DateTime(current.year > 2100 ? current.year : 2100, 12, 31),
      helpText: last ? '结束日期' : '开始日期',
    );
    if (date == null || !mounted) return;
    if (last) {
      setState(() => end = date);
    } else {
      _selectStart(date);
    }
  }

  Future<void> _pickTime(int initial, ValueChanged<int> apply) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => apply(picked.hour * 60 + picked.minute));
  }

  void _reminder([int? index]) {
    final initial = index == null ? 9 * 60 : reminders[index].minuteOfDay;
    _pickTime(initial, (time) {
      if (reminders.any((r) => r.minuteOfDay == time)) return;
      if (index == null) {
        reminders.add(TaskReminder(id: const Uuid().v4(), minuteOfDay: time));
      } else {
        final old = reminders[index];
        reminders[index] = TaskReminder(
          id: old.id,
          minuteOfDay: time,
          anchor: old.anchor,
        );
      }
    });
  }

  Future<void> _pickDeadline() async {
    final current = deadline ?? start;
    final selected = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(math.min(current.year, 1900)),
      lastDate: DateTime(math.max(current.year, 2100), 12, 31),
      helpText: '截止日',
    );
    if (selected != null && mounted) {
      setState(() => deadline = dateOnly(selected));
    }
  }

  void _done() {
    if (!valid || invalidEnd) return;
    Navigator.pop(
      context,
      TaskSchedule(
        // Editing just the deadline must not silently schedule an undated task.
        date:
            widget.initial.date == null &&
                deadline != widget.initial.deadline &&
                !_pickedDay &&
                !range &&
                pointTime == null &&
                reminders.isEmpty &&
                repeat.kind == TaskRepeatKind.none
            ? null
            : start,
        deadline: deadline,
        endDate: range ? end : null,
        dueTime: !range
            ? pointTime
            : allDay
            ? null
            : from,
        endTime: range && !allDay ? until : null,
        reminders: reminders,
        repeat: repeat,
      ),
    );
  }

  Widget _card(List<Widget> children) => Card(
    margin: EdgeInsets.zero,
    color: QhPalette.of(context).canvas,
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );

  Widget _value(
    IconData icon,
    String title,
    String value,
    VoidCallback tap, {
    VoidCallback? clear,
  }) {
    final palette = QhPalette.of(context);
    final muted = value == '无' || value == '未设置';
    return ListTile(
      leading: Icon(icon, color: palette.primary),
      title: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: QhSpacing.sm,
        children: [
          Text(title),
          Text(
            value,
            style: TextStyle(color: muted ? palette.muted : palette.primary),
          ),
        ],
      ),
      onTap: tap,
      trailing: clear == null
          ? null
          : IconButton(
              tooltip: '清除$title',
              onPressed: clear,
              icon: const Icon(Symbols.close_rounded),
            ),
    );
  }

  List<Widget> _datePage() {
    return [
      CalendarDatePicker(
        key: ValueKey(start),
        initialDate: start,
        firstDate: DateTime(start.year < 1900 ? start.year : 1900),
        lastDate: DateTime(start.year > 2100 ? start.year : 2100, 12, 31),
        onDateChanged: _selectStart,
      ),
      const SizedBox(height: QhSpacing.sm),
    ];
  }

  List<Widget> _rangePage() {
    final palette = QhPalette.of(context);
    Widget summary(
      String label,
      String text,
      String detail,
      VoidCallback? tap,
    ) => Card(
      color: palette.canvas,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.all(QhSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: QhSpacing.xs),
              Text(
                text,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: tap == null ? palette.muted : palette.primary,
                ),
              ),
              Text(detail, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
    final date = summary(
      '日期',
      '${start.month}月${start.day}日，周${'日一二三四五六'[start.weekday % 7]}',
      '${start.year}年',
      () => _pickDay(false),
    );
    final time = summary(
      '时间',
      allDay ? '全天' : '${formatWallTime(from)}–${formatWallTime(until)}',
      allDay
          ? '不设具体时间'
          : minutes <= 0
          ? '未设置时长'
          : '持续 ${minutes ~/ 60}小时${minutes % 60}分钟',
      allDay ? null : _pickRange,
    );
    final stacked =
        MediaQuery.textScalerOf(context).scale(1) >= 1.4 ||
        MediaQuery.sizeOf(context).width < QhControl.drawerWidth;
    return [
      if (stacked) ...[
        date,
        const SizedBox(height: QhSpacing.sm),
        time,
      ] else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: date),
            const SizedBox(width: QhSpacing.sm),
            Expanded(child: time),
          ],
        ),
      _value(
        Symbols.calendar_month_rounded,
        '结束日期',
        isoDate(end),
        () => _pickDay(true),
      ),
      if (!valid) Text('结束须晚于开始', style: TextStyle(color: palette.highRed)),
      _card([
        QhSwitchTile(
          title: const Text('全天'),
          value: allDay,
          onChanged: (v) => setState(() => allDay = v),
        ),
      ]),
      const SizedBox(height: QhSpacing.sm),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return FractionallySizedBox(
      heightFactor: 0.93,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.sm),
              child: Container(
                key: const ValueKey('task-schedule-handle'),
                width: QhControl.sheetHandleWidth,
                height: QhControl.sheetHandleHeight,
                decoration: BoxDecoration(
                  color: palette.line,
                  borderRadius: BorderRadius.circular(
                    QhControl.sheetHandleHeight / 2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: QhSpacing.xs),
            Row(
              children: [
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Symbols.close_rounded),
                ),
                Expanded(
                  child: Center(
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: false, label: Text('日期')),
                        ButtonSegment(value: true, label: Text('时间段')),
                      ],
                      selected: {range},
                      onSelectionChanged: _selectMode,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '完成日期时间设置',
                  onPressed: valid && !invalidEnd ? _done : null,
                  icon: const Icon(Symbols.check_rounded),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                key: ValueKey(range),
                padding: const EdgeInsets.all(QhSpacing.md),
                children: [
                  if (range) ..._rangePage() else ..._datePage(),
                  _card([
                    if (!range)
                      _value(
                        Symbols.schedule_rounded,
                        '时间',
                        pointTime == null ? '未设置' : formatWallTime(pointTime!),
                        () => _pickTime(pointTime ?? from, (value) {
                          pointTime = value;
                          from = value;
                        }),
                        clear: pointTime == null
                            ? null
                            : () => setState(() => pointTime = null),
                      ),
                    if (!range) const Divider(height: QhSpacing.xxs),
                    if (reminders.isEmpty)
                      _value(
                        Symbols.notifications_rounded,
                        '提醒',
                        '无',
                        _reminder,
                      ),
                    for (var i = 0; i < reminders.length; i++)
                      _value(
                        Symbols.notifications_rounded,
                        '提醒',
                        formatWallTime(reminders[i].minuteOfDay),
                        () => _reminder(i),
                        clear: () => setState(() => reminders.removeAt(i)),
                      ),
                    if (!widget.singleReminder &&
                        reminders.isNotEmpty &&
                        reminders.length < ReminderPlanner.maxRemindersPerTask)
                      TextButton.icon(
                        onPressed: _reminder,
                        icon: const Icon(Symbols.add_rounded),
                        label: const Text('添加提醒'),
                      ),
                    if (widget.allowDeadline) ...[
                      const Divider(height: QhSpacing.xxs),
                      _value(
                        Symbols.flag_rounded,
                        '截止日',
                        deadline == null ? '未设置' : isoDate(deadline!),
                        _pickDeadline,
                        clear: deadline == null
                            ? null
                            : () => setState(() => deadline = null),
                      ),
                    ],
                    if (widget.allowRepeat) ...[
                      const Divider(height: QhSpacing.xxs),
                      _value(
                        Symbols.repeat_rounded,
                        '重复',
                        repeat.summary,
                        _pickRepeat,
                      ),
                      if (invalidEnd)
                        Text(
                          '重复结束日期不能早于任务日期',
                          style: TextStyle(color: palette.highRed),
                        ),
                    ],
                  ]),
                  TextButton(
                    onPressed: () => Navigator.pop(
                      context,
                      TaskSchedule(deadline: deadline),
                    ),
                    child: Text('清除', style: TextStyle(color: palette.highRed)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

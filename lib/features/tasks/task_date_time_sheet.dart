// Shared single-date and ranged schedule draft for all editor entry points.
// Changes remain local until confirmation. An empty value clears the schedule;
// dismissing the sheet returns null and preserves the parent draft.
import 'package:qinghui_tasks/design/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:uuid/uuid.dart';

import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/reminder_planner.dart';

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
    this.endDate,
    this.dueTime,
    this.endTime,
    this.reminders = const [],
    this.repeat = TaskRepeatKind.none,
  });

  final DateTime? date;
  final DateTime? endDate;
  final int? dueTime;
  final int? endTime;
  final List<TaskReminder> reminders;
  final TaskRepeatKind repeat;
}

Future<TaskSchedule?> showTaskDateTimeSheet(
  BuildContext context,
  TaskSchedule initial, {
  bool allowRepeat = true,
  bool singleReminder = false,
}) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<TaskSchedule>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: false,
    clipBehavior: Clip.antiAlias,
    builder: (_) => _DateTimeSheet(initial, allowRepeat, singleReminder),
  );
}

class _DateTimeSheet extends StatefulWidget {
  const _DateTimeSheet(this.initial, this.allowRepeat, this.singleReminder);

  final TaskSchedule initial;
  final bool allowRepeat;
  final bool singleReminder;

  @override
  State<_DateTimeSheet> createState() => _DateTimeSheetState();
}

class _DateTimeSheetState extends State<_DateTimeSheet> {
  final today = dateOnly(DateTime.now());
  late DateTime start;
  late DateTime end;
  late bool range;
  late bool _rangeInitialized;
  late bool allDay;
  late int? pointTime;
  late int from;
  late int until;
  late TaskRepeatKind repeat;
  late final List<TaskReminder> reminders;

  @override
  void initState() {
    super.initState();
    final value = widget.initial;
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
  bool get valid => !range || (days >= 0 && (allDay || minutes > 0));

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
      if (end == start || end.isBefore(date)) end = date;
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
    final initial = index == null
        ? ((range && !allDay ? from : pointTime ?? 9 * 60) - 10)
              .clamp(0, 1439)
              .toInt()
        : reminders[index].minuteOfDay;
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

  void _done() {
    if (!valid) return;
    Navigator.pop(
      context,
      TaskSchedule(
        date: start,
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
    String title,
    String value,
    VoidCallback tap, {
    VoidCallback? clear,
  }) {
    return ListTile(
      title: Text(title),
      subtitle: Text(
        value,
        style: TextStyle(color: QhPalette.of(context).primary),
      ),
      onTap: tap,
      trailing: clear == null
          ? const Icon(Symbols.chevron_right_rounded)
          : IconButton(
              tooltip: '清除$title',
              onPressed: clear,
              icon: const Icon(Symbols.close_rounded),
            ),
    );
  }

  List<Widget> _datePage() {
    final shortcuts = {
      '今天': today,
      '明天': addCalendarDays(today, 1),
      '下周一': addCalendarDays(today, 8 - today.weekday),
    };
    return [
      CalendarDatePicker(
        key: ValueKey(start),
        initialDate: start,
        firstDate: DateTime(start.year < 1900 ? start.year : 1900),
        lastDate: DateTime(start.year > 2100 ? start.year : 2100, 12, 31),
        onDateChanged: _selectStart,
      ),
      Wrap(
        alignment: WrapAlignment.spaceEvenly,
        spacing: QhSpacing.xs,
        children: [
          for (final item in shortcuts.entries)
            ChoiceChip(
              label: Text(item.key),
              selected: start == item.value,
              onSelected: (_) => _selectStart(item.value),
            ),
        ],
      ),
      const SizedBox(height: QhSpacing.sm),
    ];
  }

  List<Widget> _rangePage() => [
    _card([
      _value('开始日期', isoDate(start), () => _pickDay(false)),
      _value('结束日期', isoDate(end), () => _pickDay(true)),
    ]),
    const SizedBox(height: QhSpacing.sm),
    _card([
      SwitchListTile(
        title: const Text('全天'),
        value: allDay,
        onChanged: (value) => setState(() => allDay = value),
      ),
      if (!allDay) ...[
        _value(
          '开始时间',
          formatWallTime(from),
          () => _pickTime(from, (v) {
            from = v;
            pointTime = v;
          }),
        ),
        _value(
          '结束时间',
          formatWallTime(until),
          () => _pickTime(until, (v) => until = v),
        ),
      ],
      Padding(
        padding: const EdgeInsets.all(QhSpacing.sm),
        child: Text(
          !valid
              ? '结束日期和时间须晚于开始时间'
              : allDay
              ? '共 ${days + 1} 天'
              : '时长 ${minutes ~/ 60} 小时 ${minutes % 60} 分钟',
          style: TextStyle(
            color: valid
                ? QhPalette.of(context).mutedStrong
                : QhPalette.of(context).highRed,
          ),
        ),
      ),
    ]),
    const SizedBox(height: QhSpacing.sm),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return FractionallySizedBox(
      heightFactor: 0.93,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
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
                  onPressed: valid ? _done : null,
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
                    for (var i = 0; i < reminders.length; i++)
                      _value(
                        '提醒',
                        formatWallTime(reminders[i].minuteOfDay),
                        () => _reminder(i),
                        clear: () => setState(() => reminders.removeAt(i)),
                      ),
                    if (reminders.isEmpty ||
                        (!widget.singleReminder &&
                            reminders.length <
                                ReminderPlanner.maxRemindersPerTask))
                      ListTile(
                        title: Text(reminders.isEmpty ? '提醒' : '添加提醒'),
                        trailing: const Icon(Symbols.add_rounded),
                        onTap: () => _reminder(),
                      ),
                    if (widget.allowRepeat)
                      ListTile(
                        title: const Text('重复'),
                        trailing: DropdownButton<TaskRepeatKind>(
                          value: repeat,
                          underline: const SizedBox.shrink(),
                          items: [
                            for (final kind in TaskRepeatKind.values)
                              DropdownMenuItem(
                                value: kind,
                                child: Text(kind.label),
                              ),
                          ],
                          onChanged: (kind) {
                            if (kind != null) setState(() => repeat = kind);
                          },
                        ),
                      ),
                  ]),
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(context, const TaskSchedule()),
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

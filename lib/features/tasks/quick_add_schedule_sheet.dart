// Quick-add date and time sheet and confirmed schedule value.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'quick_add_sheet.dart';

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

// Task schedule sheet draft, confirmation and application to the editor.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_editor_sheet.dart';

extension _TaskEditorSchedulePicker on _TaskEditorSheetState {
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
    _updateState(() {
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
}

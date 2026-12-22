// Task schedule sheet draft, confirmation and application to the editor.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_editor_sheet.dart';

extension _TaskEditorSchedulePicker on _TaskEditorSheetState {
  Future<void> _showScheduleSheet() async {
    final result = await showTaskDateTimeSheet(
      context,
      TaskSchedule(
        date: _dueDate,
        dueTime: _dueTimeMinutes,
        endDate: _endDate,
        endTime: _endTimeMinutes,
        reminders: _reminders,
        repeat: _repeatKind,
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

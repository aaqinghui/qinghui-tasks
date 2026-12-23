// Task editor date pickers and repeat configuration controls.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_editor_sheet.dart';

extension _TaskEditorDateControls on _TaskEditorSheetState {
  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      _updateState(() {
        _rule = _rule.moveAnchor(_dueDate, picked);
        _dueDate = dateOnly(picked);
        _dirty = true;
      });
    }
  }

  Future<void> _pickTime() async {
    final initial =
        _dueTimeMinutes ?? TimeOfDay.now().hour * 60 + TimeOfDay.now().minute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (picked != null) {
      _updateState(() {
        _dueTimeMinutes = picked.hour * 60 + picked.minute;
        _dirty = true;
      });
    }
  }

  Future<void> _pickEndDate() async {
    final today = dateOnly(DateTime.now());
    final first = _dueDate ?? today;
    final initial = _endDate ?? first;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: first,
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      _updateState(() {
        _dueDate ??= first;
        _endDate = dateOnly(picked);
        if (_endDate!.isBefore(_dueDate!)) _endDate = _dueDate;
        _dirty = true;
      });
    }
  }

  Future<void> _pickEndTime() async {
    final initial =
        _endTimeMinutes ??
        _dueTimeMinutes ??
        TimeOfDay.now().hour * 60 + TimeOfDay.now().minute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (picked != null) {
      _updateState(() {
        _dueDate ??= dateOnly(DateTime.now());
        _endDate ??= _dueDate;
        _endTimeMinutes = picked.hour * 60 + picked.minute;
        _dirty = true;
      });
    }
  }

  Future<void> _pickDeadlineDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadlineDate ?? _dueDate ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      _updateState(() {
        _deadlineDate = dateOnly(picked);
        _dirty = true;
      });
    }
  }

  Future<void> _pickExcludeDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? DateTime.now(),
      firstDate: _dueDate ?? DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    final value = isoDate(dateOnly(picked));
    if (_excludeDates.contains(value)) return;
    _updateState(() {
      _excludeDates = [..._excludeDates, value]..sort();
      _dirty = true;
    });
  }
}

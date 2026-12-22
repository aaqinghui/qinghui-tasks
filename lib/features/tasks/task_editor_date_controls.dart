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

  Future<void> _pickRepeatUntil() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _repeatUntil ?? _dueDate ?? now,
      firstDate: _dueDate ?? now,
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      final date = dateOnly(picked);
      _updateState(() {
        _repeatUntil = date;
        _repeatEndType = 'date';
        _repeatConfig = {
          ..._repeatConfig,
          'endType': 'date',
          'endDate': isoDate(date),
        }..remove('endCount');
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

  void _selectRepeatKind(TaskRepeatKind repeat) {
    if (repeat == _repeatKind) return;
    _updateState(() {
      _repeatKind = repeat;
      if (repeat != TaskRepeatKind.none && _dueDate == null) {
        _dueDate = dateOnly(DateTime.now());
      }
      if (repeat == TaskRepeatKind.none) {
        _repeatUntil = null;
        _repeatEndType = 'never';
        _repeatEndCount = 1;
        _repeatWeekDays = const {};
        _repeatConfig = const {};
      } else {
        final anchor = _dueDate ?? dateOnly(DateTime.now());
        final config = Map<String, dynamic>.from(_repeatConfig)
          ..['enabled'] = true
          ..['type'] = repeat.wireValue;
        _TaskEditorSheetState._clearRepeatKindFields(config);
        if (repeat == TaskRepeatKind.weekly) {
          if (_repeatWeekDays.isEmpty) {
            _repeatWeekDays = {anchor.weekday % 7};
          }
          config['weekDays'] = _repeatWeekDays.toList()..sort();
        } else if (repeat == TaskRepeatKind.custom &&
            _repeatWeekDays.isNotEmpty) {
          config['weekDays'] = _repeatWeekDays.toList()..sort();
        }
        if (repeat == TaskRepeatKind.ebbinghaus) {
          config['ebbinghausPattern'] = const [1, 2, 4, 7, 15];
          config['interval'] ??= 15;
        }
        if (repeat == TaskRepeatKind.monthly) {
          config['monthDays'] = [anchor.day];
        }
        if (repeat == TaskRepeatKind.yearly) {
          config['months'] = [anchor.month];
          config['monthDays'] = [anchor.day];
          config['monthlyRepeatMode'] = 'date';
        }
        if (repeat == TaskRepeatKind.yearlyLunar) {
          final lunar = LunarCalendar.fromSolar(anchor);
          if (lunar != null) {
            config['lunarMonth'] = lunar.month;
            config['lunarDay'] = lunar.day;
            config['lunarLeap'] = lunar.isLeapMonth;
          }
        }
        _repeatConfig = config;
      }
      _dirty = true;
    });
  }
}

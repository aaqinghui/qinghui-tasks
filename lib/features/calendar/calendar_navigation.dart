// Calendar range navigation, search visibility and page-header labels.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'calendar_page.dart';

extension _CalendarNavigation on _CalendarPageState {
  void _selectReadingDay(DateTime day) {
    if (_selectedDate == day) return;
    _updateState(() {
      if (_mode == _CalendarMode.agenda) _listStart ??= _selectedDate;
      _selectedDate = day;
      _visibleMonth = DateTime(day.year, day.month);
    });
    if (widget.desktopFocus == null) {
      ref.read(calendarSelectedDateProvider.notifier).select(day);
    }
  }

  void _resetFocus() {
    _listStart = null;
    _resumeAgendaDay = null;
    _searchWeekOffset = null;
    _searchAnchor = null;
    _jumpRevision++;
  }

  void _goToday() {
    final now = _now;
    final today = DateTime(now.year, now.month, now.day);
    _updateState(() {
      _resetFocus();
      _selectedDate = today;
      _visibleMonth = DateTime(now.year, now.month);
      _expandedDate = null;
      _monthExpansionAnchor = null;
    });
  }

  int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  void _onMonthChanged(DateTime month) {
    final day = _selectedDate.day.clamp(
      1,
      _daysInMonth(month.year, month.month),
    );
    final selected = DateTime(month.year, month.month, day);
    _updateState(() {
      _selectedDate = selected;
      _visibleMonth = DateTime(month.year, month.month);
      _expandedDate = null;
      _monthExpansionAnchor = null;
    });
  }

  void _shiftPeriod(int direction) {
    DateTime next;
    switch (_mode) {
      case _CalendarMode.year:
        final year = _selectedDate.year + direction;
        next = DateTime(
          year,
          _selectedDate.month,
          _selectedDate.day.clamp(1, _daysInMonth(year, _selectedDate.month)),
        );
      case _CalendarMode.month:
        final month = DateTime(
          _selectedDate.year,
          _selectedDate.month + direction,
        );
        next = DateTime(
          month.year,
          month.month,
          _selectedDate.day.clamp(1, _daysInMonth(month.year, month.month)),
        );
      case _CalendarMode.week:
        next = addCalendarDays(_selectedDate, 7 * direction);
      case _CalendarMode.threeDay:
        next = addCalendarDays(_selectedDate, 3 * direction);
      case _CalendarMode.agenda:
        final start = addCalendarDays(_agendaStart, direction);
        final end = addCalendarDays(start, 6);
        _listStart = start;
        next = _selectedDate.isBefore(start)
            ? start
            : _selectedDate.isAfter(end)
            ? end
            : _selectedDate;
      case _CalendarMode.day:
        next = addCalendarDays(_selectedDate, direction);
    }
    _updateState(() {
      _selectedDate = dateOnly(next);
      _visibleMonth = DateTime(next.year, next.month);
      _expandedDate = null;
      _monthExpansionAnchor = null;
    });
  }

  String _modeTitle(_CalendarMode mode) {
    return switch (mode) {
      _CalendarMode.agenda => '列表',
      _CalendarMode.year => '年',
      _CalendarMode.month => '月',
      _CalendarMode.week => '周',
      _CalendarMode.threeDay => '3日',
      _CalendarMode.day => '日',
    };
  }

  String _periodLabel() {
    final monday = addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));
    return switch (_mode) {
      _CalendarMode.month => '${_selectedDate.year}年${_selectedDate.month}月',
      _CalendarMode.week =>
        '${monday.month}月${monday.day}日 – '
            '${addCalendarDays(monday, 6).month}月'
            '${addCalendarDays(monday, 6).day}日',
      _CalendarMode.threeDay =>
        '${_selectedDate.month}月${_selectedDate.day}日 · 三日',
      _CalendarMode.day => todayDisplayLabel(_selectedDate),
      _CalendarMode.agenda => '${_agendaStart.month}月${_agendaStart.day}日 起',
      _CalendarMode.year => '${_selectedDate.year}年',
    };
  }

  String _compactPeriodLabel() {
    final monday = addCalendarDays(_selectedDate, -(_selectedDate.weekday - 1));
    return switch (_mode) {
      _CalendarMode.month =>
        '${_selectedDate.year}.${_selectedDate.month.toString().padLeft(2, '0')}',
      _CalendarMode.week =>
        '${monday.month}.${monday.day}–'
            '${addCalendarDays(monday, 6).month}.${addCalendarDays(monday, 6).day}',
      _CalendarMode.threeDay =>
        '${_selectedDate.month}.${_selectedDate.day} · 3日',
      _CalendarMode.day => '${_selectedDate.month}月${_selectedDate.day}日',
      _CalendarMode.agenda => '${_agendaStart.month}月${_agendaStart.day}日',
      _CalendarMode.year => '${_selectedDate.year}',
    };
  }

  ({DateTime start, DateTime end}) _rangeForMode(DateTime today) {
    final selected = dateOnly(_selectedDate);
    switch (_mode) {
      case _CalendarMode.month:
        return (
          start: DateTime(selected.year, selected.month, 1),
          end: DateTime(selected.year, selected.month + 1, 0),
        );
      case _CalendarMode.year:
        return (
          start: DateTime(selected.year, 1, 1),
          end: DateTime(selected.year, 12, 31),
        );
      case _CalendarMode.week:
        final monday = addCalendarDays(selected, -(selected.weekday - 1));
        return (start: monday, end: addCalendarDays(monday, 6));
      case _CalendarMode.threeDay:
        return (start: selected, end: addCalendarDays(selected, 2));
      case _CalendarMode.day:
        return (start: selected, end: selected);
      case _CalendarMode.agenda:
        return (start: _agendaStart, end: addCalendarDays(_agendaStart, 6));
    }
  }

  void _setMode(_CalendarMode mode) {
    _updateState(() {
      if (_mode != mode) {
        _resetFocus();
        _waitingOpen = false;
      }
      _mode = mode;
      if (mode != _CalendarMode.week && mode != _CalendarMode.day) {
        _adjustSchedule = false;
      }
      _expandedDate = null;
      _monthExpansionAnchor = null;
    });
  }

  void _toggleSearch() {
    if (_searchOpen) {
      _closeSearch();
    } else {
      _updateState(() {
        // Search replaces the body. Store the wall-clock position and
        // the independent week-list offset before it loses its controllers.
        _searchAnchor = _timelineKey.currentState?.anchor;
        final week = _weekListKey.currentState?._scroll;
        _searchWeekOffset = week != null && week.hasClients
            ? week.offset
            : null;
        _searchOpen = true;
        _expandedDate = null;
        _monthExpansionAnchor = null;
      });
      if (widget.desktopFocus == null) {
        ref.read(searchOverlayActiveProvider.notifier).setActive(true);
      }
    }
  }

  void _closeSearch() {
    if (!_searchOpen) return;
    _searchController.clear();
    _resetCalendarSearch();
    _updateState(() {
      _searchOpen = false;
      _query = '';
      _searchAllLists = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_searchOpen) {
        _searchAnchor = null;
        _searchWeekOffset = null;
      }
    });
    if (widget.desktopFocus == null) {
      ref.read(searchOverlayActiveProvider.notifier).setActive(false);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    _updateState(() {
      _resetFocus();
      _selectedDate = dateOnly(picked);
      _visibleMonth = DateTime(picked.year, picked.month);
      _expandedDate = null;
      _monthExpansionAnchor = null;
    });
  }
}

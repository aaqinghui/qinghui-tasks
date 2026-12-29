// A day is a sliver group, not a fixed multiple of the task row height.
// Read only seven extents. Never scan the full task list on a scroll frame.
// Drag, navigation and layout repair must not compete for selection.
part of 'calendar_page.dart';

mixin _AgendaScroll on ConsumerState<_CalendarAgendaList> {
  late final ScrollController _scroll;

  @override
  void initState() {
    super.initState();
    final restore =
        widget.week &&
        widget.rangeStart != widget.rangeEnd &&
        widget.key == widget.owner._weekListKey;
    _scroll = ScrollController(
      keepScrollOffset: false,
      initialScrollOffset: restore
          ? (widget.owner._searchWeekOffset ?? 0.0)
          : 0.0,
    );
  }

  final _sections = <DateTime, GlobalKey>{};
  final _headers = <DateTime, GlobalKey>{};
  final _viewport = GlobalKey();
  List<DateTime> _dates = const [];
  int _sequence = 0;
  bool _seeking = false;
  bool _queued = false;
  DateTime? _requested;
  double _extent(DateTime day) {
    final box = _sections[day]?.currentContext?.findRenderObject();
    if (box is RenderSliver && box.attached) {
      return box.geometry?.scrollExtent ?? 0;
    }
    return 0;
  }

  double _offset(DateTime day) {
    var y = 0.0;
    for (final d in _dates) {
      if (!d.isBefore(day)) break;
      y += _extent(d);
    }
    return y;
  }

  void _report() {
    _queued = false;
    if (!mounted ||
        widget.week ||
        _seeking ||
        !_scroll.hasClients ||
        _dates.isEmpty) {
      return;
    }
    final pos = _scroll.offset.clamp(0.0, _scroll.position.maxScrollExtent);
    var top = 0.0;
    var result = _dates.first;
    for (final d in _dates) {
      if (top > pos + .5) break;
      result = d;
      top += _extent(d);
    }
    widget.owner._resumeAgendaDay = result;
    widget.owner._resumeAgendaOffset = math.max(0, pos - _offset(result));
    if (result != widget.selected) widget.owner._selectReadingDay(result);
  }

  bool _observe(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _sequence++;
      _seeking = false;
    }
    if (!widget.week &&
        !_seeking &&
        !_queued &&
        n is ScrollUpdateNotification) {
      _queued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    }
    return false;
  }

  void locate(DateTime day, {bool animated = true, double within = 0}) {
    final seq = ++_sequence;
    _seeking = true;
    setState(() => _requested = day);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      bool valid() => mounted && seq == _sequence && _scroll.hasClients;
      if (!valid()) {
        if (mounted && seq == _sequence) _seeking = false;
        return;
      }
      double target() {
        final delta = within.clamp(
          0.0,
          math.max(0.0, _extent(day) - QhControl.minTouch),
        );
        return (_offset(day) + delta).clamp(
          0.0,
          _scroll.position.maxScrollExtent,
        );
      }

      if (animated && !MediaQuery.disableAnimationsOf(context)) {
        await _scroll.animateTo(
          target(),
          duration: const Duration(milliseconds: QhMotionMs.settleMs),
          curve: Curves.easeOutCubic,
        );
      }
      // A newly built lazy group can replace an estimated extent while seeking.
      for (int i = 0; i < 3 && valid(); i++) {
        final offset = target();
        if ((_scroll.offset - offset).abs() < .5) break;
        _scroll.jumpTo(offset);
        await WidgetsBinding.instance.endOfFrame;
      }
      if (valid()) {
        _seeking = false;
        if (!widget.week) {
          widget.owner._resumeAgendaDay = day;
          widget.owner._resumeAgendaOffset = within;
        }
      }
    });
  }

  void _restoreWindow(_CalendarAgendaList old) {
    final reset = old.revision != widget.revision;
    if (!reset && old.rangeStart == widget.rangeStart) return;
    final d = widget.selected;
    final overlap = !reset && !widget.week && old.selected == d;
    var within = 0.0;
    if (overlap && _scroll.hasClients && _dates.contains(d)) {
      within = math.max(0, _scroll.offset - _offset(d));
      // A spanning row can move into another day. In that case date wins.
      final first = old.rangeStart.isAfter(widget.rangeStart)
          ? old.rangeStart
          : widget.rangeStart;
      if (d == first &&
          (old.events.any(
                (e) => e.startDate.isBefore(first) && e.covers(first),
              ) ||
              old.tasks.any(
                (t) =>
                    (t.dueDate ?? t.endDate ?? first).isBefore(first) &&
                    !(t.endDate ?? t.dueDate ?? first).isBefore(first),
              ))) {
        within = 0;
      }
    }
    locate(
      widget.week ? widget.rangeStart : d,
      animated: false,
      within: within,
    );
  }

  @override
  void dispose() {
    _sequence++;
    _scroll.dispose();
    super.dispose();
  }
}

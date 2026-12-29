// Date headers and columns share a gutter. Only the time grid scrolls.
// Keep clock position across period changes and separate an explicit seek
// from ordinary rebuilds, lazy neighbour previews and minute ticks.
part of 'calendar_page.dart';

// topMinute is the wall time at the grid edge. A preview additionally
// compensates for fixed bands so adjacent hours line up under the finger.
typedef _TimelineAnchor = ({bool full, double topMinute, double band});

typedef _ShowItems =
    void Function(DateTime date, List<_CalendarAgendaEntry> entries);

class _CalendarTimeline extends StatefulWidget {
  const _CalendarTimeline({
    super.key,
    required this.anchor,
    required this.days,
    required this.tasksByDate,
    required this.eventsByDate,
    required this.today,
    required this.scrollController,
    required this.selected,
    required this.onOpenTask,
    required this.onAddSlot,
    required this.onExternalTap,
    required this.onDetails,
    required this.clock,
    required this.revision,
    required this.preview,
    required this.gutter,
    this.onScheduleDrop,
  });
  final _TimelineAnchor? anchor;
  final List<DateTime> days;
  final Map<DateTime, List<Task>> tasksByDate;
  final Map<DateTime, List<ExternalEvent>> eventsByDate;
  final DateTime today, selected;
  final ScrollController scrollController;
  final ValueChanged<Task> onOpenTask;
  final void Function(DateTime date, int minutes) onAddSlot;
  final ValueChanged<ExternalEvent> onExternalTap;
  final _ShowItems onDetails;
  final DateTime Function() clock;
  final int revision;
  final bool preview;
  final double gutter;
  final ScheduleDrop? onScheduleDrop;

  @override
  State<_CalendarTimeline> createState() => _CalendarTimelineState();
}

class _CalendarTimelineState extends State<_CalendarTimeline> {
  bool _full = true;
  bool _initial = true;
  double _hour = QhControl.timelineHourHeight;
  double _band = 0;
  ScrollController? _previewScroll;

  _TimelineAnchor? get anchor {
    final scroll = widget.scrollController;
    if (!scroll.hasClients) return null;
    return (
      full: _full,
      topMinute: (_full ? 0 : 420) + scroll.offset * 60 / _hour,
      band: _band,
    );
  }

  int _request = 0;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _full = widget.anchor?.full ?? true;
    if (!widget.preview) {
      _tick = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted && TickerMode.valuesOf(context).enabled) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _previewScroll?.dispose();
    _tick?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(_CalendarTimeline old) {
    super.didUpdateWidget(old);
    if (widget.revision != old.revision ||
        widget.days.length != old.days.length) {
      _initial = true;
      _full = true;
    } else if (!widget.preview &&
        old.days.first != widget.days.first &&
        widget.scrollController.hasClients) {
      final pos = widget.scrollController.position;
      final center =
          (_full ? 0 : 420) +
          (pos.pixels + pos.viewportDimension / 2) * 60 / _hour;
      _seek(center, centered: true);
    }
  }

  void _seek(
    double minute, {
    double inset = QhControl.calendarNowScrollLead,
    bool centered = false,
  }) {
    final token = ++_request;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          token != _request ||
          !widget.scrollController.hasClients) {
        return;
      }
      final pos = widget.scrollController.position;
      final target =
          (minute / 60 - (_full ? 0 : 7)) * _hour -
          (centered ? pos.viewportDimension / 2 : inset);
      pos.jumpTo(target.clamp(0.0, pos.maxScrollExtent));
    });
  }

  void _jump(int minute) {
    setState(() => _full = true);
    _seek(minute.toDouble());
  }

  Widget _allDay(DateTime day, List<_CalendarAgendaEntry> entries, bool large) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final first = entries.first;
    final compact = widget.days.length > 3;
    final single = widget.days.length == 1;
    final task = first.task;
    final palette = QhPalette.of(context);
    final body = Semantics(
      label: '${day.year}年${todayDisplayLabel(day)} 全天 ${entries.length} 项',
      child: InkWell(
        key: ValueKey('timeline-all-${isoDate(day)}'),
        onTap: () {
          if (entries.length == 1 && single) {
            if (task != null) {
              widget.onOpenTask(task);
            } else {
              widget.onExternalTap(first.event!);
            }
          } else {
            widget.onDetails(day, entries);
          }
        },
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 1 : 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!compact)
                Expanded(
                  child: Text(
                    first.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              if (compact || entries.length > 1)
                Flexible(
                  flex: single ? 0 : 1,
                  fit: FlexFit.loose,
                  child: Text(
                    single
                        ? '共 ${entries.length} 项'
                        : compact
                        ? '${entries.length}'
                        : '+${entries.length - 1}',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.primary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (!large && !compact && entries.length > 1)
                const Icon(Symbols.expand_more_rounded, size: 16),
            ],
          ),
        ),
      ),
    );
    if (task == null || widget.onScheduleDrop == null || entries.length > 1) {
      return body;
    }
    return calendarScheduleDraggable(context, task, body);
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    final palette = QhPalette.of(context);
    final large = MediaQuery.textScalerOf(context).scale(16) >= 22.4;
    final dense = QhAppearanceScope.layoutOf(context, 'timeline') == 'dense';
    final hour = dense
        ? (large
              ? QhControl.timelineHourHeightDenseLarge
              : QhControl.timelineHourHeightDense)
        : (large
              ? QhControl.timelineHourHeightLarge
              : QhControl.timelineHourHeight);
    final start = _full ? 0 : 7;
    final end = _full ? 24 : 21;
    final days = widget.days;
    final all = <DateTime, List<_CalendarAgendaEntry>>{};
    final night =
        <String, ({DateTime date, int minute, _CalendarAgendaEntry entry})>{};
    int? earliest;
    for (final day in days) {
      all[day] = [];
      for (final item in _entriesFor(
        day,
        widget.tasksByDate,
        widget.eventsByDate,
      )) {
        if (!item.timed) {
          all[day]!.add(item);
          continue;
        }
        final piece = item.segment(day);
        if (piece == null) continue;
        earliest = math.min(earliest ?? 1440, piece.start);
        if (piece.start < 420 || piece.end > 1260) {
          night.putIfAbsent(
            item.key,
            () => (date: day, minute: piece.start, entry: item),
          );
        }
      }
    }
    final today = dateOnly(now);
    final minute = now.hour * 60 + now.minute;
    if (!widget.preview) {
      if (_initial) {
        _initial = false;
        final resume = widget.anchor;
        if (resume != null) {
          _seek(resume.topMinute, inset: 0);
        } else {
          _seek((days.contains(today) ? minute : earliest ?? 540).toDouble());
        }
      } else if (_hour != hour && widget.scrollController.hasClients) {
        _seek((widget.scrollController.offset / _hour + start) * 60, inset: 0);
      }
    }
    _hour = hour;
    final hasAll = all.values.any((l) => l.isNotEmpty);
    _band = hasAll || night.isNotEmpty
        ? (large
              ? QhControl.timelineSummaryHeightLarge
              : QhControl.timelineSummaryHeight)
        : 0;
    if (widget.preview) {
      final source = widget.anchor;
      final offset = source == null
          ? 0.0
          : (source.topMinute / 60 - start) * hour + _band - source.band;
      _previewScroll ??= ScrollController(
        initialScrollOffset: math.max(0.0, offset),
        keepScrollOffset: false,
      );
    }
    final scroll = _previewScroll ?? widget.scrollController;
    final height = (end - start) * hour;
    return Column(
      children: [
        if (hasAll || night.isNotEmpty)
          Material(
            color: palette.surface,
            child: SizedBox(
              height: _band,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: widget.gutter,
                    child: night.isEmpty
                        ? Center(
                            child: Text(
                              '全天',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          )
                        : IconButton(
                            tooltip: '查看夜间安排',
                            icon: const Icon(Symbols.bedtime_rounded, size: 20),
                            onPressed: () async {
                              final list = night.values.toList();
                              final selected = list.length == 1
                                  ? 0
                                  : await showModalBottomSheet<int>(
                                      context: context,
                                      useSafeArea: true,
                                      builder: (ctx) => SafeArea(
                                        child: ListView.builder(
                                          shrinkWrap: true,
                                          itemCount: list.length,
                                          itemBuilder: (_, i) {
                                            final row = list[i];
                                            return ListTile(
                                              title: Text(row.entry.title),
                                              subtitle: Text(
                                                '${todayDisplayLabel(row.date)} · ${formatWallTime(row.minute)}',
                                              ),
                                              onTap: () =>
                                                  Navigator.pop(ctx, i),
                                            );
                                          },
                                        ),
                                      ),
                                    );
                              if (!mounted || selected == null) return;
                              _jump(list[selected].minute);
                            },
                          ),
                  ),
                  if (hasAll)
                    for (final day in days)
                      Expanded(child: _allDay(day, all[day]!, large))
                  else
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '夜间 ${night.length} 项',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Expanded(
          child: Scrollbar(
            controller: scroll,
            child: SingleChildScrollView(
              key: const ValueKey('calendar-hours'),
              controller: scroll,
              child: Column(
                children: [
                  SizedBox(
                    height: height,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: widget.gutter,
                          child: Column(
                            children: [
                              for (int h = start; h < end; h++)
                                SizedBox(
                                  height: hour,
                                  child: Align(
                                    alignment: Alignment.topRight,
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        top:
                                            QhControl.timelineHourLabelTopInset,
                                        right: QhControl.timelineHourLabelInset,
                                      ),
                                      child: Text(
                                        formatWallTime(h * 60),
                                        maxLines: 1,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: palette.mutedStrong,
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        for (final day in days)
                          Expanded(
                            child: _TimelineDayColumn(
                              day: day,
                              hourHeight: hour,
                              firstHour: start,
                              lastHour: end - 1,
                              selected:
                                  days.length > 1 && day == widget.selected,
                              nowMinute:
                                  today == day &&
                                      minute >= start * 60 &&
                                      minute < end * 60
                                  ? minute
                                  : null,
                              entries: _entriesFor(
                                day,
                                widget.tasksByDate,
                                widget.eventsByDate,
                              ),
                              onOpenTask: widget.onOpenTask,
                              onExternalTap: widget.onExternalTap,
                              onAddSlot: widget.onAddSlot,
                              onScheduleDrop: widget.onScheduleDrop,
                              onDetails: widget.onDetails,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 80),
                    child: TextButton(
                      onPressed: () {
                        final m =
                            (widget.scrollController.offset / hour + start) *
                            60;
                        setState(() => _full = !_full);
                        _seek(m, inset: 0);
                      },
                      child: Text(_full ? '收起夜间时段' : '显示全天时段'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

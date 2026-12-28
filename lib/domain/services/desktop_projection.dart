// Projects device-local tasks into one host-visible window. Shared v2 remains
// unchanged for WidgetKit. Only the allowlisted display fields cross the bridge.
// Original occurrence dates survive rescheduling and are never guessed from a row.
import 'package:characters/characters.dart';

import '../models/desktop_widget.dart';
import '../models/organizer.dart';
import '../models/task.dart';
import 'local_date.dart';
import 'day_plan.dart';
import 'manual_sort.dart';
import 'recurrence.dart';
import 'task_day_logic.dart';
import 'task_definition.dart';
import 'task_filter.dart';
import 'task_ordering.dart';
import 'widget_snapshot.dart';

String desktopTaskKey(Task t) => '${t.id}:${t.occurrenceDate ?? ''}';

/// Full result before clipping. The same rows back the in-app destination.
class DesktopView {
  const DesktopView(
    this.title,
    this.tasks, {
    this.invalid = false,
    this.upcoming = false,
    this.nextBoundary,
  });
  final String title;
  final List<Task> tasks;
  final bool invalid;
  final bool upcoming;
  final DateTime? nextBoundary;
  int get done => tasks.where((e) => e.completed).length;
  int get open => tasks.length - done;
}

/// One consistent source generation reused across cards and daily windows.
class DesktopProjection {
  DesktopProjection({
    required Iterable<Task> tasks,
    required this.projects,
    required this.plans,
    List<TaskTag> tags = const [],
    List<SavedTaskFilter> filters = const [],
    this.sort = 'date',
    this.categories = const {},
  }) : tasks = tasks
           .where(
             (e) =>
                 !e.deleted &&
                 !e.purged &&
                 (e.repeats || e.status != TaskStatus.cancelled) &&
                 (e.repeats || projects.containsKey(e.projectId)),
           )
           .toList(),
       tags = {
         for (final t in tags)
           if (!t.deleted && projects.containsKey(t.projectId)) t.id: t,
       },
       filters = {
         for (final f in filters)
           if (!f.deleted) f.id: f,
       };
  final List<Task> tasks;
  final Map<String, String> projects;
  final Set<String> categories;
  final List<DayPlanItem> Function(DateTime) plans;
  final Map<String, TaskTag> tags;
  final Map<String, SavedTaskFilter> filters;
  final String sort;
  late final byId = {for (final t in tasks) t.id: t};
  final _ranges = <String, List<Task>>{};
  final _overdue = <DateTime, List<Task>>{};
  static const _any = TaskFilterCriteria.all;
  static const unavailable = DesktopView('来源不可用', [], invalid: true);
  List<Task> range(DateTime from, DateTime to) => _ranges.putIfAbsent(
    '${isoDate(from)}:${isoDate(to)}',
    () => RecurrenceProjector.projectRange(tasks, start: from, end: to)
        .where(
          (t) =>
              t.status != TaskStatus.cancelled &&
              projects.containsKey(t.projectId),
        )
        .toList(),
  );
  TaskFilterCriteria? criteria(DesktopConfig c) {
    if (c.source == 'project' && projects.containsKey(c.projectId)) {
      return TaskFilterCriteria(projectId: c.projectId, includeCompleted: true);
    }
    if (c.source == 'all') {
      return const TaskFilterCriteria(includeCompleted: true);
    }
    if (c.source == 'tag' && tags[c.sourceId]?.projectId == c.projectId) {
      return TaskFilterCriteria(
        projectId: c.projectId,
        tagId: c.sourceId,
        includeCompleted: true,
      );
    }
    if (c.source != 'filter') return null;
    final f = filters[c.sourceId]?.criteria;
    if (f == null ||
        f.projectId != _any && !projects.containsKey(f.projectId) ||
        f.categoryId != _any && !categories.contains(f.categoryId)) {
      return null;
    }
    if (f.tagId != _any &&
        (!tags.containsKey(f.tagId) ||
            f.projectId != _any && tags[f.tagId]!.projectId != f.projectId)) {
      return null;
    }
    return f;
  }

  /// Re-evaluate the effective instance rather than accepting its parent row.
  bool acceptsInstance(DesktopConfig c, Task row, DateTime now) {
    if (row.deleted ||
        row.purged ||
        row.status == TaskStatus.cancelled ||
        row.hasUnsupportedRule ||
        !projects.containsKey(row.projectId)) {
      return false;
    }
    if (c.kind != DeskKind.list) return true;
    final f = criteria(c);
    if (f == null || row.completed && !c.flag('completed')) return false;
    final tag = tags[f.tagId];
    if (tag != null && tag.projectId != row.projectId) return false;
    if (f.dateScope != TaskFilterDateScope.all) {
      return view(c, now).tasks.any(
        (candidate) => desktopTaskKey(candidate) == desktopTaskKey(row),
      );
    }
    return TaskFilterProjector.project(
      [row],
      f,
      today: now,
      tagNames: {if (tag != null) tag.id: tag.name},
    ).isNotEmpty;
  }

  String? input(DesktopConfig c) {
    if (c.kind == DeskKind.quickAdd) {
      return projects.containsKey(c.projectId) ? c.projectId : null;
    }
    if (c.kind != DeskKind.list) return 'inbox';
    final f = criteria(c);
    if (f == null) return null;
    final id = f.projectId != _any
        ? f.projectId
        : tags[f.tagId]?.projectId ?? c.text('inputProjectId');
    return projects.containsKey(id) ? id : null;
  }

  String? sourceName(DesktopConfig c) => switch (c.source) {
    'all' => '全部任务',
    'project' => projects[c.projectId],
    'tag' => tags[c.sourceId]?.name,
    'filter' => filters[c.sourceId]?.name,
    _ => null,
  };
  List<Task> _order(
    DesktopConfig c,
    Iterable<Task> rows, {
    List<Task> plan = const [],
  }) {
    final key = c.text('sort', 'auto');
    final mode =
        TaskSortMode.values
            .where((m) => m.name == (key == 'auto' ? sort : key))
            .firstOrNull ??
        TaskSortMode.date;
    final list =
        mode == TaskSortMode.manual &&
            c.kind == DeskKind.list &&
            c.source == 'project'
        ? tasksInManualOrderForVisible(
            tasks.where((t) => t.projectId == c.projectId).toList(),
            rows.toList(),
          )
        : sortTasks(rows, mode: mode, roots: byId);
    final keys = plan.map(desktopTaskKey).toSet();
    return [
      if (key == 'auto') ...plan.where((e) => e.isOpen),
      ...list.where(
        (t) => t.isOpen && (key != 'auto' || !keys.contains(desktopTaskKey(t))),
      ),
      ...list.where((t) => t.completed),
    ];
  }

  List<Task> _planned(DateTime day) {
    final rows = <String, Task>{};
    for (final item in plans(day)) {
      final t = byId[item.taskId];
      if (t == null) continue;
      final original = parseIsoDate(item.occurrenceDate);
      if (t.repeats && original == null) {
        for (final a in range(day, day).where((a) => a.id == t.id)) {
          rows[desktopTaskKey(a)] = a;
        }
        continue;
      }
      final row = original == null
          ? t
          : RecurrenceProjector.occurrenceAt(t, original);
      if (row != null &&
          row.status != TaskStatus.cancelled &&
          projects.containsKey(row.projectId)) {
        rows[desktopTaskKey(row)] = row;
      }
    }
    return rows.values.toList();
  }

  DesktopView view(DesktopConfig c, DateTime now) {
    final day = dateOnly(now);
    final kind = c.kind;
    if (kind == DeskKind.assistant) return DesktopView(kind.label, const []);
    if (kind == DeskKind.quickAdd) {
      return input(c) == null ? unavailable : DesktopView(kind.label, const []);
    }
    if (kind == DeskKind.nextTask) return _next(c, now);
    if (kind == DeskKind.list) {
      final f = criteria(c);
      if (f == null) return unavailable;
      final tag = tags[f.tagId];
      final rows =
          TaskFilterProjector.project(
            tasks,
            f,
            today: day,
            tagNames: {if (tag != null) tag.id: tag.name},
          ).where(
            (t) =>
                projects.containsKey(t.projectId) &&
                (tag == null || t.projectId == tag.projectId) &&
                (!t.completed || c.flag('completed')),
          );
      return DesktopView(sourceName(c)!, _order(c, rows));
    }
    final current = range(day, day);
    if (kind == DeskKind.monthAgenda || kind == DeskKind.fiveDays) {
      return DesktopView(
        kind == DeskKind.fiveDays ? kind.label : '${day.year}年${day.month}月',
        sortTasks(current.where((t) => t.isOpen), mode: TaskSortMode.date),
      );
    }
    // Progress counts completed plan rows. Today only lets current plan
    // references hide another overdue occurrence of the same series.
    final plan = kind == DeskKind.dayProgress
        ? _planned(day)
        : resolveDayPlanTasks(items: plans(day), tasks: tasks, date: day)
              .where(
                (item) =>
                    item.status != TaskStatus.cancelled &&
                    projects.containsKey(item.projectId),
              )
              .toList();
    final rows = <String, Task>{
      for (final t in [...plan, ...current]) desktopTaskKey(t): t,
    };
    if (kind == DeskKind.dayProgress) {
      return DesktopView(kind.label, _order(c, rows.values));
    }
    if (c.flag('overdue', true)) {
      final planned = plan.map((e) => e.id).toSet();
      for (final t in _overdue.putIfAbsent(
        day,
        () => TaskDayLogic.overdueOccurrences(tasks, day),
      )) {
        if (!planned.contains(t.id) && projects.containsKey(t.projectId)) {
          rows[desktopTaskKey(t)] = t;
        }
      }
    }
    if (c.flag('completed') && !c.private) {
      for (final t in tasks) {
        if (t.completed &&
            !t.repeats &&
            t.completedAt != null &&
            dateOnly(t.completedAt!) == day) {
          rows[desktopTaskKey(t)] = t;
        }
      }
    } else {
      rows.removeWhere((_, t) => t.completed);
    }
    if (rows.isEmpty && !c.private && c.flag('future')) {
      final future = TaskFilterProjector.upcoming(
        tasks,
        day,
      ).where((t) => t.isOpen && projects.containsKey(t.projectId));
      if (future.isNotEmpty) {
        return DesktopView('未来 7 天', _order(c, future), upcoming: true);
      }
    }
    return DesktopView(kind.label, _order(c, rows.values, plan: plan));
  }

  DesktopView _next(DesktopConfig c, DateTime now) {
    if (criteria(c) == null) return unavailable;
    final day = dateOnly(now);
    final last = addCalendarDays(day, 7);
    final edge = addCalendarDays(last, 1);
    DateTime? best, change;
    Task? item;
    var ongoing = false;
    void boundary(DateTime x) {
      if (x.isAfter(now) && (change == null || x.isBefore(change!))) change = x;
    }

    for (final t in range(day, last)) {
      if (!t.isOpen || c.source == 'project' && t.projectId != c.projectId) {
        continue;
      }
      final minute = t.dueTimeMinutes ?? t.endTimeMinutes;
      final d = t.dueTimeMinutes == null
          ? t.endDate ?? t.dueDate
          : t.dueDate ?? t.endDate;
      if (minute == null || d == null) continue;
      final start = DateTime(d.year, d.month, d.day, 0, minute);
      final endDate = t.endDate ?? d;
      final span = t.dueTimeMinutes != null && t.endTimeMinutes != null;
      final end = span
          ? DateTime(
              endDate.year,
              endDate.month,
              endDate.day,
              0,
              t.endTimeMinutes!,
            )
          : start.add(const Duration(minutes: 1));
      if (!start.isBefore(edge) || !end.isAfter(now)) continue;
      final active = span && !start.isAfter(now);
      final key = active ? end : start;
      boundary(end);
      if (span) boundary(start);
      if (item == null ||
          active && !ongoing ||
          active == ongoing &&
              (key.isBefore(best!) ||
                  key == best &&
                      (t.priority.index > item.priority.index ||
                          t.priority == item.priority &&
                              desktopTaskKey(
                                    t,
                                  ).compareTo(desktopTaskKey(item)) <
                                  0))) {
        item = t;
        best = key;
        ongoing = active;
      }
    }
    return DesktopView(c.kind.label, [?item], nextBoundary: change);
  }

  String timeLabel(Task t, DateTime day) {
    final d = t.dueTimeMinutes == null
        ? t.endDate ?? t.dueDate
        : t.dueDate ?? t.endDate;
    if (d == null) return '';
    final m = t.dueTimeMinutes ?? t.endTimeMinutes;
    final text = m == null ? '' : formatWallTime(m);
    final date = dateOnly(d) == day ? '' : '${d.month}/${d.day}';
    final over = TaskDayLogic.isOverdue(t, day);
    return [
      if (over) '逾期',
      if (date.isNotEmpty) date,
      if (text.isNotEmpty) text,
    ].join(' ');
  }

  // W3 columns already identify the date. Never repeat the opening day's
  // clock in later columns or present an all-day task as an untimed blank.
  String _columnTime(Task task, DateTime day) {
    final start = dateOnly(task.dueDate ?? task.endDate!);
    final end = dateOnly(task.endDate ?? start);
    final until = task.endTimeMinutes;
    if (day.isAfter(start)) {
      return day == end && until != null
          ? '延续至 ${formatWallTime(until)}'
          : '延续';
    }
    final from = task.dueTimeMinutes;
    if (from != null) return formatWallTime(from);
    return until != null && day == end ? '至 ${formatWallTime(until)}' : '全天';
  }

  Map<String, dynamic> _row(DesktopConfig c, Task t, DateTime day) {
    final detail = [
      if (c.flag('time', true))
        c.kind == DeskKind.fiveDays ? _columnTime(t, day) : timeLabel(t, day),
      if (c.flag('project')) projects[t.projectId] ?? '',
      if (c.flag('priority') && t.priority != TaskPriority.none)
        t.priority.label,
    ].where((e) => e.isNotEmpty).join(' · ');
    return {
      'taskId': t.id,
      'version': t.version,
      'definitionKey': taskOccurrenceKey(t),
      if (t.occurrenceDate != null) 'occurrenceDate': t.occurrenceDate,
      'title': t.title.characters.take(64).toString(),
      'detail': detail.characters.take(48).toString(),
      'complete': t.completed,
      'canCheck':
          c.kind.isList &&
          t.isOpen &&
          !t.hasUnsupportedRule &&
          (!t.repeats || t.occurrenceDate != null),
    };
  }

  /// No private fields are ever added to a count-only map, even temporarily.
  Map<String, dynamic> window(DesktopConfig c, DateTime now) {
    final day = dateOnly(now);
    final v = view(c, now);
    final end = addCalendarDays(day, 1);
    final data = <String, dynamic>{
      'date': isoDate(day),
      'from': now.millisecondsSinceEpoch,
      'until': end.millisecondsSinceEpoch,
      'offset': now.timeZoneOffset.inMinutes,
      'title': v.invalid
          ? '来源不可用'
          : c.private
          ? c.kind.label
          : v.title.characters.take(32).toString(),
      'total': v.open,
    };
    if (v.invalid) return {...data, 'invalid': true};
    if (c.private) return {...data, 'private': true};
    if (c.kind == DeskKind.assistant) return data;
    if (c.kind == DeskKind.quickAdd) {
      return {
        ...data,
        if (c.flag('target', true))
          'target': c.flag('legacy') ? '沿用当前页面' : projects[c.projectId],
      };
    }
    if (c.kind == DeskKind.dayProgress) return {...data, 'done': v.done};
    if (v.upcoming) data['future'] = true;
    if (c.showAdd) data['addLabel'] = v.upcoming ? '添加到今天' : '快速添加';
    if (c.kind == DeskKind.nextTask &&
        v.nextBoundary != null &&
        v.nextBoundary!.isBefore(end)) {
      data['until'] = v.nextBoundary!.millisecondsSinceEpoch;
    }
    if (c.kind.large) {
      final first = c.kind == DeskKind.monthAgenda
          ? DateTime(day.year, day.month)
          : day;
      final length = c.kind == DeskKind.monthAgenda
          ? DateTime(day.year, day.month + 1, 0).day
          : 5;
      final days = <Map<String, dynamic>>[];
      final candidates = range(first, addCalendarDays(first, length - 1));
      for (var n = 0; n < length; n++) {
        final date = addCalendarDays(first, n);
        final rows = candidates
            .where(
              (t) =>
                  t.isOpen &&
                  !dateOnly(t.dueDate ?? t.endDate!).isAfter(date) &&
                  !dateOnly(t.endDate ?? t.dueDate!).isBefore(date),
            )
            .toList();
        final timed = rows
            .where(
              (t) =>
                  t.dueTimeMinutes != null &&
                  t.dueDate != null &&
                  dateOnly(t.dueDate!) == date,
            )
            .toList();
        days.add({
          'date': isoDate(date),
          'day': date.day,
          'label': date.month == day.month
              ? '${date.day}'
              : '${date.month}/${date.day}',
          'week': date.weekday,
          'count': rows.length,
          if (c.kind == DeskKind.fiveDays)
            'items': sortTasks(rows, mode: TaskSortMode.date)
                .take(4)
                .map(
                  (t) => {
                    ..._row(c, t, date),
                    'overlap':
                        timed.contains(t) &&
                        WidgetSnapshotPlanner.overlaps(t, timed),
                  },
                )
                .toList(),
        });
      }
      data['days'] = days;
    }
    data['rows'] = v.tasks.take(32).map((t) => _row(c, t, day)).toList();
    data['count'] = v.tasks.length;
    return data;
  }

  /// Native code only switches precomputed windows. A bounded gap fails closed.
  Iterable<Map<String, dynamic>> windows(DesktopConfig c, DateTime now) sync* {
    final day = dateOnly(now);
    var cursor = now;
    for (var i = 0; i < 128 && cursor.isBefore(addCalendarDays(day, 7)); i++) {
      final w = window(c, cursor);
      yield w;
      final next = DateTime.fromMillisecondsSinceEpoch(w['until'] as int);
      if (!next.isAfter(cursor)) break;
      cursor = next;
    }
  }
}

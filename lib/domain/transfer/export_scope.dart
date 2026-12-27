// Resolve identity and privacy boundaries before either encoder sees data.
// Series keep only eligible exceptions. A moved-in occurrence is detached so
// that exporting a private list cannot expose its parent's history.
import '../models/task.dart';
import '../services/local_date.dart';
import '../services/recurrence.dart';

/// Only these tasks may be serialized. Exclusions are reported as counts.
class ExportSelection {
  const ExportSelection(this.tasks, this.skipped, this.expanded);
  final List<Task> tasks;
  final int skipped, expanded;
}

/// Project keys refer to the local database. A null set means all projects.
class ExportScope {
  const ExportScope({
    this.projects,
    this.completed = true,
    this.cancelled = true,
    this.trash = false,
    this.from,
    this.to,
    this.undated = true,
    this.calendar = false,
  });
  final Set<String>? projects;
  final bool completed, cancelled, trash, undated, calendar;
  final DateTime? from, to;

  bool _accept(Task t) {
    if (t.purged ||
        (t.deleted && !trash) ||
        !(projects?.contains(t.projectId) ?? true)) {
      return false;
    }
    if ((!completed && t.completed) ||
        (!cancelled && t.status == TaskStatus.cancelled)) {
      return false;
    }
    final first = t.dueDate ?? t.endDate;
    if (first == null) return undated && !calendar;
    return from == null ||
        (!(t.endDate ?? first).isBefore(from!) && !first.isAfter(to!));
  }

  /// Produces a bounded snapshot or fails closed on an ambiguous selection.
  ExportSelection select(Iterable<Task> input) {
    if ((from == null) != (to == null) ||
        (from != null &&
            (to!.isBefore(from!) ||
                calendarDayDifference(from!, to!) > 3658))) {
      throw const FormatException('请选择不超过十年的有效日期范围');
    }
    final output = <Task>[];
    int skip = 0, expanded = 0;
    void single(Task t) {
      if (!_accept(t)) return;
      output.add(
        t.copyWith(
          repeatKind: TaskRepeatKind.none,
          repeatInterval: 1,
          repeatConfig: const {},
          repeatUntil: null,
          completedOccurrences: const {},
          occurrenceRevisions: const {},
          parentId: null,
          definitionBaseKey: null,
          completedAt: null,
        ),
      );
      expanded++;
    }

    for (final t in input) {
      if (output.length > 100000) throw const FormatException('任务过多，请缩小导出范围');
      if (t.purged || (t.deleted && !trash)) {
        skip++;
        continue;
      }
      if (!t.repeats) {
        if (_accept(t)) {
          output.add(t);
        } else {
          skip++;
        }
        continue;
      }
      if (t.hasUnsupportedRule || t.dueDate == null) {
        skip++;
        continue;
      }
      final before = output.length;
      final cfg = Map<String, dynamic>.from(t.repeatConfig);
      final instances =
          (cfg['instances'] as Map?)?.cast<String, dynamic>() ?? {};
      final originalKeys = {...instances.keys, ...t.completedOccurrences};
      final count = cfg['endType'] == 'count' ? cfg['endCount'] as int? : null;
      final master = _accept(t);
      final exclusions = <String>{
        ...?(cfg['excludeDates'] as List?)?.whereType<String>(),
      };
      final allowed = <String, dynamic>{};
      final done = <String>{};
      var clipped = false;
      for (final k in originalKeys) {
        final day = parseIsoDate(k);
        if (day == null) throw const FormatException('重复实例日期无效');
        final o = RecurrenceProjector.occurrenceAt(t, day);
        if (o == null || !_accept(o)) {
          exclusions.add(k);
          clipped = true;
        } else {
          if (instances.containsKey(k)) allowed[k] = instances[k];
          if (t.completedOccurrences.contains(k)) done.add(k);
          if (!master && from == null) single(o);
        }
      }
      if (from != null || (count != null && clipped && master)) {
        final begin = from ?? t.dueDate!;
        if (from == null && count! > 3659) {
          throw const FormatException('计次系列过长，请指定日期范围');
        }
        final end = to ?? addCalendarDays(begin, 3659);
        final projected = RecurrenceProjector.projectRange(
          [t],
          start: begin,
          end: end,
          maxPerTask: 100001,
          originalWindow: from == null,
        );
        if (projected.length > 100000 ||
            (from == null && projected.length < count!)) {
          throw const FormatException('重复系列不能完整展开，请指定日期范围');
        }
        for (final o in projected) {
          single(o);
        }
      } else if (master) {
        cfg.remove('instances');
        if (allowed.isNotEmpty) cfg['instances'] = allowed;
        if (exclusions.isNotEmpty) {
          cfg['excludeDates'] = exclusions.toList()..sort();
        }
        output.add(t.copyWith(repeatConfig: cfg, completedOccurrences: done));
      }
      if (output.length == before) skip++;
    }
    if (output.length > 100000) throw const FormatException('任务过多，请缩小导出范围');
    return ExportSelection(output, skip, expanded);
  }
}

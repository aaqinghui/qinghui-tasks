// Evaluate only the selected occurrence. The same decision powers all four
// buckets, the explanation sheet, native previews and agent summaries.
// Missing identities suspend the smallest enclosing group, even exclusions.
part of 'matrix.dart';

class MatrixCatalog {
  MatrixCatalog({
    Iterable<String> projects = const ['inbox'],
    Iterable<String> categories = const [],
    Iterable<TaskTag> tags = const [],
    this.names = const {},
  }) : projects = projects.toSet(),
       categories = categories.toSet(),
       tags = {
         for (final t in tags)
           if (!t.deleted) t.id: t,
       } {
    for (final t in this.tags.values) {
      (byName[(t.projectId, t.name.toLowerCase())] ??= <String>[]).add(t.id);
    }
  }
  factory MatrixCatalog.from(
    Iterable<TaskProject> projects,
    Iterable<TaskCategory> categories,
    Iterable<TaskTag> tags,
  ) => MatrixCatalog(
    projects: projects.where((p) => !p.archived).map((p) => p.id),
    categories: categories.where((c) => !c.deleted).map((c) => c.id),
    tags: tags,
    names: {
      for (final p in projects) 'project:${p.id}': p.name,
      for (final c in categories) 'category:${c.id}': c.name,
    },
  );
  final Set<String> projects, categories;
  final Map<String, TaskTag> tags;
  final Map<String, String> names;
  final byName = <(String, String), List<String>>{};
  bool hasTag(Task t, RuleJson ref) {
    if (t.projectId != ref['projectId']) return false;
    final id = ref['tagId'];
    return t.labels.any((l) {
      if (l == id) return true;
      if (isTagReference(l) || tags.containsKey(l)) return false;
      final ids = byName[(t.projectId, l.toLowerCase())];
      return ids != null && ids.length == 1 && ids.first == id;
    });
  }

  bool valid(RuleJson c) => switch (c['type']) {
    'project' => (c['ids'] as List).every(projects.contains),
    'category' => (c['ids'] as List).every(categories.contains),
    'tag' => (c['refs'] as List).every(
      (r) =>
          projects.contains(r['projectId']) &&
          tags[r['tagId']]?.projectId == r['projectId'],
    ),
    _ => true,
  };
  String describe(RuleJson c) {
    switch (c['type']) {
      case 'priority':
        return '优先级 ${(c['values'] as List).map((v) => TaskPriority.fromWire(v).label).join('、')}';
      case 'project':
      case 'category':
        final kind = c['type'];
        return (kind == 'project' ? '清单 ' : '分类 ') +
            (c['ids'] as List).map((v) => names['$kind:$v'] ?? '待修复').join('、');
      case 'tag':
        return (c['refs'] as List)
            .map((r) {
              final tag = tags[r['tagId']];
              if (tag == null || tag.projectId != r['projectId']) {
                return '标签待修复';
              }
              final project = names['project:${tag.projectId}'];
              return '#${tag.name}${project == null ? '' : '（$project）'}';
            })
            .join(c['match'] == 'all' ? ' 且 ' : ' 或 ');
      case 'pinned':
        return c['value'] ? '已置顶' : '未置顶';
      case 'span':
        return '跨度${c['op'] == 'gte' ? '至少' : '至多'} ${c['days']} 天';
      case 'date':
        final s = matrixDateSources[c['source']];
        return '$s · ${switch (c['op']) {
          'missing' => '无日期',
          'today' => '今天',
          'overdue' => '已过期',
          _ => '第 ${c['fromDays']}–${c['toDays']} 天',
        }}';
      case 'window':
        return [
          matrixDateSources[c['source']],
          '提前 ${c['days']} 天',
          if (c['long'] != null) '长期提前 ${c['long']['days']} 天',
          if (c['overdue'] == true) '含逾期',
        ].join(' · ');
      default:
        return '未知条件';
    }
  }

  String shortLabel(RuleJson group) {
    final labels = [
      for (final c in group['include']) describe(c),
      for (final c in group['exclude']) '排除 ${describe(c)}',
    ];
    if (labels.length <= 2) return groupLabel(group);
    return '${labels.take(2).join(group['match'] == 'all' ? ' 且 ' : ' 或 ')} · 另 ${labels.length - 2} 项';
  }

  String groupLabel(RuleJson g) {
    if (g['match'] == 'never') return '都不满足';
    final text = (g['include'] as List)
        .cast<RuleJson>()
        .map(describe)
        .join(g['match'] == 'any' ? ' 或 ' : ' 且 ');
    return (g['exclude'] as List).isEmpty
        ? text
        : '$text，排除 ${(g['exclude'] as List).cast<RuleJson>().map(describe).join('、')}';
  }
}

typedef MatrixDecision = ({MatrixQuadrant quadrant, String reason, int hits});
typedef _Outcome = ({bool yes, String reason});

class MatrixEvaluator {
  MatrixEvaluator(this.profile, this.catalog, DateTime today)
    : today = dateOnly(today) {
    if (profile['mode'] == 'axes') {
      _inspect(profile['importance'], '重要');
      _inspect(profile['urgency'], '紧急');
    }
    for (final e in profile['exceptions']) {
      if (e['enabled']) _inspect(e['when'], '例外');
    }
  }
  final RuleJson profile;
  final MatrixCatalog catalog;
  final DateTime today;
  final _paused = <RuleJson>{};
  final warnings = <String>{};
  void _inspect(RuleJson g, String label) {
    for (final c in [...g['include'], ...g['exclude']]) {
      if (!catalog.valid(c)) {
        _paused.add(g);
        warnings.add('$label条件待修复，已暂停 · ${catalog.describe(c)}');
      }
      if (c['long'] != null) _inspect(c['long']['when'], '长期');
    }
  }

  /// Check only boundaries where a supported predicate could change.
  /// A recurrence can pick another instance, so do not predict its next cell.
  String explanation(Task t) {
    final current = decide(t);
    if (t.repeats || t.occurrenceDate != null) return current.reason;
    final boundaries = <int>{};
    void inspect(Object? value) {
      if (value is List) {
        value.forEach(inspect);
        return;
      }
      if (value is! RuleJson) return;
      if (value['type'] == 'date' || value['type'] == 'window') {
        for (final date in [
          t.dueDate ?? t.endDate,
          t.deadlineDate,
        ].whereType<DateTime>()) {
          final d = calendarDayDifference(today, date);
          boundaries.addAll([d, d + 1]);
          if (value['type'] == 'window') {
            boundaries.add(d - (value['days'] as int));
            if (value['long'] != null) {
              boundaries.add(d - (value['long']['days'] as int));
            }
          } else if (value['op'] == 'range') {
            boundaries.addAll([
              d - (value['toDays'] as int),
              d - (value['fromDays'] as int) + 1,
            ]);
          }
        }
      } else {
        value.values.forEach(inspect);
      }
    }

    inspect(profile);
    for (final delta in (boundaries.where((n) => n > 0).toList()..sort())) {
      final future = addCalendarDays(today, delta);
      final next = MatrixEvaluator(
        profile,
        catalog,
        future,
      ).decide(t, explain: false);
      if (next.quadrant != current.quadrant) {
        return '${current.reason}\n${isoDate(future)} 将进入「${next.quadrant.label}」';
      }
    }
    return current.reason;
  }

  MatrixDecision decide(Task t, {bool explain = true}) {
    int hits = 0;
    MatrixQuadrant? first;
    String why = '';
    int i = 0;
    for (final e in profile['exceptions']) {
      i++;
      if (!e['enabled']) continue;
      final r = _group(t, e['when'], explain);
      if (!r.yes) continue;
      hits++;
      if (first == null) {
        first = MatrixQuadrant.values.byName(e['quadrant']);
        why = '第 $i 条例外 · ${r.reason}';
      }
    }
    if (first != null) {
      return (
        quadrant: first,
        hits: hits,
        reason: hits > 1 ? '$why（命中 $hits 条，采用第一条）' : why,
      );
    }
    if (profile['mode'] == 'priorityMap') {
      return (
        quadrant: MatrixQuadrant.values.byName(
          profile['mapping'][t.priority.wireValue],
        ),
        hits: 0,
        reason: '按优先级映射 · ${t.priority.label}优先级',
      );
    }
    final a = _group(t, profile['importance'], explain),
        b = _group(t, profile['urgency'], explain);
    return (
      quadrant: MatrixQuadrant.values[(a.yes ? 0 : 2) + (b.yes ? 0 : 1)],
      hits: 0,
      reason: explain
          ? '${a.yes ? '重要' : '不重要'} · ${a.reason}\n${b.yes ? '紧急' : '不紧急'} · ${b.reason}'
          : '',
    );
  }

  _Outcome _group(Task t, RuleJson g, bool explain) {
    if (_paused.contains(g)) return (yes: false, reason: '关联对象不可用，此组已暂停');
    if (g['match'] == 'never') return (yes: false, reason: '已设为都不满足');
    for (final c in g['exclude']) {
      final r = _match(t, c, explain);
      if (r.yes) return (yes: false, reason: '已排除 ${r.reason}');
    }
    final all = g['match'] == 'all';
    final reasons = <String>[];
    for (final c in g['include']) {
      final r = _match(t, c, explain);
      if (r.yes != all) return r;
      if (explain) reasons.add(r.reason);
    }
    return (yes: all, reason: reasons.join('，'));
  }

  _Outcome _match(Task t, RuleJson c, bool explain) {
    if (c['type'] == 'date' || c['type'] == 'window') {
      return _date(t, c, explain);
    }
    final yes = switch (c['type']) {
      'priority' => (c['values'] as List).contains(t.priority.wireValue),
      'category' => (c['ids'] as List).contains(t.categoryId),
      'project' => (c['ids'] as List).contains(t.projectId),
      'tag' =>
        c['match'] == 'all'
            ? (c['refs'] as List).every((r) => catalog.hasTag(t, r))
            : (c['refs'] as List).any((r) => catalog.hasTag(t, r)),
      'pinned' => t.pinned == c['value'],
      'span' => _span(t, c),
      _ => false,
    };
    return (
      yes: yes,
      reason: explain ? '${yes ? '符合' : '未符合'}${catalog.describe(c)}' : '',
    );
  }

  bool _span(Task t, RuleJson c) {
    if (t.dueDate == null || t.endDate == null) return false;
    final days = calendarDayDifference(t.dueDate!, t.endDate!) + 1;
    return days > 0 &&
        (c['op'] == 'gte' ? days >= c['days'] : days <= c['days']);
  }

  _Outcome _date(Task t, RuleJson c, bool explain) {
    final plan = t.dueDate ?? t.endDate;
    final end = t.deadlineDate;
    final useDeadline = switch (c['source']) {
      'deadlineOnly' => true,
      'deadlineFirst' => end != null,
      'earliest' =>
        end != null && (plan == null || calendarDayDifference(plan, end) <= 0),
      _ => false,
    };
    final actual = useDeadline ? end : plan;
    final label = useDeadline
        ? (c['source'] == 'earliest' &&
                  plan != null &&
                  end != null &&
                  calendarDayDifference(plan, end) == 0
              ? '排期与截止日'
              : '截止日')
        : (t.dueDate == null ? '结束日' : '安排日');
    if (actual == null) {
      return (
        yes: c['op'] == 'missing',
        reason: useDeadline ? '未设截止日' : '无可用排期',
      );
    }
    final days = calendarDayDifference(today, actual);
    final base = explain ? '$label ${isoDate(actual)}' : '';
    if (c['type'] == 'date') {
      final yes = switch (c['op']) {
        'today' => days == 0,
        'overdue' => days < 0,
        'range' => days >= c['fromDays'] && days <= c['toDays'],
        _ => false,
      };
      return (
        yes: yes,
        reason: explain
            ? '$base，${yes ? '符合' : '未符合'}${catalog.describe(c)}'
            : '',
      );
    }
    final long = c['long'];
    final isLong = long != null && _group(t, long['when'], false).yes;
    final threshold = isLong ? long['days'] : c['days'];
    final yes = days < 0 ? c['overdue'] == true : days <= threshold;
    return (
      yes: yes,
      reason: explain
          ? '$base，${days < 0 ? (yes ? '含逾期' : '不含逾期') : '${isLong ? '长期任务' : ''}提前 $threshold 天'}'
          : '',
    );
  }
}

typedef MatrixMove = ({
  Task task,
  MatrixQuadrant from,
  MatrixQuadrant to,
  bool visible,
});

class MatrixDiff {
  MatrixDiff.compare(
    Iterable<Task> tasks,
    MatrixEvaluator current,
    MatrixEvaluator candidate, {
    bool Function(Task)? visible,
  }) {
    final seen = <(String, String?)>{};
    for (final series in tasks) {
      _roots[series.id] = series;
      final t = matrixDisplayTask(series, current.today);
      if (t == null || !seen.add((t.id, t.occurrenceDate))) continue;
      final a = current.decide(t, explain: false).quadrant;
      final result = candidate.decide(t, explain: false);
      final b = result.quadrant;
      if (result.hits > 1) overlaps++;
      before[a.index]++;
      after[b.index]++;
      counts[a.index][b.index]++;
      final show = visible?.call(t) ?? true;
      if (show) {
        visibleTotal++;
        visibleCounts[a.index][b.index]++;
      }
      if (a != b) {
        if (show) visibleMoved++;
        moves.add((task: t, from: a, to: b, visible: show));
      }
    }
  }
  final before = List.filled(4, 0), after = List.filled(4, 0);
  final counts = List.generate(4, (_) => List.filled(4, 0)),
      visibleCounts = List.generate(4, (_) => List.filled(4, 0));
  final moves = <MatrixMove>[];
  late final List<MatrixMove> orderedMoves = List.of(moves)
    ..sort((a, b) {
      final group = a.to.index.compareTo(b.to.index);
      return group != 0
          ? group
          : compareMatrixTasks(a.task, b.task, roots: _roots);
    });
  final _roots = <String, Task>{};
  int overlaps = 0, visibleTotal = 0, visibleMoved = 0;
}

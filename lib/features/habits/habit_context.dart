// Capture an interaction's authority before a route, dialog or drag can wait.
// A new destination on the same database is still a different generation.
// Validation and the synchronous repository command run in the same turn.
part of 'habit_page.dart';

class _HabitSession {
  _HabitSession(this.repo) : lease = repo.ledger.lease, today = repo.today;
  final HabitRepository repo;
  final SyncLease lease;
  final String today;
  void check(HabitRepository current, {bool sameDay = false}) {
    requireHabit(
      identical(repo, current) && lease == current.ledger.lease,
      '数据空间或同步目标已变化，请重新打开',
    );
    requireHabit(!sameDay || today == current.today, '日期已变化，请重新核对');
  }

  HabitProjector verify(
    HabitRepository r,
    HabitProjector before,
    DateTime date, {
    bool sameDay = false,
    bool record = false,
  }) {
    check(r, sameDay: sameDay);
    final fresh = r.one(before.habit.id, date: date, notes: false);
    const warn = '习惯已变化，请重新查看';
    requireHabit(
      before.habit.fact.stamp == fresh.habit.fact.stamp &&
          before.rules.first.fact.stamp == fresh.rules.first.fact.stamp &&
          before.rule(isoDate(date)).fact.stamp ==
              fresh.rule(isoDate(date)).fact.stamp,
      warn,
    );
    if (record) {
      final d = fresh.day(date);
      requireHabit(
        fresh.habit.deleted == null &&
            fresh.habit.archived == null &&
            d.writable &&
            !(d.done && fresh.habit.kind == HabitKind.check),
        warn,
      );
    }
    return fresh;
  }

  bool accepts(
    BuildContext c,
    WidgetRef ref,
    HabitProjector p,
    DateTime date, {
    bool record = false,
    bool sameDay = false,
  }) {
    try {
      verify(
        ref.read(habitRepositoryProvider),
        p,
        date,
        record: record,
        sameDay: sameDay,
      );
      return true;
    } on FormatException catch (e) {
      showQhMessage(ScaffoldMessenger.of(c), e.message);
      return false;
    }
  }
}

String _groupOf(HabitProjector p, DateTime day) =>
    p.day(day).rule.weekly ? '每周任选' : p.habit.period.label;

class _HabitOrder {
  _HabitOrder(this.session, this.day, List<HabitProjector> rows)
    : group = _groupOf(rows.first, day),
      members = _versions(rows, day);
  final _HabitSession session;
  final DateTime day;
  final String group;
  final List<(String, String, String)> members;
  static List<(String, String, String)> _versions(
    Iterable<HabitProjector> rows,
    DateTime day,
  ) => [
    for (final p in rows)
      (p.habit.id, p.habit.fact.stamp, p.day(day).rule.fact.stamp),
  ];
  void move(HabitRepository r, int from, int to) {
    session.check(r, sameDay: true);
    final rows = visibleHabits(
      r.load(from: day, to: day),
      day,
    ).where((p) => _groupOf(p, day) == group);
    requireHabit(
      listEquals(members, _versions(rows, day)) &&
          from >= 0 &&
          to >= 0 &&
          from < members.length &&
          to < members.length,
      '分组或顺序已变化，请重新排序',
    );
    if (from == to) return;
    final ids = members.map((v) => v.$1).toList();
    ids.insert(to, ids.removeAt(from));
    r.reorder(ids);
  }
}

DateTime? _firstPlan(HabitProjector p) {
  final first = parseIsoDate(p.habit.start)!;
  for (var i = 0; i < 7; i++) {
    final day = addCalendarDays(first, i);
    if (day.isAfter(_lastDay)) break;
    if (!day.isBefore(_firstDay) && p.day(day).planned) return day;
  }
  return null;
}

void _showCreated(BuildContext c, HabitProjector p) {
  final first = _firstPlan(p);
  final text = first == null ? '这段时间没有计划日' : '首次计划 ${isoDate(first)}';
  showQhMessage(
    ScaffoldMessenger.of(c),
    '已新建「${p.habit.name}」 · $text',
    actionLabel: first == null ? '管理' : '查看',
    onAction: () {
      if (!c.mounted) return;
      if (first == null) {
        c.push('/habits/manage');
        return;
      }
      _page(c, HabitDetail(id: p.habit.id, date: first));
    },
  );
}

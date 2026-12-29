// Day, week, summary and reminder eligibility use the same historical rules.
// Calendar arithmetic is independent of daylight-saving offsets. No rule is
// generated for a date without an obligation and no task is ever materialized.
import '../models/habit.dart';
import 'local_date.dart';

DateTime habitMonday(DateTime date) =>
    addCalendarDays(dateOnly(date), 1 - date.weekday);

/// A displayable day. A partial rest day retains its actual amount.
class HabitDay {
  const HabitDay(
    this.day,
    this.rule,
    this.amount,
    this.planned,
    this.rest,
    this.skipped,
    this.future,
    this.past,
    this.conflict,
  );
  final String day;
  final HabitRule rule;
  final int amount;
  final bool planned, rest, skipped, future, past, conflict;
  bool get missed => past && eligible && !done && amount == 0 && !rule.weekly;
  bool get done => planned && !conflict && !future && amount >= rule.target;
  bool get eligible => planned && !conflict && !skipped && (!rest || done);
  bool get writable => planned && !rest && !skipped && !future && !conflict;
  String get status => conflict
      ? '待核对'
      : !planned
      ? '非计划日'
      : skipped
      ? '已跳过'
      : done
      ? '已达标'
      : rest
      ? '休息'
      : future
      ? '未开始'
      : amount > 0
      ? '部分完成'
      : missed
      ? '漏打'
      : past
      ? '未记录'
      : '待打卡';
}

/// Weekly goals count calendar days rather than individual repetitions.
class HabitWeek {
  const HabitWeek(this.done, this.available, this.target, this.pending);
  final int done, available, target;
  final bool pending;
  bool get assessed => !pending && target > 0 && available >= target;
  bool get reached => assessed && done >= target;
}

/// Totals are computed per unit and never add weekly and daily denominators.
class HabitStats {
  // Availability is distinct from closed denominators. These values are
  // transient, derived from rules, and never sent to another device.
  bool hasDays = false, hasWeeks = false, upcoming = false, exemptWeek = false;
  bool futurePeriod = false;
  bool get relevant =>
      hasDays || hasWeeks || upcoming || weekCount > 0 || dayCount > 0;
  int amount = 0,
      achievedDays = 0,
      daySuccess = 0,
      dayCount = 0,
      weekSuccess = 0,
      weekCount = 0;
  int dayStreak = 0, weekStreak = 0, longestDay = 0, longestWeek = 0;
  void tally({
    required bool weekly,
    required bool reached,
    required bool closed,
  }) {
    if (weekly) {
      if (closed) {
        weekCount++;
        if (reached) weekSuccess++;
      }
      if (reached) {
        weekStreak++;
        if (weekStreak > longestWeek) longestWeek = weekStreak;
      } else if (closed) {
        weekStreak = 0;
      }
    } else {
      if (closed) {
        dayCount++;
        if (reached) daySuccess++;
      }
      if (reached) {
        dayStreak++;
        if (dayStreak > longestDay) longestDay = dayStreak;
      } else if (closed) {
        dayStreak = 0;
      }
    }
  }
}

/// Range-loaded facts for one habit. Dates before the first rule are neutral.
class HabitProjector {
  HabitProjector(
    this.habit,
    Iterable<HabitFact> facts,
    DateTime now, {
    this.conflicts = const {},
  }) : today = isoDate(now) {
    for (final f in facts) {
      if (f.voided) continue;
      switch (f.type) {
        case 'rule':
          rules.add(HabitRule.from(f));
        case 'break':
          breaks.add(f);
        case 'day':
          days[f.day] = f;
        case 'entry':
          (entries[f.day] ??= []).add(f);
        case 'note':
          notes[f.day] = f;
      }
    }
    rules.sort((a, b) => b.fact.day.compareTo(a.fact.day));
    for (final values in entries.values) {
      values.sort((a, b) {
        final c = (b.value['recordedAt'] as int).compareTo(
          a.value['recordedAt'],
        );
        return c != 0 ? c : a.id.compareTo(b.id);
      });
    }
  }
  final Habit habit;
  final String today;
  final Set<String> conflicts;
  final rules = <HabitRule>[];
  final breaks = <HabitFact>[];
  final days = <String, HabitFact>{}, notes = <String, HabitFact>{};
  final entries = <String, List<HabitFact>>{};
  final _dayCache = <String, HabitDay>{};
  HabitRule rule(String d) => rules.firstWhere(
    (r) => r.fact.day.compareTo(d) <= 0,
    orElse: () => rules.last,
  );
  HabitRule? get pending =>
      rules.first.fact.day.compareTo(today) > 0 ? rules.first : null;
  bool resting(String d, {String? reason}) => breaks.any(
    (b) =>
        (reason == null || b.value['reason'] == reason) &&
        b.day.compareTo(d) <= 0 &&
        (b.value['untilDay'] == null || d.compareTo(b.value['untilDay']) < 0),
  );
  HabitState get state {
    if (habit.deleted != null) return HabitState.deleted;
    if (habit.archived != null) return HabitState.archived;
    if (habit.end != null && habit.end!.compareTo(today) < 0) {
      return HabitState.ended;
    }
    if (resting(today, reason: 'pause')) return HabitState.paused;
    return habit.start.compareTo(today) > 0
        ? HabitState.future
        : HabitState.active;
  }

  HabitDay day(DateTime date) {
    final d = isoDate(date);
    return _dayCache.putIfAbsent(d, () {
      final r = rule(d);
      final valid =
          d.compareTo(habit.start) >= 0 &&
          (habit.end == null || d.compareTo(habit.end!) <= 0) &&
          r.planned(date);
      final v = days[d]?.value;
      final amount = habit.kind == HabitKind.check
          ? (activeChecks(v).isEmpty ? 0 : 1)
          : (entries[d] ?? const <HabitFact>[]).fold<int>(
              0,
              (s, e) => s + (e.value['amount'] as int),
            );
      return HabitDay(
        d,
        r,
        amount,
        valid,
        resting(d),
        v?['skipState'] == 'skipped',
        d.compareTo(today) > 0,
        d.compareTo(today) < 0,
        conflicts.contains(d) || conflicts.contains('*'),
      );
    });
  }

  HabitWeek week(DateTime date) {
    final monday = habitMonday(date);
    final target = rule(isoDate(date)).quota;
    int count = 0, available = 0;
    bool pending = false;
    for (int i = 0; i < 7; i++) {
      final item = day(addCalendarDays(monday, i));
      if (!item.rule.weekly) continue;
      if (item.conflict) pending = true;
      if (item.eligible) available++;
      if (item.done) count++;
    }
    return HabitWeek(count, available, target, pending);
  }

  bool needsReminder(DateTime date) {
    final d = day(date);
    return habit.deleted == null &&
        habit.archived == null &&
        d.eligible &&
        !d.done &&
        (!d.rule.weekly || !week(date).reached);
  }

  HabitStats stats(DateTime start, DateTime end) {
    final result = HabitStats();
    final min = parseIsoDate(habit.start)!;
    final through = parseIsoDate(today)!;
    var last = end.isAfter(through) ? through : dateOnly(end);
    final first = start.isBefore(min) ? min : dateOnly(start);
    result.upcoming = min.isAfter(through) && !end.isBefore(through);
    // The selected period may be in the future even if this habit has
    // already started. Inspect its schedule without creating a denominator.
    if (!min.isAfter(through) && first.isAfter(through)) {
      for (var d = first; !d.isAfter(end); d = addCalendarDays(d, 1)) {
        final key = isoDate(d);
        if (habit.end != null && key.compareTo(habit.end!) > 0) break;
        final scheduled = rule(key);
        if (!scheduled.planned(d)) continue;
        result.futurePeriod = true;
        if (scheduled.weekly) {
          result.hasWeeks = true;
        } else {
          result.hasDays = true;
        }
        if (result.hasDays && result.hasWeeks) break;
      }
      return result;
    }
    bool? weekly;
    DateTime? evaluatedWeek;
    for (var d = first; !d.isAfter(last); d = addCalendarDays(d, 1)) {
      final entry = day(d);
      if (weekly != null && weekly != entry.rule.weekly) {
        result.dayStreak = 0;
        result.weekStreak = 0;
      }
      weekly = entry.rule.weekly;
      if (entry.planned) {
        if (weekly) {
          result.hasWeeks = true;
          if (evaluatedWeek == null || d.weekday == DateTime.monday) {
            evaluatedWeek = d;
            final w = week(d);
            if (!w.pending && !w.assessed) result.exemptWeek = true;
          }
        } else {
          result.hasDays = true;
        }
      }
      if (entry.conflict) continue;
      result.amount += entry.amount;
      if (entry.done) result.achievedDays++;
      if (weekly) {
        final closed = d.weekday == 7 && entry.day != today;
        if (closed || entry.day == today) {
          final w = week(d);
          if (w.assessed) {
            result.hasWeeks = true;
            result.tally(weekly: true, reached: w.reached, closed: closed);
          }
        }
      } else if (entry.eligible) {
        result.tally(
          weekly: false,
          reached: entry.done,
          closed: entry.day != today,
        );
      }
    }
    return result;
  }
}

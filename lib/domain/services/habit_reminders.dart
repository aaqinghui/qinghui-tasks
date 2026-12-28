// Build local-date reminders without materializing tasks or exposing notes.
// Native schedulers reserve actual capacity, including active snoozes.
// Calendar days and their wall times must not be stepped by fixed UTC offsets.
import 'dart:convert';
import 'package:crypto/crypto.dart';

import 'habit_projector.dart';
import 'local_date.dart';
import '../../platform/native_surfaces.dart';

class HabitReminderPlanner {
  static String definition(HabitProjector p, String day) => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            p.habit.id,
            p.habit.fact.stamp,
            p.rule(day).fact.stamp,
            day,
          ]),
        ),
      )
      .toString();

  /// Resolve the first occurrence of repeated local times. Spring gaps advance
  /// to the first civil minute that exists, not an hour after the selected time.
  static DateTime _time(DateTime d, int minute) {
    DateTime at(int m) => DateTime(d.year, d.month, d.day, m ~/ 60, m % 60);
    var t = at(minute);
    if (t.hour * 60 + t.minute != minute) {
      for (var i = minute + 1; i < 1440; i++) {
        final next = at(i);
        if (next.hour * 60 + next.minute == i) {
          t = next;
          break;
        }
      }
    }
    final delta = at(0).timeZoneOffset - at(1440).timeZoneOffset;
    if (delta > Duration.zero) {
      final earlier = t.subtract(delta);
      if (earlier.hour == t.hour &&
          earlier.minute == t.minute &&
          earlier.day == d.day) {
        return earlier;
      }
    }
    return t;
  }

  static List<ReminderEntry> upcoming(
    Iterable<HabitProjector> all, {
    required DateTime now,
    required String dataSpaceId,
    required int writerGeneration,
  }) {
    final result = <ReminderEntry>[];
    for (final p in all) {
      final h = p.habit;
      if (h.reminders.isEmpty || h.deleted != null || h.archived != null) {
        continue;
      }
      for (int i = 0; i < 14; i++) {
        final d = addCalendarDays(dateOnly(now), i);
        if (!p.needsReminder(d)) continue;
        final day = isoDate(d);
        final times = <int>{};
        for (final min in h.reminders) {
          final at = _time(d, min);
          if (!at.isAfter(now) ||
              isoDate(at) != day ||
              !times.add(at.millisecondsSinceEpoch)) {
            continue;
          }
          result.add(
            ReminderEntry.habit(
              id: 'habit:$dataSpaceId:${h.id}:$day:$min',
              habitId: h.id,
              triggerAtUtcMs: at.millisecondsSinceEpoch,
              dataSpaceId: dataSpaceId,
              writerGeneration: writerGeneration,
              occurrenceDate: day,
              definitionKey: definition(p, day),
            ),
          );
        }
      }
    }
    result.sort((a, b) {
      final c = a.triggerAtUtcMs.compareTo(b.triggerAtUtcMs);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    return result;
  }

  static bool canOpen(HabitProjector p, String day, String? key) {
    final date = parseIsoDate(day);
    return date != null &&
        day.compareTo(p.today) <= 0 &&
        p.habit.deleted == null &&
        p.habit.archived == null &&
        p.day(date).planned &&
        !p.day(date).rest &&
        key == definition(p, day);
  }
}

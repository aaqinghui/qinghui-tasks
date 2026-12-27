import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/domain/services/habit_reminders.dart';
import 'package:qinghui_tasks/platform/native_surfaces.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('H08 达标、跳过和撤销只影响未来时刻，周目标跨月重算', () {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final now = DateTime(2027, 1, 2, 12);
    final r = HabitRepository(db, clock: () => now);
    final id = r.create(
      const HabitDraft(
        name: '不要出现在通知上',
        quota: 3,
        start: '2026-12-28',
        reminders: [480, 900, 1140],
      ),
    );
    r.record(id, '2026-12-28');
    r.record(id, '2026-12-30');
    List<ReminderEntry> plan() => HabitReminderPlanner.upcoming(
      r.load(),
      now: now,
      dataSpaceId: 'space',
      writerGeneration: 8,
    );
    final all = plan();
    expect(all.where((e) => e.occurrenceDate == r.today), hasLength(2));
    expect(all.map((e) => e.id).toSet().length, all.length);
    expect(
      jsonEncode(all.map((e) => e.toJson()).toList()),
      isNot(contains('不要出现在通知上')),
    );
    final key = r.record(id, r.today);
    expect(plan().first.occurrenceDate, '2027-01-04');
    r.removeObserved(id, r.today, {key});
    expect(
      plan().first.triggerAtUtcMs,
      DateTime(2027, 1, 2, 15).millisecondsSinceEpoch,
    );
    r.setSkipped(id, r.today, true);
    expect(plan().first.occurrenceDate, '2027-01-03');
    r.lifecycle(id, 'archive');
    expect(plan(), isEmpty);
    expect(
      HabitReminderPlanner.canOpen(r.one(id), r.today, all.first.definitionKey),
      isFalse,
    );
  });
  test('旧桥接不接收习惯条目，新桥接使用独立身份', () async {
    const channel = MethodChannel('qinghui/habit-test');
    final native = NativeSurfaces(channel: channel);
    var supported = false;
    late List<dynamic> sent;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'supportsHabitReminders') return supported;
      sent = jsonDecode(call.arguments['plan']);
      return jsonEncode({'scheduled': sent.length});
    });
    const entry = ReminderEntry.habit(
      id: 'habit-id',
      habitId: 'h1',
      triggerAtUtcMs: 1,
      dataSpaceId: 's',
      writerGeneration: 1,
      occurrenceDate: '2026-12-28',
      definitionKey: 'v',
    );
    final old = await native.syncReminders([entry]);
    expect(old['habitUnsupported'], true);
    expect(sent, isEmpty);
    supported = true;
    await native.syncReminders([entry]);
    expect(sent.single['kind'], 'habit');
    expect(sent.single.containsKey('taskId'), isFalse);
  });
}

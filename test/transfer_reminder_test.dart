import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/reminder_planner.dart';

import 'dart:convert';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_codec.dart';
import 'package:qinghui_tasks/data/sync/task_sync_payload.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  test(
    'a silent timed task stays silent in SQLite, backup and transport payloads',
    () {
      final db = QhDatabase.inMemory(), other = QhDatabase.inMemory();
      addTearDown(db.close);
      addTearDown(other.close);
      final writer = TaskRepository(db), target = TaskRepository(other);
      final date = DateTime(2027, 1, 1);
      final t = writer.createTask(
        TaskDraft(
          title: '不响铃',
          dueDate: date,
          dueTimeMinutes: 540,
          scheduleReminderEnabled: false,
        ),
      );
      final stored = writer.findById(t.id)!;
      expect(stored.scheduleReminderEnabled, isFalse);
      expect(
        taskSyncPayload(stored, tags: const [])['scheduleReminderEnabled'],
        false,
      );
      expect(decodeTask(encodeTask(stored)).scheduleReminderEnabled, isFalse);
      final backup = BackupService(writer).exportJson();
      expect(jsonDecode(backup)['version'], 2);
      BackupService(target).importJson(backup);
      final copy = target.findById(t.id)!;
      expect(copy.dueTimeMinutes, 540);
      expect(copy.scheduleReminderEnabled, isFalse);
      final updated = target.saveTask(copy.copyWith(dueTimeMinutes: 600));
      expect(
        ReminderPlanner.upcoming(
          [updated],
          now: date,
          dataSpaceId: 'local',
          writerGeneration: 1,
        ),
        isEmpty,
      );
      expect(
        ReminderPlanner.upcoming(
          [updated.copyWith(scheduleReminderEnabled: true)],
          now: date,
          dataSpaceId: 'local',
          writerGeneration: 1,
        ),
        hasLength(1),
      );
    },
  );

  test(
    'an imported occurrence may suppress implicit alarms without losing time',
    () {
      final now = DateTime(2027, 1, 1);
      final series = Task(
        id: 'silent-occurrence',
        title: '会议',
        createdAt: now,
        updatedAt: now,
        dueDate: now,
        dueTimeMinutes: 540,
        repeatKind: TaskRepeatKind.daily,
        repeatUntil: DateTime(2027, 1, 2),
        repeatConfig: const {
          'instances': {
            '2027-01-01': {
              'scheduleReminderEnabled': false,
              'reminderTimes': <String>[],
            },
          },
        },
      );
      final plan = ReminderPlanner.upcoming(
        [series],
        now: now,
        dataSpaceId: 'local',
        writerGeneration: 1,
      );
      expect(plan.map((e) => e.occurrenceDate), ['2027-01-02']);
      final states = ReminderPlanner.taskStates(
        [series],
        now: now,
        dataSpaceId: 'local',
        writerGeneration: 1,
      );
      expect(states.map((s) => s.occurrenceDate), ['2027-01-02']);
    },
  );
}

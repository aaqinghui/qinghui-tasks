// Statistics input regressions exercise actual SQLite and backup entry points.
// Fixtures deliberately distinguish an operation date from an import date.
// Sync timestamps must never be derived from the time of receipt.
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/data/sync/s3_codec.dart' as s3;
import 'package:qinghui_tasks/data/sync/s3_wire.dart' show S3Error;
import 'package:qinghui_tasks/domain/services/task_statistics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';

void main() {
  TaskRepository create() {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    return TaskRepository(db, clock: () => DateTime.utc(2026, 12, 25, 10));
  }

  Map<String, dynamic> remote(
    String id, {
    int version = 2,
    String? created,
    Object? repeat,
  }) => {
    'entityType': 'task',
    'entityId': id,
    'operation': 'upsert',
    'entity': {
      'id': id,
      'title': '云端',
      'projectId': 'inbox',
      'status': 'open',
      'version': version,
      'createdAt': ?created,
      'updatedAt': '2026-12-25T12:00:00Z',
      'repeat': repeat,
    },
  };
  test(
    'negotiated legacy repeat history remains read only until its repair page',
    () async {
      final repo = create();
      final wire = MockClient((req) async {
        expect(
          req.headers['X-Qinghui-Capabilities'],
          contains('task-repeat-quarantine-v1'),
        );
        final first = jsonDecode(req.body)['sinceRevision'] == 0;
        final int version = first ? 1 : 2;
        final change = remote(
          'legacy',
          version: version,
          repeat: first
              ? {
                  'type': 'unsupported_legacy_rule',
                  'originalRule': {
                    'type': 'daily',
                    'endType': 'count',
                    'endCount': 0,
                  },
                }
              : {'type': 'daily', 'endType': 'count', 'endCount': 2},
        );
        change['revision'] = version;
        change['entity']['dueDate'] = '2026-12-21';
        return http.Response(
          jsonEncode({
            'changes': [change],
            'revision': version,
            'hasMore': first,
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      addTearDown(wire.close);
      final client = QinghuiSyncClient(client: wire);
      final now = DateTime(2026, 12, 25, 18);
      for (final revision in [1, 2]) {
        final page = await client.pull(
          serverUrl: 'https://tasks.example.com',
          token: 'test',
          deviceId: 'test-device',
          sinceRevision: repo.readSyncState().lastRevision,
        );
        repo.applyRemotePage(page.changes, page.revision);
        expect(repo.readSyncState().lastRevision, revision);
        final r = TaskStatistics.build(
          repo.listActive(),
          period: StatisticsPeriod.at(now),
          now: now,
        );
        if (revision == 1) {
          expect(r.complete, isFalse);
          final stale = repo.findById('legacy')!;
          expect(stale.repeatConfig['originalRule']['endCount'], 0);
          expect(
            () => repo.saveTask(stale.copyWith(title: '拒绝')),
            throwsA(isA<TaskValidationException>()),
          );
        } else {
          expect(r.complete, isTrue);
          expect(r[StatMetric.scheduled], hasLength(2));
        }
        expect(repo.pendingMutations(), isEmpty);
      }
    },
  );
  test('a closed series keeps an explicit reopen after personal backup', () {
    final a = create(), b = create();
    final task = a.createTask(
      TaskDraft(
        title: '练习',
        repeatKind: TaskRepeatKind.daily,
        dueDate: DateTime(2026, 12, 21),
      ),
    );
    a.setOccurrenceCompleted(task.id, '2026-12-21', true);
    a.setCompleted(task.id, true);
    a.setOccurrenceCompleted(task.id, '2026-12-22', false);
    Task? at(TaskRepository repo, int day) => RecurrenceProjector.occurrenceAt(
      repo.findById(task.id)!,
      DateTime(2026, 12, day),
    );
    expect(at(a, 22)!.isOpen, isTrue);
    BackupService(b).importJson(BackupService(a).exportJson());
    expect(at(b, 21)!.completed, isTrue);
    expect(at(b, 22)!.isOpen, isTrue);
  });
  test('server choice replaces imported creation placeholder in SQLite', () {
    final repo = create();
    repo.importTasks([
      Task(
        id: 'old',
        title: '旧档',
        createdAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        updatedAt: DateTime.utc(2026),
      ),
    ]);
    repo.applyRemotePage([remote('old', created: '2026-12-21T00:00:00Z')], 2);
    repo.resolveConflictWithServer(repo.listConflicts().single.id);
    expect(repo.findById('old')!.createdAt, DateTime.utc(2026, 12, 21));
  });
  test(
    'non-object recurrence cannot advance a pull page and erase the prior rule',
    () {
      final repo = create();
      repo.applyRemotePage([
        remote('bad', repeat: {'type': 'daily'}),
      ], 2);
      expect(
        () => repo.applyRemotePage([
          remote('side'),
          remote('bad', version: 3, repeat: ['daily']),
        ], 3),
        throwsA(isA<Exception>()),
      );
      expect(repo.readSyncState().lastRevision, 2);
      expect(repo.findById('side'), isNull);
      expect(repo.findById('bad')!.repeatKind, TaskRepeatKind.daily);
    },
  );
  test('missing remote creation time is unknown, never arrival time', () {
    final repo = create();
    repo.applyRemotePage([remote('missing')], 2);
    expect(repo.findById('missing')!.createdAt.millisecondsSinceEpoch, 0);
  });
  test(
    'instance reminders reject invalid hours without clearing inherited reminders',
    () {
      final r = create();
      final row = r.createTask(
        TaskDraft(
          title: '提醒继承',
          dueDate: DateTime(2026, 12, 21),
          repeatKind: TaskRepeatKind.daily,
          reminders: const [TaskReminder(id: 'm', minuteOfDay: 480)],
        ),
      );
      final pending = r.pendingMutations().length;
      for (final invalid in [
        '25:30',
        '24:00',
        '00:60',
        '9:7',
        '',
        '08:00:00',
      ]) {
        final times = ['09:00', invalid];
        expect(
          () => r.setOccurrenceOverride(row.id, '2026-12-22', {
            'reminderTimes': times,
          }),
          throwsA(isA<TaskValidationException>()),
        );
      }
      expect(r.pendingMutations(), hasLength(pending));
      final instance = RecurrenceProjector.occurrenceAt(
        r.findById(row.id)!,
        DateTime(2026, 12, 22),
      )!;
      expect(instance.reminders.single.minuteOfDay, 480);
    },
  );
  test('reject malformed reminder time from HTTP, S3 and local creation', () {
    final r = create();
    final rule = {
      'type': 'daily',
      'instances': {
        '2026-12-22': {
          'reminderTimes': ['25:30'],
        },
      },
    };
    expect(
      () => r.applyRemotePage([remote('invalid-clock', repeat: rule)], 2),
      throwsA(isA<FormatException>()),
    );
    expect(r.readSyncState().lastRevision, 0);
    final t = Task(
      id: 'bad-clock',
      title: '提醒',
      dueDate: DateTime(2026, 12, 21),
      repeatKind: TaskRepeatKind.daily,
      repeatConfig: rule,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    expect(
      () => s3.validatePayload(('task', t.id), s3.encodeTask(t)),
      throwsA(isA<S3Error>()),
    );
    expect(
      () => r.createTask(
        TaskDraft(
          title: '非法',
          dueDate: t.dueDate,
          repeatKind: t.repeatKind,
          repeatConfig: rule,
        ),
      ),
      throwsA(isA<TaskValidationException>()),
    );
    expect(r.listActive(), isEmpty);
    expect(r.pendingMutations(), isEmpty);
  });
  test(
    'empty instance reminder list explicitly clears, absence inherits, valid times round trip',
    () {
      final r = create(), target = create();
      final row = r.createTask(
        TaskDraft(
          title: '提醒边界',
          dueDate: DateTime(2026, 12, 21),
          repeatKind: TaskRepeatKind.daily,
          reminders: const [TaskReminder(id: 'm', minuteOfDay: 480)],
        ),
      );
      r.setOccurrenceOverride(row.id, '2026-12-22', {
        'reminderTimes': <String>[],
      });
      r.setOccurrenceOverride(row.id, '2026-12-23', {
        'reminderTimes': ['0:00', '09:30', '23:59'],
      });
      BackupService(target).importJson(BackupService(r).exportJson());
      final copy = target.findById(row.id)!;
      Iterable<int> minutes(int day) => RecurrenceProjector.occurrenceAt(
        copy,
        DateTime(2026, 12, day),
      )!.reminders.map((v) => v.minuteOfDay);
      expect(minutes(21), [480]);
      expect(minutes(22), isEmpty);
      expect(minutes(23), [0, 570, 1439]);
    },
  );
  for (final raw in [
    '{"type":"daily","instances":{"2026-12-22":{"reminderTimes":["09:00","25:30"]}}}',
    '{bad',
    '{"enabled":true,"type":"unsupported"}',
    '[]',
    '{"enabled":true}',
    '{"type":"yearly_lunar","lunarMonth":13,"lunarDay":2}',
    '{"type":"yearly_lunar","lunarMonth":1,"lunarDay":31}',
    '{"type":"monthly","monthlyRepeatMode":"weekday","monthlyWeekRules":[{"order":0,"weekday":1}]}',
    '{"type":"monthly","monthlyRepeatMode":"weekday","monthlyWeekOrder":1,"monthlyWeekday":7}',
    '{"type":"daily","instances":{"2026-12-22":{"checklistItems":[{"completed":1}]}}}',
    '{"type":"daily","instances":{"2026-12-22":{"tagIds":[42]}}}',
    '{"type":"daily","endType":"count","endCount":0}',
    '{"type":"daily","endType":"date","endDate":"2026-02-31"}',
    '{"type":"daily","instances":{"2026-12-01":{"completed":"true"}}}',
  ]) {
    test('invalid repeat $raw cannot become an ordinary imported task', () {
      final a = create(), b = create();
      a.createTask(const TaskDraft(title: '无损恢复'));
      final data = jsonDecode(BackupService(a).exportJson());
      data['tasks'][0]['repeatJson'] = raw;
      expect(
        () => BackupService(b).importJson(jsonEncode(data)),
        throwsA(isA<BackupException>()),
      );
      expect(b.listActive(), isEmpty);
    });
  }
  test(
    'unknown remote rule is retained, cannot be edited, next page can repair it',
    () {
      final repo = create();
      repo.applyRemotePage([
        remote('new-rule', repeat: {'type': 'future-rule'}),
      ], 2);
      final entry = repo.findById('new-rule')!;
      expect(entry.repeatConfig['type'], 'future-rule');
      expect(
        () => repo.saveTask(entry.copyWith(title: '不应覆盖')),
        throwsA(isA<TaskValidationException>()),
      );
      expect(repo.readSyncState().lastRevision, 2);
      repo.applyRemotePage([remote('new-rule', version: 3)], 3);
      expect(repo.findById('new-rule')!.repeatConfig, isEmpty);
      expect(repo.readSyncState().lastRevision, 3);
    },
  );
}

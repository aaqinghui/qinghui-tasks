import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  test(
    'large multi-part backup survives reopening without duplicating unchanged text',
    () {
      final folder = Directory.systemTemp.createTempSync('qinghui-history-');
      addTearDown(() => folder.deleteSync(recursive: true));
      final path = '${folder.path}/timeline.sqlite';
      final source = QhDatabase.open(path);
      final repo = TaskRepository(source);
      final note = '你🌱好\n' * 1200;
      var task = repo.createTask(TaskDraft(title: '长文', note: note));
      for (int i = 0; i < 45; i++) {
        task = repo.saveTask(task.copyWith(note: '$note$i'));
      }
      final initial = repo.historyStorage;
      for (int i = 0; i < 50; i++) {
        task = repo.setCompleted(task.id, i.isEven);
      }
      expect(repo.historyStorage, initial);
      final raw = BackupService(
        repo,
      ).exportJson(includeHistory: true, includeHistoryText: true);
      expect((jsonDecode(raw)['history'] as List).length, greaterThan(1));
      source.close();
      final reopened = QhDatabase.open(path);
      addTearDown(reopened.close);
      final restored = QhDatabase.inMemory();
      addTearDown(restored.close);
      final dest = TaskRepository(restored);
      BackupService(dest).importJson(raw);
      for (final r in [TaskRepository(reopened), dest]) {
        final versions = r.activities(
          taskId: task.id,
          kinds: {'note'},
          includeText: true,
          limit: 100,
        );
        expect(versions, hasLength(45));
        expect(versions.last.before, note);
        expect(versions.first.after, '${note}44');
        expect(r.historyStorage, initial);
      }
    },
  );
  late QhDatabase a, b;
  late TaskRepository left, right;
  late String id;
  setUp(() {
    a = QhDatabase.inMemory();
    b = QhDatabase.inMemory();
    left = TaskRepository(a);
    right = TaskRepository(b);
    final t = left.createTask(const TaskDraft(title: '公开标题', note: '旧描述不应泄露'));
    id = t.id;
    left.saveTask(t.copyWith(note: '替换后'));
  });
  tearDown(() {
    a.close();
    b.close();
  });
  test(
    'backup restores project milestones and avoids unrelated same-ID groups',
    () {
      final p = left.createProject(name: '筹划');
      final task = left.createTask(TaskDraft(title: '确认', projectId: p.id));
      left.setCompleted(task.id, true);
      final backup = BackupService(
        left,
      ).exportJson(includeHistory: true, includeHistoryText: true);
      BackupService(right).importJson(backup);
      expect(
        right.activities(projectId: p.id, kinds: {'projectComplete'}),
        hasLength(1),
      );
      expect(
        right
            .activities(
              projectId: p.id,
              kinds: {'projectCreate'},
              includeText: true,
            )
            .single
            .after,
        p.name,
      );
    },
  );
  test('legacy files remain readable; sharing events omits private values', () {
    final legacy = BackupService(left).exportJson(includeHistory: false);
    expect(jsonDecode(legacy)['version'], 1);
    expect(BackupService(right).decode(legacy).tasks.single.note, '替换后');
    final file = BackupService(left).exportJson(includeHistory: true);
    final preview = BackupService(right).decode(file);
    expect(preview.history!.texts, isEmpty);
    expect(jsonEncode(preview.history!.events), isNot(contains('旧描述不应泄露')));
    BackupService(right).importJson(file);
    expect(
      right.activities(taskId: id, includeText: true).first.before,
      isNull,
    );
    expect(right.activities(taskId: id), hasLength(2));
  });
  test('retention is opt-in for each target and independent of text', () {
    const target = 'fixture-space';
    left.allowHistoryPolicy(target, true);
    left.setHistoryRetention(7);
    final batch = left.historyBundle(target: target);
    expect(batch.texts, isEmpty);
    expect(
      left
          .historyBundle(target: 'another-space')
          .events
          .any((e) => e['kind'] == 'retention'),
      isFalse,
    );
    right.mergeHistory(batch, target: target);
    expect(right.historyRetentionDays, 30);
    right.allowHistoryPolicy(target, true);
    right.mergeHistory(batch, target: target);
    expect(right.historyRetentionDays, 7);
    expect(right.activities().any((e) => e.kind == 'retention'), isFalse);
    expect(right.historyTextAllowed(target), isFalse);
  });
  test(
    'authorized backup preserves history, origins, undo, and skips duplicate tasks',
    () {
      final file = BackupService(
        left,
      ).exportJson(includeHistory: true, includeHistoryText: true);
      BackupService(right).importJson(file);
      BackupService(right).importJson(file);
      final log = right.activities(taskId: id, includeText: true);
      expect(log, hasLength(2));
      expect(log.first.before, '旧描述不应泄露');
      expect(
        right.restoreHistory(right.previewHistory(log.first.id)).note,
        '旧描述不应泄露',
      );
    },
  );
  test(
    'same id different task is not adopted and corrupt history is atomic',
    () {
      right.createTask(const TaskDraft(title: '另一个任务'), id: id);
      final file = BackupService(
        left,
      ).exportJson(includeHistory: true, includeHistoryText: true);
      BackupService(right).importJson(file);
      expect(right.activities(taskId: id).single.kind, 'create');
      final data = jsonDecode(file) as Map<String, dynamic>;
      data['history'] = ['damaged'];
      expect(
        () => BackupService(right).importJson(jsonEncode(data)),
        throwsA(isA<BackupException>()),
      );
      expect(right.listActive().single.title, '另一个任务');
    },
  );
  test(
    'history can arrive late, cannot override a redaction or change an event',
    () {
      BackupService(
        right,
      ).importJson(BackupService(left).exportJson(includeHistory: false));
      final saved = left.historyBundle(includeText: true);
      right.mergeHistory(saved);
      right.mergeHistory(saved);
      expect(
        right.activities(taskId: id, includeText: true).first.before,
        '旧描述不应泄露',
      );
      left.cleanHistory(clearText: true);
      right.mergeHistory(left.historyBundle());
      right.mergeHistory(saved);
      expect(
        right.activities(taskId: id, includeText: true).first.before,
        isNull,
      );
      expect(right.activities(taskId: id).first.expired, isTrue);
      expect(right.activities(taskId: id), hasLength(2));
      saved.events.first['source'] = 'assistant';
      expect(() => right.mergeHistory(saved), throwsA(isA<FormatException>()));
    },
  );
}

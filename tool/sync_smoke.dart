import 'dart:convert';
import 'dart:io';

import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln(
      'Usage: dart run tool/sync_smoke.dart <http://127.0.0.1:8080>',
    );
    exitCode = 64;
    return;
  }
  final serverUrl = args.single;
  final client = QinghuiSyncClient();
  final email =
      'flutter-smoke-${DateTime.now().microsecondsSinceEpoch}@example.com';
  const password = 'password-12345';
  final databaseA = QhDatabase.inMemory();
  final databaseB = QhDatabase.inMemory();
  try {
    final deviceA = TaskRepository(databaseA);
    final deviceB = TaskRepository(databaseB);
    final session = await client.login(
      serverUrl: serverUrl,
      email: email,
      password: password,
      deviceId: 'flutter-smoke-a',
      register: true,
    );
    deviceA.configureSync(
      serverUrl: serverUrl,
      workspaceId: session.workspaceId,
    );
    final project = deviceA.createProject(name: 'Flutter 冒烟清单');
    final created = deviceA.createTask(
      TaskDraft(
        title: 'Flutter 同步冒烟任务',
        projectId: project.id,
        dueDate: DateTime(2026, 12, 20),
        repeatKind: TaskRepeatKind.daily,
        labels: ['同步'],
        checklistItems: [TaskChecklistItem(id: 'smoke-check', title: '确认往返')],
      ),
    );
    await _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    final echoed = deviceA.findById(created.id)!;
    if (echoed.dirty || echoed.title != 'Flutter 同步冒烟任务') {
      throw StateError('Device A did not apply its server echo');
    }

    final sessionB = await client.login(
      serverUrl: serverUrl,
      email: email,
      password: password,
      deviceId: 'flutter-smoke-b',
    );
    deviceB.configureSync(
      serverUrl: serverUrl,
      workspaceId: sessionB.workspaceId,
    );
    await _sync(client, deviceB, serverUrl, sessionB, 'flutter-smoke-b');
    final fromA = deviceB.findById(created.id);
    if (fromA == null || fromA.title != 'Flutter 同步冒烟任务') {
      throw StateError('Device B did not see Device A task');
    }
    if (deviceB.listProjects().every((item) => item.id != project.id)) {
      throw StateError('Device B did not see Device A project');
    }
    if (fromA.repeatKind != TaskRepeatKind.daily ||
        fromA.dueDate != DateTime(2026, 12, 20)) {
      throw StateError('Device B did not preserve the recurring rule');
    }

    final fromB = deviceB.createTask(const TaskDraft(title: '第二台设备创建的任务'));
    await _sync(client, deviceB, serverUrl, sessionB, 'flutter-smoke-b');
    await _sync(client, deviceA, serverUrl, session, 'flutter-smoke-a');
    final backOnA = deviceA.findById(fromB.id);
    if (backOnA == null || backOnA.title != '第二台设备创建的任务') {
      throw StateError('Device A did not see Device B task');
    }
    stdout.writeln('HTTP sync round-trip passed: ${created.id}, ${fromB.id}');
  } finally {
    databaseA.close();
    databaseB.close();
  }
}

Future<void> _sync(
  QinghuiSyncClient client,
  TaskRepository repository,
  String serverUrl,
  SyncAuthSession session,
  String deviceId,
) async {
  for (var pageIndex = 0; pageIndex < 50; pageIndex++) {
    final state = repository.readSyncState();
    final page = await client.pull(
      serverUrl: serverUrl,
      token: session.token,
      deviceId: deviceId,
      sinceRevision: state.lastRevision,
    );
    repository.applyRemotePage(page.changes, page.revision);
    if (!page.hasMore) break;
  }
  final pending = repository.pendingMutations();
  final projects = repository.pendingProjectMutations();
  for (final row in projects) {
    final mutationId = row['mutation_id'] as String;
    final payload =
        jsonDecode(row['payload'] as String) as Map<String, dynamic>;
    await client.createProject(
      serverUrl: serverUrl,
      token: session.token,
      deviceId: deviceId,
      baseRevision: repository.readSyncState().lastRevision,
      mutation: {...payload, 'mutationId': mutationId, 'updatedBy': deviceId},
    );
    repository.markProjectMutationsDone([mutationId]);
  }
  if (pending.isNotEmpty) {
    final result = await client.push(
      serverUrl: serverUrl,
      token: session.token,
      deviceId: deviceId,
      baseRevision: repository.readSyncState().lastRevision,
      mutations: pending,
    );
    repository.markMutationsDone([...result.accepted, ...result.duplicates]);
    for (var pageIndex = 0; pageIndex < 50; pageIndex++) {
      final state = repository.readSyncState();
      final page = await client.pull(
        serverUrl: serverUrl,
        token: session.token,
        deviceId: deviceId,
        sinceRevision: state.lastRevision,
      );
      repository.applyRemotePage(page.changes, page.revision);
      if (!page.hasMore) break;
    }
  }
}

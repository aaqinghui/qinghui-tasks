import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

import '../tool/handoff_check.dart' as handoff;

void main() {
  test('reports integrity counts and detects handoff differences', () {
    final directory = Directory.systemTemp.createTempSync('qinghui_handoff_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final source = QhDatabase.inMemory();
    addTearDown(source.close);
    final sourceRepository = TaskRepository(source);
    sourceRepository.createTask(const TaskDraft(title: '交接前任务'));
    final sourceService = BackupService(sourceRepository);
    final beforePath = p.join(directory.path, 'before.json');
    File(beforePath).writeAsStringSync(sourceService.exportJson());

    final backupOutput = StringBuffer();
    final backupError = StringBuffer();
    expect(
      handoff.runHandoffCheck(
        ['backup', beforePath],
        out: backupOutput,
        err: backupError,
      ),
      0,
    );
    expect(backupError.toString(), isEmpty);
    final summary = jsonDecode(backupOutput.toString()) as Map<String, dynamic>;
    expect((summary['tasks'] as Map)['total'], 1);
    expect((summary['integrity'] as Map)['missingProjects'], 0);
    expect((summary['integrity'] as Map)['duplicateTaskIds'], 0);

    final target = QhDatabase.inMemory();
    addTearDown(target.close);
    final targetRepository = TaskRepository(target);
    final targetService = BackupService(targetRepository);
    targetService.importJson(File(beforePath).readAsStringSync());
    targetRepository.createTask(const TaskDraft(title: '交接后新增'));
    final afterPath = p.join(directory.path, 'after.json');
    File(afterPath).writeAsStringSync(targetService.exportJson());

    final sameOutput = StringBuffer();
    expect(
      handoff.runHandoffCheck(
        ['compare', beforePath, beforePath],
        out: sameOutput,
        err: StringBuffer(),
      ),
      0,
    );
    final sameReport =
        jsonDecode(sameOutput.toString()) as Map<String, dynamic>;
    expect(
      (sameReport['differences'] as Map).values.every((value) => value == 0),
      isTrue,
    );

    final changedOutput = StringBuffer();
    expect(
      handoff.runHandoffCheck(
        ['compare', beforePath, afterPath],
        out: changedOutput,
        err: StringBuffer(),
      ),
      2,
    );
    final changedReport =
        jsonDecode(changedOutput.toString()) as Map<String, dynamic>;
    expect((changedReport['differences'] as Map)['TaskAdded'], 1);

    final orphan =
        jsonDecode(File(beforePath).readAsStringSync()) as Map<String, dynamic>;
    ((orphan['tasks'] as List).first as Map<String, dynamic>)['parentId'] =
        'missing-parent';
    final orphanPath = p.join(directory.path, 'orphan.json');
    File(orphanPath).writeAsStringSync(jsonEncode(orphan));
    final orphanOutput = StringBuffer();
    expect(
      handoff.runHandoffCheck(
        ['compare', orphanPath, orphanPath],
        out: orphanOutput,
        err: StringBuffer(),
      ),
      2,
    );
    final orphanReport =
        jsonDecode(orphanOutput.toString()) as Map<String, dynamic>;
    expect(
      ((orphanReport['before'] as Map)['integrity'] as Map)['orphanParents'],
      1,
    );
  });

  test('returns stable exit codes for usage and corrupt backups', () {
    expect(
      handoff.runHandoffCheck(
        const [],
        out: StringBuffer(),
        err: StringBuffer(),
      ),
      64,
    );
    final directory = Directory.systemTemp.createTempSync('qinghui_handoff_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final corrupt = p.join(directory.path, 'corrupt.json');
    File(corrupt).writeAsStringSync('{not-json');
    final error = StringBuffer();
    expect(
      handoff.runHandoffCheck(
        ['backup', corrupt],
        out: StringBuffer(),
        err: error,
      ),
      65,
    );
    expect(error.toString(), contains('备份校验失败'));
  });

  test('detects completion-time differences and rejects invalid dates', () {
    final directory = Directory.systemTemp.createTempSync('qinghui_handoff_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final task = repository.createTask(const TaskDraft(title: '已验证任务'));
    repository.setCompleted(task.id, true);
    final beforePath = p.join(directory.path, 'before.json');
    File(beforePath).writeAsStringSync(BackupService(repository).exportJson());

    final edited =
        jsonDecode(File(beforePath).readAsStringSync()) as Map<String, dynamic>;
    final editedTask = (edited['tasks'] as List).single as Map<String, dynamic>;
    editedTask['completedAt'] = '2024-01-02T03:04:05.000Z';
    final editedPath = p.join(directory.path, 'edited.json');
    File(editedPath).writeAsStringSync(jsonEncode(edited));
    final output = StringBuffer();
    expect(
      handoff.runHandoffCheck(
        ['compare', beforePath, editedPath],
        out: output,
        err: StringBuffer(),
      ),
      2,
    );
    final report = jsonDecode(output.toString()) as Map<String, dynamic>;
    expect((report['differences'] as Map)['TaskChanged'], 1);

    editedTask['dueDate'] = '2026-02-30';
    final invalidPath = p.join(directory.path, 'invalid.json');
    File(invalidPath).writeAsStringSync(jsonEncode(edited));
    final error = StringBuffer();
    expect(
      handoff.runHandoffCheck(
        ['compare', beforePath, invalidPath],
        out: StringBuffer(),
        err: error,
      ),
      65,
    );
    expect(error.toString(), contains('备份校验失败'));
  });
}

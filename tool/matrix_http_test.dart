// Paired with TestMatrixFlutterRoundTrip. A temporary authenticated server
// owns all fixture data. Verify both directions by classifying a real task
// after reopening the two device databases.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/qinghui_sync_client.dart';
import 'package:qinghui_tasks/data/sync/matrix_exchange.dart';
import 'package:qinghui_tasks/domain/services/matrix.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

void main() {
  test('私人矩阵跨两库双向回读和实际任务去向', () async {
    const url = String.fromEnvironment('QH_MATRIX_TEST_SERVER');
    expect(Uri.parse(url).host, '127.0.0.1');
    final client = QinghuiSyncClient();
    final login = await client.login(
      serverUrl: url,
      email: 'test@example.com',
      password: 'secret123',
      deviceId: 'matrix-fixture',
    );
    final token = login.token;
    final identity = await client.identify(
      serverUrl: url,
      token: token,
      deviceId: 'matrix-fixture',
    );
    client.bindIdentity(token, identity);
    final meta = await client.fetchMetadata(
      serverUrl: url,
      token: token,
      deviceId: 'matrix-fixture',
    );
    expect(meta.capabilities, contains('matrix-rules-v1'));
    final dir = Directory.systemTemp.createTempSync('qh_matrix_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final day = DateTime(2026, 12, 29);
    Future<void> run(
      String id, {
      String? set,
      required int expected,
      bool conflict = false,
      bool resolve = false,
    }) async {
      final db = QhDatabase.open('${dir.path}/$id.db');
      try {
        final r = TaskRepository(db);
        final l = r.ledger;
        if (!l.active) {
          l.complete(
            l.begin('http', 'fixture', previous: l.lease, revision: l.revision),
          );
          r.createTask(TaskDraft(title: '合同', deadlineDate: day));
        }
        if (set != null) {
          r.matrix.save(
            MatrixRules.empty.activate(set),
            expected: r.matrix.read().revision,
          );
        }
        final x = MatrixExchange(r.matrix, l.lease);
        final outcome = await x.http(
          (data) => client.matrixRequest(
            serverUrl: url,
            token: token,
            deviceId: 'matrix-fixture',
            body: data,
          ),
          choose: !x.enabled || resolve
              ? (v) async => v.local ?? v.remote.first
              : null,
        );
        expect(outcome.conflicts, conflict ? 1 : 0);
        expect(
          MatrixEvaluator(
            r.matrix.read().rules.active,
            MatrixCatalog(),
            day,
          ).decide(r.listActive().single).quadrant.index,
          expected,
        );
      } finally {
        db.close();
      }
    }

    await run('a', set: MatrixRules.deadlineId, expected: 2);
    await run('b', expected: 2);
    await run('b', set: MatrixRules.classicId, expected: 3);
    await run('a', expected: 3);
    await run('a', set: MatrixRules.priorityId, expected: 3);
    await run('b', set: MatrixRules.deadlineId, expected: 2, conflict: true);
    await run('b', expected: 2, resolve: true);
    await run('a', expected: 2);
    await run('a', expected: 2);
  });
}

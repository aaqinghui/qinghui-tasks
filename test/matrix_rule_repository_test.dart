import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/services/matrix.dart';

void main() {
  late QhDatabase db;
  late TaskRepository repo;
  setUp(() {
    db = QhDatabase.inMemory();
    repo = TaskRepository(db);
  });
  tearDown(() => db.close());
  test('首次未发送撤销不创建空文档，过期、异参及事务失败不覆盖本机', () {
    final store = repo.matrix;
    final next = MatrixRules.empty.activate(MatrixRules.deadlineId);
    expect(store.save(next, expected: 0, commandId: 'x'), 1);
    expect(store.save(next, expected: 0, commandId: 'x'), 1);
    expect(
      () => store.save(MatrixRules.empty, expected: 0, commandId: 'x'),
      throwsFormatException,
    );
    expect(
      () => store.save(MatrixRules.empty, expected: 0),
      throwsFormatException,
    );
    expect(store.undo(1), 2);
    expect(store.read().exists, isFalse);
    expect(store.read().mutation, isNull);
    expect(
      () => repo.runInTransaction(() {
        store.save(next, expected: 2);
        throw StateError('rollback');
      }),
      throwsStateError,
    );
    expect(store.read().revision, 2);
    expect(store.save(next, expected: 2), 3);
    store.markExposed();
    store.undo(3);
    expect(store.read().exists, isTrue);
    expect(store.read().mutation, isNotNull);
  });
  test('远端更新保留前像并拒绝过期撤销，本地损坏只读回退', () {
    final store = repo.matrix;
    store.save(MatrixRules.empty.activate(MatrixRules.priorityId), expected: 0);
    store.save(
      MatrixRules.empty.activate(MatrixRules.deadlineId),
      expected: 1,
      remote: true,
    );
    expect(() => store.undo(1), throwsFormatException);
    db.raw.execute("UPDATE matrix_rule_sets SET document='bad'");
    expect(store.read().readOnly, isTrue);
    expect(store.read().rules.activeId, MatrixRules.deadlineId);
    expect(
      () => store.save(MatrixRules.empty, expected: 2),
      throwsFormatException,
    );
  });
  test('矩阵独立数据表在新库就绪，不自动创建或上传默认数据', () {
    expect(
      db.raw.select(
        "SELECT name FROM sqlite_master WHERE name='matrix_rule_sets'",
      ),
      hasLength(1),
    );
    expect(db.raw.select('SELECT * FROM matrix_rule_sets'), isEmpty);
  });
}

// Private rules must be compared explicitly before their first transfer.
// Use independent SQLite databases and simulate two authorized writers;
// deterministic transports also expose lost acknowledgements and stale reads.
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/matrix_exchange.dart';
import 'package:qinghui_tasks/domain/services/matrix.dart';

class _Files implements MatrixFiles {
  final rows = <String, String>{};
  int reads = 0, writes = 0;
  bool lost = false, failBeforeWrite = false;
  MapEntry<String, String>? delayed;
  @override
  Future<List<String>> list() async {
    reads++;
    return rows.keys.toList();
  }

  @override
  Future<String?> read(String writer) async => rows[writer];
  @override
  Future<void> put(String id, String data) async {
    writes++;
    if (failBeforeWrite) {
      delayed = MapEntry(id, data);
      throw const FormatException('delayed');
    }
    rows[id] = data;
    if (lost) throw const FormatException('lost');
  }
}

void main() {
  TaskRepository setup(String channel) {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final r = TaskRepository(db);
    final s = r.ledger;
    final lease = s.begin(
      channel,
      'source',
      previous: s.lease,
      revision: s.revision,
    );
    s.complete(lease);
    return r;
  }

  Future<MatrixRules?> select(MatrixReview r) async =>
      r.local ?? r.remote.firstOrNull ?? MatrixRules.empty;
  test('相同绑定已在远端存在时，首存撤销也应补偿，不让旧方案重现', () async {
    final files = _Files(), a = setup('s3'), b = setup('s3');
    final same = MatrixRules.empty.activate(MatrixRules.deadlineId);
    for (final device in [a, b]) {
      device.matrix.save(same, expected: 0);
      await MatrixExchange(
        device.matrix,
        device.ledger.lease,
      ).files(files, choose: select);
    }
    b.matrix.undo(1);
    await MatrixExchange(b.matrix, b.ledger.lease).files(files);
    await MatrixExchange(a.matrix, a.ledger.lease).files(files);
    expect(a.matrix.read().rules.activeId, MatrixRules.classicId);
  });
  test('撤销授权后迟到的比较不落库，未知槽不覆盖本机', () async {
    final files = _Files(), a = setup('s3'), b = setup('s3');
    a.matrix.save(
      MatrixRules.empty.activate(MatrixRules.priorityId),
      expected: 0,
    );
    await MatrixExchange(a.matrix, a.ledger.lease).files(files, choose: select);
    await expectLater(
      MatrixExchange(b.matrix, b.ledger.lease).files(
        files,
        choose: (v) async {
          MatrixExchange.revoke(b.ledger, b.ledger.lease.source);
          return v.remote.single;
        },
      ),
      throwsException,
    );
    expect(b.matrix.read().revision, 0);
    files.rows.updateAll(
      (_, v) => v.replaceFirst('"source":"source"', '"source":"other"'),
    );
    await expectLater(
      MatrixExchange(b.matrix, b.ledger.lease).files(files, choose: select),
      throwsException,
    );
    expect(b.matrix.read().revision, 0);
  });
  test('第三库先看见两个相同离线方案，再分别删除不会合成幽灵版本', () async {
    final files = _Files(),
        seed = setup('s3'),
        a = setup('s3'),
        b = setup('s3'),
        c = setup('s3');
    Future<MatrixSyncResult> round(TaskRepository r, _Files f) async {
      final x = MatrixExchange(r.matrix, r.ledger.lease);
      return x.files(f, choose: x.enabled ? null : select);
    }

    seed.matrix.save(
      MatrixRules.empty.activate(MatrixRules.priorityId),
      expected: 0,
    );
    await round(seed, files);
    await round(a, files);
    await round(b, files);
    final other = _Files()..rows.addAll(files.rows);
    final profile = MatrixRules.copyProfile(MatrixRules.classic, '并行方案');
    final x = MatrixRules.empty.upsert(profile, activate: true);
    a.matrix.save(x, expected: 1);
    b.matrix.save(x, expected: 1);
    await round(a, files);
    await round(b, other);
    final combined = _Files()
      ..rows.addAll(files.rows)
      ..rows.addAll(other.rows);
    await round(c, combined);
    expect(c.matrix.read().rules.profiles, hasLength(1));
    a.matrix.save(x.remove(profile['id']), expected: 2);
    b.matrix.save(x.remove(profile['id']), expected: 2);
    await round(a, files);
    await round(b, other);
    combined.rows
      ..clear()
      ..addAll(other.rows)
      ..addAll(files.rows);
    expect((await round(c, combined)).conflicts, 0);
    expect(c.matrix.read().rules.profiles, isEmpty);
    expect(combined.writes, 0);
  });
  test('HTTP 重新授权选远端不能重放未送达的本机请求', () async {
    final r = setup('http');
    final deadline = MatrixRules.empty.activate(MatrixRules.deadlineId);
    RuleJson remote = {'version': 1, 'document': deadline.json};
    final sent = <String>[];
    var fail = true;
    Future<RuleJson> request(RuleJson? data) async {
      if (data != null) {
        sent.add(data['document']['activeId']);
        if (fail) throw const FormatException('lost');
        remote = {
          'version': remote['version'] + 1,
          'document': data['document'],
        };
      }
      return remote;
    }

    MatrixExchange open() => MatrixExchange(r.matrix, r.ledger.lease);
    await open().http(request, choose: select);
    r.matrix.save(MatrixRules.empty, expected: 1);
    await expectLater(open().http(request), throwsException);
    MatrixExchange.revoke(r.ledger, 'source');
    fail = false;
    sent.clear();
    await open().http(request, choose: (v) async => v.remote.single);
    expect(sent, isNot(contains(MatrixRules.classicId)));
    expect(r.matrix.read().rules.activeId, MatrixRules.deadlineId);
    expect(remote['document']['activeId'], MatrixRules.deadlineId);
  });
  for (final revoke in [true, false]) {
    test('文件待确认选择远端，旧请求迟到也不会覆盖选择 revoke=$revoke', () async {
      final r = setup('webdav'), f = _Files();
      final remote = MatrixRules.empty.activate(MatrixRules.deadlineId);
      MatrixExchange open() => MatrixExchange(r.matrix, r.ledger.lease);
      r.matrix.save(remote, expected: 0);
      await open().files(f, choose: select);
      r.matrix.save(MatrixRules.empty, expected: 1);
      f.failBeforeWrite = true;
      await expectLater(open().files(f), throwsException);
      if (revoke) MatrixExchange.revoke(r.ledger, 'source');
      f.failBeforeWrite = false;
      int asked = 0;
      await open().files(
        f,
        choose: (v) async {
          asked++;
          return v.remote.single;
        },
      );
      expect(asked, 1);
      expect(r.matrix.read().rules.activeId, MatrixRules.deadlineId);
      expect(f.rows.length, 2);
      f.rows.addEntries([f.delayed!]);
      expect((await open().files(f)).conflicts, 0);
      expect(r.matrix.read().rules.activeId, MatrixRules.deadlineId);
    });
  }
  test('撤权后新写入使用新的设备槽', () async {
    final r = setup('s3'), f = _Files();
    r.matrix.save(
      MatrixRules.empty.activate(MatrixRules.deadlineId),
      expected: 0,
    );
    await MatrixExchange(r.matrix, r.ledger.lease).files(f, choose: select);
    final key = f.rows.keys.single;
    MatrixExchange.revoke(r.ledger, 'source');
    r.matrix.save(MatrixRules.empty, expected: 1);
    await MatrixExchange(r.matrix, r.ledger.lease).files(f, choose: select);
    expect(f.rows.length, 2);
    expect(f.rows.keys, contains(key));
  });
  test('损坏的矩阵组记录独立错误，不终止同轮其他组', () async {
    final files = _Files(), r = setup('s3');
    final x = MatrixExchange(r.matrix, r.ledger.lease);
    r.matrix.save(
      MatrixRules.empty.activate(MatrixRules.priorityId),
      expected: 0,
    );
    await x.files(files, choose: select);
    final valid = files.rows.values.single;
    files.rows.updateAll((_, _) => 'bad');
    await x.background(() => x.files(files));
    expect(x.error, isNotNull);
    expect(r.ledger.active, isTrue);
    expect(files.writes, 1);
    files.rows.updateAll((_, _) => valid);
    await x.background(() => x.files(files));
    expect(x.error, isNull);
    r.ledger.pause();
    await expectLater(x.background(() => x.files(files)), throwsException);
  });
  for (final channel in ['s3', 'webdav']) {
    test('$channel 授权前不读，取消无写，双向重开、离线冲突保留本机', () async {
      final files = _Files(), a = setup(channel), b = setup(channel);
      Future<MatrixSyncResult> sync(TaskRepository r, [MatrixChoice? choose]) =>
          MatrixExchange(r.matrix, r.ledger.lease).files(files, choose: choose);
      final deadline = MatrixRules.empty.activate(MatrixRules.deadlineId);
      a.matrix.save(deadline, expected: 0);
      await sync(a);
      expect(files.reads, 0);
      await sync(a, (_) async => null);
      expect(files.writes, 0);
      await sync(a, select);
      expect(files.writes, 1);
      await sync(b, select);
      expect(b.matrix.read().rules.activeId, MatrixRules.deadlineId);
      b.matrix.save(
        MatrixRules.empty.activate(MatrixRules.priorityId),
        expected: 1,
      );
      await sync(b);
      await sync(a);
      expect(a.matrix.read().rules.activeId, MatrixRules.priorityId);
      a.matrix.save(MatrixRules.empty, expected: a.matrix.read().revision);
      b.matrix.save(deadline, expected: b.matrix.read().revision);
      await sync(b);
      expect((await sync(a)).conflicts, 1);
      expect(a.matrix.read().rules.activeId, MatrixRules.classicId);
      await sync(a, select);
      await sync(b);
      expect(b.matrix.read().rules.activeId, MatrixRules.classicId);
      final n = files.writes;
      await sync(a);
      await sync(b);
      expect(files.writes, n);
    });
  }
  test('比较期间改规则使授权失效，丢回执后重读不重复发', () async {
    final f = _Files(), r = setup('s3');
    final x = MatrixExchange(r.matrix, r.ledger.lease);
    await expectLater(
      x.files(
        f,
        choose: (v) async {
          r.matrix.save(
            MatrixRules.empty.activate(MatrixRules.priorityId),
            expected: 0,
          );
          return MatrixRules.empty;
        },
      ),
      throwsA(isA<Exception>()),
    );
    expect(f.writes, 0);
    f.lost = true;
    await expectLater(
      MatrixExchange(r.matrix, r.ledger.lease).files(f, choose: select),
      throwsA(isA<Exception>()),
    );
    expect(() => r.ledger.checkSwitch('http', 'elsewhere'), throwsException);
    f.lost = false;
    await MatrixExchange(r.matrix, r.ledger.lease).files(f);
    expect(f.writes, 1);
  });
}

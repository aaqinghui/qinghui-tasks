// Exercise the production signing adapter, not only an in-memory replica.
// Keep the HTTP bucket separate from each SQLite device and inject failures
// before and after visibility. No public network or account is involved.
import 'dart:convert';
import 'dart:io';
import 'package:qinghui_tasks/domain/services/matrix.dart';
import 'package:qinghui_tasks/data/repositories/navigation_repository.dart';
import 'package:qinghui_tasks/domain/models/main_navigation.dart';
import 'package:qinghui_tasks/data/sync/habit_exchange.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';

import 'package:qinghui_tasks/data/repositories/nickname_repository.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/application/s3_controller.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/features/settings/s3_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/transfer/task_csv.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

final _config = S3Config(
  endpoint: 's3.example.org',
  region: 'us-east-1',
  bucket: 'private',
  key: 'plan.json',
  style: S3Style.virtual,
);

class _Cloud {
  final objects = <String, String>{};
  final puts = <String>[], reads = <String>[];
  void Function(String)? onPut;
  int deletes = 0;
  bool throttle = false;
  int sent = 0;
  http.Client open() => MockClient((r) async {
    sent++;
    if (throttle) {
      return http.Response('', 429, headers: {'retry-after': '600'});
    }
    final key = r.url.pathSegments.join('/');
    if (r.url.queryParameters['list-type'] == '2') {
      final prefix = r.url.queryParameters['prefix']!;
      final names = objects.keys
          .where((k) => k.startsWith(prefix))
          .map((k) => '<Contents><Key>$k</Key></Contents>')
          .join();
      return http.Response(
        '<ListBucketResult>$names<IsTruncated>false</IsTruncated></ListBucketResult>',
        200,
      );
    }
    if (r.method == 'GET') {
      reads.add(key);
      return http.Response.bytes(
        utf8.encode(objects[key] ?? ''),
        objects.containsKey(key) ? 200 : 404,
      );
    }
    if (r.method == 'PUT') {
      puts.add(key);
      objects[key] = utf8.decode(r.bodyBytes);
      onPut?.call(key);
      return http.Response('', 200);
    }
    if (r.method == 'DELETE') deletes++;
    return http.Response('', 403);
  });
  Iterable<String> get publications => puts.where((k) => k.contains('/tips/'));
  List<String> get data => [
    for (final k in puts)
      if (k.contains('/parts/')) utf8.decode(base64Decode(objects[k]!)),
  ];
}

class _Phone {
  _Phone(this.file, this.cloud) {
    open();
  }
  final String file;
  final _Cloud cloud;
  final secure = MemoryAgentCredentialStore();
  late QhDatabase db;
  late S3Service sync;
  TaskRepository get repo => sync.repo;
  void open() {
    db = QhDatabase.open(file);
    sync = S3Service(
      TaskRepository(db),
      secure,
      factory: (c, a, s) => S3Wire(c, a, s, client: cloud.open()),
    );
  }

  Future<void> restart() async {
    db.close();
    open();
    await sync.load();
    repo.cleanHistory(afterRestart: true);
  }

  Future<S3Result?> join({bool accept = true, String secret = 'fixture'}) =>
      sync.saveAndSync(
        _config,
        'fixture',
        secret,
        incremental: true,
        confirm: (_) async => accept,
      );
  void rename(String id, String title) =>
      repo.saveTask(repo.findById(id)!.copyWith(title: title));
  String add(String title) => repo.createTask(TaskDraft(title: title)).id;
  String? title(String id) => repo.findById(id)?.title;
}

void main() {
  late _Cloud cloud;
  late _Phone a, b;
  setUp(() async {
    final tmp = await Directory.systemTemp.createTemp('qh-delta-s3-');
    cloud = _Cloud();
    a = _Phone('${tmp.path}/a', cloud);
    b = _Phone('${tmp.path}/b', cloud);
    addTearDown(() {
      a.db.close();
      b.db.close();
      tmp.deleteSync(recursive: true);
    });
  });
  test('delta preferences independent navigation and nickname', () async {
    await a.join();
    await b.join();
    final initial = NavigationLayout(MainTab.defaults, BottomMode.scroll);
    final first = NavigationRepository(a.db)
      ..initialize(initial)
      ..authorize(true);
    final second = NavigationRepository(b.db)
      ..initialize(initial)
      ..authorize(true);
    await a.sync.sync();
    await b.sync.sync();
    first.save(
      NavigationLayout(MainTab.defaults.reversed.toList(), BottomMode.more),
    );
    final names = NicknameRepository(a.repo)..edit('合成昵称');
    await a.sync.sync();
    await b.sync.sync();
    expect(second.current!.toJson(), first.current!.toJson());
    expect(NicknameRepository(b.repo).value, isNull);
    names.grant(first.target, true);
    NicknameRepository(b.repo).grant(second.target, true);
    await a.sync.sync();
    await b.sync.sync();
    expect(NicknameRepository(b.repo).value, '合成昵称');
    second.authorize(false);
    first.save(initial);
    names.edit('再改昵称');
    await a.sync.sync();
    await b.sync.sync();
    expect(second.current!.mode, BottomMode.more);
    expect(NicknameRepository(b.repo).value, '再改昵称');
  });
  test(
    'delta preferences habit records can travel between separate grants',
    () async {
      await a.join();
      await b.join();
      for (final d in [a, b]) {
        HabitExchange.authorize(
          d.repo.habits,
          d.sync.config!.source,
          'core',
          true,
        );
      }
      final id = a.repo.habits.create(const HabitDraft(name: '合成习惯'));
      await a.sync.sync();
      await b.sync.sync();
      expect(b.repo.habits.one(id).habit.name, '合成习惯');
    },
  );
  test(
    'delta matrix v22 queue survives migration, rollback and two-way edits',
    () async {
      await a.join();
      await b.join();
      final id = a.add('待发');
      a.db.raw.execute('DROP TABLE matrix_rule_commands');
      a.db.raw.execute('DROP TABLE matrix_rule_sets');
      a.db.raw.execute('PRAGMA user_version=22');
      await a.restart();
      expect(a.db.userVersion, QhDatabase.schemaVersion);
      expect(a.sync.queued, isTrue);
      expect(
        () => a.repo.runInTransaction(() {
          a.repo.matrix.save(
            MatrixRules.empty.activate(MatrixRules.priorityId),
            expected: 0,
          );
          a.rename(id, '回滚');
          throw StateError('rollback');
        }),
        throwsStateError,
      );
      expect(a.title(id), '待发');
      expect(a.repo.matrix.read().exists, isFalse);
      a.repo.matrix.save(
        MatrixRules.empty.activate(MatrixRules.deadlineId),
        expected: 0,
      );
      await a.sync.compareMatrix(a.sync.ledger.lease, (r) async => r.local!);
      await a.sync.sync();
      await b.sync.sync();
      expect(b.title(id), '待发');
      expect(b.repo.matrix.read().exists, isFalse);
      await b.sync.compareMatrix(
        b.sync.ledger.lease,
        (r) async => r.remote.single,
      );
      expect(b.repo.matrix.read().rules.activeId, MatrixRules.deadlineId);
      b.repo.matrix.save(
        MatrixRules.empty.activate(MatrixRules.priorityId),
        expected: b.repo.matrix.read().revision,
      );
      await b.sync.sync();
      await a.sync.sync();
      await a.restart();
      expect(a.repo.matrix.read().rules.activeId, MatrixRules.priorityId);
    },
  );
  test('delta nickname S3 shares a space, never the local grant', () async {
    final id = a.add('first');
    await a.join();
    await b.join();
    expect(a.sync.config!.source, isNot(b.sync.config!.source));
    final names = NicknameRepository(a.repo);
    names.edit('霜降');
    names.grant(a.sync.config!.source, true);
    await a.sync.syncNickname(a.repo.ledger.lease);
    final stored = cloud.objects.entries
        .singleWhere((e) => e.key.contains('/profile/'))
        .value;
    expect(stored, isNot(contains(a.sync.config!.source)));
    NicknameRepository(b.repo).grant(b.sync.config!.source, true);
    await b.sync.sync();
    expect(NicknameRepository(b.repo).value, '霜降');
    b.rename(id, 'second');
    NicknameRepository(b.repo).edit('冬至');
    await b.sync.sync();
    await a.restart();
    await a.sync.sync();
    expect(NicknameRepository(a.repo).value, '冬至');
    expect(a.title(id), 'second');
  });
  test(
    'empty preview is read-only, partial permissions cannot migrate an old slot',
    () async {
      a.add('draft');
      expect(await a.join(accept: false), isNull);
      expect(cloud.puts, isEmpty);
      cloud.objects[_config.key] = 'old';
      await expectLater(a.join(), throwsA(isA<S3Error>()));
      expect(cloud.puts, isEmpty);
      expect(a.sync.config, isNull);
    },
  );
  test(
    'signed S3 only sends changed entities, no echo, reverse edit survives restart',
    () async {
      final id = a.add('alpha');
      a.add('unrelated-body');
      await a.join();
      cloud.puts.clear();
      await b.join();
      expect(b.title(id), 'alpha');
      expect(cloud.puts, isEmpty);
      a.rename(id, 'beta');
      expect(a.sync.queued, isTrue);
      await a.restart();
      expect(a.sync.queued, isTrue);
      await a.sync.sync();
      expect(a.sync.queued, isFalse);
      expect(cloud.data.single, contains('beta'));
      expect(cloud.data.single, isNot(contains('unrelated-body')));
      expect(
        cloud.puts.fold<int>(
          0,
          (n, k) => n + utf8.encode(cloud.objects[k]!).length,
        ),
        lessThan(32768),
      );
      cloud.puts.clear();
      await b.sync.sync();
      expect(cloud.puts, isEmpty);
      expect(b.title(id), 'beta');
      b.rename(id, 'gamma');
      await b.sync.sync();
      cloud.puts.clear();
      await a.sync.sync();
      await a.restart();
      expect(a.title(id), 'gamma');
      expect(cloud.puts, isEmpty);
      cloud.reads.clear();
      final source = a.sync.config!.source;
      final sequence = jsonDecode(a.repo.readS3State(source)!)['sequence'];
      await a.sync.sync();
      expect(
        jsonDecode(a.repo.readS3State(source)!)['sequence'],
        sequence,
        reason:
            'an unchanged automatic round must not reconstruct and merge the entire library',
      );
      expect(cloud.reads.where((k) => k.contains('/parts/')), isEmpty);
      expect(cloud.puts, isEmpty);
    },
  );
  test(
    'lost tip response followed by another edit only confirms the first flight',
    () async {
      final id = a.add('alpha');
      await a.join();
      await b.join();
      a.rename(id, 'beta');
      cloud.puts.clear();
      cloud.onPut = (k) {
        if (k.contains('/tips/')) {
          cloud.onPut = null;
          a.rename(id, 'gamma');
          throw const SocketException('lost reply');
        }
      };
      await expectLater(a.sync.sync(), throwsA(anything));
      expect(a.sync.pending, isTrue);
      await b.sync.sync();
      expect(b.title(id), 'beta');
      await a.restart();
      await a.sync.sync();
      expect(cloud.publications, hasLength(2));
      expect(a.sync.pending, isFalse);
      expect(a.sync.queued, isFalse);
      await b.sync.sync();
      expect(b.title(id), 'gamma');
    },
  );
  test(
    'batch with one concurrent branch stays atomic across restart',
    () async {
      final ids = List.generate(10, (i) => a.add('before$i'));
      await a.join();
      await b.join();
      b.rename(ids.first, 'local');
      a.repo.runInTransaction(() {
        for (final id in ids) {
          a.rename(id, 'remote');
        }
      });
      await a.sync.sync();
      await b.sync.sync();
      expect(b.sync.conflicts, hasLength(1));
      await b.restart();
      expect(b.title(ids.last), 'before9');
      final conflict = b.sync.conflicts.single;
      await b.sync.resolve(conflict, conflict.others.single);
      await b.restart();
      expect(
        ids.map(b.title),
        everyElement('remote'),
        reason: 'offline recovery must not show only one of ten edits',
      );
      await b.sync.sync();
      expect(ids.map(b.title), everyElement('remote'));
    },
  );
  test(
    'two choices in a group never expose a partial batch or stale edit',
    () async {
      final ids = List.generate(3, (i) => a.add('base$i'));
      await a.join();
      await b.join();
      b.rename(ids[0], 'mine0');
      b.rename(ids[1], 'mine1');
      a.repo.runInTransaction(() {
        for (final id in ids) {
          a.rename(id, 'remote');
        }
      });
      await a.sync.sync();
      await b.sync.sync();
      expect(b.sync.conflicts, hasLength(2));
      final first = b.sync.conflicts.first;
      await b.sync.resolve(first, first.others.single);
      await b.restart();
      expect(ids.map(b.title), ['mine0', 'mine1', 'base2']);
      final last = b.sync.conflicts.single;
      await b.sync.resolve(last, last.others.single);
      await b.restart();
      expect(ids.map(b.title), everyElement('remote'));
      expect(b.sync.conflicts, isEmpty);
    },
  );
  test(
    'disappearing secondary stream cannot be taken for an empty device',
    () async {
      a.add('a');
      await a.join();
      await b.join();
      b.add('b');
      await b.sync.sync();
      cloud.objects.remove(cloud.publications.last);
      final c = _Phone('${a.file}-fresh', cloud);
      addTearDown(c.db.close);
      await expectLater(c.join(), throwsA(isA<S3Error>()));
      expect(c.repo.listActive(), isEmpty);
    },
  );
  test('restart during undo window keeps the exact purge guard', () async {
    final id = a.add('retain');
    await a.join();
    a.repo.moveToTrash(id);
    final rows = a.repo.purgeTasksFromTrash([id]);
    await a.restart();
    expect(a.repo.heldPurges, contains(id));
    a.repo.restorePurgedTasks(rows);
    expect(a.repo.findById(id)!.purged, isFalse);
    await a.sync.sync();
    await b.join();
    expect(b.repo.listTrash().single.id, id);
  });
  test('a clear publishes a minimal terminal, not the old task text', () async {
    final id = a.add('secret-title');
    await a.join();
    await b.join();
    b.repo.moveToTrash(id);
    b.repo.purgeFromTrash(id);
    cloud.puts.clear();
    await b.sync.sync();
    expect(cloud.data.join(), isNot(contains('secret-title')));
    expect(cloud.data.join(), contains('purgedAt'));
    await a.sync.sync();
    await a.restart();
    expect(a.repo.findById(id)!.purged, isTrue);
    cloud.puts.clear();
    await a.sync.sync();
    expect(cloud.puts, isEmpty);
  });
  test(
    'purge deadline holds only that task and permits unrelated changes',
    () async {
      final id = a.add('pending'), other = a.add('edit me');
      await a.join();
      await b.join();
      a.repo.moveToTrash(id);
      final undo = a.repo.purgeTasksFromTrash([id]);
      a.rename(other, 'ready');
      await a.sync.sync();
      await b.sync.sync();
      expect(b.title(other), 'ready');
      expect(b.repo.findById(id)!.purged, isFalse);
      expect(a.sync.queued, isTrue);
      a.repo.restorePurgedTasks(undo);
      await a.sync.sync();
      await b.sync.sync();
      expect(b.repo.listTrash().single.id, id);
    },
  );
  test('transfer undo is acknowledged by frozen request, not target', () async {
    await a.join();
    final store = TransferStore(a.db);
    String add(String title) {
      final csv = 'title\n$title';
      return store.commit(store.preview(TaskCsv.parse(csv), csv)).id;
    }

    final one = add('one'), two = add('two');
    await a.sync.sync();
    store.undo(one);
    cloud.onPut = (k) {
      if (k.contains('/tips/')) {
        cloud.onPut = null;
        store.undo(two);
      }
    };
    await a.sync.sync();
    expect(store.undoSummary(one).pending, 0);
    expect(store.undoSummary(two).pending, 1);
    await a.sync.sync();
    expect(store.undoSummary(two).pending, 0);
  });
  test('S3 rate limit survives restart and manual retry', () async {
    a.add('first');
    await a.join();
    cloud.throttle = true;
    await expectLater(a.sync.sync(), throwsA(isA<S3Error>()));
    final sent = cloud.sent;
    cloud.throttle = false;
    await a.restart();
    await expectLater(a.sync.sync(), throwsA(isA<S3Error>()));
    expect(cloud.sent, sent);
  });
  testWidgets(
    'S3 renewal clears the two fields and re-enables automatic sync',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final secure = MemoryAgentCredentialStore();
      final service = S3Service(
        TaskRepository(db),
        secure,
        factory: (c, a, s) => S3Wire(c, a, s, client: cloud.open()),
      );
      await service.saveAndSync(
        _config,
        'fixture',
        'fixture',
        incremental: true,
        confirm: (_) async => true,
      );
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            qhDatabaseProvider.overrideWithValue(db),
            agentCredentialStoreProvider.overrideWithValue(secure),
            s3ServiceProvider.overrideWithValue(service),
          ],
          child: MaterialApp(theme: QhTheme.dark(), home: const S3Page()),
        ),
      );
      await tester.pumpAndSettle();
      Finder field(String name) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == name,
      );
      Future<void> tap(String title) async {
        final f = find.text(title).last;
        await tester.ensureVisible(f);
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(f);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        if (title != '保存并同步') await tester.pumpAndSettle();
      }

      await tap('编辑配置');
      for (final label in ['Access Key ID', 'Secret Access Key']) {
        await tester.ensureVisible(field(label));
        await tester.enterText(field(label), 'replacement');
        await tester.pumpAndSettle();
      }
      await tap('保存并同步');
      await tap('取消');
      expect(
        tester.widget<TextField>(field('Secret Access Key')).controller!.text,
        'replacement',
      );
      await tap('保存并同步');
      await tap('切换并同步');
      expect(find.byType(TextField), findsNothing);
      await tap('编辑配置');
      for (final label in ['Access Key ID', 'Secret Access Key']) {
        expect(
          tester.widget<TextField>(field(label)).controller!.text,
          isEmpty,
        );
      }
      expect(
        tester.widget<TextField>(field('Secret Access Key')).obscureText,
        isTrue,
      );
      await tap('前台自动同步');
      expect(service.automatic, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  test('rotate expired credentials with an unpublished local edit', () async {
    final id = a.add('v1');
    await a.join();
    await b.join();
    final old = a.sync.config!.source;
    a.repo.allowHistoryText(old, true);
    a.rename(id, 'v2');
    expect(await a.join(accept: false, secret: 'replacement'), isNull);
    expect(a.sync.config!.source, old);
    expect(a.sync.queued, isTrue);
    await a.join(secret: 'replacement');
    expect(a.sync.config!.source, isNot(old));
    expect(a.repo.historyTextAllowed(a.sync.config!.source), isFalse);
    await b.restart();
    await b.sync.sync();
    expect(b.title(id), 'v2');
  });
  test(
    'replacement credentials can verify a previously accepted tip without replay',
    () async {
      final id = a.add('initial');
      await a.join();
      await b.join();
      a.rename(id, 'changed');
      cloud.onPut = (key) {
        if (key.contains('/tips/')) {
          cloud.onPut = null;
          throw const SocketException('lost after commit');
        }
      };
      await expectLater(a.sync.sync(), throwsA(isA<S3Error>()));
      expect(a.sync.pending, isTrue);
      await expectLater(a.sync.clear(), throwsA(isA<S3Error>()));
      final count = cloud.publications.length;
      await a.join(secret: 'replacement');
      expect(a.sync.pending, isFalse);
      expect(a.sync.queued, isFalse);
      expect(cloud.publications.length, count);
      await b.sync.sync();
      expect(b.title(id), 'changed');
    },
  );
  test(
    'credential renewal previews the actual conflict before switching grants',
    () async {
      final id = a.add('v1');
      await a.join();
      await b.join();
      a.rename(id, 'local');
      b.rename(id, 'other');
      await b.sync.sync();
      await a.sync.sync();
      expect(a.sync.conflicts, hasLength(1));
      var presented = false;
      await a.sync.saveAndSync(
        _config,
        'fixture',
        'replacement',
        incremental: true,
        confirm: (p) async {
          presented = true;
          for (final entry in p.conflicts.entries) {
            p.choices[entry.key] = entry.value.local!.digest;
          }
          return true;
        },
      );
      expect(presented, isTrue);
      expect(a.sync.conflicts, isEmpty);
      await b.sync.sync();
      expect(b.title(id), 'local');
    },
  );
  test(
    'history maintenance on read/write-only storage does not block future receipts',
    () async {
      final id = a.add('one');
      await a.join();
      final source = a.sync.config!.source;
      a.repo.allowHistoryText(source, true);
      a.rename(id, 'two');
      await a.sync.sync();
      expect(cloud.puts.any((k) => k.contains('/history/')), isTrue);
      a.repo.cleanHistory(clearText: true);
      a.rename(id, 'three');
      await a.sync.sync();
      final deletes = cloud.deletes;
      expect(deletes, greaterThan(0));
      expect(a.sync.ledger.get(source, 'delta:maintenance'), isNotNull);
      expect(
        a.sync.ledger.get(source, 'delta:applied'),
        a.sync.ledger.revision.toString(),
      );
      expect(a.sync.queued, isFalse);
      final pubs = cloud.publications.length;
      await a.sync.sync();
      expect(cloud.deletes, deletes);
      expect(cloud.publications.length, pubs);
      await b.join();
      expect(b.title(id), 'three');
    },
  );
  test(
    'revoke after immutable part write keeps queued intent and last receipt unchanged',
    () async {
      final id = a.add('one');
      await a.join();
      await b.join();
      final source = a.sync.config!.source;
      a.repo.allowHistoryText(source, true);
      a.rename(id, 'two');
      final last = a.sync.last, before = cloud.publications.length;
      final idle = a.sync.ledger.get(source, 'delta:idle');
      cloud.onPut = (key) {
        if (key.contains('/parts/')) {
          cloud.onPut = null;
          a.repo.allowHistoryText(source, false);
        }
      };
      await expectLater(a.sync.sync(), throwsA(isA<S3Error>()));
      expect(cloud.publications.length, before);
      expect(a.sync.last, last);
      expect(a.sync.queued, isTrue);
      expect(a.sync.ledger.get(source, 'delta:idle'), idle);
      final result = await a.sync.sync();
      expect(result.pushed, 1);
      expect(cloud.publications.length, before + 1);
      expect(a.sync.pending, isFalse);
      expect(a.sync.queued, isFalse);
      await b.sync.sync();
      expect(b.title(id), 'two');
    },
  );
  test(
    'ledger isolation on credential replacement and database rollback',
    () async {
      final id = a.add('ok');
      await a.join();
      final old = a.sync.config!.source;
      expect(
        () => a.repo.runInTransaction(() {
          a.rename(id, 'never');
          throw StateError('rollback');
        }),
        throwsStateError,
      );
      expect(a.sync.queued, isFalse);
      expect(a.title(id), 'ok');
      await a.join(secret: 'changed');
      expect(a.sync.config!.source, isNot(old));
      expect(a.sync.automatic, isFalse);
    },
  );
}

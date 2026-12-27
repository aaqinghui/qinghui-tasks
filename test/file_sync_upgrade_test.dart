// These fixture bytes are emitted by fab03ec8, before the v15 migration.
// The third device published a joined vector for two identical live copies.
// Neither old copy is still live when the upgraded client first connects.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_codec.dart';
import 'package:qinghui_tasks/data/sync/s3_merge.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

import 's3_sync_test.dart' as f;

Json legacy(String file) =>
    jsonDecode(File('test/fixtures/webdav/$file.json').readAsStringSync())
        as Json;
List<S3Entity> versions(Json fixture, String name) => [
  for (final raw in (fixture[name] as Json).values)
    for (final j in jsonDecode(raw as String)['entities'] as List)
      if (j['kind'] == 'task') S3Entity.parse(j as Json),
];
Iterable<List<T>> orders<T>(List<T> xs) sync* {
  if (xs.isEmpty) {
    yield [];
    return;
  }
  for (final first in xs) {
    for (final rest in orders([...xs]..remove(first))) {
      yield [first, ...rest];
    }
  }
}

void main() {
  final fixture = legacy('legacy_s3');
  final start = versions(fixture, 'initial'),
      end = versions(fixture, 'objects');
  final live = start.singleWhere((e) => e.vector.length == 2);
  final key = live.key;
  final input = [
    ...start.where((e) => e.vector.length == 1),
    ...end.where((e) => e.deleted),
  ];
  test(
    'discard dominated branches before matching by digest, all 24 permutations',
    () {
      var count = 0;
      for (final order in orders(input)) {
        final db = QhDatabase.inMemory();
        try {
          final repo = TaskRepository(db);
          final result = mergeS3(
            repo,
            f.config.source,
            'e90a438f-d0ca-480c-af94-05331a4df5ec',
            order,
          );
          expect(repo.findById(key.$2)?.deleted, isTrue);
          expect(
            result.entities.where((e) => e['id'] == key.$2).single['digest'],
            isNot(live.digest),
          );
          expect(
            S3Baseline.read(
              repo,
              f.config.source,
            ).pending[key]?.others.any((e) => !e.deleted),
            isNot(true),
          );
          count++;
        } finally {
          db.close();
        }
      }
      expect(count, 24);
    },
  );
  for (final hasLocal in [true, false]) {
    test(
      'retired v1 joined slot cannot bring back X after restart local=$hasLocal',
      () async {
        final temp = await Directory.systemTemp.createTemp('qh-legacy-');
        addTearDown(() => temp.delete(recursive: true));
        final path = '${temp.path}/test.sqlite';
        var db = QhDatabase.open(path);
        final old = TaskRepository(db);
        expect(fixture['source'], f.config.source);
        if (hasLocal) {
          old.runInTransaction(() => old.applyS3Rows([live]));
          old.writeS3State(f.config.source, jsonDecode(fixture['state']), []);
        }
        db.close();
        final bucket = f.Bucket()
          ..objects.addAll(Map<String, String>.from(fixture['objects']));
        final secure = MemoryAgentCredentialStore();
        for (var i = 0; i < 2; i++) {
          db = QhDatabase.open(path);
          try {
            final repo = TaskRepository(db);
            final service = S3Service(
              repo,
              secure,
              factory: (_, _, _) => bucket,
            );
            if (await service.load() == null) {
              await service.save(f.config, 'fixture', 'fixture');
            }
            await service.sync();
            expect(
              repo.listActive().where((task) => task.id == key.$2),
              isEmpty,
            );
            expect(repo.findById(key.$2)?.deleted, isTrue);
            expect(service.conflicts, isNotEmpty);
            expect(bucket.writes, 0);
          } finally {
            db.close();
          }
        }
      },
    );
  }
  test(
    'clearing one file profile does not erase another destination',
    () async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db);
      final service = S3Service(repo, MemoryAgentCredentialStore());
      await service.save(f.config, 'a', 'b');
      repo.writeS3State('another', {'entities': []}, []);
      repo.recordS3Decision('another', {}, {});
      await service.clear();
      expect(repo.hasS3State('another'), isTrue);
      expect(repo.s3DecisionCount('another'), 1);
    },
  );
}

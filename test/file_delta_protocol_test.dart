// Immutable tip lists stay bounded across page boundaries. Cold readers must
// verify continuity and recover the latest group even without historical parts.
// A corrupt or missing checkpoint is not permission to initialize an empty one.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/database/sync_ledger.dart';
import 'package:qinghui_tasks/data/sync/delta_store.dart';
import 'package:qinghui_tasks/data/sync/file_store.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/sync/s3_codec.dart';
import 'package:qinghui_tasks/data/sync/webdav_config.dart';
import 'package:uuid/uuid.dart';

class _Store implements DeltaWire, FileStore {
  final objects = <String, String>{};
  int partReads = 0;
  int peakPage = 0;
  @override
  Future<List<String>> deltaNames(String folder) async {
    final names = objects.keys
        .where((p) => p.startsWith('$folder/'))
        .map((p) => p.substring(folder.length + 1))
        .toList();
    if (names.length > peakPage) peakPage = names.length;
    return names;
  }

  @override
  Future<String?> deltaRead(String path) async {
    if (path.contains('/parts/')) partReads++;
    return objects[path];
  }

  @override
  Future<void> deltaWrite(
    String path,
    String body,
    void Function() guard,
  ) async {
    guard();
    expect(objects.containsKey(path), isFalse);
    objects[path] = body;
  }

  @override
  void close() {}
  @override
  Future<List<String>> list() async => [];
  @override
  Future<void> put(String key, String data) =>
      throw UnsupportedError('No legacy PUT');
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> remove(String key) => throw UnsupportedError('No DELETE');
}

void main() {
  test(
    '129 commits cross a bounded page and cold recovery checks predecessor and group proofs',
    () async {
      const uuid = Uuid();
      final store = _Store(), writer = uuid.v4(), binding = uuid.v4();
      final location = WebDavConfig(
        address: 'https://dav.example.org',
        username: 'demo',
      ).withDelta(uuid.v4(), uuid.v4());
      DeltaStore device({bool create = false}) {
        final db = QhDatabase.inMemory();
        addTearDown(db.close);
        return DeltaStore(
          store,
          location,
          SyncLedger(db.raw),
          creating: create,
        );
      }

      final src = device(create: true);
      expect(await src.list(), isEmpty);
      for (int n = 1; n <= 129; n++) {
        final entities = [
          for (final id in ['a', 'b'])
            S3Entity(
              ('dayPlan', id),
              {
                'id': id,
                'data': {'title': 'v$n'},
                'updatedAt': n,
                'deleted': false,
              },
              {writer: n},
            ).toJson(),
        ];
        final slot = jsonEncode({
          'format': location.format,
          'version': 2,
          'writerId': writer,
          'deviceBindingId': binding,
          'sequence': n,
          'writtenAt': n,
          'sourceFingerprint': location.source,
          'history': {
            'version': 1,
            'inline': {
              'version': 1,
              'events': [],
              'texts': [],
              'redactions': [],
            },
            'blocks': [],
            'text': [],
          },
          'entities': entities,
        });
        final flight = src.plan(slot, [], {
          if (n == 1) 'first': entities.map(deltaKeyForTest).toList(),
        });
        await src.publish(flight, check: () {});
      }
      expect(store.peakPage, 128);
      store.partReads = 0;
      final dst = device();
      final key = (await dst.list()).single;
      expect(dst.groups.single, hasLength(2));
      expect(await dst.read(key), contains('v129'));
      expect(store.partReads, 1);
      dst.acceptApplied(dst.observed);
      expect(dst.groups, isEmpty);
      final last = store.objects.keys.singleWhere((p) => p.contains('/1/129-'));
      final bytes = store.objects.remove(last)!;
      await expectLater(dst.list(), throwsA(isA<S3Error>()));
      final later = last.replaceFirst('/1/129-', '/2/257-');
      store.objects[later] = bytes;
      await expectLater(
        device().list(),
        throwsA(isA<S3Error>()),
        reason: 'a cold reader must not accept a missing middle page',
      );
      store.objects.remove(later);
      store.objects[last] = bytes;
      final tip = jsonDecode(bytes);
      final part = store.objects.keys.singleWhere(
        (p) => p.endsWith('/${tip['parts'][0]}.json'),
      );
      store.objects[part] = 'malformed';
      await expectLater(device().list(), throwsA(isA<S3Error>()));
    },
  );
}

String deltaKeyForTest(Json e) => jsonEncode([e['kind'], e['id']]);

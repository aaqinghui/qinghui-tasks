import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/data/transfer/calendar_exchange.dart';
import 'package:qinghui_tasks/domain/transfer/ics_codec.dart';

class _Memory implements CalendarPort {
  final values = <String, Map<String, dynamic>>{};
  final reads = <String>[];
  @override
  Future<List<String>> list() async => values.keys.toList();
  @override
  Future<List<Map<String, dynamic>>> heads(String id) async => [
    if (values[id] != null) values[id]!,
  ];
  @override
  Future<String> body(String id, Map<String, dynamic> head) async {
    reads.add(id);
    return head['content'];
  }

  @override
  Future<void> write(
    String id,
    Map<String, dynamic> header,
    String content,
  ) async {
    values[id] = {...header, 'content': content};
  }
}

void main() {
  test(
    'an old grant cannot silently authorise the same bucket after switching back',
    () async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      db.raw.execute(
        "UPDATE sync_authority SET channel='s3',source='bucket',phase='active'",
      );
      final service = CalendarExchange(db);
      service.allow('10000000-0000-4000-8000-000000000001');
      expect(service.grants, isNotEmpty);
      db.raw.execute("UPDATE sync_authority SET epoch=epoch+2");
      expect(service.grants, isEmpty);
    },
  );

  test(
    'consent is collection and endpoint scoped, deletion survives an offline reader',
    () async {
      final db = QhDatabase.inMemory(), other = QhDatabase.inMemory();
      addTearDown(db.close);
      addTearDown(other.close);
      for (final d in [db, other]) {
        d.raw.execute(
          "UPDATE sync_authority SET channel='s3',source='target',phase='active'",
        );
      }
      final a = CalendarExchange(db), b = CalendarExchange(other);
      const id = '10000000-0000-4000-8000-000000000001',
          second = '10000000-0000-4000-8000-000000000002';
      final file = IcsCodec.parse(
        'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:example\nSUMMARY:会议\nDTSTART;VALUE=DATE:20270201\nEND:VEVENT\nEND:VCALENDAR',
      );
      final first = TransferStore(db), recipient = TransferStore(other);
      first.addFile(file, '工作', id);
      first.addFile(file, '私人', second, separate: true);
      final cloud = _Memory();
      await a.sync(cloud);
      expect(cloud.values, isEmpty);
      a.allow(id);
      a.allow(second);
      await a.sync(cloud);
      cloud.reads.clear();
      await b.sync(cloud);
      expect(recipient.files, isEmpty);
      b.allow(id);
      await b.sync(cloud);
      expect(cloud.reads, [id]);
      expect(recipient.files.single.name, '工作');
      recipient.changeFile(recipient.files.single, name: '改名');
      await b.sync(cloud);
      await a.sync(cloud);
      expect(first.files.firstWhere((f) => f.id == id).name, '改名');
      first.changeFile(first.files.firstWhere((f) => f.id == id), remove: true);
      await a.sync(cloud);
      await b.sync(cloud);
      expect(recipient.files, isEmpty);
      b.revoke(id);
      cloud.reads.clear();
      await b.sync(cloud);
      expect(cloud.reads, isEmpty);
    },
  );
}

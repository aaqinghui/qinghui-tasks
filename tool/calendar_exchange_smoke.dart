// Exercise the opt-in calendar flow with isolated SQLite databases.
// Run against the loopback HTTP and DAV fixtures or a mock object transport.
// No device account, user event or saved credentials are required.
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/transfer/calendar_exchange.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/transfer/ics_codec.dart';

Future<void> checkCalendarExchange(
  QhDatabase a,
  QhDatabase b,
  CalendarPort left,
  CalendarPort right,
) async {
  const id = '50d63df6-9c84-490e-aa1c-33082b299164',
      other = '50d63df6-9c84-490e-aa1c-33082b299165';
  final send = CalendarExchange(a), receive = CalendarExchange(b);
  final x = TransferStore(a), y = TransferStore(b);
  final count = x.tasks.listActive().length;
  final file = IcsCodec.parse(
    'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:test@sample.invalid\nSUMMARY:合成日程\nDTSTART;VALUE=DATE:20270112\nEND:VEVENT\nEND:VCALENDAR',
  );
  x.addFile(file, '日历一', id);
  x.addFile(file, '日历二', other, separate: true);
  send.allow(id);
  send.allow(other);
  expect(await send.sync(left), 2);
  expect(await right.list(), containsAll([id, other]));
  expect(y.files, isEmpty);
  receive.allow(id);
  expect(await receive.sync(right), 1);
  expect(y.files.single.name, '日历一');
  y.changeFile(y.files.single, name: '重命名');
  await receive.sync(right);
  await send.sync(left);
  expect(x.files.singleWhere((f) => f.id == id).name, '重命名');
  expect(await send.sync(left), 0);
  x.changeFile(x.files.singleWhere((f) => f.id == id), remove: true);
  await send.sync(left);
  await receive.sync(right);
  expect(y.files, isEmpty);
  expect(x.files.single.id, other);
  expect(x.tasks.listActive(), hasLength(count));
  send.revoke(id);
  send.revoke(other);
  receive.revoke(id);
}

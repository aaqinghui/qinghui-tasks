import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/transfer/ics_codec.dart';
import 'package:qinghui_tasks/domain/transfer/export_scope.dart';
import 'dart:convert';

void main() {
  String wrap(String body) =>
      'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:1\r\nSUMMARY:开始\r\n$body\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';
  test('midnight keeps real interval while excluding the end day', () {
    final set = IcsCodec.parse(
      wrap(
        'DTSTART;TZID=America/New_York:20270112T233000\nDTEND;TZID=America/New_York:20270113T000000',
      ),
    );
    final day = DateTime(2027, 1, 12);
    final event = set.events(day, day, zone: 'America/New_York').single;
    expect(event.startDate, day);
    expect(event.endDate, day);
    expect(event.endUtc!.difference(event.startUtc!).inMinutes, 30);
    expect(
      set.events(
        DateTime(2027, 1, 13),
        DateTime(2027, 1, 13),
        zone: 'America/New_York',
      ),
      isEmpty,
    );
  });
  test(
    'multi-day all-day date and folded UTF-8 survive an independent file',
    () {
      final title = '活动日程🗓️' * 23;
      final t = Task(
        id: 'one',
        title: title,
        createdAt: DateTime(2027),
        updatedAt: DateTime(2027),
        dueDate: DateTime(2027, 1, 12),
        endDate: DateTime(2027, 1, 13),
      );
      final file = IcsCodec.exportTasks([t]);
      expect(file, contains('DTEND;VALUE=DATE:20270114'));
      for (final line in file.split('\r\n')) {
        expect(utf8.encode(line).length, lessThanOrEqualTo(75));
      }
      final e = IcsCodec.parse(file)
          .events(
            DateTime(2027, 1, 1),
            DateTime(2027, 1, 31),
            zone: 'America/New_York',
          )
          .single;
      expect(e.title, title);
      expect(e.endDate, DateTime(2027, 1, 13));
    },
  );
  test('count precedes exclusion and weekly local time survives DST', () {
    final s = IcsCodec.parse(
      wrap(
        'DTSTART;TZID=America/New_York:20270308T090000\nRRULE:FREQ=WEEKLY;COUNT=3\nEXDATE;TZID=America/New_York:20270322T090000',
      ),
    );
    final e = s.events(
      DateTime(2027, 3, 1),
      DateTime(2027, 4, 30),
      zone: 'America/New_York',
    );
    expect(e.map((o) => o.startTimeMinutes), [540, 540]);
    expect(e.map((o) => o.startUtc!.hour), [14, 13]);
  });
  test('clamped local recurrence is expanded before ICS serialization', () {
    final t = Task(
      id: 't',
      title: '每月',
      createdAt: DateTime(2027),
      updatedAt: DateTime(2027),
      dueDate: DateTime(2027, 1, 31),
      repeatKind: TaskRepeatKind.monthly,
      repeatConfig: const {
        'endType': 'count',
        'endCount': 3,
        'monthDays': [31],
      },
    );
    final visible = ExportScope(calendar: true).select([t]);
    final file = IcsCodec.exportTasks(visible.tasks);
    final events = IcsCodec.parse(
      file,
    ).events(DateTime(2027), DateTime(2027, 4, 1));
    expect(events.map((o) => o.startDate.day), [31, 28, 31]);
  });
}

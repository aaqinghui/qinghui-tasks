import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/platform/device_calendar_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('qinghui/device_calendars');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  test(
    'only selected calendars reach the projection, even on a stale native reply',
    () async {
      final calls = <String>[];
      final day = DateTime(2027, 1, 1);
      messenger.setMockMethodCallHandler(channel, (c) async {
        calls.add(c.method);
        if (c.method == 'list') {
          return [
            {'id': 'a', 'name': 'Work'},
            {'id': 'b', 'name': 'Private'},
          ];
        }
        if (c.method == 'events') {
          return [
            for (final key in ['a', 'b'])
              {
                'calendar': key,
                'id': '1',
                'title': key,
                'start': day
                    .add(const Duration(hours: 23, minutes: 30))
                    .millisecondsSinceEpoch,
                'end': DateTime(2027, 1, 2).millisecondsSinceEpoch,
                'allDay': false,
              },
          ];
        }
        return true;
      });
      final items = await DeviceCalendarGateway.events(
        {'a': (name: 'Work', color: '#5574D6')},
        day,
        day,
      );
      expect(items.single.title, 'a');
      expect(items.single.endDate, day);
      expect(
        items.single.endUtc!.difference(items.single.startUtc!).inMinutes,
        30,
      );
      expect(calls, isNot(contains('request')));
    },
  );
}

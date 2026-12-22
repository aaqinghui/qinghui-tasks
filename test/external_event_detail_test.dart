import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/external_event.dart';
import 'package:qinghui_tasks/features/calendar/external_event_detail.dart';

ExternalEvent _event({required String url}) {
  return ExternalEvent(
    id: 'event-1',
    subscriptionId: 'sub-1',
    calendarName: '团队日历',
    title: '外部评审',
    startDate: DateTime(2026, 12, 20),
    endDate: DateTime(2026, 12, 21),
    startTimeMinutes: 9 * 60,
    endTimeMinutes: 10 * 60 + 30,
    allDay: false,
    color: '#5479D4',
    location: '会议室 A',
    description: '只读说明',
    sourceName: '项目团队',
    url: url,
    recurring: true,
  );
}

void main() {
  testWidgets('external detail shows all source fields and opens safe links', (
    tester,
  ) async {
    const channel = MethodChannel('qinghui/native_surfaces');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return true;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: QhTheme.light(),
        home: const Scaffold(body: SizedBox()),
      ),
    );
    final context = tester.element(find.byType(Scaffold));
    final dialog = showExternalEventDetail(
      context,
      _event(url: 'localhost:8080/event/1'),
    );
    await tester.pumpAndSettle();

    expect(find.text('外部评审'), findsOneWidget);
    expect(find.text('外部日历 · 只读'), findsOneWidget);
    expect(find.text('2026-12-20 09:00 至 2026-12-21 10:30'), findsOneWidget);
    expect(find.text('会议室 A'), findsOneWidget);
    expect(find.text('只读说明'), findsOneWidget);
    expect(find.text('来源：项目团队'), findsOneWidget);

    await tester.tap(find.text('打开来源'));
    await tester.pumpAndSettle();
    expect(calls.single.method, 'openUrl');
    expect(calls.single.arguments, {'url': 'https://localhost:8080/event/1'});

    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    await dialog;
  });

  testWidgets('external detail hides the open action for unsafe links', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: QhTheme.light(),
        home: Scaffold(
          body: ExternalEventDetailDialog(
            event: _event(url: 'javascript:alert(1)'),
          ),
        ),
      ),
    );
    expect(find.text('外部评审'), findsOneWidget);
    expect(find.text('打开来源'), findsNothing);
  });
}

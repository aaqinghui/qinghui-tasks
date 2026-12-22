import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/services/external_url.dart';
import 'package:qinghui_tasks/platform/native_surfaces.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('external links only forward http and https URLs', () async {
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

    expect(await launchExternalUrl('file:///tmp/task.html'), isFalse);
    expect(await launchExternalUrl('javascript:alert(1)'), isFalse);
    expect(await launchExternalUrl('https://example.com/notes'), isTrue);
    expect(await launchExternalUrl('example.com/plain'), isTrue);
    expect(await launchExternalUrl('localhost:8080/tasks'), isTrue);
    expect(await launchExternalUrl('https://?'), isFalse);
    expect(await launchExternalUrl('javascript:alert(1)'), isFalse);
    expect(calls, hasLength(3));
    expect(calls.first.arguments, {'url': 'https://example.com/notes'});
    expect(calls.elementAt(1).arguments, {'url': 'https://example.com/plain'});
    expect(calls.last.arguments, {'url': 'https://localhost:8080/tasks'});
  });

  test(
    'external URL normalization preserves safe hosts and rejects schemes',
    () {
      expect(
        normalizeExternalUrl('HTTPS://Example.com/a'),
        'https://example.com/a',
      );
      expect(
        normalizeExternalUrl('intranet/report'),
        'https://intranet/report',
      );
      expect(
        normalizeExternalUrl('localhost:8080/tasks'),
        'https://localhost:8080/tasks',
      );
      expect(
        normalizeExternalUrl('http://localhost:8080/tasks'),
        'http://localhost:8080/tasks',
      );
      expect(normalizeExternalUrl('file:///tmp/task.html'), isNull);
      expect(normalizeExternalUrl('javascript:alert(1)'), isNull);
      expect(normalizeExternalUrl('mailto:me@example.com'), isNull);
      expect(
        normalizeExternalUrl('mailto:me@example.com', allowMailto: true),
        'mailto:me@example.com',
      );
      expect(
        normalizeExternalUrl('MAILTO:me@example.com', allowMailto: true),
        'mailto:me@example.com',
      );
      expect(
        normalizeExternalUrl('  intranet/report  '),
        'https://intranet/report',
      );
      expect(normalizeExternalUrl('http://intranet'), 'http://intranet');
    },
  );
}

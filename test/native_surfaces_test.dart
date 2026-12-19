import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
    expect(await launchExternalUrl('https://?'), isFalse);
    expect(calls, hasLength(2));
    expect(calls.first.arguments, {'url': 'https://example.com/notes'});
    expect(calls.last.arguments, {'url': 'https://example.com/plain'});
  });
}

// The startup gate must not expose the task shell on a failed upgrade.
// Exercise retry and the separate-store decision without a real document picker.
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/app/legacy_startup.dart';
import 'package:qinghui_tasks/platform/legacy_paths.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('只接收宿主的沙箱地址，并在打开日常库之前执行', () async {
    const channel = MethodChannel('test/upgrade');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'nativeUpgradePaths');
      return ['/app/private', '/app/databases/qinghui_tasks.db'];
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final upgrade = await nativeUpgradePaths(
      '/app/files/qinghui_tasks.sqlite',
      channel: channel,
    );
    expect(upgrade.sources, ['/app/databases/qinghui_tasks.db']);
    expect(upgrade.vault, '/app/private');
    final boot = File(
      'lib/main.dart',
    ).readAsStringSync().split('Future<void> main()').last;
    expect(boot, contains('await prepareLegacy'));
    expect(
      boot.indexOf('await prepareLegacy'),
      lessThan(boot.indexOf('QhDatabase.open(')),
    );
    expect(
      File(
        'android/app/src/main/kotlin/com/qinghui/tasks/flutter/MainActivity.kt',
      ).readAsStringSync(),
      contains('getDatabasePath("qinghui_tasks.db")'),
    );
    expect(
      File(
        'ohos/entry/src/main/ets/platform/NativeSurfacesHandler.ets',
      ).readAsStringSync(),
      contains('rdb/qinghui_tasks.db'),
    );
  });
  testWidgets('失败不进入任务页，320 宽大字可重试和复制诊断', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    int retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: LegacyNotice(
            message: '旧版数据有缺失或不兼容的记录。',
            onContinue: () {
              retries++;
            },
          ),
        ),
      ),
    );
    expect(find.text('重试'), findsOneWidget);
    expect(find.text('继续使用现有数据'), findsNothing);
    await tester.ensureVisible(find.text('重试'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重试'));
    expect(retries, 1);
    expect(tester.takeException(), isNull);
  });
  testWidgets('只复制诊断码，不复制任务、文件名或异常正文', (tester) async {
    String? copied;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LegacyNotice(message: '私人文件名', onContinue: () {}),
      ),
    );
    await tester.tap(find.text('复制诊断信息'));
    await tester.pumpAndSettle();
    expect(copied, contains('清辉清单'));
    expect(copied, isNot(contains('私人文件名')));
    expect(find.text('已复制诊断信息'), findsOneWidget);
  });
  testWidgets('双库可取消导出，不自动进入账号或覆盖数据', (tester) async {
    var continued = false;
    await tester.pumpWidget(
      MaterialApp(
        home: LegacyNotice(
          message: '两份数据',
          onContinue: () {
            continued = true;
          },
          onExport: () async => false,
        ),
      ),
    );
    await tester.tap(find.text('导出旧版个人备份'));
    await tester.pumpAndSettle();
    expect(find.text('已取消导出'), findsOneWidget);
    expect(continued, isFalse);
    await tester.tap(find.text('继续使用现有数据'));
    expect(continued, isTrue);
  });
}

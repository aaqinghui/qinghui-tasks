// Use the real settings, editor, picker gateway and SQLite file. Let the
// asynchronous parser and write isolate finish before pumping each route.
// No device account or system document is accessed.
import 'dart:io';
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/app/router.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/transfer/task_csv.dart';
import 'package:qinghui_tasks/domain/transfer/ics_codec.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('file picker to preview, confirm, export both formats and undo', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync('qh-transfer-ui-');
    final db = QhDatabase.open('${dir.path}/sample.sqlite');
    addTearDown(() {
      db.close();
      dir.deleteSync(recursive: true);
    });
    t.view.physicalSize = const Size(410, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = TaskRepository(db);
    const channel = MethodChannel('qinghui/documents');
    final saved = <String, String>{};
    var useCalendar = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'pickText') {
        if (useCalendar) return saved['text/calendar'];
        return 'title,project,start_date,start_time\n验证会议,部门,2027-01-02,09:00\n无日期任务,私人,,';
      }
      saved[call.arguments['mimeType']] = call.arguments['content'];
      return 'output';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          qhDatabaseProvider.overrideWithValue(db),
        ],
        child: const QinghuiApp(),
      ),
    );
    await t.pumpAndSettle();
    appRouter.push('/transfer');
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      final f = find.text(label).last;
      await t.ensureVisible(f);
      await t.tap(f);
      await t.pump();
    }

    Future<void> waitFor(String text) async {
      for (var i = 0; i < 120; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await t.pump(const Duration(milliseconds: 50));
        if (find.textContaining(text).evaluate().isNotEmpty) {
          await t.pump(const Duration(milliseconds: 500));
          return;
        }
      }
      fail(
        'Expected $text in active route: ${t.takeException()} ${t.widgetList<Text>(find.byType(Text)).map((t) => t.data).toList()}',
      );
    }

    await tap('CSV 文件');
    await waitFor('导入 2 项');
    expect(repo.listActive(), isEmpty);
    await tap('导入 2 项');
    await waitFor('本机已导入 2 个任务');
    expect(repo.listActive(), hasLength(2));
    await t.tap(find.byType(BackButton).last);
    await t.pumpAndSettle();
    for (final action in ['导出任务', '导出日历']) {
      await tap(action);
      await t.pumpAndSettle();
      await tap(action == '导出任务' ? '导出 CSV' : '导出 ICS');
      await waitFor('选择位置');
      await tap('选择位置');
      await waitFor('已保存');
      await t.tap(find.byType(BackButton).last);
      await t.pumpAndSettle();
    }
    expect(TaskCsv.parse(saved['text/csv']!).rows, hasLength(2));
    expect(IcsCodec.parse(saved['text/calendar']!).count, 1);
    await tap('CSV · 2 项');
    await t.pumpAndSettle();
    await tap('撤销本次导入');
    await t.pumpAndSettle();
    await tap('确认撤销');
    await t.pumpAndSettle();
    expect(repo.listActive(), isEmpty);
    expect(repo.listTrash(), hasLength(2));
    useCalendar = true;
    await tap('日历文件（ICS）');
    await waitFor('导入到本机');
    expect(TransferStore(db).files, isEmpty);
    await tap('导入到本机');
    await waitFor('本机已导入 1 组日程');
    expect(TransferStore(db).files.single.content, contains('验证会议'));
    expect(repo.listActive(), isEmpty);
    await t.tap(find.byType(BackButton).last);
    await t.pumpAndSettle();
    appRouter.go('/');
    await t.pumpAndSettle();
  });
}

import 'dart:convert';
import 'dart:io';
import 'package:qinghui_tasks/features/assistant/assistant_page.dart';
import 'package:qinghui_tasks/application/desktop_controller.dart';
import 'package:qinghui_tasks/domain/models/desktop_widget.dart';
import 'package:qinghui_tasks/features/desktop/desktop_editor.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:flutter/services.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/app_shell.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/navigation_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/external_calendar_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/external_event.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/transfer/ics_codec.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';

Future<SharedPreferences> _pumpApp(
  WidgetTester tester,
  QhDatabase database, {
  Map<String, Object> initialValues = const {},
}) async {
  tester.view.physicalSize = const Size(1000, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues(initialValues);
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
      ],
      child: const QinghuiApp(),
    ),
  );
  await tester.pumpAndSettle();
  return preferences;
}

Finder _bottomTab(String label) =>
    find.descendant(of: find.byType(QhBottomBar), matching: find.text(label));

void main() {
  testWidgets(
    'A16 repeated W8 focuses the single composer without blocking another card edit or W4',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('qinghui/native_surfaces');
      final kinds = {
        'alpha': 'assistant',
        'beta': 'assistant',
        'add': 'quickAdd',
      };
      final guards = <String, String>{};
      final queue = <(String, String)>[];
      var ack = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'desktopWidgets') {
          final body = jsonDecode(call.arguments['payload']);
          if (body['op'] == 'inspect') {
            return jsonEncode({
              'os': 'android',
              'root': ':memory:',
              'complete': true,
              'hosts': [
                for (final key in kinds.keys)
                  {
                    'kind': kinds[key],
                    'key': key,
                    'guard': guards[key] ?? '',
                    'size': '2×2',
                  },
              ],
            });
          }
          if (body['op'] == 'protect') guards[body['key']] = body['next'];
          return '{"ok":true}';
        }
        if (call.method == 'consumeLaunchAction' && queue.isNotEmpty) {
          final (key, target) = queue.first;
          return jsonEncode({
            'action': 'desktop',
            'kind': kinds[key],
            'key': key,
            'guard': guards[key],
            'target': target,
            'launchId': 'call-$ack',
          });
        }
        if (call.method == 'ackLaunchAction') {
          queue.removeAt(0);
          ack++;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await _pumpApp(tester, db);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(QinghuiApp)),
        listen: false,
      );
      final control = container.read(desktopControllerProvider.notifier);
      await control.refresh();
      for (final key in kinds.keys) {
        await control.save(
          container.read(desktopControllerProvider).find(key)!,
          DesktopConfig(DeskKind.values.byName(kinds[key]!)),
        );
      }
      await tester.pumpAndSettle();
      Future<void> open(String key, String target) async {
        queue.add((key, target));
        await messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('launchActionAvailable'),
          ),
          null,
        );
        await tester.pumpAndSettle();
        expect(queue, isEmpty);
      }

      // AppShell keeps the regular tab in its IndexedStack while covered.
      final allPages = find.byType(AssistantPage, skipOffstage: false);
      final basePages = tester.widgetList<AssistantPage>(allPages).toList();
      expect(basePages.every((page) => !page.fromDesktop), isTrue);
      await open('alpha', 'open');
      final composer = find.byKey(const ValueKey('agent-composer'));
      final node = tester.widget<TextField>(composer).focusNode!;
      node.unfocus();
      await tester.pumpAndSettle();
      expect(node.hasFocus, isFalse);
      await open('alpha', 'open');
      expect(node.hasFocus, isTrue);
      expect(find.byType(AssistantPage), findsOneWidget);
      expect(tester.widget<TextField>(composer).focusNode, same(node));
      final activePages = tester.widgetList<AssistantPage>(allPages);
      expect(activePages, hasLength(basePages.length + 1));
      expect(activePages.where((page) => page.fromDesktop), hasLength(1));
      await open('beta', 'edit');
      expect(
        tester.widget<DesktopEditor>(find.byType(DesktopEditor)).card!.host.key,
        'beta',
      );
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await open('add', 'open');
      expect(find.byKey(const ValueKey('quick-add-input')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(composer, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(composer, findsNothing);
      expect(
        tester.widgetList<AssistantPage>(allPages),
        orderedEquals(basePages),
      );
      expect(ack, 4);
    },
  );
  testWidgets(
    'A11 launcher targets only the specified same-kind card and cancel preserves both',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('qinghui/native_surfaces');
      final guards = <String, String>{};
      var ack = false;
      var protects = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'desktopWidgets') {
          final body = jsonDecode(call.arguments['payload']);
          if (body['op'] == 'inspect') {
            return jsonEncode({
              'os': 'android',
              'root': ':memory:',
              'complete': true,
              'hosts': [
                for (final key in ['first', 'second'])
                  {
                    'kind': 'today',
                    'key': key,
                    'guard': guards[key] ?? '',
                    'legacy': true,
                    'size': '4×2',
                  },
              ],
            });
          }
          if (body['op'] == 'protect') {
            protects++;
            guards[body['key']] = body['next'];
          }
          return '{"ok":true}';
        }
        if (call.method == 'consumeLaunchAction' && !ack) {
          return jsonEncode({
            'action': 'desktop',
            'kind': 'today',
            'key': 'second',
            'guard': guards['second'] ?? '',
            'target': 'edit',
            'launchId': 'edit-second',
          });
        }
        if (call.method == 'ackLaunchAction') ack = true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await _pumpApp(tester, db);
      expect(ack, isTrue);
      expect(
        tester.widget<DesktopEditor>(find.byType(DesktopEditor)).card!.host.key,
        'second',
      );
      expect(guards.keys, unorderedEquals(['first', 'second']));
      final saved = Map.of(guards);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(DesktopEditor), findsNothing);
      expect(guards, saved);
      expect(protects, 2);
      expect(TaskRepository(db).listActive(), isEmpty);
    },
  );
  for (final week in [true, false]) {
    testWidgets(
      week
          ? 'R10 hidden week list ignores stale filters and search is local'
          : 'R12 two opens acknowledge immediately and a third shortcut reaches quick add',
      (tester) async {
        final db = QhDatabase.inMemory();
        addTearDown(db.close);
        final repo = TaskRepository(db);
        final p = repo.createProject(name: '工作');
        repo.createTask(TaskDraft(title: '收集箱可见', dueDate: DateTime.now()));
        repo.createTask(
          TaskDraft(title: '工作可见', projectId: p.id, dueDate: DateTime.now()),
        );
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const channel = MethodChannel('qinghui/native_surfaces');
        final guards = <String, String>{};
        final entries = week ? ['fiveDays'] : ['today', 'today', 'quickAdd'];
        int ack = 0;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'desktopWidgets') {
            final body = jsonDecode(call.arguments['payload']);
            if (body['op'] == 'inspect') {
              return jsonEncode({
                'root': ':memory:',
                'os': 'android',
                'complete': true,
                'hosts': [
                  for (final kind in entries.toSet())
                    {
                      'key': kind,
                      'kind': kind,
                      'legacy': true,
                      'guard': guards[kind] ?? '',
                      'size': '4×4',
                    },
                ],
              });
            }
            if (body['op'] == 'protect') guards[body['key']] = body['next'];
            return '{"ok":true}';
          }
          if (call.method == 'consumeLaunchAction' && ack < entries.length) {
            final kind = entries[ack];
            return jsonEncode({
              'action': 'desktop',
              'kind': kind,
              'key': kind,
              'guard': guards[kind] ?? '',
              'target': 'open',
              'launchId': 'id-$ack',
            });
          }
          if (call.method == 'ackLaunchAction') ack++;
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        final prefs = await _pumpApp(
          tester,
          db,
          initialValues: {
            'shell.main_tabs': ['mine', 'tasks'],
            'shell.main_tab': 'mine',
            'calendar.week_grid': false,
            'calendar.filter_project': p.id,
          },
        );
        expect(ack, entries.length);
        if (week) {
          expect(find.text('工作可见'), findsWidgets);
          expect(find.text('收集箱可见'), findsWidgets);
          await tester.tap(find.byTooltip('日历视图与更多'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('搜索任务'));
          await tester.pumpAndSettle();
          final c = ProviderScope.containerOf(
            tester.element(find.byType(QinghuiApp)),
            listen: false,
          );
          expect(c.read(searchOverlayActiveProvider), isFalse);
          expect(prefs.getString('calendar.filter_project'), p.id);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        } else {
          expect(find.byKey(const ValueKey('quick-add-input')), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.text('今日待办'), findsOneWidget);
          await tester.tap(find.byType(BackButton).first);
          await tester.pumpAndSettle();
          expect(find.text('今日待办'), findsNothing);
        }
        expect(_bottomTab('我的'), findsOneWidget);
      },
    );
  }
  testWidgets(
    'desktop today opens a scoped view even when the task tab is hidden',
    (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('qinghui/native_surfaces');
      var guard = '';
      var handled = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'desktopWidgets') {
          final body = jsonDecode(call.arguments['payload']);
          if (body['op'] == 'inspect') {
            return jsonEncode({
              'root': ':memory:',
              'os': 'android',
              'complete': true,
              'hosts': [
                {
                  'key': 'today-key',
                  'kind': 'today',
                  'legacy': true,
                  'guard': guard,
                  'size': '4×2',
                },
              ],
            });
          }
          if (body['op'] == 'protect') guard = body['next'];
          return '{"ok":true}';
        }
        if (call.method == 'consumeLaunchAction' && !handled) {
          return jsonEncode({
            'action': 'desktop',
            'kind': 'today',
            'key': 'today-key',
            'guard': guard,
            'target': 'open',
            'launchId': 'call-1',
          });
        }
        if (call.method == 'ackLaunchAction') handled = true;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final prefs = await _pumpApp(
        tester,
        db,
        initialValues: const {
          'shell.main_tabs': ['mine', 'calendar'],
          'shell.main_tab': 'mine',
        },
      );
      expect(find.text('今日待办'), findsOneWidget);
      expect(
        handled,
        isTrue,
        reason: 'R12 acknowledge when the route opens, before the user leaves',
      );
      await tester.tap(find.byType(BackButton).first);
      await tester.pumpAndSettle();
      expect(handled, isTrue);
      expect(prefs.getStringList('shell.main_tabs'), ['mine', 'calendar']);
      expect(_bottomTab('我的'), findsOneWidget);
    },
  );

  testWidgets('关于清辉清单显示当前客户端版本', (tester) async {
    final manifest = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*([^+\s]+)\+\d+',
      multiLine: true,
    ).firstMatch(manifest)!.group(1)!;
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    await _pumpApp(tester, db);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    final about = find.byKey(const ValueKey('settings-shortcut-about'));
    await tester.ensureVisible(about);
    await tester.pumpAndSettle();
    await tester.tap(about);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('版本 $version'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('我的可进入八种桌面小组件并预览，取消不添加', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-shortcut-widgets')),
      findsOneWidget,
    );
    await tester.tap(find.text('桌面小组件'));
    await tester.pumpAndSettle();
    for (final name in [
      '今日待办',
      '指定清单',
      '近日安排',
      '快速添加',
      '下一件事',
      '月历日程',
      '今日进度',
      '助手快捷入口',
    ]) {
      expect(find.text(name), findsWidgets);
    }
    await tester.tap(find.text('今日待办').first);
    await tester.pumpAndSettle();
    expect(find.text('添加到桌面'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('已添加到本机'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'P2-05 an empty system calendar offers a date instead of a silent return',
    (t) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final store = TransferStore(db);
      store.setDevices({
        'a': (name: '私人', color: '#1177EE', visibility: 'calendar'),
      });
      const channel = MethodChannel('qinghui/device_calendars');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (c) async => c.method == 'events' ? [] : true,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await _pumpApp(t, db);
      await t.tap(_bottomTab('我的'));
      await t.pumpAndSettle();
      await t.tap(find.text('关联与导入导出'));
      await t.pumpAndSettle();
      await t.tap(find.text('日历').last);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('查看日历'));
      await t.pumpAndSettle();
      expect(find.textContaining('没有日程'), findsWidgets);
      expect(find.text('选择日期'), findsOneWidget);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
    },
  );

  for (final copy in [false, true]) {
    testWidgets(
      'R02 revoking device calendar hides private ${copy ? "draft" : "detail"} and blocks writes',
      (tester) async {
        final db = QhDatabase.inMemory();
        addTearDown(db.close);
        final store = TransferStore(db);
        store.setDevices({
          'a': (name: '私人', color: '#1177EE', visibility: 'tasks'),
        });
        var allowed = true;
        const channel = MethodChannel('qinghui/device_calendars');
        final api =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        api.setMockMethodCallHandler(channel, (call) async {
          final now = DateTime.now();
          final day = DateTime(now.year, now.month, now.day, 9);
          if (call.method == 'list') {
            return [
              {'id': 'a', 'name': '私人'},
            ];
          }
          if (call.method == 'events') {
            return [
              {
                'calendar': 'a',
                'id': 'evt',
                'title': '权限标记',
                'start': day.millisecondsSinceEpoch,
                'end': day.add(const Duration(hours: 1)).millisecondsSinceEpoch,
                'allDay': false,
              },
            ];
          }
          return allowed;
        });
        addTearDown(() => api.setMockMethodCallHandler(channel, null));
        await _pumpApp(tester, db);
        await tester.pumpAndSettle();
        await tester.tap(find.text('权限标记'));
        await tester.pumpAndSettle();
        if (copy) {
          await tester.tap(find.text('复制为任务'));
          await tester.pumpAndSettle();
          if (find.text('确认复制').evaluate().isNotEmpty) {
            await tester.tap(find.text('确认复制'));
            await tester.pumpAndSettle();
          }
          expect(find.byType(TextField), findsWidgets);
        }
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        allowed = false;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.text('权限标记'), findsNothing);
        expect(find.text('外部日历 · 只读'), findsNothing);
        expect(find.byType(TextField), findsNothing);
        expect(store.tasks.listActive(), isEmpty);
      },
    );
  }

  testWidgets('移动端能查看日历来源、保存模板并选择 CSV 文件', (t) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    const channel = MethodChannel('qinghui/documents');
    final service =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    service.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'exportText') return 'synthetic.csv';
      return null;
    });
    addTearDown(() => service.setMockMethodCallHandler(channel, null));
    await _pumpApp(t, db);
    await t.tap(_bottomTab('我的'));
    await t.pumpAndSettle();
    await t.tap(find.text('关联与导入导出'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('下载 CSV 示例'));
    await t.pumpAndSettle();
    expect(calls.single.arguments['mimeType'], 'text/csv');
    expect(calls.single.arguments['content'], contains('title'));
    await t.tap(find.text('CSV 文件'));
    await t.pumpAndSettle();
    expect(calls.last.method, 'pickText');
    expect(TaskRepository(db).listActive(), isEmpty);
    await t.tap(find.text('日历').last);
    await t.pumpAndSettle();
    expect(find.text('本地日历'), findsOneWidget);
    expect(find.text('URL 订阅'), findsOneWidget);
    expect(find.text('CalDAV'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
  });

  testWidgets('仅有已选文件日历时仍显示今天，复制操作可取消', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final day = isoDate(DateTime.now()).replaceAll('-', '');
    final store = TransferStore(database);
    final file = IcsCodec.parse(
      'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nUID:local\nSUMMARY:入学报到\nDTSTART;VALUE=DATE:$day\nEND:VEVENT\nEND:VCALENDAR',
    );
    store.addFile(file, '课表', 'a1234567890123');
    store.changeFile(store.files.single, visibility: 'tasks');
    await _pumpApp(tester, database);
    expect(find.text('入学报到'), findsOneWidget);
    expect(find.text('今天没有安排'), findsNothing);
    await tester.tap(find.text('入学报到'));
    await tester.pumpAndSettle();
    expect(find.text('复制为任务'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(store.tasks.listActive(), isEmpty);
  });

  testWidgets('冷启动后从我的查看绑定工作区的只读订阅与子日历', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    const server = 'https://tasks.example.com';
    TaskRepository(
      database,
    ).configureSync(serverUrl: server, workspaceId: 'ws1');
    ExternalCalendarRepository(database).replaceCache(
      subscriptions: const [
        ExternalCalendarSubscription(
          id: 'parent',
          kind: 'caldav',
          name: '团队订阅',
          color: '#5479D4',
          enabled: true,
          calendars: [
            ExternalCalendarSource(id: 's1', name: '工作', enabled: true),
            ExternalCalendarSource(id: 's2', name: '家庭', enabled: false),
          ],
        ),
      ],
      events: const [],
    );
    await _pumpApp(
      tester,
      database,
      initialValues: const {
        'sync.server_url': server,
        'sync.email': 'user@example.com',
      },
    );
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('关联与导入导出'));
    await tester.pumpAndSettle();
    expect(find.text('CSV 文件'), findsOneWidget);
    expect(find.text('导出日历'), findsOneWidget);
    await tester.tap(find.text('日历').last);
    await tester.pumpAndSettle();
    expect(find.text('团队订阅'), findsOneWidget);
    expect(find.text('工作'), findsOneWidget);
    expect(find.text('家庭'), findsOneWidget);
    expect(find.text('已隐藏'), findsOneWidget);
    expect(find.byTooltip('删除日历'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    // The router is shared by the test process; leave it at the root route.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('关联与导入导出'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(_bottomTab('我的'), findsOneWidget);
  });

  testWidgets('任务切换到助手时旧指示器立即清除', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(
      tester,
      database,
      initialValues: const {
        'shell.main_tabs': ['tasks', 'matrix', 'calendar', 'mine', 'assistant'],
      },
    );
    await tester.tap(_bottomTab('助手'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      tester
          .widgetList<NavigationIndicator>(find.byType(NavigationIndicator))
          .map((indicator) => indicator.animation.value),
      [0, 0, 0, 0, 1],
    );
    await tester.pumpAndSettle();
  });

  testWidgets('隐藏当前我的 tab 后回退到可见根页并清理返回状态', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);

    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('底栏页面'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('隐藏我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    expect(container.read(mainTabProvider), MainTab.tasks);
    expect(container.read(profileRootProvider).settingsMode, isFalse);
    expect(container.read(profileRootProvider).returnTab, MainTab.tasks);
    expect(_bottomTab('我的'), findsNothing);
    expect(find.byTooltip('搜索任务'), findsOneWidget);
  });

  testWidgets('侧栏按视图、清单和分类分组，底部操作不跟随滚动', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    TaskRepository(database).createProject(name: '毕业设计');
    await _pumpApp(tester, database);
    tester.view.physicalSize = const Size(390, 600);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    Finder entry(String label) =>
        find.descendant(of: find.byType(Drawer), matching: find.text(label));
    double y(String label) => tester.getCenter(entry(label)).dy;
    final order = [
      '快捷视图',
      '所有任务',
      '今天',
      '未来 7 天',
      '我的清单',
      '收集箱',
      '毕业设计',
      '分类',
      '工作',
      '历史记录',
    ];
    for (var i = 1; i < order.length; i++) {
      expect(y(order[i]), greaterThan(y(order[i - 1])));
    }
    final footer = y('设置');
    expect(footer, lessThan(600));
    expect(y('管理'), footer);
    await tester.drag(entry('今天'), const Offset(0, -360));
    await tester.pumpAndSettle();
    expect(y('设置'), footer);
    await tester.tap(entry('生活'));
    await tester.pumpAndSettle();
    for (final dest in {
      '管理': '/manage',
      '设置': '/settings',
      '已完成': '/completed',
      '最近删除': '/trash',
    }.entries) {
      await tester.tap(find.byTooltip('打开清单导航'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(entry(dest.key));
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(entry(dest.key));
      await tester.tap(entry(dest.key));
      await tester.tap(entry(dest.key));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final page = find.byKey(ValueKey('settings-route-${dest.value}'));
      expect(page, findsOneWidget);
      expect(
        tester.getTopLeft(page).dx,
        inExclusiveRange(0, tester.view.physicalSize.width),
      );
      expect(tester.getTopLeft(entry(dest.key)), before);
      await tester.pumpAndSettle();
      expect(page, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(entry(dest.key)), before);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('生活'), findsOneWidget);
      expect(find.byType(Drawer), findsNothing);
    }
  });

  testWidgets('深色大字号下从设置返回保留侧栏，切换视图不重放跳转', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    tester.binding.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(
      tester.binding.platformDispatcher.clearTextScaleFactorTestValue,
    );
    await _pumpApp(
      tester,
      db,
      initialValues: const {'appearance.theme_mode': 'dark'},
    );
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    final drawer = find.byType(Drawer);
    expect(Theme.of(tester.element(drawer)).brightness, Brightness.dark);
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('返回'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(drawer, findsOneWidget);
    await tester.tap(find.descendant(of: drawer, matching: find.text('收集箱')));
    await tester.pumpAndSettle();
    expect(drawer, findsNothing);
    expect(find.text('收集箱'), findsOneWidget);
    expect(find.text('设置'), findsNothing);
  });

  testWidgets('隐藏我的 tab 时抽屉设置仍可打开并返回原根页', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(
      tester,
      database,
      initialValues: const {
        'shell.main_tabs': ['tasks', 'matrix', 'calendar', 'assistant'],
      },
    );

    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
    expect(find.byTooltip('返回'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    expect(container.read(mainTabProvider), MainTab.tasks);
    expect(container.read(profileRootProvider).settingsMode, isTrue);
    expect(container.read(profileRootProvider).returnTab, MainTab.tasks);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(container.read(mainTabProvider), MainTab.tasks);
    expect(container.read(profileRootProvider).settingsMode, isFalse);
    expect(container.read(profileRootProvider).returnTab, MainTab.tasks);
    expect(find.byType(Drawer), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('搜索任务'), findsOneWidget);
  });

  testWidgets('从我 tab 打开抽屉设置后隐藏我的会退出设置回根页', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('打开清单导航'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);

    await tester.tap(find.text('底栏页面'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('隐藏我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    expect(container.read(mainTabProvider), MainTab.tasks);
    expect(container.read(profileRootProvider).settingsMode, isFalse);
    expect(container.read(profileRootProvider).returnTab, MainTab.tasks);
    expect(find.byType(Drawer), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('搜索任务'), findsOneWidget);
    expect(find.text('设置'), findsNothing);
  });

  testWidgets('登录在线订阅无需选择或更换任务同步目标', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('关联与导入导出'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('日历').last);
    await tester.pumpAndSettle();
    for (final action in ['URL 订阅', 'CalDAV']) {
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      await tester.tap(find.text('去登录'));
      await tester.pumpAndSettle();
      expect(find.text('登录日历订阅'), findsOneWidget);
      expect(find.text('同步方式'), findsNothing);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  });

  testWidgets('昵称独立可编辑，三种同步入口同级，个人备份可达', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-identity-row')));
    await tester.pumpAndSettle();
    expect(find.text('编辑昵称'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('nickname-input')),
      '  小满  ',
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('小满'), findsOneWidget);
    expect(find.text('仅存本机'), findsOneWidget);
    await tester.tap(find.text('同步与备份'));
    await tester.pumpAndSettle();
    expect(find.text('同步与备份'), findsOneWidget);
    expect(find.text('个人备份'), findsOneWidget);
    expect(find.text('凭据安全'), findsNothing);
    expect(find.text('服务器地址'), findsNothing);
    expect(find.text('WebDAV'), findsOneWidget);
    await tester.tap(find.text('清辉服务器'));
    await tester.pumpAndSettle();
    expect(find.text('服务器地址'), findsOneWidget);
    expect(find.text('连接你的清辉服务端'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('S3 兼容存储'));
    await tester.pumpAndSettle();
    expect(find.text('存储服务商'), findsOneWidget);
    expect(find.text('测试连接'), findsOneWidget);
    expect(find.text('保存并同步'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('同步与备份'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  });

  testWidgets('设置子页以不透明画布滑入且连点只入栈一次', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    await _pumpApp(tester, database);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();
    final shortcut = find.byKey(const ValueKey('settings-shortcut-calendar'));
    await tester.tap(shortcut);
    await tester.tap(shortcut);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 130));
    final surface = find.byKey(
      const ValueKey('settings-route-/settings/calendar'),
    );
    expect(
      tester.getTopLeft(surface).dx,
      inExclusiveRange(0, tester.getSize(surface).width),
    );
    expect(tester.widget<ColoredBox>(surface).color.a, 1);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(surface).dx, 0);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shortcut, findsOneWidget);
  });

  testWidgets('设置子页返回后焦点恢复到入口', (tester) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final preferences = await _pumpApp(
      tester,
      database,
      initialValues: const {
        'shell.main_tabs': ['tasks', 'matrix', 'calendar', 'mine', 'assistant'],
      },
    );
    expect(preferences.getStringList('shell.main_tabs'), [
      'tasks',
      'matrix',
      'calendar',
      'mine',
      'assistant',
    ]);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    expect(container.read(mainTabProvider), MainTab.tasks);
    expect(container.read(appPreferencesProvider).mainTabs, [
      MainTab.tasks,
      MainTab.matrix,
      MainTab.calendar,
      MainTab.mine,
      MainTab.assistant,
    ]);
    expect(find.byType(QhBottomBar), findsOneWidget);
    await tester.tap(_bottomTab('我的'));
    await tester.pumpAndSettle();

    final shortcut = find.byKey(const ValueKey('settings-shortcut-appearance'));
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final inkWell = tester.widget<InkWell>(
      find.byKey(const ValueKey('settings-shortcut-appearance')),
    );
    expect(inkWell.focusNode?.hasFocus, isTrue);
  });
}

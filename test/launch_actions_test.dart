import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/app/qinghui_app.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/native_surfaces.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNativeSurfaces extends NativeSurfaces {
  _FakeNativeSurfaces(this.actions)
    : super(channel: MethodChannel('qinghui/test_${_next++}'));

  static int _next = 0;
  final List<Map<String, dynamic>> actions;

  @override
  Future<Map<String, dynamic>?> consumeLaunchAction() async {
    return actions.isEmpty ? null : actions.removeAt(0);
  }

  @override
  Future<void> ackLaunchAction(String? launchId) async {}

  @override
  Future<List<NativeTaskCommand>> consumeTaskCommands() async => const [];

  @override
  Future<void> ackTaskCommand(String commandId) async {}

  @override
  Future<Map<String, dynamic>> syncReminders(
    List<ReminderEntry> plan, {
    bool requestPermission = false,
    List<ReminderTaskState> taskStates = const [],
  }) async {
    return const {'scheduled': 0};
  }

  @override
  Future<bool> syncWidgetSnapshot(String snapshotJson) async => false;
}

Future<void> _pumpApp(
  WidgetTester tester, {
  required QhDatabase database,
  required NativeSurfaces surfaces,
}) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
        nativeSurfacesProvider.overrideWithValue(surfaces),
      ],
      child: const QinghuiApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'external task links open the current task without widget identity',
    (tester) async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final task = TaskRepository(
        database,
      ).createTask(const TaskDraft(title: '深链任务'));
      final surfaces = _FakeNativeSurfaces([
        {
          'launchId': '00000000000000000001-launch',
          'action': 'task',
          'taskId': task.id,
        },
      ]);

      await _pumpApp(tester, database: database, surfaces: surfaces);

      expect(find.byKey(const ValueKey('editor-document')), findsOneWidget);
      expect(find.text('深链任务'), findsOneWidget);
    },
  );

  testWidgets('launch actions from an old data space are rejected', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final task = TaskRepository(
      database,
    ).createTask(const TaskDraft(title: '旧空间任务'));
    final surfaces = _FakeNativeSurfaces([
      {
        'launchId': '00000000000000000002-launch',
        'action': 'task',
        'taskId': task.id,
        'dataSpaceId': 'old-space',
        'writerGeneration': 999,
      },
    ]);

    await _pumpApp(tester, database: database, surfaces: surfaces);

    expect(find.text('收到旧数据空间的入口，已拒绝'), findsOneWidget);
    expect(find.byKey(const ValueKey('editor-document')), findsNothing);
  });

  testWidgets('external calendar links focus the requested date and view', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final surfaces = _FakeNativeSurfaces([
      {
        'launchId': '00000000000000000003-launch',
        'action': 'calendar',
        'date': '2026-12-20',
        'view': 'day',
      },
    ]);

    await _pumpApp(tester, database: database, surfaces: surfaces);

    expect(find.text('12月20日 星期日'), findsOneWidget);
  });

  testWidgets('volatile launch actions report that they were not persisted', (
    tester,
  ) async {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final surfaces = _FakeNativeSurfaces([
      {
        'launchId': '00000000000000000004-launch',
        'action': 'today',
        'volatile': true,
      },
    ]);

    await _pumpApp(tester, database: database, surfaces: surfaces);

    expect(find.text('存储空间不足，本次入口仅在当前进程处理'), findsOneWidget);
  });
}

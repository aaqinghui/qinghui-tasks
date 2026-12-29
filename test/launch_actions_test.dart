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
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/application/habit_controller.dart';
import 'package:qinghui_tasks/platform/native_surfaces.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNativeSurfaces extends NativeSurfaces {
  _FakeNativeSurfaces(this.actions)
    : super(channel: MethodChannel('qinghui/test_${_next++}'));

  static int _next = 0;
  final List<Map<String, dynamic>> actions;
  List<ReminderEntry> upcoming = const [];
  bool denied = false;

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
    upcoming = plan;
    if (denied) return const {'notificationsAllowed': false};
    return const {'scheduled': 0};
  }

  @override
  Future<bool> syncWidgetSnapshot(String snapshotJson) async => false;
}

Future<void> _pumpApp(
  WidgetTester tester, {
  required QhDatabase database,
  required NativeSurfaces surfaces,
  Map<String, Object> initial = const {},
}) async {
  SharedPreferences.setMockInitialValues(initial);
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
  testWidgets('HUI32 已过期的习惯提醒不进入详情也不写入', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final r = HabitRepository(db);
    final surfaces = _FakeNativeSurfaces([
      {
        'action': 'habit',
        'dataSpaceId': 'habit-demo',
        'writerGeneration': 1,
        'habitId': 'removed',
        'occurrenceDate': r.today,
        'launchId': 'habit-expired',
      },
    ]);
    await _pumpApp(
      tester,
      database: db,
      surfaces: surfaces,
      initial: {
        'native.data_space_id': 'habit-demo',
        'native.writer_generation': 1,
      },
    );
    expect(find.text('这条习惯提醒已失效'), findsOneWidget);
    expect(r.rows('day'), isEmpty);
  });
  testWidgets('HUI22 拒绝系统提醒权限仍保留已保存的习惯', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final r = HabitRepository(db);
    final id = r.create(const HabitDraft(name: '晚读', reminders: [600]));
    final surfaces = _FakeNativeSurfaces([])..denied = true;
    await _pumpApp(tester, database: db, surfaces: surfaces);
    expect(find.textContaining('未开启通知权限'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(r.rows('habit'), hasLength(1));
    expect(r.one(id).habit.reminders, [600]);
  });

  testWidgets('H08 习惯计划不包含任务 ID 或正文，达标后移除当天提醒', (tester) async {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = HabitRepository(db);
    final id = repo.create(
      const HabitDraft(name: '保密习惯', reminders: [600, 1200]),
    );
    final surfaces = _FakeNativeSurfaces([]);
    await _pumpApp(tester, database: db, surfaces: surfaces);
    final first = surfaces.upcoming.map((e) => e.toJson()).toList();
    expect(first, isNotEmpty);
    expect(
      first.every(
        (e) =>
            e['kind'] == 'habit' &&
            e['habitId'] == id &&
            !e.containsKey('taskId'),
      ),
      isTrue,
    );
    expect(first.toString(), isNot(contains('保密习惯')));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QinghuiApp)),
    );
    container
        .read(habitRevisionProvider.notifier)
        .run((r) => r.record(id, r.today));
    await tester.pumpAndSettle();
    expect(
      surfaces.upcoming.where((e) => e.occurrenceDate == repo.today),
      isEmpty,
    );
    expect(surfaces.upcoming, isNotEmpty);
  });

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

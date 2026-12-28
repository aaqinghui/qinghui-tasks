// Failure injection at the real controller/storage boundary. Each fixture
// models one physical host and two independently scheduled Dart engines.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/application/desktop_controller.dart';
import 'package:qinghui_tasks/application/habit_controller.dart';
import 'package:qinghui_tasks/domain/models/habit.dart';
import 'package:qinghui_tasks/domain/models/desktop_widget.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/task_definition.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/desktop_store.dart';
import 'package:qinghui_tasks/data/repositories/habit_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late QhDatabase tasks;
  late SharedPreferences prefs;
  late Map<String, dynamic> host;
  late List<Map<String, dynamic>> jobs, frames;
  late List<String> calls;
  late Set<String> fail;
  late DesktopController control;
  late ProviderContainer ui;
  late String barrier;
  late List<List<dynamic>> reminders;
  late String pause;
  late Completer<void> entered, release;
  const channel = MethodChannel('qinghui/native_surfaces');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  ProviderContainer engine() {
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        qhDatabaseProvider.overrideWithValue(tasks),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() async {
    root = Directory.systemTemp.createTempSync('desk-review-');
    addTearDown(() => root.deleteSync(recursive: true));
    tasks = QhDatabase.inMemory();
    addTearDown(tasks.close);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    host = {'key': 'physical', 'kind': 'today', 'guard': '', 'size': '4×2'};
    jobs = [];
    frames = [];
    calls = [];
    fail = {};
    reminders = [];
    barrier = '';
    pause = '';
    entered = Completer<void>();
    release = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'syncReminders') {
        expect(call.arguments['requestPermission'], isFalse);
        reminders.add(jsonDecode(call.arguments['plan']));
        if (fail.contains('cancel')) return '{"failed":0,"cancelFailed":1}';
        if (fail.contains('unknown')) return '{"failed":0,"unknown":1}';
        return fail.contains('reminders') ? '{"failed":1}' : '{"scheduled":1}';
      }
      final body =
          jsonDecode(call.arguments['payload']) as Map<String, dynamic>;
      final op = body['op'] as String;
      calls.add(op);
      if (op == pause) {
        pause = '';
        final snap = Map.of(host);
        entered.complete();
        await release.future;
        if (op == 'inspect') {
          return jsonEncode({
            'root': root.path,
            'hosts': [snap],
            'complete': true,
          });
        }
      }
      if (fail.contains(op)) throw PlatformException(code: 'injected');
      if (op == 'location') return jsonEncode({'root': root.path});
      if (op == 'inspect') {
        return jsonEncode({
          'root': root.path,
          'os': 'ohos',
          'hosts': [host],
          'complete': true,
          'queued': jobs.isNotEmpty,
          'frozen': barrier,
        });
      }
      if (op == 'queue') return jsonEncode({'actions': jobs});
      if (op == 'ack') jobs.removeWhere((a) => a['launchId'] == body['token']);
      if (op == 'protect') {
        if (body['guard'] != host['guard']) return '{"ok":false}';
        host['guard'] = body['next'];
      }
      if (op == 'freeze') {
        barrier = body['token'];
        return jsonEncode({'ok': true, 'token': barrier});
      }
      if (op == 'reset' || op == 'resume') {
        if (body['token'] != barrier || barrier.isEmpty) return '{"ok":false}';
        final token = barrier;
        if (op == 'reset') host['guard'] = 'revoked';
        barrier = '';
        return jsonEncode({'ok': true, 'token': token});
      }
      if (op == 'publish') {
        expect(barrier, isEmpty);
        frames.add(body);
      }
      return '{"ok":true}';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    ui = engine();
    control = ui.read(desktopControllerProvider.notifier);
  });
  DeskState state() => ui.read(desktopControllerProvider);
  Future<void> bind({bool private = false}) async {
    await control.refresh();
    await control.save(
      state().cards.single,
      DesktopConfig(DeskKind.today, {
        'private': private,
        'theme': 'dark',
        'alias': '本机名称',
      }),
    );
  }

  test(
    'R05 R06 reject an unreadable job and replan reminders, even after an interrupted receipt',
    () async {
      final tc = ui.read(taskControllerProvider.notifier);
      final now = DateTime.now();
      final first = tc.createTask(
        TaskDraft(
          title: '先完成',
          dueDate: now.add(const Duration(days: 1)),
          dueTimeMinutes: 600,
        ),
      );
      final other = tc.createTask(
        TaskDraft(
          title: '仍然提醒',
          dueDate: now.add(const Duration(days: 1)),
          dueTimeMinutes: 650,
        ),
      );
      host['kind'] = 'list';
      await control.refresh();
      await control.save(
        state().cards.single,
        DesktopConfig(DeskKind.list, {'source': 'all', 'add': false}),
      );
      final op = {
        'launchId': 'a1',
        'key': 'physical',
        'guard': host['guard'],
        'target': 'check',
        'taskId': first.id,
        'definitionKey': taskOccurrenceKey(first),
        'version': first.version,
        'issuedAt': now.millisecondsSinceEpoch,
        'until': now.millisecondsSinceEpoch + 60000,
      };
      jobs.addAll([
        {
          ...op,
          'launchId': 'bad',
          'issuedAt': 9999999999999999,
          'until': 99999999999999999,
        },
        op,
      ]);
      fail.add('reminders');
      await control.refresh();
      expect(
        ui.read(taskRepositoryProvider).findById(first.id)!.completed,
        isTrue,
      );
      expect(jobs, isEmpty);
      expect(reminders.single.map((x) => x['taskId']), [other.id]);
      fail.clear();
      await control.refresh();
      expect(reminders.length, 2);
      expect(reminders.last.map((x) => x['taskId']), [other.id]);
    },
  );
  test(
    'R07 foreground retry requires a live placement and cannot replay a completed row',
    () async {
      final task = ui
          .read(taskControllerProvider.notifier)
          .createTask(TaskDraft(title: '确认一次', dueDate: DateTime.now()));
      await bind();
      final card = state().cards.single;
      expect(await control.confirmCompletion(card, task), isTrue);
      expect(await control.confirmCompletion(card, task), isFalse);
      expect(
        ui.read(taskRepositoryProvider).findById(task.id)!.version,
        task.version + 1,
      );
    },
  );
  test(
    'A07 completing from desktop preserves the other habit alarms without exposing their titles',
    () async {
      final repo = ui.read(habitRepositoryProvider);
      final id = repo.create(
        const HabitDraft(name: '私密习惯名称', reminders: [600]),
      );
      final task = ui
          .read(taskControllerProvider.notifier)
          .createTask(TaskDraft(title: '普通待办', dueDate: DateTime.now()));
      await bind();
      final now = DateTime.now();
      jobs.add({
        'launchId': 'one-tap',
        'key': 'physical',
        'guard': host['guard'],
        'target': 'check',
        'taskId': task.id,
        'definitionKey': taskOccurrenceKey(task),
        'version': task.version,
        'issuedAt': now.millisecondsSinceEpoch,
        'until': now.millisecondsSinceEpoch + 60000,
      });
      final bg = engine().read(desktopControllerProvider.notifier);
      await bg.refresh();
      expect(jobs, isEmpty);
      expect(
        ui.read(taskRepositoryProvider).findById(task.id)!.completed,
        isTrue,
      );
      final plan = reminders.single;
      expect(plan, isNotEmpty);
      expect(
        plan.every((item) => item['kind'] == 'habit' && item['habitId'] == id),
        isTrue,
      );
      expect(jsonEncode(plan), isNot(contains('私密习惯名称')));
      expect(repo.one(id).day(now).done, isFalse);
    },
  );
  for (final failure in ['cancel', 'unknown']) {
    test(
      'A07 preserve retry on a $failure receipt without replaying completion',
      () async {
        final task = ui
            .read(taskControllerProvider.notifier)
            .createTask(TaskDraft(title: '待重试', dueDate: DateTime.now()));
        await bind();
        fail.add(failure);
        expect(
          await control.confirmCompletion(state().cards.single, task),
          isTrue,
        );
        expect(control.needsBackgroundRetry, isTrue);
        fail.clear();
        await control.refresh();
        expect(reminders, hasLength(2));
        expect(control.needsBackgroundRetry, isFalse);
        expect(
          ui
              .read(taskRepositoryProvider)
              .activities(taskId: task.id, kinds: {'complete'}),
          hasLength(1),
        );
      },
    );
  }
  test('R17 an old identification stop cannot stop a newer session', () async {
    await bind();
    final card = state().cards.single;
    await control.identify(card);
    final previous = state().identifyId;
    await control.identify(card);
    final next = state().identifyId;
    expect(next, isNot(previous));
    calls.clear();
    await control.identify(card, stop: true, expected: previous);
    expect(state().identifyId, next);
    expect(calls, isNot(contains('identify')));
    await control.identify(card, stop: true, expected: next);
    expect(state().identifying, isNull);
  });
  test(
    'R01 lost Form metadata must not restore a second legacy plaintext binding',
    () async {
      await bind(private: true);
      host = {
        'kind': 'today',
        'key': 'another',
        'guard': '',
        'legacy': true,
        'size': '4×2',
      };
      await control.refresh();
      expect(state().cards.single.config, isNull);
      expect(frames.last['windows'], isEmpty);
    },
  );
  test(
    'R02 reset or inventory failure must not expose stale settings',
    () async {
      await bind();
      await control.add(DesktopConfig(DeskKind.list, {'source': 'all'}));
      fail = {'reset', 'inspect'};
      await expectLater(control.resetScope(), throwsA(anything));
      expect(barrier, isNotEmpty);
      await control.refresh();
      expect(state().cards, isEmpty);
      expect(state().draft, isNull);
    },
  );
  test(
    'R04 a delayed inventory cannot clear a newer private binding',
    () async {
      await bind();
      final background = engine().read(desktopControllerProvider.notifier);
      await background.refresh();
      pause = 'inspect';
      final late = background.refresh();
      await entered.future;
      await control.save(
        state().cards.single,
        DesktopConfig(DeskKind.today, {'private': true}),
      );
      release.complete();
      await late;
      await control.refresh();
      expect(state().cards.single.config?.private, isTrue);
    },
  );
  test(
    'R04 queue suspended during privacy handoff must not mutate the task',
    () async {
      final t = ui
          .read(taskControllerProvider.notifier)
          .createTask(TaskDraft(title: '会议', dueDate: DateTime.now()));
      await bind();
      final background = engine().read(desktopControllerProvider.notifier);
      await background.refresh();
      jobs.add({
        'launchId': 'frozen',
        'key': 'physical',
        'guard': host['guard'],
        'taskId': t.id,
        'target': 'check',
        'definitionKey': taskOccurrenceKey(t),
        'version': t.version,
        'issuedAt': DateTime.now().millisecondsSinceEpoch,
        'until': DateTime.now().millisecondsSinceEpoch + 60000,
      });
      pause = 'queue';
      final late = background.refresh();
      await entered.future;
      await control.save(
        state().cards.single,
        DesktopConfig(DeskKind.today, {'private': true}),
      );
      release.complete();
      await late;
      await control.refresh();
      expect(ui.read(taskRepositoryProvider).findById(t.id)!.isOpen, isTrue);
    },
  );
  test(
    'R14 source retirement blocks a failed publication and requires explicit rebind',
    () async {
      final p = ui.read(taskControllerProvider.notifier).createProject('临时清单');
      host['kind'] = 'list';
      await control.refresh();
      await control.save(
        state().cards.single,
        DesktopConfig(DeskKind.list, {'source': 'project', 'projectId': p.id}),
      );
      final guard = host['guard'];
      ui.read(taskRepositoryProvider).updateProject(id: p.id, archived: true);
      ui.read(taskControllerProvider.notifier).refresh();
      fail.add('publish');
      await control.refresh();
      expect(host['guard'], isNot(guard));
      fail.clear();
      ui.read(taskRepositoryProvider).updateProject(id: p.id, archived: false);
      ui.read(taskControllerProvider.notifier).refresh();
      await control.refresh();
      expect(state().cards.single.config, isNull);
      expect(frames.last['windows'], isEmpty);
    },
  );
  test(
    'R15 publication sequence persists across independent engines and clock corrections',
    () async {
      final early = DesktopStore(root.path), late = DesktopStore(root.path);
      addTearDown(early.close);
      addTearDown(late.close);
      final n = early.nextSequence();
      expect(late.nextSequence(), n + 1);
      expect(early.nextSequence(), n + 2);
    },
  );
  test(
    'R19 aborted or empty imports keep settings, actual replacement keeps only safe appearance',
    () async {
      await bind();
      final before = state().cards.single;
      await control.importWithProtection(() => false);
      expect(state().cards.single.config?.alias, before.config?.alias);
      await expectLater(
        control.importWithProtection(() => throw const FormatException()),
        throwsFormatException,
      );
      expect(barrier, isEmpty);
      expect(state().cards.single.host.guard, before.host.guard);
      await control.importWithProtection(() => true);
      await control.refresh();
      expect(state().cards.single.config, isNull);
      expect(state().cards.single.initial.theme, 'dark');
      expect(state().cards.single.initial.alias, isEmpty);
    },
  );
}

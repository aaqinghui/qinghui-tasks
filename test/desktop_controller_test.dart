import 'dart:convert';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/task_definition.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/application/desktop_controller.dart';
import 'package:qinghui_tasks/domain/models/desktop_widget.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';

void main() {
  test(
    'native checkbox queue completes the exact task once and validates the placement',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
          qhDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);
      const channel = MethodChannel('qinghui/native_surfaces');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final task = container
          .read(taskControllerProvider.notifier)
          .createTask(TaskDraft(title: '队列提交', dueDate: DateTime.now()));
      String guard = '';
      Map<String, dynamic>? pending;
      int acks = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        final body = jsonDecode(call.arguments['payload']);
        switch (body['op']) {
          case 'inspect':
            return jsonEncode({
              'root': ':memory:',
              'os': 'android',
              'queued': pending != null,
              'complete': true,
              'hosts': [
                {
                  'key': 'a',
                  'kind': 'today',
                  'legacy': true,
                  'guard': guard,
                  'size': '4×2',
                },
              ],
            });
          case 'protect':
            guard = body['next'];
          case 'queue':
            return jsonEncode({
              'actions': [pending],
            });
          case 'ack':
            acks++;
        }
        return '{"ok":true}';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final ctrl = container.read(desktopControllerProvider.notifier);
      await ctrl.refresh();
      pending = {
        'launchId': 'd-1',
        'key': 'a',
        'guard': 'stale',
        'target': 'check',
        'taskId': task.id,
        'definitionKey': taskOccurrenceKey(task),
        'version': task.version,
        'issuedAt': DateTime.now().millisecondsSinceEpoch,
        'until': DateTime.now()
            .add(const Duration(days: 1))
            .millisecondsSinceEpoch,
      };
      await ctrl.refresh();
      final repo = container.read(taskRepositoryProvider);
      expect(repo.findById(task.id)!.completed, isFalse);
      pending['guard'] = guard;
      await ctrl.refresh();
      expect(repo.findById(task.id)!.completed, isTrue);
      await ctrl.refresh();
      expect(repo.findById(task.id)!.version, task.version + 1);
      expect(acks, 3);
    },
  );
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'native protection precedes configuration, cancelled or ambiguous additions cannot replace a card',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
          qhDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);
      const channel = MethodChannel('qinghui/native_surfaces');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final hosts = <Map<String, dynamic>>[];
      final calls = <String>[];
      final latest = <String, Map<String, dynamic>>{};
      bool reject = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method != 'desktopWidgets') return null;
        final json = jsonDecode(call.arguments['payload']);
        final op = json['op'] as String;
        calls.add(op);
        if (op == 'inspect') {
          return jsonEncode({
            'os': 'android',
            'root': ':memory:',
            'hosts': hosts,
            'complete': true,
            'pin': true,
          });
        }
        if (op == 'protect') {
          if (reject) return '{"ok":false}';
          hosts.singleWhere((h) => h['key'] == json['key'])['guard'] =
              json['next'];
        }
        if (op == 'publish') latest[json['key']] = json;
        return '{"ok":true}';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final control = container.read(desktopControllerProvider.notifier);
      DeskState read() => container.read(desktopControllerProvider);
      await control.refresh();
      final config = DesktopConfig(DeskKind.today, {'size': '4×4'});
      await control.add(config);
      expect(read().draft, isNotNull);
      expect(read().cards, isEmpty);
      await control.continueAdding();
      expect(calls.where((op) => op == 'pin'), hasLength(2));
      expect(read().draft?.suggestedSize, '4×4');
      hosts.addAll([
        for (final id in ['a', 'b'])
          {
            'kind': 'today',
            'key': id,
            'size': '2×2',
            'guard': '',
            'legacy': id == 'b',
          },
      ]);
      await control.refresh();
      expect(read().candidates.length, 2);
      expect(await control.continueAdding(), isFalse);
      expect(calls.where((op) => op == 'pin'), hasLength(2));
      expect(read().cards.every((c) => c.config == null), isTrue);
      await control.save(read().cards.first, config, claim: true);
      expect(read().draft, isNull);
      expect(read().message, contains('2×2'));
      final a = read().cards.first;
      reject = true;
      await expectLater(
        control.save(a, config.withValues({'private': true})),
        throwsA(isA<StateError>()),
      );
      expect(read().cards.first.config!.private, isFalse);
      reject = false;
      calls.clear();
      await control.save(a, config.withValues({'private': true}));
      expect(calls.indexOf('protect'), lessThan(calls.indexOf('publish')));
      expect(latest['a']!['windows'].first['private'], isTrue);
      expect(read().cards.last.config, isNull);
      await expectLater(control.save(a, config), throwsA(isA<StateError>()));
    },
  );
}

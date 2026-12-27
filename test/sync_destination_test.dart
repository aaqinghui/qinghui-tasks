// Manual task refresh must never accidentally target the Qinghui account.
// Use the real controller, ledger and two independent transport fixtures.
// That includes refresh during an outstanding file upload.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/application/agent_controller.dart';
import 'package:qinghui_tasks/application/s3_controller.dart';
import 'package:qinghui_tasks/application/sync_controller.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 's3_sync_test.dart' as f;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'task refresh follows the confirmed file destination without HTTP login',
    () async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final secure = MemoryAgentCredentialStore();
      final bucket = f.Bucket();
      final repo = TaskRepository(db);
      final service = S3Service(repo, secure, factory: (_, _, _) => bucket);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          qhDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          agentCredentialStoreProvider.overrideWithValue(secure),
          s3ServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);
      final http = container.read(syncControllerProvider.notifier);
      final file = container.read(s3ControllerProvider.notifier);
      await file.ready;
      await file.save(f.config, 'access', 'key', confirm: (_) async => true);
      repo.createTask(const TaskDraft(title: '刷新到文件'));
      final before = bucket.writes;
      expect(await http.pullToRefresh(), SyncPullOutcome.completed);
      expect(bucket.writes, before + 1);
      expect(bucket.objects.values.single, contains('刷新到文件'));
    },
  );
}

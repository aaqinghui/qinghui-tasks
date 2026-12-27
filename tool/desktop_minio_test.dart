// Opt-in only. flutter test tool/desktop_minio_test.dart with an isolated
// loopback MinIO, empty widget-smoke bucket and throwaway test credentials.
// No platform account or saved app connection is read.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/sync/s3_wire.dart';
import 'package:qinghui_tasks/data/sync/s3_service.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';
import 'desktop_roundtrip.dart';

void main() {
  test('desktop tasks through an isolated local MinIO bucket', () async {
    final port = int.parse(Platform.environment['QH_TEST_DESKTOP_MINIO_PORT']!);
    final target = S3Config(
      provider: S3Provider.minio,
      endpoint: 'http://127.0.0.1:$port',
      region: 'us-east-1',
      bucket: 'widget-smoke',
      key: 'checks/${DateTime.now().microsecondsSinceEpoch}/tasks.json',
      allowInsecure: true,
    );
    final a = QhDatabase.inMemory(), b = QhDatabase.inMemory();
    addTearDown(a.close);
    addTearDown(b.close);
    final first = S3Service(TaskRepository(a), MemoryAgentCredentialStore());
    final second = S3Service(TaskRepository(b), MemoryAgentCredentialStore());
    for (final s in [first, second]) {
      await s.save(
        target,
        Platform.environment['QH_TEST_DESKTOP_MINIO_USER']!,
        Platform.environment['QH_TEST_DESKTOP_MINIO_PASSWORD']!,
      );
    }
    await desktopRoundTrip(
      first.repo,
      second.repo,
      () async {
        await first.sync();
      },
      () async {
        await second.sync();
      },
    );
    expect(first.conflicts, isEmpty);
    expect(second.conflicts, isEmpty);
  });
}

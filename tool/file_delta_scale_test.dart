// Opt-in, synthetic two-client volume test. No external credentials.
// Separate steady-state uploads from the cost of initial replication.
// Report body bytes and wall-clock latency independently for both directions.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import '../test/webdav_roundtrip_test.dart' show DavCloud, DavDevice;
import '../test/webdav_transport_test.dart' as dav;

void main() {
  test('incremental file transfer at volume', () async {
    final count = int.parse(Platform.environment['QH_DELTA_ROWS'] ?? '10000');
    final rounds = int.parse(Platform.environment['QH_DELTA_ROUNDS'] ?? '1');
    final tmp = await Directory.systemTemp.createTemp('delta-volume-');
    final cloud = DavCloud();
    final a = DavDevice('${tmp.path}/a', cloud),
        b = DavDevice('${tmp.path}/b', cloud);
    await a.open();
    await b.open();
    addTearDown(() {
      a.db.close();
      b.db.close();
      tmp.deleteSync(recursive: true);
    });
    a.repo.runInTransaction(() {
      for (int i = 0; i < count; i++) {
        a.repo.createTask(TaskDraft(title: '合成任务 $i'), id: 'volume-$i');
      }
    });
    final c = dav.config();
    int putBytes() => cloud.requests
        .where((r) => r.method == 'PUT')
        .fold(0, (sum, r) => sum + r.bodyBytes.length);
    await a.service.saveAndSync(
      c,
      c.username,
      'fixture',
      incremental: true,
      confirm: (_) async => true,
    );
    final first = putBytes();
    cloud.requests.clear();
    await b.service.saveAndSync(
      c,
      c.username,
      'fixture',
      incremental: true,
      confirm: (_) async => true,
    );
    expect(b.repo.listActive().length, count);
    expect(putBytes(), 0);
    final sizes = <int>[], latencies = <int>[];
    for (var n = 0; n < rounds; n++) {
      cloud.requests.clear();
      final src = n.isEven ? a : b, dst = n.isEven ? b : a;
      final id = 'volume-${n % count}';
      final title = '编辑 $n';
      final before = src.repo.findById(id)!;
      src.repo.saveTask(before.copyWith(title: title));
      final clock = Stopwatch()..start();
      await src.service.sync();
      sizes.add(putBytes());
      expect(sizes.last, inInclusiveRange(1, 32768));
      cloud.requests.clear();
      await dst.service.sync();
      expect(dst.repo.findById(id)!.title, title);
      expect(putBytes(), 0);
      latencies.add(clock.elapsedMilliseconds);
    }
    cloud.requests.clear();
    final idle = Stopwatch()..start();
    await a.service.sync();
    final ms = idle.elapsedMilliseconds;
    expect(putBytes(), 0);
    expect(
      cloud.requests.where((r) => r.url.path.contains('/parts/')),
      isEmpty,
    );
    stdout.writeln(
      jsonEncode({
        'rows': count,
        'firstBytes': first,
        'editBytes': sizes,
        'roundTripMs': latencies,
        'idleMs': ms,
        'idleRequests': cloud.requests.length,
        'peakRss': ProcessInfo.maxRss,
      }),
    );
  }, timeout: const Timeout(Duration(minutes: 15)));
}

// Host-only synthetic volume fixture, independent of any real account.
// Capture cold and warm time, emitted bytes, peak process RSS, and writes.
// Shared preferences, system credentials and the user's data are never read.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';

import '../test/webdav_roundtrip_test.dart';
import '../test/webdav_transport_test.dart' as dav;

void main() {
  test('10k tasks round-trip with a single subsequent edit', () async {
    final tmp = await Directory.systemTemp.createTemp('dav-size-');
    final cloud = DavCloud();
    final a = DavDevice('${tmp.path}/a', cloud);
    final b = DavDevice('${tmp.path}/b', cloud);
    await a.open();
    await b.open();
    addTearDown(() {
      a.db.close();
      b.db.close();
      tmp.deleteSync(recursive: true);
    });
    a.repo.runInTransaction(() {
      for (var i = 0; i < 10000; i++) {
        a.repo.createTask(TaskDraft(title: '合成任务 $i'), id: 'synthetic-$i');
      }
    });
    final clock = Stopwatch()..start();
    await a.confirm(dav.config());
    final first = clock.elapsedMilliseconds;
    await b.confirm(dav.config());
    await b.restart();
    expect(b.repo.listActive(), hasLength(10000));
    final receive = clock.elapsedMilliseconds - first;
    await a.service.sync();
    final baseline = cloud.uploads;
    clock.reset();
    await a.service.sync();
    expect(cloud.uploads, baseline);
    final warm = clock.elapsedMilliseconds;
    clock.reset();
    b.repo.saveTask(b.repo.findById('synthetic-9999')!.copyWith(title: '改期'));
    await b.service.sync();
    await a.service.sync();
    expect(a.repo.findById('synthetic-9999')!.title, '改期');
    final metrics = {
      'firstMs': first,
      'receiveAndReopenMs': receive,
      'warmMs': warm,
      'editRoundTripMs': clock.elapsedMilliseconds,
      'peakProcessRss': ProcessInfo.maxRss,
      'bytes': utf8.encode(cloud.files.values.first).length,
      'requests': cloud.requests.length,
    };
    stdout.writeln(jsonEncode(metrics));
  }, timeout: const Timeout(Duration(minutes: 6)));
}

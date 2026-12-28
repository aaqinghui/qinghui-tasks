// Isolated, synthetic local-database transfer test. No network calls, account
// data or user files. The output describes host-process resources only.
// The preview is replayed after reopening and the exported CSV parsed anew.
import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/transfer/task_csv.dart';
import 'package:qinghui_tasks/domain/transfer/export_scope.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';

void main() {
  test('10000-row file import, relaunch, dedup and CSV round trip', () {
    final tmp = Directory.systemTemp.createTempSync('qh-transfer-scale-');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final path = '${tmp.path}/transfer.sqlite';
    var db = QhDatabase.open(path);
    addTearDown(() => db.close());
    final source = StringBuffer(
      'id,title,project,note,start_date,start_time\r\n',
    );
    for (var i = 0; i < 10000; i++) {
      source.write('$i,任务 $i,项目 ${i % 20},"第一行,备注\n第二行",2027-01-02,09:00\r\n');
    }
    final text = source.toString();
    final timer = Stopwatch()..start();
    var store = TransferStore(db);
    final preview = store.preview(TaskCsv.parse(text), text);
    expect(preview.selected().length, 10000);
    final parseMs = timer.elapsedMilliseconds;
    final result = store.commit(preview, mute: true);
    expect(result.count, 10000);
    final commitMs = timer.elapsedMilliseconds - parseMs;
    db.close();
    db = QhDatabase.open(path);
    store = TransferStore(db);
    expect(store.preview(TaskCsv.parse(text), text).duplicates.length, 10000);
    final rows = store.tasks.listActive();
    final csv = TaskCsv.encode(
      const ExportScope().select(rows).tasks,
      projectNames: {for (final p in store.tasks.listProjects()) p.id: p.name},
    );
    final back = TaskCsv.parse(csv);
    expect(back.rows.length, 10000);
    expect(
      back.rows.every(
        (r) => r.task.note == '第一行,备注\n第二行' && !r.task.scheduleReminderEnabled,
      ),
      true,
    );
    stdout.writeln(
      jsonEncode({
        'rows': rows.length,
        'previewMs': parseMs,
        'commitMs': commitMs,
        'totalMs': timer.elapsedMilliseconds,
        'csvBytes': utf8.encode(csv).length,
        'maxRss': ProcessInfo.maxRss,
      }),
    );
  }, timeout: const Timeout(Duration(minutes: 10)));
}

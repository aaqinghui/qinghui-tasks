import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/desktop_widget.dart';
import 'package:qinghui_tasks/data/desktop_store.dart';

void main() {
  test(
    'two equal cards remain independently addressable through restore, ID reuse and a cancelled pin',
    () {
      final dir = Directory.systemTemp.createTempSync('desk-host-');
      addTearDown(() => dir.deleteSync(recursive: true));
      var db = DesktopStore(dir.path);
      final hosts = [
        for (final id in ['a', 'b']) DeskHost(id, DeskKind.today, '4×2', ''),
      ];
      db.reconcile(hosts, 's', complete: true);
      final a = db.get('a')!, b = db.get('b')!;
      expect(a.number, isNot(b.number));
      final conf = DesktopConfig(DeskKind.today, {'private': true});
      db.bind(a, conf, 'ga', 's');
      db.request(conf, 's', hosts, 'r');
      db.close();
      db = DesktopStore(dir.path);
      addTearDown(db.close);
      expect(db.get('a')!.config!.private, isTrue);
      expect(db.get('b')!.config, isNull);
      expect(db.requestId, 'r');
      expect(db.candidates(hosts), isEmpty);
      db.discard();
      db.reconcile([hosts.first.withGuard('ga')], 's', complete: false);
      expect(db.get('b'), isNotNull);
      db.reconcile([hosts.first.withGuard('ga')], 's', complete: true);
      expect(db.get('b'), isNull);
      db.reconcile([hosts.first.withGuard('newer')], 's', complete: true);
      expect(db.get('a')!.config, isNull);
    },
  );
  test(
    'pin cancellation, replacement and space switch never bind the previous configuration',
    () {
      final db = DesktopStore(':memory:');
      addTearDown(db.close);
      final config = DesktopConfig(DeskKind.list, {
        'projectId': 'p',
        'source': 'project',
      });
      db.request(config, 's', [], 'old');
      db.discard();
      final h = DeskHost('c', DeskKind.list, '2×2', '', request: 'old');
      db.reconcile([h], 's', complete: true);
      expect(db.get('c')!.config, isNull);
      db.bind(db.get('c')!, config, 'token', 's');
      db.request(config, 's', [h], 'new');
      db.reconcile([h.withGuard('token')], 'different', complete: true);
      expect(db.get('c')!.config, isNull);
      expect(db.requestId, isNull);
    },
  );
}

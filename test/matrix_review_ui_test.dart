// Full-page entry and the paused-target escape route, using real SQLite.
// Semantic controls must remain reachable even without the previous account
// or an active connection to its remote location.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/application/task_controller.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/features/matrix/matrix_sync_card.dart';

void main() {
  for (final kind in ['flight', 'conflict']) {
    testWidgets('同步位置已暂停，取消不放行，确认封存保留原始 $kind 后可切换', (tester) async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final ledger = TaskRepository(db).ledger;
      ledger.complete(
        ledger.begin(
          's3',
          'one',
          previous: ledger.lease,
          revision: ledger.revision,
        ),
      );
      ledger.put('one', 'matrix:$kind', 'frozen');
      ledger.pause();
      expect(() => ledger.checkSwitch('webdav', 'two'), throwsException);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [qhDatabaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: Scaffold(body: MatrixSyncCard())),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      expect(find.text('封存待核对记录'), findsOneWidget);
      await tap('封存待核对记录');
      await tap('取消');
      expect(() => ledger.checkSwitch('webdav', 'two'), throwsException);
      await tap('封存待核对记录');
      await tap('确认封存');
      expect(ledger.get('one', 'matrix:$kind'), 'frozen');
      expect(ledger.get('one', 'matrix:grant'), isNull);
      ledger.checkSwitch('webdav', 'two');
    });
  }
}

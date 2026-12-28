import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/transfer/transfer_store.dart';
import 'package:qinghui_tasks/domain/transfer/task_csv.dart';

void main() {
  late QhDatabase db;
  late TransferStore store;
  const csv = 'id,title,parent_id\np,父,\nc,子,p\na,独立,';
  setUp(() {
    db = QhDatabase.inMemory();
    store = TransferStore(db);
    db.raw.execute(
      "UPDATE sync_authority SET source='http',channel='http',phase='active'",
    );
    final result = store.commit(store.preview(TaskCsv.parse(csv), csv));
    store.tasks.markMutationsDone(
      store.tasks.pendingMutations().map((r) => r['mutation_id'] as String),
    );
    expect(store.undo(result.id), 3);
  });
  tearDown(() => db.close());
  for (final local in [true, false]) {
    test('R07 conflicting parent freezes original children, local=$local', () {
      final repo = store.tasks;
      final parent = repo.listTrash().singleWhere((t) => t.title == '父');
      final pending = repo.pendingMutations();
      final p = pending.singleWhere((r) => r['entity_id'] == parent.id);
      repo.markMutationConflict(p['mutation_id'] as String, {
        'id': parent.id,
        'title': '父',
        'version': 2,
        'projectId': parent.projectId,
      });
      expect(
        repo.pendingMutations().map(
          (r) => repo.findById(r['entity_id'] as String)!.title,
        ),
        ['独立'],
      );
      final id = repo.listConflicts().single.id;
      if (local) {
        repo.resolveConflictKeepingLocal(id);
        final retry = repo
            .pendingMutations()
            .where(
              (e) => repo.findById(e['entity_id'] as String)!.title != '独立',
            )
            .toList();
        expect(retry, hasLength(2));
        expect(
          retry
              .map((e) => jsonDecode(e['payload'] as String)['importUndo'])
              .toSet(),
          {jsonDecode(p['payload'] as String)['importUndo']},
        );
        expect(retry.last['entity_id'], parent.id);
      } else {
        repo.resolveConflictWithServer(id);
        expect(
          repo.listActive().singleWhere((e) => e.title == '子').parentId,
          parent.id,
        );
        expect(repo.findById(parent.id)!.deleted, isFalse);
      }
    });
  }
  test(
    'R08 restore cannot pass a guarded delete, purge cannot erase its evidence',
    () {
      final repo = store.tasks;
      final free = repo.listTrash().singleWhere((t) => t.title == '独立');
      repo.restoreFromTrash(free.id);
      expect(
        repo
            .pendingMutations()
            .where((r) => r['entity_id'] == free.id)
            .map((r) => r['operation']),
        ['delete'],
      );
      repo.purgeExpiredTrash(
        1,
        now: DateTime.now().add(const Duration(days: 50)),
      );
      expect(repo.listTrash(), hasLength(2));
    },
  );
}

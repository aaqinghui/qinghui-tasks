// Confirm that definitive rejection releases the frozen request.
// Uncertain transport failures must still replay byte-identical intentions.
// A malformed remote value can only be repaired by explicit user action.
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/repositories/nickname_repository.dart';
import 'package:qinghui_tasks/data/sync/nickname_exchange.dart';
import 'package:qinghui_tasks/data/sync/sync_protocol.dart';

void main() {
  test('nickname validation counts graphemes and rejects C1', () {
    expect(NicknameRepository.valid('a\u0081b'), false);
    expect(NicknameRepository.valid('👨‍👩‍👧‍👦' * 32), true);
    expect(NicknameRepository.valid('舒' * 33), false);
  });
  for (final status in [422, 408, 429]) {
    test('nickname response $status preserves the right retry', () async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db), l = repo.ledger;
      final ticket = l.begin(
        'http',
        'profile',
        previous: l.lease,
        revision: l.revision,
      );
      l.complete(ticket);
      final names = NicknameRepository(repo);
      names.grant('profile', true);
      names.edit('原稿');
      final stream = NicknameExchange(repo, ticket);
      final sent = <String>[];
      var version = 0, id = '', value = '';
      Future<Map<String, dynamic>> call(Map<String, dynamic>? op) async {
        if (op == null) {
          return {'schema': 1, 'id': id, 'version': version, 'value': value};
        }
        sent.add(op['value']);
        if (sent.length == 1) {
          throw SyncApiException('模拟响应', statusCode: status);
        }
        value = op['value'];
        id = op['id'];
        version++;
        return {'schema': 1, 'id': id, 'version': version};
      }

      await expectLater(stream.http(call), throwsA(isA<SyncApiException>()));
      expect(l.get('profile', 'nick.pending'), isNotNull);
      expect(l.get('profile', 'nick.flight') != null, status != 422);
      names.edit('改正');
      await stream.http(call);
      expect(sent, status == 422 ? ['原稿', '改正'] : ['原稿', '原稿', '改正']);
      expect(value, '改正');
    });
  }
  test(
    'legacy oversized HTTP name is repaired only after explicit choice',
    () async {
      final db = QhDatabase.inMemory();
      addTearDown(db.close);
      final repo = TaskRepository(db), l = repo.ledger;
      final ticket = l.begin(
        'http',
        'profile',
        previous: l.lease,
        revision: l.revision,
      );
      l.complete(ticket);
      final names = NicknameRepository(repo);
      names.grant('profile', true);
      names.edit('可用');
      final stream = NicknameExchange(repo, ticket);
      var writes = 0;
      Future<Map<String, dynamic>> call(Map<String, dynamic>? op) async {
        if (op == null) {
          return {
            'schema': 1,
            'id': '3637b723-d88a-4d71-9dc4-e63936ee6766',
            'version': 3,
            'value': 'a' * 33,
          };
        }
        expect(op['base'], 3);
        expect(op['value'], '可用');
        writes++;
        return {'schema': 1, 'id': op['id'], 'version': 4};
      }

      await stream.http(call);
      expect(writes, 0);
      names.choose('profile', '可用', l.get('profile', 'nick.conflict')!);
      await stream.http(call);
      expect(writes, 1);
    },
  );
}

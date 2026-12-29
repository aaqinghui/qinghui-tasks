import 'dart:convert';
import 'package:qinghui_tasks/data/repositories/navigation_repository.dart';
import 'package:qinghui_tasks/data/repositories/nickname_repository.dart';
import 'package:qinghui_tasks/domain/models/main_navigation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/services/matrix.dart';

void main() {
  TaskRepository open() {
    final d = QhDatabase.inMemory();
    addTearDown(d.close);
    return TaskRepository(d);
  }

  test(
    'eight backup layouts restore nickname, navigation and matrix independently',
    () {
      final layout = NavigationLayout(
        MainTab.defaults.reversed.toList(),
        BottomMode.more,
      );
      final base = NavigationLayout(MainTab.defaults, BottomMode.scroll);
      final rules = MatrixRules.empty.upsert(
        MatrixRules.copyProfile(MatrixRules.deadline, '新方案'),
        activate: true,
      );
      for (var mask = 0; mask < 8; mask++) {
        final src = open();
        NavigationRepository(src.habits.database).initialize(layout);
        NicknameRepository(src).edit('新昵称');
        if (mask & 4 != 0) src.matrix.save(rules, expected: 0);
        final raw = BackupService(src).exportJson(
          includeNickname: mask & 1 != 0,
          includeNavigation: mask & 2 != 0,
        );
        final data = jsonDecode(raw) as Map;
        expect(data['version'], mask == 0 ? 1 : 5);
        expect(data.containsKey('profile'), mask & 1 != 0);
        expect(data.containsKey('navigationPreferences'), mask & 2 != 0);
        expect(data.containsKey('matrixRules'), mask & 4 != 0);
        for (var restore = 0; restore < 8; restore++) {
          final dst = open();
          final nav = NavigationRepository(dst.habits.database)
            ..initialize(base);
          final names = NicknameRepository(dst)..edit('旧昵称');
          BackupService(dst).importJson(
            raw,
            restoreNickname: restore & 1 != 0,
            restoreNavigation: restore & 2 != 0,
            restoreMatrix: restore & 4 != 0,
          );
          final selected = mask & restore;
          expect(names.value, selected & 1 != 0 ? '新昵称' : '旧昵称');
          expect(
            nav.current!.toJson(),
            (selected & 2 != 0 ? layout : base).toJson(),
          );
          expect(
            dst.matrix.read().rules.encoded,
            (selected & 4 != 0 ? rules : MatrixRules.empty).encoded,
          );
        }
        for (final key in ['profile', 'matrixRules', 'navigationPreferences']) {
          if (!data.containsKey(key)) continue;
          final bad = jsonEncode({...data, key: null});
          expect(
            () => BackupService(src).importJson(bad),
            throwsA(isA<BackupException>()),
          );
        }
      }
    },
  );
  for (final before in [true, false]) {
    test('删除标签前后制作的备份，原标签保持删除且关联待修复 before=$before', () {
      final a = open();
      final tag = a.saveTag(projectId: 'inbox', name: '客户');
      final p = MatrixRules.copyProfile(MatrixRules.classic, '客户相关')
        ..['importance'] = matrixGroup([
          {
            'type': 'tag',
            'match': 'any',
            'refs': [
              {'projectId': 'inbox', 'tagId': tag.id},
            ],
          },
        ]);
      a.matrix.save(MatrixRules.empty.upsert(p, activate: true), expected: 0);
      final service = BackupService(a);
      if (!before) a.deleteTag(tag.id);
      final data = service.exportJson();
      if (before) a.deleteTag(tag.id);
      a.matrix.save(MatrixRules.empty, expected: 1);
      service.importJson(data);
      service.importJson(data);
      final profile = a.matrix.read().rules.profiles.single;
      expect(profile['importance']['include'][0]['refs'][0]['tagId'], tag.id);
      expect(a.listTags(), isEmpty);
      expect(
        MatrixEvaluator(
          profile,
          MatrixCatalog(tags: a.listTags()),
          DateTime.now(),
        ).warnings,
        isNotEmpty,
      );
    });
  }
  test('备份带个人方案，旧文件不清空，损坏不落库', () {
    final a = open(), b = open();
    final original = BackupService(a).exportJson();
    final rules = MatrixRules.empty.upsert(
      MatrixRules.copyProfile(MatrixRules.deadline, '工作日'),
      activate: true,
    );
    a.matrix.save(rules, expected: 0);
    final raw = BackupService(a).exportJson();
    expect(jsonDecode(raw)['version'], 5);
    expect(jsonDecode(raw)['matrixRules'], rules.json);
    final preflight = BackupService(b).importJson(raw, save: false);
    expect(preflight.matrixChanged, isTrue);
    expect(b.matrix.read().exists, isFalse);
    final result = BackupService(b).importJson(raw);
    expect(result.matrixChanged, isTrue);
    expect(result.matrixAdded, 1);
    expect(result.imported, 0);
    expect(b.matrix.read().rules.encoded, rules.encoded);
    BackupService(b).importJson(original);
    final duplicate = BackupService(b).importJson(raw);
    expect(duplicate.matrixChanged, isFalse);
    expect(duplicate.matrixSkipped, 1);
    expect(b.matrix.read().rules.encoded, rules.encoded);
    final bad = jsonDecode(raw);
    bad['matrixRules']['profiles'][0]['urgency']['include'][0]['bogus'] = true;
    expect(
      () => BackupService(b).importJson(jsonEncode(bad)),
      throwsA(isA<BackupException>()),
    );
    expect(b.matrix.read().revision, 1);
  });
  test('备份不会按同名异标识重绑矩阵标签', () {
    final a = open(), b = open();
    final tag = a.saveTag(projectId: 'inbox', name: '客户');
    b.saveTag(projectId: 'inbox', name: '客户');
    final profile = MatrixRules.copyProfile(MatrixRules.classic, '客户项目')
      ..['importance'] = matrixGroup([
        {
          'type': 'tag',
          'match': 'any',
          'refs': [
            {'tagId': tag.id, 'projectId': 'inbox'},
          ],
        },
      ]);
    a.matrix.save(
      MatrixRules.empty.upsert(profile, activate: true),
      expected: 0,
    );
    final raw = BackupService(a).exportJson();
    expect(
      () => BackupService(b).importJson(raw),
      throwsA(isA<BackupException>()),
    );
    expect(b.matrix.read().exists, isFalse);
    expect(b.listTags().single.id, isNot(tag.id));
  });
}

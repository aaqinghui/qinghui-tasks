import 'dart:convert';
import 'package:qinghui_tasks/data/repositories/nickname_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/data/backup/backup_service.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/navigation_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/main_navigation.dart';

void main() {
  NavigationRepository repository() {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    return NavigationRepository(db);
  }

  final base = NavigationLayout(MainTab.defaults, BottomMode.scroll);
  final six = NavigationLayout(
    MainTab.values.reversed.toList(),
    BottomMode.more,
  );
  test('评审 R7 第七项声明和旧习惯位置边界', () {
    final extended = [
      ...MainTab.values.map((t) => t.name).where((t) => t != 'habits'),
      'newPage',
      'habits',
    ];
    final parts = NavigationLayout.partition(extended, BottomMode.more);
    expect(parts.direct, extended.take(4));
    expect(parts.extra, ['assistant', 'newPage', 'habits']);
    expect(
      NavigationLayout.canMirrorPosition(extended.indexOf('habits')),
      isFalse,
    );
    expect(NavigationLayout.canMirrorPosition(5), isTrue);
    expect(NavigationLayout.canMirrorPosition(-1), isTrue);
    expect(MainTab.defaults.map((t) => t.name), [
      'tasks',
      'matrix',
      'calendar',
      'mine',
      'assistant',
    ]);
    expect(
      MainTab.values.map((t) => t.guard).toSet(),
      NavigationGuard.values.toSet(),
    );
  });
  test('评审 D01 损坏的 SQLite 主导航记录不会导致启动失败', () async {
    SharedPreferences.setMockInitialValues({
      'shell.main_tabs': ['mine', 'tasks'],
    });
    final prefs = await SharedPreferences.getInstance();
    for (final broken in [
      '{',
      '{}',
      '{"shell.main_tabs":[],"shell.main_tabs_mode":"more"}',
      '{"shell.main_tabs":["unknown","tasks"],"shell.main_tabs_mode":"more"}',
      '{"shell.main_tabs":["tasks","tasks"],"shell.main_tabs_mode":"scroll"}',
    ]) {
      final r = repository();
      final l = r.book;
      l.complete(
        l.begin('s3', 'test-damage', previous: l.lease, revision: l.revision),
      );
      l.put(r.target, NavigationRepository.grantKey, 'active');
      l.put(r.space, 'layout', broken);
      initializeNavigation(r, prefs, fresh: false);
      expect(r.current!.tabs, [MainTab.mine, MainTab.tasks]);
      expect(r.current!.mode, BottomMode.scroll);
      expect(l.get(r.space, 'quarantinedLayout'), broken);
      expect(r.authorized, isFalse);
      expect(l.get(r.target, NavigationRepository.dirtyKey), isNull);
      initializeNavigation(r, prefs, fresh: true);
      expect(r.current!.tabs, [MainTab.mine, MainTab.tasks]);
    }
  });
  test('评审 R4 仅恢复导航返回真实变更，重复恢复不重复算变更', () {
    final a = repository()..initialize(six), b = repository()..initialize(base);
    final raw = BackupService(
      TaskRepository(a.database),
    ).exportJson(includeNavigation: true);
    final service = BackupService(TaskRepository(b.database));
    final result = service.importJson(raw, restoreNavigation: true);
    expect(result.navigationChanged, isTrue);
    expect(result.imported, 0);
    final again = service.importJson(raw, restoreNavigation: true);
    expect(again.navigationChanged, isFalse);
  });
  test('D01 新装、未自定义升级、损坏、重启', () async {
    for (final fresh in [true, false]) {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final r = repository();
      initializeNavigation(r, prefs, fresh: fresh);
      expect(r.current!.mode, fresh ? BottomMode.more : BottomMode.scroll);
      expect(r.current!.tabs, MainTab.defaults);
      r.save(six);
      initializeNavigation(r, prefs, fresh: false);
      expect(r.current!.toJson(), six.toJson());
    }
    SharedPreferences.setMockInitialValues({
      'shell.main_tabs': ['bad', 'mine', 'mine', 'tasks'],
    });
    final r = repository();
    initializeNavigation(
      r,
      await SharedPreferences.getInstance(),
      fresh: false,
    );
    expect(r.current!.tabs, [MainTab.mine, MainTab.tasks]);
  });
  test('D02 事务写失败回滚习惯位置，重试不产生重复', () {
    final r = repository();
    r.initialize(base);
    r.database.raw.execute(
      "CREATE TRIGGER bad_nav BEFORE INSERT ON sync_local_state WHEN NEW.name='layout' BEGIN SELECT RAISE(ABORT,'fail'); END",
    );
    expect(() => r.save(six), throwsA(anything));
    expect(r.current!.toJson(), base.toJson());
    expect(r.legacyStamp, isNull);
    r.database.raw.execute('DROP TRIGGER bad_nav');
    r.save(six);
    final stamp = r.legacyStamp;
    r.save(six);
    expect(stamp, isNotNull);
    expect(stamp, r.legacyStamp);
  });
  test('v5 independent nickname and navigation selections', () {
    final a = repository()..initialize(six);
    final input = TaskRepository(a.database);
    NicknameRepository(input).edit('夏至');
    final source = BackupService(input);
    for (final withName in [true, false]) {
      for (final withNav in [true, false]) {
        final raw = source.exportJson(
          includeNavigation: withNav,
          includeNickname: withName,
        );
        final data = jsonDecode(raw) as Map;
        expect(data['version'], withNav || withName ? 5 : 1);
        expect(data.containsKey('profile'), withName);
        expect(data.containsKey('navigationPreferences'), withNav);
        for (final restoreName in [false, true]) {
          for (final restoreNav in [false, true]) {
            final b = repository()..initialize(base);
            final output = TaskRepository(b.database);
            final nickname = NicknameRepository(output)..edit('旧值');
            BackupService(output).importJson(
              raw,
              restoreNickname: restoreName,
              restoreNavigation: restoreNav,
            );
            expect(nickname.value, restoreName && withName ? '夏至' : '旧值');
            expect(
              b.current!.toJson(),
              (restoreNav && withNav ? six : base).toJson(),
            );
          }
        }
        data['version'] = withNav || withName ? 1 : 5;
        expect(
          () => source.decode(jsonEncode(data)),
          throwsA(isA<BackupException>()),
        );
      }
    }
  });
  test('D05 导航备份只在选择后恢复，旧包不覆盖，畸形包整批拒绝', () {
    final a = repository()..initialize(six), b = repository()..initialize(base);
    final source = BackupService(TaskRepository(a.database)),
        target = BackupService(TaskRepository(b.database));
    final old = source.exportJson();
    expect(jsonDecode(old)['navigationPreferences'], isNull);
    final raw = source.exportJson(includeNavigation: true);
    expect(jsonDecode(raw)['version'], 5);
    target.importJson(raw, save: false, restoreNavigation: true);
    target.importJson(raw);
    expect(b.current!.toJson(), base.toJson());
    target.importJson(raw, restoreNavigation: true);
    target.importJson(old, restoreNavigation: true);
    expect(b.current!.toJson(), six.toJson());
    final broken = jsonDecode(raw);
    broken['navigationPreferences']['shell.main_tabs'] = ['tasks', 'tasks'];
    expect(
      () => target.importJson(jsonEncode(broken), restoreNavigation: true),
      throwsA(isA<BackupException>()),
    );
    expect(b.current!.toJson(), six.toJson());
  });
  test('R4 主导航和旧习惯四种恢复组合，位置不回发', () {
    final a = repository()..initialize(base);
    a.habits.setPreference('tabPosition', 0);
    a.apply(
      NavigationLayout([...MainTab.defaults, MainTab.habits], BottomMode.more),
    );
    final raw = BackupService(
      TaskRepository(a.database),
    ).exportJson(includeHabitPreferences: true, includeNavigation: true);
    for (final nav in [false, true]) {
      for (final legacy in [false, true]) {
        final b = repository()..initialize(base);
        BackupService(TaskRepository(b.database)).importJson(
          raw,
          restoreNavigation: nav,
          restoreHabitPreferences: legacy,
        );
        expect(
          b.reconcile()!.tabs.indexOf(MainTab.habits),
          nav
              ? 5
              : legacy
              ? 0
              : -1,
        );
        expect(b.current!.mode, nav ? BottomMode.more : BottomMode.scroll);
        expect(b.habits.revision, 0);
      }
    }
  });
  test('所有启用顺序、当前页及两种模式都有唯一落点', () {
    var count = 0;
    void check(List<MainTab> list) {
      if (list.isNotEmpty) {
        for (final mode in BottomMode.values) {
          final layout = NavigationLayout(list, mode);
          expect([...layout.direct, ...layout.extra], list);
          for (final active in list) {
            final i = layout.index(active);
            expect(
              i < layout.direct.length
                  ? layout.direct[i] == active
                  : layout.extra.contains(active),
              true,
            );
            count++;
          }
        }
      }
      for (final t in MainTab.values.where((t) => !list.contains(t))) {
        check([...list, t]);
      }
    }

    check([]);
    expect(count, 19572);
  });
}

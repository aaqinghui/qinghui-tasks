import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temp;
  late String projectRoot;

  setUp(() {
    projectRoot = Directory.current.path;
    temp = Directory.systemTemp.createTempSync('qinghui-acceptance-docs-');
    for (final relative in const [
      'design/parity/presentations.json',
      'design/parity/actions.json',
      'design/parity/interaction-journeys.json',
      'design/parity/acceptance-inventory.json',
      'docs/acceptance/README.md',
      'docs/acceptance/ANDROID.md',
      'docs/acceptance/IOS.md',
      'docs/acceptance/HARMONYOS.md',
      'tool/check_acceptance_docs.dart',
    ]) {
      final source = File('$projectRoot/$relative');
      final target = File('${temp.path}/$relative');
      target.parent.createSync(recursive: true);
      source.copySync(target.path);
    }
  });

  tearDown(() {
    temp.deleteSync(recursive: true);
  });

  ProcessResult runCheck() {
    return Process.runSync('dart', [
      '${temp.path}/tool/check_acceptance_docs.dart',
      '--check',
    ], workingDirectory: temp.path);
  }

  test('acceptance documents cover the registry exactly', () {
    final result = runCheck();
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    expect('${result.stdout}', contains('47 个场景'));
    expect('${result.stdout}', contains('165 个注册动作'));
  });

  test('acceptance checker rejects a missing registered action', () {
    final android = File('${temp.path}/docs/acceptance/ANDROID.md');
    android.writeAsStringSync(
      android.readAsStringSync().replaceFirst(
        '<!-- action:task.work.open -->',
        '<!-- action:task.work.missing -->',
      ),
    );
    final result = runCheck();
    expect(result.exitCode, isNonZero);
    expect('${result.stderr}', contains('task.work.open'));
    expect('${result.stderr}', contains('task.work.missing'));
  });

  test('acceptance checker rejects an unchecked-evidence pass', () {
    final android = File('${temp.path}/docs/acceptance/ANDROID.md');
    final current = android.readAsStringSync();
    android.writeAsStringSync(current.replaceFirst('- [ ] 视觉：', '- [x] 视觉：'));
    final result = runCheck();
    expect(result.exitCode, isNonZero);
    expect('${result.stderr}', contains('已勾选行缺少证据编号'));
  });

  test('acceptance checker rejects unimplemented plus passed', () {
    final android = File('${temp.path}/docs/acceptance/ANDROID.md');
    final current = android.readAsStringSync();
    android.writeAsStringSync(
      current.replaceFirst(
        '`task.work.open` — 清单 → 轻触任务行打开详情；呈现：`taskDetail`；'
            '实现：差异｜执行：失败｜证据：A-WORK-01',
        '`task.work.open` — 清单 → 轻触任务行打开详情；呈现：`taskDetail`；'
            '实现：未实现｜执行：通过｜证据：A-WORK-01',
      ),
    );
    final result = runCheck();
    expect(result.exitCode, isNonZero);
    expect('${result.stderr}', contains('`通过` 只能与 `已实现` 组合'));
  });
}

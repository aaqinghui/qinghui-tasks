// Keep the routes from developer guidance to actual Flutter examples usable.
// Only check local Markdown destinations and directly linked Dart class names.
// Historical native component names need not match current Flutter classes.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const catalog = 'docs/UI_COMPONENTS.md';
  const guides = [
    'AGENTS.md',
    '.agents/skills/qinghui-ui-parity/SKILL.md',
    '.agents/skills/qinghui-review-gate/SKILL.md',
    '.agents/skills/qinghui-flutter-implementation/SKILL.md',
    'docs/UI_DESIGN_PRINCIPLES.md',
    catalog,
    'docs/UI_MOTION.md',
    'docs/UI_INTERACTION_RULES.md',
    'docs/UI_PARITY.md',
    'docs/TESTING.md',
    'design/README.md',
    'design/parity/README.md',
    'design/parity/ANATOMY.md',
  ];
  test('界面开发入口、技能与现行示例的本地链接可用', () {
    final missing = <String>[];
    final links = RegExp(r'\[[^\]\n]*\]\(([^\s)]+)\)');
    for (final path in guides) {
      final file = File(path);
      if (!file.existsSync()) {
        missing.add(path);
        continue;
      }
      for (final match in links.allMatches(file.readAsStringSync())) {
        final ref = Uri.parse(match[1]!);
        if (ref.hasScheme || ref.path.isEmpty) continue;
        final destination = file.absolute.uri.resolve(ref.path);
        if (FileSystemEntity.typeSync(destination.toFilePath()) ==
            FileSystemEntityType.notFound) {
          missing.add('$path → ${ref.path}');
        }
      }
    }
    expect(missing, isEmpty);
  });

  test('组件目录中的类可以在链接的 Flutter 文件中找到', () {
    final guide = File(catalog).readAsStringSync();
    final entries = RegExp(
      r'\[\x60([A-Z]\w+)\x60\]\(([^)]+\.dart)\)',
    ).allMatches(guide);
    expect(entries, isNotEmpty);
    for (final entry in entries) {
      final name = entry[1]!;
      final source = File.fromUri(
        File(catalog).absolute.uri.resolve(entry[2]!),
      );
      expect(
        source.readAsStringSync(),
        matches(RegExp('class\\s+$name\\b')),
        reason: '$catalog 中的 $name 与 ${entry[2]} 不一致',
      );
    }
  });
}

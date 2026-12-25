import 'dart:convert';
import 'dart:io';

const _defaultLimit = 2000;

void main() {
  final budgetFile = File('tool/file_size_budgets.json');
  if (!budgetFile.existsSync()) {
    stderr.writeln('Missing tool/file_size_budgets.json');
    exitCode = 1;
    return;
  }
  final budgets = Map<String, int>.from(
    jsonDecode(budgetFile.readAsStringSync()) as Map,
  );
  final errors = <String>[];
  final oversized = <String>[];
  for (final file in _dartFiles(Directory('lib'))) {
    final relative = file.path.replaceAll('\\', '/');
    if (relative.contains('/generated/')) continue;
    final source = file.readAsStringSync();
    if (source.startsWith('// GENERATED CODE')) continue;
    final lines = source.split('\n').length - (source.endsWith('\n') ? 1 : 0);
    final limit = budgets[relative] ?? _defaultLimit;
    if (lines > _defaultLimit) oversized.add('$relative ($lines/$limit)');
    if (lines > limit) {
      errors.add(
        '$relative grew to $lines lines, over its budget of $limit; '
        'split responsibilities before adding more code',
      );
    }
  }
  if (errors.isNotEmpty) {
    for (final error in errors) {
      stderr.writeln(error);
    }
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'File budgets: ${oversized.length} tracked large files stay within their '
    'ratchet budget (${budgets.length} entries)',
  );
}

Iterable<File> _dartFiles(Directory directory) sync* {
  for (final entity in directory.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith('.dart')) yield entity;
  }
}

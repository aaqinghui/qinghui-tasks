import 'dart:io';

const _headerThreshold = 400;
const _headerLines = 3;
const _requiredDocSymbols = <String>[
  'Task',
  'TaskDraft',
  'ExternalEvent',
  'TaskFilterCriteria',
  'AgentToolCatalog',
  'AgentToolExecutor',
  'AgentToolGate',
  'SyncController',
  'BackupService',
  'TaskRepository',
  'ExternalCalendarRepository',
  'QinghuiSyncClient',
  'NativeSurfaces',
  'RecurrenceProjector',
  'ReminderPlanner',
  'TaskDayLogic',
  'QhInteractionRules',
];

void main() {
  final errors = <String>[];
  final files = _dartFiles(Directory('lib')).toList(growable: false);
  for (final file in files) {
    final relative = file.path.replaceAll('\\', '/');
    if (relative.contains('/generated/')) continue;
    final source = file.readAsStringSync();
    if (source.startsWith('// GENERATED CODE')) continue;
    final lines = source.split('\n');
    if (lines.length > _headerThreshold) {
      var leadingComments = 0;
      for (final line in lines) {
        if (line.trimLeft().startsWith('//')) {
          leadingComments++;
        } else if (line.trim().isEmpty) {
          continue;
        } else {
          break;
        }
      }
      if (leadingComments < _headerLines) {
        errors.add(
          '$relative has ${lines.length} lines but only $leadingComments '
          'file-header comment lines (minimum $_headerLines)',
        );
      }
    }
    for (final symbol in _requiredDocSymbols) {
      final pattern = RegExp(
        '^\\s*(?:abstract\\s+final\\s+|final\\s+|sealed\\s+)?'
        '(class|enum|mixin|extension)\\s+$symbol\\b',
      );
      final index = lines.indexWhere((line) => pattern.hasMatch(line));
      if (index < 0) continue;
      var hasDoc = false;
      for (
        var cursor = index - 1;
        cursor >= 0 && cursor >= index - 4;
        cursor--
      ) {
        final line = lines[cursor].trimLeft();
        if (line.startsWith('///')) {
          hasDoc = true;
          break;
        }
        if (line.isNotEmpty &&
            !line.startsWith('//') &&
            !line.startsWith('@')) {
          break;
        }
      }
      if (!hasDoc) {
        errors.add('$relative: $symbol needs a Dart /// contract comment');
      }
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
    'Comments: ${files.length} Dart files checked; large-file headers and '
    'core contract doc comments are present',
  );
}

Iterable<File> _dartFiles(Directory directory) sync* {
  for (final entity in directory.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith('.dart')) yield entity;
  }
}

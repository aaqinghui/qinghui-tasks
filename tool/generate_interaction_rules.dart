import 'dart:convert';
import 'dart:io';

const _rulesPath = 'design/parity/interaction-rules.json';
const _tokensPath = 'design/tokens.json';
const _outputPath = 'lib/domain/services/generated/qh_interaction_rules.dart';

void main(List<String> args) {
  final check = args.contains('--check');
  for (final path in [_rulesPath, _tokensPath]) {
    if (!File(path).existsSync()) {
      stderr.writeln('Missing $path');
      exitCode = 1;
      return;
    }
  }
  final rules = jsonDecode(File(_rulesPath).readAsStringSync());
  final tokens = jsonDecode(File(_tokensPath).readAsStringSync());
  if (rules is! Map || rules['version'] != 1 || tokens is! Map) {
    stderr.writeln('Unsupported interaction rules or tokens format');
    exitCode = 1;
    return;
  }
  final generated = _format(
    _render(
      Map<String, Object?>.from(rules),
      Map<String, Object?>.from(tokens),
    ),
  );
  final output = File(_outputPath);
  if (check) {
    if (!output.existsSync() || output.readAsStringSync() != generated) {
      stderr.writeln(
        '$_outputPath is out of date. Run dart run tool/generate_interaction_rules.dart.',
      );
      exitCode = 1;
    }
    return;
  }
  output.parent.createSync(recursive: true);
  output.writeAsStringSync(generated);
}

String _render(Map<String, Object?> rules, Map<String, Object?> tokens) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln('// Source: $_rulesPath, $_tokensPath')
    ..writeln(
      '// Shared interaction rules and cross-platform interaction cases.',
    )
    ..writeln()
    ..writeln('abstract final class QhInteractionRulesData {')
    ..writeln('  static const Map<String, Object?> rules = ${_literal(rules)};')
    ..writeln(
      '  static const Map<String, Object?> motion = '
      '${_literal(tokens['motion'])};',
    )
    ..writeln(
      '  static const Map<String, Object?> opacity = '
      '${_literal(tokens['opacity'])};',
    )
    ..writeln(
      '  static const Map<String, Object?> control = '
      '${_literal(tokens['control'])};',
    )
    ..writeln('}');
  return buffer.toString();
}

String _literal(Object? value) {
  if (value == null) return 'null';
  if (value is bool || value is int || value is double) return value.toString();
  if (value is String) return jsonEncode(value);
  if (value is List) {
    if (value.isEmpty) return '<Object?>[]';
    final items = value.map(_literal).join(', ');
    if (value.every((item) => item is Map)) {
      return '<Map<String, Object?>>[$items]';
    }
    if (value.every((item) => item is bool)) return '<bool>[$items]';
    if (value.every((item) => item is int)) return '<int>[$items]';
    if (value.every((item) => item is num)) return '<double>[$items]';
    if (value.every((item) => item is String)) {
      return '<String>[$items]';
    }
    return '<Object?>[$items]';
  }
  if (value is Map) {
    final entries = value.entries
        .map(
          (entry) =>
              '${jsonEncode(entry.key.toString())}: ${_literal(entry.value)}',
        )
        .join(', ');
    return '<String, Object?>{$entries}';
  }
  return jsonEncode(value);
}

String _format(String source) {
  Directory('.dart_tool').createSync(recursive: true);
  final directory = Directory('.dart_tool').createTempSync('qh_interaction_');
  try {
    final file = File('${directory.path}/generated.dart')
      ..writeAsStringSync(source);
    final result = Process.runSync(
      Platform.resolvedExecutable.endsWith('dart')
          ? Platform.resolvedExecutable
          : 'dart',
      ['format', file.path],
    );
    if (result.exitCode != 0) {
      throw StateError('dart format failed: ${result.stderr}');
    }
    return file.readAsStringSync();
  } finally {
    directory.deleteSync(recursive: true);
  }
}

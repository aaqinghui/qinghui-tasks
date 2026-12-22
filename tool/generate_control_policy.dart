import 'dart:convert';
import 'dart:io';

const _sourcePath = 'design/parity/control-policy.json';
const _outputPath = 'lib/domain/services/generated/qh_control_policy.dart';

void main(List<String> args) {
  final check = args.contains('--check');
  final sourceFile = File(_sourcePath);
  if (!sourceFile.existsSync()) {
    stderr.writeln('Missing $_sourcePath');
    exitCode = 1;
    return;
  }
  final policy = jsonDecode(sourceFile.readAsStringSync());
  if (policy is! Map<String, dynamic> || policy['version'] != 1) {
    stderr.writeln('Unsupported control policy format');
    exitCode = 1;
    return;
  }
  final generated = _format(_render(policy));
  final outputFile = File(_outputPath);
  if (check) {
    if (!outputFile.existsSync() ||
        outputFile.readAsStringSync() != generated) {
      stderr.writeln(
        '$_outputPath is out of date. Run dart run tool/generate_control_policy.dart.',
      );
      exitCode = 1;
    }
    return;
  }
  outputFile.parent.createSync(recursive: true);
  outputFile.writeAsStringSync(generated);
}

String _render(Map<String, dynamic> policy) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln('// Source: $_sourcePath')
    ..writeln('// Shared client control, gesture, limit and copy policy.')
    ..writeln()
    ..writeln('abstract final class QhControlPolicy {');
  for (final entry in policy.entries) {
    if (entry.key == 'version') continue;
    final value = entry.value;
    if (value is Map<String, dynamic>) {
      for (final child in value.entries) {
        buffer.writeln(
          '  static const ${_type(child.value)} '
          '${_lowerFirst(_pascal(entry.key))}${_pascal(child.key)} = '
          '${_literal(child.value)};',
        );
      }
    }
  }
  buffer.writeln('}');
  return buffer.toString();
}

String _pascal(String value) {
  final parts = value
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .where((part) => part.isNotEmpty)
      .map((part) => part[0].toUpperCase() + part.substring(1));
  return parts.join();
}

String _lowerFirst(String value) {
  if (value.isEmpty) return value;
  return value[0].toLowerCase() + value.substring(1);
}

String _type(Object? value) {
  if (value is bool) return 'bool';
  if (value is int) return 'int';
  if (value is double) return 'double';
  if (value is String) return 'String';
  if (value is List) {
    if (value.isEmpty) return 'List<Object?>';
    if (value.every((item) => item is int)) return 'List<int>';
    if (value.every((item) => item is double || item is int)) {
      return 'List<double>';
    }
    if (value.every((item) => item is bool)) return 'List<bool>';
    if (value.every((item) => item is String)) return 'List<String>';
    if (value.every((item) => item is Map)) {
      return 'List<Map<String, Object>>';
    }
    return 'List<Object?>';
  }
  if (value is Map) return 'Map<String, Object>';
  return 'Object?';
}

String _literal(Object? value) {
  if (value == null) return 'null';
  if (value is bool || value is int || value is double) return value.toString();
  if (value is String) return jsonEncode(value);
  if (value is List) {
    final items = value.map(_literal).join(', ');
    if (value.every((item) => item is Map)) {
      return '<Map<String, Object>>[$items]';
    }
    if (value.any((item) => item is double) &&
        value.every((item) => item is num)) {
      return '<double>[${value.map((item) => '${(item as num).toDouble()}').join(', ')}]';
    }
    if (value.isEmpty) return 'const <Object?>[]';
    return '[$items]';
  }
  if (value is Map) {
    final entries = value.entries
        .map(
          (entry) =>
              '${jsonEncode(entry.key.toString())}: ${_literal(entry.value)}',
        )
        .join(', ');
    return '<String, Object>{$entries}';
  }
  return jsonEncode(value);
}

String _format(String source) {
  Directory('.dart_tool').createSync(recursive: true);
  final directory = Directory(
    '.dart_tool',
  ).createTempSync('qh_control_policy_');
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

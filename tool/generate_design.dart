import 'dart:convert';
import 'dart:io';

const _sourcePath = 'design/tokens.json';
const _outputPath = 'lib/design/generated/qh_tokens.dart';
const _appearanceSourcePath = 'design/layout-v2.json';
const _appearanceOutputPath = 'lib/design/generated/qh_appearance_catalog.dart';

void main(List<String> args) {
  final check = args.contains('--check');
  final sourceFile = File(_sourcePath);
  if (!sourceFile.existsSync()) {
    stderr.writeln('Missing $_sourcePath');
    exitCode = 1;
    return;
  }

  final tokens =
      jsonDecode(sourceFile.readAsStringSync()) as Map<String, dynamic>;
  final generated = _render(tokens);
  final appearanceSource = File(_appearanceSourcePath);
  if (!appearanceSource.existsSync()) {
    stderr.writeln('Missing $_appearanceSourcePath');
    exitCode = 1;
    return;
  }
  final appearanceGenerated = _renderAppearance(
    tokens,
    appearanceSource.readAsStringSync(),
  );
  final outputFile = File(_outputPath);
  final appearanceOutputFile = File(_appearanceOutputPath);

  if (check) {
    if (!outputFile.existsSync() ||
        outputFile.readAsStringSync() != generated) {
      stderr.writeln(
        '$_outputPath is out of date. Run dart run tool/generate_design.dart.',
      );
      exitCode = 1;
    }
    if (!appearanceOutputFile.existsSync() ||
        appearanceOutputFile.readAsStringSync() != appearanceGenerated) {
      stderr.writeln(
        '$_appearanceOutputPath is out of date. '
        'Run dart run tool/generate_design.dart.',
      );
      exitCode = 1;
    }
    return;
  }

  outputFile.parent.createSync(recursive: true);
  outputFile.writeAsStringSync(generated);
  appearanceOutputFile.parent.createSync(recursive: true);
  appearanceOutputFile.writeAsStringSync(appearanceGenerated);
}

String _render(Map<String, dynamic> tokens) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln('// Source: $_sourcePath')
    ..writeln("import 'package:qinghui_tasks/design/material.dart';")
    ..writeln()
    ..writeln('abstract final class QhColors {');

  final colors = tokens['color'] as Map<String, dynamic>;
  final seeds = colors['brandSeeds'] as Map<String, dynamic>;
  for (final entry in seeds.entries) {
    final seed = entry.value as Map<String, dynamic>;
    buffer
      ..writeln(
        '  static const Color ${entry.key}Primary = ${_color(seed['primary'])};',
      )
      ..writeln(
        '  static const Color ${entry.key}Pressed = ${_color(seed['pressed'])};',
      )
      ..writeln(
        '  static const Color ${entry.key}SoftLight = ${_color(seed['softLight'])};',
      )
      ..writeln(
        '  static const Color ${entry.key}SoftDark = ${_color(seed['softDark'])};',
      );
  }

  for (final mode in const ['light', 'dark']) {
    final values = colors[mode] as Map<String, dynamic>;
    for (final entry in values.entries) {
      buffer.writeln(
        '  static const Color $mode${_pascal(entry.key)} = ${_color(entry.value)};',
      );
    }
  }
  buffer.writeln('}\n');

  buffer.writeln('abstract final class QhSpacing {');
  for (final entry in (tokens['spacing'] as Map<String, dynamic>).entries) {
    buffer.writeln(
      '  static const double ${entry.key} = ${_number(entry.value)};',
    );
  }
  buffer.writeln('}\n');

  buffer.writeln('abstract final class QhRadii {');
  for (final entry in (tokens['radius'] as Map<String, dynamic>).entries) {
    buffer.writeln(
      '  static const double ${entry.key} = ${_number(entry.value)};',
    );
  }
  buffer.writeln('}\n');

  buffer.writeln('abstract final class QhControl {');
  for (final entry in (tokens['control'] as Map<String, dynamic>).entries) {
    buffer.writeln(
      '  static const double ${entry.key} = ${_number(entry.value)};',
    );
  }
  buffer.writeln('}\n');

  buffer.writeln('abstract final class QhMotionMs {');
  for (final entry in (tokens['motion'] as Map<String, dynamic>).entries) {
    buffer.writeln('  static const int ${entry.key} = ${entry.value};');
  }
  buffer.writeln('}\n');

  buffer.writeln('abstract final class QhType {');
  for (final entry in (tokens['typography'] as Map<String, dynamic>).entries) {
    final value = entry.value as Map<String, dynamic>;
    buffer
      ..writeln(
        '  static const double ${entry.key}Size = ${_number(value['size'])};',
      )
      ..writeln(
        '  static const double ${entry.key}LineHeight = ${_number(value['lineHeight'])};',
      )
      ..writeln('  static const int ${entry.key}Weight = ${value['weight']};');
  }
  buffer.writeln('}');
  return buffer.toString();
}

String _renderAppearance(Map<String, dynamic> tokens, String layoutSource) {
  final appearance = tokens['appearanceV2'] as Map<String, dynamic>;
  final radii = appearance['roleRadius'] as Map<String, dynamic>;
  final gaps = appearance['rhythmGap'] as Map<String, dynamic>;
  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln('// Sources: $_appearanceSourcePath, $_sourcePath')
    ..writeln()
    ..writeln("const String qhAppearanceLayoutV2Json = r'''")
    ..write(layoutSource.trimRight())
    ..writeln()
    ..writeln("''';")
    ..writeln()
    ..writeln(
      'const int qhAppearanceCompactRadiusReduction = '
      '${appearance['compactRadiusReduction']};',
    )
    ..writeln()
    ..writeln('const Map<String, int> qhAppearanceRoleRadius = {');
  for (final entry in radii.entries) {
    buffer.writeln("  '${entry.key}': ${entry.value},");
  }
  buffer
    ..writeln('};')
    ..writeln()
    ..writeln('const Map<String, int> qhAppearanceRhythmGap = {');
  for (final entry in gaps.entries) {
    buffer.writeln("  '${entry.key}': ${entry.value},");
  }
  buffer.writeln('};');
  return buffer.toString();
}

String _color(Object? value) {
  final hex = value.toString().replaceFirst('#', '');
  if (!RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(hex)) {
    throw FormatException('Unsupported color value: $value');
  }
  return 'Color(0xFF${hex.toUpperCase()})';
}

String _number(Object? value) {
  if (value is int) return '$value.0';
  return value.toString();
}

String _pascal(String value) {
  return value
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .where((part) => part.isNotEmpty)
      .map((part) => part[0].toUpperCase() + part.substring(1))
      .join();
}

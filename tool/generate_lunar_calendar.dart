import 'dart:convert';
import 'dart:io';

const _sourcePath = 'design/parity/lunar-calendar.json';
const _outputPath = 'lib/domain/generated/lunar_calendar_data.dart';

Future<void> main(List<String> args) async {
  final source = File(_sourcePath);
  if (!source.existsSync()) {
    stderr.writeln('Missing $_sourcePath');
    exitCode = 66;
    return;
  }
  final decoded = jsonDecode(source.readAsStringSync());
  if (decoded is! Map<String, dynamic>) {
    stderr.writeln('Invalid lunar calendar source');
    exitCode = 65;
    return;
  }
  final generated = await _format(_render(decoded));
  final output = File(_outputPath);
  if (args.contains('--check')) {
    if (!output.existsSync() || output.readAsStringSync() != generated) {
      stderr.writeln('$_outputPath is out of date.');
      stderr.writeln('Run: dart run tool/generate_lunar_calendar.dart');
      exitCode = 1;
    }
    return;
  }
  output.parent.createSync(recursive: true);
  output.writeAsStringSync(generated);
  stdout.writeln('Generated $_outputPath');
}

Future<String> _format(String content) async {
  final directory = Directory.systemTemp.createTempSync('qinghui_lunar_gen_');
  try {
    final temporary = File('${directory.path}/data.dart');
    temporary.writeAsStringSync(content);
    final result = Process.runSync(Platform.resolvedExecutable, [
      'format',
      temporary.path,
    ]);
    if (result.exitCode != 0) {
      throw ProcessException(
        Platform.resolvedExecutable,
        ['format', temporary.path],
        result.stderr.toString(),
        result.exitCode,
      );
    }
    return temporary.readAsStringSync();
  } finally {
    directory.deleteSync(recursive: true);
  }
}

String _render(Map<String, dynamic> data) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln('// Source: $_sourcePath (version ${data['version']}).')
    ..writeln('// Run: dart run tool/generate_lunar_calendar.dart')
    ..writeln()
    ..writeln('const int lunarCalendarVersion = ${data['version']};')
    ..writeln();

  final lunarInfo = (data['lunarInfo'] as List).cast<String>();
  buffer.writeln('const List<int> lunarInfo = [');
  for (final item in lunarInfo) {
    buffer.writeln('  ${int.parse(item.replaceFirst('0x', ''), radix: 16)},');
  }
  buffer
    ..writeln('];')
    ..writeln();

  final solarTermInfo = (data['solarTermInfo'] as List).cast<num>();
  buffer.writeln(
    'const List<int> solarTermInfo = [${solarTermInfo.map((v) => v.toInt()).join(', ')}];',
  );
  final solarTermNames = (data['solarTermNames'] as List).cast<String>();
  buffer.writeln(
    'const List<String> solarTermNames = [${solarTermNames.map(jsonEncode).join(', ')}];',
  );
  buffer.writeln();

  final festivals = (data['festivals'] as List).cast<Map<String, dynamic>>();
  buffer.writeln('const List<Map<String, Object>> lunarFestivals = [');
  for (final festival in festivals) {
    final solar = festival['solar'] as List?;
    final lunar = festival['lunar'] as List?;
    final nth = festival['nthWeekday'] as Map<String, dynamic>?;
    buffer.writeln(
      '  {'
      "'id': ${jsonEncode(festival['id'])}, "
      "'name': ${jsonEncode(festival['name'])}, "
      "'category': ${jsonEncode(festival['category'])}, "
      "'solarMonth': ${solar?[0] ?? 0}, "
      "'solarDay': ${solar?[1] ?? 0}, "
      "'lunarMonth': ${lunar?[0] ?? 0}, "
      "'lunarDay': ${lunar?[1] ?? 0}, "
      "'solarTerm': ${jsonEncode(festival['solarTerm'] ?? '')}, "
      "'lunarLastDay': ${festival['lunarLastDay'] == true}, "
      "'nthWeekdayMonth': ${nth?['month'] ?? 0}, "
      "'nthWeekdayWeek': ${nth?['week'] ?? 0}, "
      "'nthWeekdayWeekday': ${nth?['weekday'] ?? 0}"
      '},',
    );
  }
  buffer
    ..writeln('];')
    ..writeln();

  final schedules =
      data['annualSchedules'] as Map<String, dynamic>? ?? const {};
  buffer.writeln('const Map<int, List<List<int>>> lunarAnnualOffRanges = {');
  final yearKeys = schedules.keys.map(int.parse).toList()..sort();
  for (final year in yearKeys) {
    final schedule = schedules['$year'] as Map<String, dynamic>;
    final off = (schedule['off'] as List).cast<Map<String, dynamic>>();
    buffer.write('  $year: [');
    buffer.write(
      off
          .map(
            (range) =>
                '[${_epochDay(range['start'] as String)}, '
                '${_epochDay(range['end'] as String)}]',
          )
          .join(', '),
    );
    buffer.writeln('],');
  }
  buffer
    ..writeln('};')
    ..writeln();

  buffer.writeln('const Map<int, List<int>> lunarAnnualWorkdays = {');
  for (final year in yearKeys) {
    final schedule = schedules['$year'] as Map<String, dynamic>;
    final work = (schedule['work'] as List).cast<String>();
    buffer.writeln('  $year: [${work.map(_epochDay).join(', ')}],');
  }
  buffer
    ..writeln('};')
    ..writeln();

  buffer.writeln('const Map<int, int> lunarSolarTermCorrections = {');
  final corrections = (data['solarTermCorrections'] as List)
      .cast<Map<String, dynamic>>();
  for (final correction in corrections) {
    final key =
        (correction['year'] as int) * 100 + (correction['termIndex'] as int);
    buffer.writeln('  $key: ${_epochDay(correction['date'] as String)},');
  }
  buffer
    ..writeln('};')
    ..writeln();

  final conversionSamples = (data['conversionSamples'] as List)
      .cast<Map<String, dynamic>>();
  buffer.writeln('const List<Map<String, Object>> lunarConversionSamples = [');
  for (final sample in conversionSamples) {
    buffer.writeln(
      '  {'
      "'solar': ${jsonEncode(sample['solar'])}, "
      "'lunarYear': ${sample['lunarYear']}, "
      "'lunarMonth': ${sample['lunarMonth']}, "
      "'lunarDay': ${sample['lunarDay']}, "
      "'isLeapMonth': ${sample['isLeapMonth']}"
      '},',
    );
  }
  buffer
    ..writeln('];')
    ..writeln();

  final solarTermSamples = (data['solarTermSamples'] as List)
      .cast<Map<String, dynamic>>();
  buffer.writeln('const List<Map<String, String>> lunarSolarTermSamples = [');
  for (final sample in solarTermSamples) {
    buffer.writeln(
      '  {'
      "'date': ${jsonEncode(sample['date'])}, "
      "'term': ${jsonEncode(sample['term'])}"
      '},',
    );
  }
  buffer
    ..writeln('];')
    ..writeln();

  final recurrenceSamples = (data['recurrenceSamples'] as List)
      .cast<Map<String, dynamic>>();
  buffer.writeln('const List<Map<String, Object>> lunarRecurrenceSamples = [');
  for (final sample in recurrenceSamples) {
    buffer.writeln(
      '  {'
      "'base': ${jsonEncode(sample['base'])}, "
      "'lunarMonth': ${sample['lunarMonth']}, "
      "'lunarDay': ${sample['lunarDay']}, "
      "'lunarLeap': ${sample['lunarLeap']}, "
      "'next': ${jsonEncode(sample['next'])}"
      '},',
    );
  }
  buffer.writeln('];');
  return buffer.toString();
}

int _epochDay(String isoDate) {
  final parts = isoDate.split('-').map(int.parse).toList();
  final date = DateTime.utc(parts[0], parts[1], parts[2]);
  return date.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
}

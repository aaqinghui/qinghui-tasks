// Static calendar import is separate from URL subscriptions and never triggers
// invitations, downloads, alarms or task mutations. Only the normalized
// VEVENT fields below are stored, not the source file or account details.
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:timezone/timezone.dart' as tz;
import '../models/external_event.dart';
import '../models/task.dart';
import '../services/local_date.dart';
import '../services/recurrence.dart';
import '../services/system_timezone.dart';

part 'ics_write.dart';
part 'ics_expand.dart';

String _hash(String s) => sha256.convert(utf8.encode(s)).toString();
String _two(int n) => n.toString().padLeft(2, '0');
String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}${_two(d.month)}${_two(d.day)}';
String _stamp(DateTime d) =>
    '${_ymd(d)}T${_two(d.hour)}${_two(d.minute)}${_two(d.second)}';
String _text(String s) => s.replaceAllMapped(
  RegExp(r'\\([nN\\,;])'),
  (m) => switch (m[1]) {
    'n' || 'N' => '\n',
    _ => m[1]!,
  },
);
DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);
tz.Location _location(String id) {
  if (id == 'UTC') return tz.UTC;
  if (!isValidTimezoneId(id)) throw const FormatException('时区无法识别');
  return tz.getLocation(id);
}

typedef _Prop = ({String value, String? zone});
typedef _Block = Map<String, List<_Prop>>;

/// An immutable copy of approved series, not a live subscription.
class FileCalendar {
  const FileCalendar(this.content, this.issues, this.count);
  final String content;
  final List<String> issues;
  final int count;

  /// Transport timestamps are not event changes. Match moved exceptions by
  /// original recurrence identity within this installation only.
  Map<String, String> matchSlots(String dataset) {
    final map = <String, String>{};
    for (final b in IcsCodec._blocks(content)) {
      final key = _hash(
        jsonEncode([
          dataset,
          b['UID']!.first.value,
          b['RECURRENCE-ID']?.first.toString(),
        ]),
      );
      final props =
          b.keys
              .where((k) => !const {'UID', 'DTSTAMP', 'SEQUENCE'}.contains(k))
              .toList()
            ..sort();
      map[key] = _hash(
        jsonEncode({
          for (final k in props)
            k: [
              for (final p in b[k]!) [p.value, p.zone],
            ],
        }),
      );
    }
    return map;
  }

  List<({String name, String info})> get samples {
    final rows = <({String name, String info})>[];
    for (final block in IcsCodec._blocks(content).take(8)) {
      final first = block['DTSTART']?.first ?? block['RECURRENCE-ID']!.first;
      final d = _parseTime(first, systemTimezoneId());
      final day = isoDate(_day(d.wall));
      final detail = d.allDay
          ? '全天'
          : '${_two(d.wall.hour)}:${_two(d.wall.minute)} · ${d.zone}';
      final kind = block.containsKey('RECURRENCE-ID')
          ? '单次变更'
          : block.containsKey('RRULE')
          ? '重复'
          : '单次';
      rows.add((
        name: _text(block['SUMMARY']?.first.value ?? '未命名日程'),
        info: '$day · $detail · $kind',
      ));
    }
    return rows;
  }

  /// Query local days inclusive; midnight ends never occupy the next day.
  List<ExternalEvent> events(
    DateTime from,
    DateTime to, {
    String? zone,
    String id = 'file',
    String name = '文件日历',
    String color = '#7B6DD8',
  }) => _expand(
    IcsCodec._blocks(content),
    from,
    to,
    _location(zone ?? systemTimezoneId()),
    id,
    name,
    color,
  );
}

/// Bounded RFC 5545 subset for user-selected files.
abstract final class IcsCodec {
  static const _properties = {
    'SUMMARY',
    'UID',
    'DESCRIPTION',
    'LOCATION',
    'DTSTART',
    'DTEND',
    'DURATION',
    'STATUS',
    'RRULE',
    'RDATE',
    'EXDATE',
    'RECURRENCE-ID',
    'SEQUENCE',
    'DTSTAMP',
  };

  static List<_Block> _blocks(String input) {
    if (utf8.encode(input).length > 25 * 1024 * 1024) {
      throw const FormatException('日历文件超过 25 MiB');
    }
    final result = <_Block>[];
    final stack = <String>[];
    var calendar = false;
    for (final line
        in input
            .replaceFirst('\ufeff', '')
            .replaceAll(RegExp(r'\r?\n[ \t]'), '')
            .split(RegExp(r'\r?\n'))) {
      if (line.trim().isEmpty) continue;
      if (utf8.encode(line).length > 262144 || line.contains('\x00')) {
        throw const FormatException('日历属性过长或损坏');
      }
      final colon = line.indexOf(':');
      if (colon <= 0) throw const FormatException('日历文件结构错误');
      final names = line.substring(0, colon).split(';');
      final key = names.first.toUpperCase(), v = line.substring(colon + 1);
      if (key == 'BEGIN') {
        if (stack.length > 6) throw const FormatException('日历层级过深');
        if (stack.isEmpty) {
          if (v != 'VCALENDAR' || calendar) {
            throw const FormatException('需要单个 VCALENDAR 日历');
          }
          calendar = true;
        }
        if (stack.length == 1 && v == 'VEVENT') result.add({});
        if (result.length > 5000) throw const FormatException('日历事件超过 5,000 条');
        stack.add(v);
        continue;
      }
      if (key == 'END') {
        if (stack.isEmpty || stack.removeLast() != v) {
          throw const FormatException('日历文件不完整');
        }
        continue;
      }
      if (stack.length == 1 &&
          key == 'METHOD' &&
          v.toUpperCase() != 'PUBLISH') {
        throw const FormatException('不支持会议邀请或取消通知');
      }
      if (stack.length == 1 && key == 'VERSION' && v != '2.0') {
        throw const FormatException('不支持此版本的日历');
      }
      if (stack.length != 2 ||
          stack.last != 'VEVENT' ||
          !_properties.contains(key)) {
        continue;
      }
      String? zone;
      for (final param in names.skip(1)) {
        if (param.toUpperCase().startsWith('TZID=')) {
          zone = param.substring(5).replaceAll('"', '');
        }
        if (param.toUpperCase().startsWith('RANGE=')) {
          throw const FormatException('不支持后续整组改期');
        }
      }
      final list = result.last.putIfAbsent(key, () => []);
      if (list.isNotEmpty && key != 'EXDATE' && key != 'RDATE') {
        throw const FormatException('日历属性重复');
      }
      list.add((value: v, zone: zone));
    }
    if (!calendar || stack.isNotEmpty || result.isEmpty) {
      throw const FormatException('文件没有可导入的日程');
    }
    return result;
  }

  /// Normalize identifiers, wall times and supported fields before persistence.
  static FileCalendar parse(String text, {String? zone}) {
    final source = _blocks(text);
    final issues = <String>[];
    final grouped = <String, List<_Block>>{};
    for (final (i, b) in source.indexed) {
      final uid = b['UID']?.first.value;
      final key = uid == null || uid.isEmpty
          ? 'missing-$i-${_hash(text)}'
          : uid;
      (grouped[key] ??= []).add(b);
    }
    final output = <String>[];
    var count = 0;
    for (final group in grouped.entries) {
      try {
        final chosen = <String, _Block>{};
        for (final b in group.value) {
          final rid = b['RECURRENCE-ID']?.first.value ?? '';
          final old = chosen[rid];
          if (old != null) {
            int seq(_Block x) =>
                int.tryParse(x['SEQUENCE']?.first.value ?? '0') ?? 0;
            final a = seq(b).compareTo(seq(old));
            final cmp = a != 0
                ? a
                : (b['DTSTAMP']?.first.value ?? '').compareTo(
                    old['DTSTAMP']?.first.value ?? '',
                  );
            if (cmp < 0) continue;
            if (cmp == 0 && b.toString() != old.toString()) {
              throw const FormatException('同一日程存在不同版本');
            }
          }
          chosen[rid] = b;
        }
        final master = chosen[''];
        if (master == null) throw const FormatException('单次改期缺少原系列');
        if (chosen.length > 1 &&
            !master.containsKey('RRULE') &&
            !master.containsKey('RDATE')) {
          throw const FormatException('单次改期没有对应的重复系列');
        }
        if (master['STATUS']?.first.value == 'CANCELLED') {
          throw const FormatException('已取消的日程');
        }
        final lines = <String>[];
        for (final b in chosen.values) {
          // Only a cancelled override can identify its slot without
          // specifying the replacement start. Expansion requires all others.
          final start =
              b['DTSTART']?.first ??
              (b['STATUS']?.first.value == 'CANCELLED'
                  ? b['RECURRENCE-ID']?.first
                  : null);
          if (start == null) throw const FormatException('缺少开始时间');
          final first = _parseTime(start, zone ?? systemTimezoneId());
          _span(b, first);
          _rule(b['RRULE']?.first.value);
          final uid =
              RegExp(r'^[0-9a-f]{64}@qinghui.local$').hasMatch(group.key)
              ? group.key
              : '${_hash(group.key)}@qinghui.local';
          lines.addAll([
            'BEGIN:VEVENT',
            'UID:$uid',
            'DTSTAMP:${b['DTSTAMP']?.first.value ?? "${_stamp(DateTime.now().toUtc())}Z"}',
          ]);
          for (final entry in b.entries) {
            if (const {'UID', 'DTSTAMP'}.contains(entry.key)) continue;
            for (final p in entry.value) {
              var param = '';
              if (const {
                'DTSTART',
                'DTEND',
                'RDATE',
                'EXDATE',
                'RECURRENCE-ID',
              }.contains(entry.key)) {
                for (final value in p.value.split(',')) {
                  final clock = _parseTime((
                    value: value,
                    zone: p.zone,
                  ), first.zone);
                  if (clock.allDay != first.allDay) {
                    throw const FormatException('日程的时间类型不一致');
                  }
                  param = clock.allDay
                      ? ';VALUE=DATE'
                      : value.endsWith('Z')
                      ? ''
                      : ';TZID=${clock.zone}';
                }
              }
              lines.add('${entry.key}$param:${p.value}');
            }
          }
          lines.add('END:VEVENT');
        }
        output.addAll(lines);
        count++;
      } on FormatException catch (e) {
        issues.add('第 ${count + issues.length + 1} 组 · ${e.message}');
      }
    }
    if (output.isEmpty) throw FormatException(issues.firstOrNull ?? '没有可导入的日程');
    final content = _calendar(output);
    if (utf8.encode(content).length > 2 * 1024 * 1024) {
      throw const FormatException('日历内容超过 2 MiB，请按日历或日期拆分');
    }
    return FileCalendar(content, issues, count);
  }

  /// Use the same filtered task selection as CSV. No system events enter it.
  static String exportTasks(Iterable<Task> tasks) => _writeTasks(tasks).text;
  static ({String text, int expanded}) exportPlan(Iterable<Task> tasks) =>
      _writeTasks(tasks);
}

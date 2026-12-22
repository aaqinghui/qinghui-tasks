// Validation and normalization for the `repeat` argument of agent tools.
// Keeps rejected inputs identical to the host-side tool contract and isolates
// deterministic parsing from the repository-writing executor.
import '../data/repositories/task_repository.dart';
import '../domain/models/task.dart';
import '../domain/services/local_date.dart';

/// Normalized repeat rule parsed from an agent tool argument.
class AgentRepeatSpec {
  const AgentRepeatSpec({
    required this.kind,
    required this.interval,
    required this.until,
    required this.config,
  });

  static const none = AgentRepeatSpec(
    kind: TaskRepeatKind.none,
    interval: 1,
    until: null,
    config: {},
  );

  final TaskRepeatKind kind;
  final int interval;
  final DateTime? until;
  final Map<String, dynamic> config;
}

/// Parses and validates the optional `repeat` object for task create/update.
AgentRepeatSpec parseAgentRepeat({required Object? raw}) {
  if (raw == null) return AgentRepeatSpec.none;
  if (raw is! Map) {
    throw const AgentToolException('INVALID_ARGUMENT', 'repeat 必须是对象');
  }
  final map = Map<String, dynamic>.from(raw);
  if (map.isEmpty) return AgentRepeatSpec.none;
  if (map.containsKey('enabled') && map['enabled'] is! bool) {
    throw const AgentToolException('INVALID_ARGUMENT', 'repeat.enabled 必须是布尔值');
  }
  if (map['enabled'] == false || map['type'] == 'none') {
    return AgentRepeatSpec.none;
  }
  final rawType = map['type'];
  if (rawType == null && map['enabled'] != true) {
    return AgentRepeatSpec.none;
  }
  if (rawType is! String || rawType.trim().isEmpty) {
    throw const AgentToolException('INVALID_ARGUMENT', 'repeat.type 不能为空');
  }
  final type = rawType.trim();
  final kind = TaskRepeatKind.values
      .where((item) => item != TaskRepeatKind.none && item.wireValue == type)
      .firstOrNull;
  if (kind == null) {
    throw AgentToolException('INVALID_ARGUMENT', '不支持的重复类型：$type');
  }
  final rawInterval =
      map['interval'] ?? (kind == TaskRepeatKind.ebbinghaus ? 15 : 1);
  final interval = _requiredPositiveInt(rawInterval, 'repeat.interval');
  if (interval > 9999) {
    throw const AgentToolException('INVALID_ARGUMENT', '重复间隔不能超过 9999');
  }
  DateTime? until;
  Object? rawUntil = map.containsKey('until') ? map['until'] : map['endDate'];
  if (rawUntil == null || (rawUntil is String && rawUntil.trim().isEmpty)) {
    if (map.containsKey('until') && map.containsKey('endDate')) {
      rawUntil = map['endDate'];
    }
  }
  if (rawUntil != null) {
    if (rawUntil is! String) {
      throw const AgentToolException(
        'INVALID_ARGUMENT',
        'repeat.until 必须是 YYYY-MM-DD',
      );
    }
    if (rawUntil.trim().isNotEmpty) {
      until = _parseDateText(rawUntil.trim(), 'repeat.until');
    }
  }
  final config = Map<String, dynamic>.from(map)
    ..['enabled'] = true
    ..['type'] = kind.wireValue
    ..['interval'] = interval;
  if (until != null) {
    config['until'] = isoDate(until);
  } else {
    config.remove('until');
  }
  final endType = config['endType'];
  if (endType != null) {
    if (endType is! String ||
        !const {'never', 'date', 'count'}.contains(endType)) {
      throw const AgentToolException(
        'INVALID_ARGUMENT',
        'repeat.endType 只能是 never、date 或 count',
      );
    }
    if (endType == 'count') {
      config['endCount'] = _requiredPositiveInt(
        config['endCount'],
        'repeat.endCount',
      );
    } else {
      config.remove('endCount');
    }
  }
  if (kind == TaskRepeatKind.ebbinghaus) {
    config.putIfAbsent('ebbinghausPattern', () => const [1, 2, 4, 7, 15]);
  }
  _validateRepeatConfig(config);
  return AgentRepeatSpec(
    kind: kind,
    interval: interval,
    until: until,
    config: config,
  );
}

void _validateRepeatConfig(Map<String, dynamic> config) {
  _validateIntList(config['weekDays'], 'repeat.weekDays', 0, 6);
  _validateIntList(config['monthDays'], 'repeat.monthDays', 1, 31);
  _validateIntList(config['months'], 'repeat.months', 1, 12);
  _validateIntList(
    config['ebbinghausPattern'],
    'repeat.ebbinghausPattern',
    0,
    100000,
  );
  final excludeDates = config['excludeDates'];
  if (excludeDates != null) {
    if (excludeDates is! List) {
      throw const AgentToolException(
        'INVALID_ARGUMENT',
        'repeat.excludeDates 必须是数组',
      );
    }
    for (final value in excludeDates) {
      if (value is! String) {
        throw const AgentToolException(
          'INVALID_ARGUMENT',
          'repeat.excludeDates 必须只包含 YYYY-MM-DD',
        );
      }
      _parseDateText(value.trim(), 'repeat.excludeDates');
    }
  }
  if (config['lunarLeap'] != null && config['lunarLeap'] is! bool) {
    throw const AgentToolException(
      'INVALID_ARGUMENT',
      'repeat.lunarLeap 必须是布尔值',
    );
  }
  _validateIntRange(config['lunarMonth'], 'repeat.lunarMonth', 1, 12);
  _validateIntRange(config['lunarDay'], 'repeat.lunarDay', 1, 30);
}

void _validateIntList(Object? raw, String name, int minimum, int maximum) {
  if (raw == null) return;
  if (raw is! List) {
    throw AgentToolException('INVALID_ARGUMENT', '$name 必须是整数数组');
  }
  for (final value in raw) {
    _validateIntRange(value, name, minimum, maximum);
  }
}

void _validateIntRange(Object? value, String name, int minimum, int maximum) {
  if (value == null) return;
  final parsed = _requiredInt(value, name);
  if (parsed < minimum || parsed > maximum) {
    throw AgentToolException('INVALID_ARGUMENT', '$name 超出允许范围');
  }
}

int _requiredInt(Object? value, String name) {
  if (value is int) return value;
  if (value is num && value.isFinite && value == value.roundToDouble()) {
    return value.toInt();
  }
  throw AgentToolException('INVALID_ARGUMENT', '$name 必须是整数');
}

int _requiredPositiveInt(Object? value, String name) {
  final result = _requiredInt(value, name);
  if (result < 1) {
    throw AgentToolException('INVALID_ARGUMENT', '$name 必须是正整数');
  }
  return result;
}

DateTime _parseDateText(String value, String name) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    throw AgentToolException('INVALID_ARGUMENT', '$name 必须是 YYYY-MM-DD');
  }
  final parsed = parseIsoDate(value);
  if (parsed == null || isoDate(parsed) != value) {
    throw AgentToolException('INVALID_ARGUMENT', '$name 必须是 YYYY-MM-DD');
  }
  return parsed;
}

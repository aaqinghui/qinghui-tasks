// Versioned personal matrix documents shared by UI, agent, backup and sync.
// Editing operates on detached objects. Parsing fails closed on extensions
// that an older writer would otherwise silently discard.
import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'task.dart';

typedef RuleJson = Map<String, dynamic>;

enum MatrixQuadrant {
  importantUrgent('重要且紧急'),
  importantNotUrgent('重要不紧急'),
  notImportantUrgent('不重要但紧急'),
  notImportantNotUrgent('不重要不紧急');

  const MatrixQuadrant(this.label);
  final String label;
}

const matrixDateSources = {
  'schedule': '按排期',
  'deadlineFirst': '截止优先',
  'deadlineOnly': '只看截止日',
  'earliest': '排期和截止日取较早',
};
RuleJson matrixGroup(List<RuleJson> conditions, {String match = 'any'}) => {
  'match': match,
  'include': conditions,
  'exclude': <RuleJson>[],
};
RuleJson matrixClone(RuleJson v) => jsonDecode(jsonEncode(v)) as RuleJson;

String matrixCanonical(Object? data) {
  Object? ordered(Object? v) {
    if (v is Map) {
      final keys = v.keys.cast<String>().toList()..sort();
      return {for (final k in keys) k: ordered(v[k])};
    }
    if (v is List) return v.map(ordered).toList();
    return v;
  }

  return jsonEncode(ordered(data));
}

/// An immutable, normalized snapshot. Draft edits cannot mutate a saved version.
class MatrixRules {
  MatrixRules._(this.encoded);
  final String encoded;
  static const classicId = 'builtin:classic@1',
      deadlineId = 'builtin:deadline@1',
      priorityId = 'builtin:priority@1';
  static const names = {
    classicId: '清辉默认',
    deadlineId: '截止优先',
    priorityId: '优先级模式',
  };
  static final empty = MatrixRules._(
    matrixCanonical({'schema': 1, 'activeId': classicId, 'profiles': []}),
  );
  static RuleJson get classic => builtin(classicId);
  static RuleJson get deadline => builtin(deadlineId);
  static RuleJson get priority => builtin(priorityId);
  static RuleJson builtin(String id) {
    if (!names.containsKey(id)) throw const FormatException('未知矩阵方案');
    return {
      'id': id,
      'name': names[id],
      'exceptions': <RuleJson>[],
      if (id == priorityId) ...{
        'mode': 'priorityMap',
        'mapping': {
          'high': 'importantUrgent',
          'medium': 'importantNotUrgent',
          'low': 'notImportantUrgent',
          'none': 'notImportantNotUrgent',
        },
      } else ...{
        'mode': 'axes',
        'importance': matrixGroup([
          {
            'type': 'priority',
            'values': ['high', 'medium'],
          },
        ]),
        'urgency': matrixGroup([
          {
            'type': 'window',
            'days': 3,
            'source': id == deadlineId ? 'deadlineFirst' : 'schedule',
            'overdue': true,
          },
        ]),
      },
    };
  }

  static RuleJson copyProfile(RuleJson p, String name) {
    final result = matrixClone(p)
      ..['id'] = const Uuid().v4()
      ..['name'] = name;
    for (final e in result['exceptions']) {
      e['id'] = const Uuid().v4();
    }
    return result;
  }

  RuleJson get json => jsonDecode(encoded) as RuleJson;
  String get activeId => json['activeId'];
  List<RuleJson> get profiles => (json['profiles'] as List).cast<RuleJson>();
  RuleJson get active => profile(activeId);
  RuleJson profile(String id) {
    if (names.containsKey(id)) return builtin(id);
    return profiles.firstWhere(
      (e) => e['id'] == id,
      orElse: () => throw const FormatException('找不到矩阵方案'),
    );
  }

  MatrixRules activate(String id) => parse(json..['activeId'] = id);
  MatrixRules remove(String id) {
    final doc = json;
    final list = doc['profiles'] as List;
    if (!list.any((p) => p['id'] == id)) {
      throw const FormatException('无法删除内置或已移除的方案');
    }
    list.removeWhere((p) => p['id'] == id);
    if (id == doc['activeId']) doc['activeId'] = classicId;
    return parse(doc);
  }

  MatrixRules upsert(RuleJson profile, {required bool activate}) {
    final doc = json;
    final list = doc['profiles'] as List;
    final index = list.indexWhere((p) => p['id'] == profile['id']);
    if (index < 0) {
      list.add(profile);
    } else {
      list[index] = profile;
    }
    if (activate) doc['activeId'] = profile['id'];
    return parse(doc);
  }

  String suggest(String name) {
    final used = {
      ...names.values,
      '标签与分类',
      '长短期',
      for (final p in profiles) p['name'],
    };
    if (!used.contains(name) && name.runes.length <= 40) return name;
    final stem = String.fromCharCodes(name.runes.take(35));
    if (!used.contains(stem)) return stem;
    for (var i = 2; ; i++) {
      if (!used.contains('$stem $i')) return '$stem $i';
    }
  }

  /// Reject malformed documents before accepting any part of a snapshot.
  static MatrixRules parse(Object? input) {
    if (input is! RuleJson) throw const FormatException('矩阵文档格式错误');
    final doc = matrixClone(input);
    _fields(doc, 'schema activeId profiles');
    _check(doc['schema'] is int && doc['schema'] == 1, '不支持的矩阵版本');
    final profiles = doc['profiles'];
    _check(profiles is List && profiles.length <= 20, '最多保存 20 个个人方案');
    final ids = {...names.keys};
    final used = {...names.values, '标签与分类', '长短期'};
    for (final profile in profiles) {
      final p = _map(profile);
      final axes = p['mode'] == 'axes';
      _fields(
        p,
        'id name mode exceptions ${axes ? 'importance urgency' : 'mapping'}',
      );
      _check(_uuid(p['id']) && ids.add(p['id']), '方案标识无效或重复');
      final n = p['name'];
      _check(_text(n, 40) && used.add(n), '请输入 1–40 个字且不重复的名称');
      final validator = _Validator();
      if (axes) {
        validator.group(p['importance']);
        validator.group(p['urgency'], allowWindow: true);
      } else {
        _check(p['mode'] == 'priorityMap');
        final m = _map(p['mapping']);
        _fields(m, 'high medium low none');
        _check(m.values.every(_zone));
      }
      final exceptions = p['exceptions'];
      _check(exceptions is List && exceptions.length <= 32, '最多设置 32 条例外');
      final eids = <String>{};
      for (final entry in exceptions) {
        final e = _map(entry);
        _fields(e, 'id enabled when quadrant');
        _check(
          _uuid(e['id']) &&
              eids.add(e['id']) &&
              e['enabled'] is bool &&
              _zone(e['quadrant']),
        );
        validator.group(e['when']);
      }
    }
    _check(ids.contains(doc['activeId']), '使用中的方案不存在');
    final encoded = matrixCanonical(doc);
    _check(utf8.encode(encoded).length <= 256 * 1024, '方案数据过大，请精简条件');
    return MatrixRules._(encoded);
  }
}

void _check(bool ok, [String message = '矩阵条件无效，请检查后再试']) {
  if (!ok) throw FormatException(message);
}

RuleJson _map(Object? v) {
  if (v is! RuleJson) throw const FormatException('矩阵条件格式错误');
  return v;
}

void _fields(RuleJson v, String keys) {
  final expected = keys.split(' ');
  _check(
    v.length == expected.length && expected.every(v.containsKey),
    '矩阵数据包含未知字段或缺少字段',
  );
}

bool _zone(Object? v) => MatrixQuadrant.values.any((q) => q.name == v);
bool _text(Object? v, [int max = 128]) =>
    v is String &&
    v.trim() == v &&
    v.isNotEmpty &&
    v.runes.length <= max &&
    !RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(v);
bool _uuid(Object? v) =>
    v is String &&
    RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    ).hasMatch(v);
bool _days(Object? v) => v is int && v >= 0 && v <= 365;

class _Validator {
  int count = 0;
  void group(Object? input, {bool allowWindow = false, bool limited = false}) {
    final g = _map(input);
    _fields(g, 'match include exclude');
    _check(g['include'] is List && g['exclude'] is List);
    final List include = g['include'], exclude = g['exclude'];
    if (g['match'] == 'never') {
      _check(include.isEmpty && exclude.isEmpty);
      return;
    }
    _check(
      ['any', 'all'].contains(g['match']) && include.isNotEmpty,
      '请选择至少一个条件或明确选择都不满足',
    );
    _check(include.length + exclude.length <= 24, '一组最多 24 个条件');
    for (final value in [...include, ...exclude]) {
      _check(++count <= 128, '每个方案最多 128 个条件');
      final c = _map(value);
      final type = c['type'];
      _check(!limited || !['date', 'window'].contains(type), '长期判断不能嵌套日期窗口');
      switch (type) {
        case 'priority':
        case 'category':
        case 'project':
        case 'tag':
          final tag = type == 'tag';
          final k = tag
              ? 'refs'
              : type == 'priority'
              ? 'values'
              : 'ids';
          _fields(c, tag ? 'type match refs' : 'type $k');
          final items = c[k];
          _check(
            items is List && items.isNotEmpty && items.length <= 64,
            '请选择 1–64 个选项',
          );
          final byKey = <String, dynamic>{};
          final owners = <String>{};
          for (final item in items) {
            if (tag) {
              final ref = _map(item);
              _fields(ref, 'projectId tagId');
              _check(_text(ref['projectId']) && _text(ref['tagId']));
              owners.add(ref['projectId']);
            } else {
              _check(
                _text(item) &&
                    (type != 'priority' ||
                        TaskPriority.values.any((p) => p.wireValue == item)),
              );
            }
            byKey[matrixCanonical(item)] = item;
          }
          if (tag) {
            _check(['any', 'all'].contains(c['match']));
            _check(
              c['match'] != 'all' || owners.length == 1,
              '不同清单的标签只能选择满足任一',
            );
          }
          c[k] = [for (final key in (byKey.keys.toList()..sort())) byKey[key]];
        case 'pinned':
          _fields(c, 'type value');
          _check(c['value'] is bool);
        case 'span':
          _fields(c, 'type op days');
          _check(
            ['gte', 'lte'].contains(c['op']) &&
                c['days'] is int &&
                c['days'] >= 1 &&
                c['days'] <= 3650,
          );
        case 'date':
          _check(matrixDateSources.containsKey(c['source']));
          if (c['op'] == 'range') {
            _fields(c, 'type source op fromDays toDays');
            _check(
              _days(c['fromDays']) &&
                  _days(c['toDays']) &&
                  c['fromDays'] <= c['toDays'],
              '日期范围须为 0–365 天，起点不晚于终点',
            );
          } else {
            _fields(c, 'type source op');
            _check(['overdue', 'today', 'missing'].contains(c['op']));
          }
        case 'window':
          _check(allowWindow && include.contains(c), '紧急条件只能设置一个提前窗口');
          allowWindow = false;
          final hasLong = c.containsKey('long');
          _fields(c, 'type source days overdue${hasLong ? ' long' : ''}');
          _check(
            matrixDateSources.containsKey(c['source']) &&
                _days(c['days']) &&
                c['overdue'] is bool,
            '请选择日期依据和 0–365 天的提前量',
          );
          if (hasLong) {
            final long = _map(c['long']);
            _fields(long, 'when days');
            _check(_days(long['days']));
            group(long['when'], limited: true);
          }
        default:
          throw const FormatException('不支持的矩阵条件');
      }
    }
  }
}

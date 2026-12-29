// Typed operations replace unrestricted JSON patching. A removal must
// identify its exact previous content, including when a proposal is refined.
// The document validator runs after applying the complete edit sequence.
import 'package:uuid/uuid.dart';
import '../data/repositories/matrix_rule_repository.dart';
import '../domain/models/matrix_rules.dart';

String _digest(Object? v) => matrixDigest(matrixCanonical(v));
List<RuleJson> matrixHandles(RuleJson p) => [
  if (p['mode'] == 'axes')
    for (final group in ['importance', 'urgency'])
      for (final list in ['include', 'exclude'])
        for (final (i, v) in (p[group][list] as List).indexed)
          {'group': group, 'list': list, 'index': i, 'digest': _digest(v)},
];

/// Patches a detached draft. Returns no keys outside the public rule schema.
RuleJson patchMatrixProfile(
  RuleJson profile,
  List<dynamic> changes, {
  required bool metadata,
}) {
  final p = matrixClone(profile);
  if (changes.length > 64) throw const FormatException('一次最多调整 64 项');
  for (final item in changes) {
    if (item is! RuleJson) throw const FormatException('条件操作格式错误');
    final op = item['op'],
        v = item['value'],
        k = item['group'],
        side = item['list'] ?? 'include';
    final list = p['exceptions'] as List;
    void fields(String keys) {
      final legal = {'op', ...keys.split(' ')};
      if (item.keys.any((s) => !legal.contains(s))) {
        throw const FormatException('包含未知操作字段');
      }
    }

    if (!metadata &&
        RegExp(
          r'"type":"(tag|project|category)"',
        ).hasMatch(matrixCanonical(v))) {
      throw const FormatException('需先启用读取清单与分类');
    }
    if (['setGroup', 'addCondition', 'removeCondition'].contains(op) &&
        (!['importance', 'urgency'].contains(k) ||
            !['include', 'exclude'].contains(side) ||
            p['mode'] != 'axes')) {
      throw const FormatException('请先明确要调整的条件组');
    }
    switch (op) {
      case 'setName':
        fields('value');
        p['name'] = v;
      case 'setGroup':
        fields('group value');
        p[k] = v;
      case 'addCondition':
        fields('group list value');
        if (p[k]['match'] == 'never') {
          p[k]['match'] = 'any';
        }
        (p[k][side] as List).add(v);
      case 'removeCondition':
        fields('group list index digest');
        final conditions = p[k][side] as List;
        final i = item['index'];
        if (i is! int ||
            i < 0 ||
            i >= conditions.length ||
            item['digest'] != _digest(conditions[i])) {
          throw const FormatException('条件已变化，请重新读取');
        }
        conditions.removeAt(i);
      case 'setWindow':
        fields('value');
        if (p['mode'] != 'axes' || v is! RuleJson || v['type'] != 'window') {
          throw const FormatException('请使用完整紧急窗口');
        }
        final group = p['urgency'];
        final all = group['include'] as List;
        final i = all.indexWhere((e) => e['type'] == 'window');
        if (i < 0) {
          all.add(v);
        } else {
          all[i] = v;
        }
        if (group['match'] == 'never') group['match'] = 'any';
      case 'setMapping':
        fields('value');
        if (p['mode'] != 'priorityMap') {
          throw const FormatException('请选择优先级模式再修改映射');
        }
        p['mapping'] = v;
      case 'upsertException':
        fields('value');
        if (v is! RuleJson) throw const FormatException('缺少例外');
        if (v.containsKey('id')) {
          final i = list.indexWhere((e) => e['id'] == v['id']);
          if (i < 0) throw const FormatException('找不到例外');
          list[i] = v;
        } else {
          list.add({...v, 'id': const Uuid().v4()});
        }
      case 'moveException':
      case 'removeException':
        fields(op == 'moveException' ? 'id index' : 'id');
        final i = list.indexWhere((e) => e['id'] == item['id']);
        if (i < 0) throw const FormatException('例外已变化');
        final row = list.removeAt(i);
        if (op == 'moveException') {
          final j = item['index'];
          if (j is! int || j < 0 || j > list.length) {
            throw const FormatException('例外位置无效');
          }
          list.insert(j, row);
        }
      default:
        throw const FormatException('不支持此矩阵操作');
    }
  }
  return p;
}

import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/services/matrix.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';

void main() {
  final day = DateTime(2026, 12, 29);
  const customer = TaskTag(id: 'client', name: '客户', projectId: 'inbox');
  final catalog = MatrixCatalog(tags: [customer], projects: ['inbox', 'other']);
  Task task(
    String id,
    TaskPriority p,
    int? due,
    int? deadline, [
    List<String> labels = const [],
  ]) => Task(
    id: id,
    title: id,
    priority: p,
    dueDate: due == null ? null : addCalendarDays(day, due),
    deadlineDate: deadline == null ? null : addCalendarDays(day, deadline),
    labels: labels,
    createdAt: day,
    updatedAt: day,
  );
  const hi = TaskPriority.high,
      mid = TaskPriority.medium,
      low = TaskPriority.low,
      none = TaskPriority.none;
  final cases = [
    task('规划', mid, 0, 30),
    task('上线', hi, 2, 3),
    task('复盘', mid, 6, 8),
    task('体检', hi, 10, null),
    task('停车', low, -1, null),
    task('快递', none, 0, null),
    task('合同', low, null, 1, ['client']),
    task('收藏', none, null, null),
  ];
  final tag = {
    'type': 'tag',
    'match': 'any',
    'refs': [
      {'projectId': 'inbox', 'tagId': 'client'},
    ],
  };
  RuleJson custom() {
    final profile = MatrixRules.copyProfile(MatrixRules.deadline, '公司');
    profile['importance']['include'].add(tag);
    profile['urgency']['include'][0]['days'] = 1;
    return profile;
  }

  test('八条任务的双轴、过滤与换格数按原始实例计数', () {
    final regular = MatrixEvaluator(MatrixRules.classic, catalog, day);
    final deadline = MatrixEvaluator(MatrixRules.deadline, catalog, day);
    final edited = MatrixEvaluator(custom(), catalog, day);
    final a = MatrixDiff.compare(cases, regular, deadline);
    expect(a.before, [2, 2, 2, 2]);
    expect(a.after, [1, 3, 3, 1]);
    final b = MatrixDiff.compare(
      cases,
      regular,
      edited,
      visible: (t) => t.priority == low,
    );
    expect(b.after, [1, 4, 2, 1]);
    expect(b.moves.map((m) => m.task.id), ['规划', '上线', '合同']);
    expect(b.orderedMoves.map((m) => m.task.id), ['合同', '规划', '上线']);
    expect(b.visibleMoved, 1);
    expect(b.visibleTotal, 2);
    expect(edited.decide(cases[6]).reason, contains('客户'));
    expect(
      edited.decide(cases[6].copyWith(projectId: 'other')).quadrant.index,
      2,
    );
    expect(edited.decide(cases[6].copyWith(labels: ['客户'])).quadrant.index, 0);
    expect(edited.decide(cases[6].copyWith(labels: [])).quadrant.index, 2);
  });
  test('窗口含两端，截止独立、逾期可选，跨度按自然日且长期失效回退', () {
    final p = custom();
    final w = p['urgency']['include'][0];
    w['overdue'] = false;
    w['long'] = {
      'when': matrixGroup([
        {'type': 'span', 'op': 'gte', 'days': 14},
      ]),
      'days': 7,
    };
    int zone(Task t, {int advance = 0}) => MatrixEvaluator(
      p,
      catalog,
      addCalendarDays(day, advance),
    ).decide(t).quadrant.index;
    final t = cases[2].copyWith(endDate: addCalendarDays(day, 19));
    expect(zone(t), 1);
    expect(zone(t, advance: 1), 0);
    expect(zone(cases[2], advance: 1), 1);
    expect(zone(cases[4]), 3);
    expect(zone(cases[5]), 2);
    w['source'] = 'deadlineOnly';
    expect(zone(cases[5]), 3);
    w['source'] = 'earliest';
    expect(zone(cases[0]), 0);
    w['source'] = 'schedule';
    w['days'] = 0;
    expect(zone(cases[6]), 1);
    expect(zone(cases[7].copyWith(endDate: day)), 2);
    w['long']['when'] = matrixGroup([
      {
        'type': 'category',
        'ids': ['removed'],
      },
    ]);
    expect(zone(t, advance: 1), 1);
  });
  test('失效排除项暂停整组，有序例外决定目标，四档映射无日期依赖', () {
    final p = custom();
    p['importance']['exclude'] = [
      {
        'type': 'category',
        'ids': ['lost'],
      },
    ];
    final e = MatrixEvaluator(p, catalog, day);
    expect(e.decide(cases[0]).quadrant.index, 3);
    expect(e.warnings, isNotEmpty);
    p['exceptions'] = [
      for (final i in [1, 3])
        {
          'id': '00000000-0000-4000-8000-00000000000$i',
          'enabled': true,
          'when': matrixGroup([tag]),
          'quadrant': MatrixQuadrant.values[i].name,
        },
    ];
    final x = MatrixEvaluator(p, catalog, day).decide(cases[6]);
    expect(x.quadrant.index, 1);
    expect(x.hits, 2);
    p['exceptions'][0]['enabled'] = false;
    expect(MatrixEvaluator(p, catalog, day).decide(cases[6]).quadrant.index, 3);
    final mapping = MatrixEvaluator(MatrixRules.priority, catalog, day);
    expect(
      [
        for (final t in [cases[3], cases[0], cases[6], cases[5]])
          mapping.decide(t).quadrant.index,
      ],
      [0, 1, 2, 3],
    );
  });
  test('单次改期保留原实例键，继承的截止跟随移动，明确清空不继承', () {
    Task series(bool clear) => cases.first.copyWith(
      dueDate: day,
      deadlineDate: addCalendarDays(day, 1),
      repeatKind: TaskRepeatKind.weekly,
      repeatConfig: {
        'instances': {
          isoDate(day): {
            'date': isoDate(addCalendarDays(day, 2)),
            'tagIds': <String>[],
            if (clear) 'deadlineDate': '',
          },
        },
      },
      labels: ['client'],
    );
    final moved = matrixDisplayTask(series(false), day)!;
    expect(moved.occurrenceDate, isoDate(day));
    expect(moved.dueDate, addCalendarDays(day, 2));
    expect(moved.deadlineDate, addCalendarDays(day, 3));
    expect(moved.labels, isEmpty);
    expect(matrixDisplayTask(series(true), day)!.deadlineDate, isNull);
  });
  test('提前量变化、同数互换和预测只看实际日期', () {
    final a = MatrixEvaluator(MatrixRules.classic, catalog, day);
    final b = MatrixEvaluator(MatrixRules.deadline, catalog, day);
    final pair = [task('a', hi, 0, 20), task('b', hi, 20, 0)];
    final diff = MatrixDiff.compare(pair, a, b);
    expect(diff.before, diff.after);
    expect(diff.moves, hasLength(2));
    expect(diff.orderedMoves.first.task.id, 'b');
    expect(a.explanation(task('下月', hi, 5, null)), contains('2026-12-31'));
    expect(a.explanation(task('已过期', low, -1, null)), isNot(contains('将进入')));
  });
  test('与 Go 共用矩阵规范 JSON 256 KiB 边界和摘要', () {
    final f = jsonDecode(
      File('test/fixtures/matrix_boundary.json').readAsStringSync(),
    );
    final p = MatrixRules.copyProfile(MatrixRules.classic, f['name'])
      ..['id'] = f['id'];
    var index = 0;
    for (final key in ['importance', 'urgency']) {
      p[key] = matrixGroup([
        for (var j = 0; j < 16; j++)
          {
            'type': 'category',
            'ids': [
              for (var i = 0; i < 64; i++)
                i.toString().padLeft(2, '0') +
                    'a' * (f['width'] + (index++ < f['extra'] ? 1 : 0) as int),
            ],
          },
      ]);
    }
    final bytes = utf8.encode(
      MatrixRules.empty.upsert(p, activate: true).encoded,
    );
    expect(bytes.length, 256 * 1024);
    expect(sha256.convert(bytes).toString(), f['digest']);
    p['name'] = '${p['name']}x';
    expect(
      () => MatrixRules.empty.upsert(p, activate: true),
      throwsFormatException,
    );
  });
  test('个人方案数量上限、同名建议、删除使用项原子回退', () {
    var set = MatrixRules.empty;
    for (int i = 0; i < 20; i++) {
      set = set.upsert(
        MatrixRules.copyProfile(MatrixRules.classic, '计划 $i'),
        activate: true,
      );
    }
    expect(set.suggest('计划 1'), isNot('计划 1'));
    expect(
      () => set.upsert(
        MatrixRules.copyProfile(MatrixRules.deadline, '超限'),
        activate: false,
      ),
      throwsFormatException,
    );
    expect(set.remove(set.activeId).activeId, MatrixRules.classicId);
    expect(set.profiles.length, 20);
  });
  test('拒绝嵌套未知字段、非法空条件、跨清单全部和错误类型', () {
    final p = custom();
    final set = MatrixRules.empty.upsert(p, activate: true);
    expect(
      MatrixRules.parse(jsonDecode(jsonEncode(set.json))).activeId,
      p['id'],
    );
    for (final bad in [
      <String, dynamic>{...p, 'name': ' '},
      {...p, 'importance': matrixGroup([])},
      {
        ...p,
        'importance': matrixGroup([
          {...tag, 'extra': 1},
        ]),
      },
      {
        ...p,
        'importance': matrixGroup([
          {
            ...tag,
            'match': 'all',
            'refs': [
              ...tag['refs'] as List,
              {'projectId': 'other', 'tagId': 'other'},
            ],
          },
        ]),
      },
      {
        ...p,
        'urgency': matrixGroup([
          {
            'type': 'window',
            'source': 'schedule',
            'days': 1.5,
            'overdue': true,
          },
        ]),
      },
    ]) {
      expect(() => set.upsert(bad, activate: true), throwsFormatException);
    }
    expect(
      set.activate(MatrixRules.deadlineId).remove(p['id']).activeId,
      MatrixRules.deadlineId,
    );
    expect(set.remove(p['id']).activeId, MatrixRules.classicId);
  });
}

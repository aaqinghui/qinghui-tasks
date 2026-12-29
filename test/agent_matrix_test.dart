// Exercise real host execution with a local database, without an online model.
// Proposals may be refined but only a live scoped candidate may be committed.
// A duplicate operation must not edit a task or enqueue a second rule change.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/data/repositories/external_calendar_repository.dart';
import 'package:qinghui_tasks/application/agent_tool_executor.dart';
import 'package:qinghui_tasks/application/matrix_agent_tools.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/application/agent_tool_gate.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/matrix.dart';

void main() {
  late QhDatabase db;
  late TaskRepository repo;
  late AgentToolExecutor tools;
  var today = DateTime(2026, 12, 29);
  setUp(() {
    db = QhDatabase.inMemory();
    repo = TaskRepository(db);
    tools = AgentToolExecutor(
      repository: repo,
      externalCalendars: ExternalCalendarRepository(db),
      clock: () => today,
    );
    repo.createTask(TaskDraft(title: '只在本机显示的合同', deadlineDate: today));
  });
  tearDown(() => db.close());
  Map<String, Object?> call(
    String name,
    RuleJson args, {
    String id = 'session:1',
  }) => tools.execute(name: name, arguments: args, operationId: id);
  test('助手试算与本地同源，按草稿接续，一次保存，重放同一回执', () {
    final read = call('matrix_rules_get', {});
    expect(read['revision'], 0);
    final p = call('matrix_rules_preview', {
      'expectedRevision': 0,
      'intent': 'apply',
      'changes': [
        {
          'op': 'setWindow',
          'value': {
            'type': 'window',
            'days': 1,
            'overdue': true,
            'source': 'deadlineFirst',
          },
        },
      ],
    });
    expect(p['moved'], 1);
    expect(jsonEncode(p), isNot(contains('只在本机显示的合同')));
    final q = call('matrix_rules_preview', {
      'expectedRevision': 0,
      'intent': 'apply',
      'baseDraftRef': p['previewRef'],
      'changes': [
        {'op': 'setName', 'value': '签约'},
      ],
    });
    expect(repo.matrix.read().exists, isFalse);
    expect(q['moved'], 1);
    final args = {'previewRef': q['previewRef'], 'expectedRevision': 0};
    final saved = call('matrix_rules_update', args);
    expect(repo.matrix.read().rules.active['name'], '签约');
    expect(saved['message'], '已应用「签约」，1 条任务换格');
    expect(call('matrix_rules_update', args, id: 'session:2'), saved);
    expect(repo.matrix.read().revision, 1);
    expect(db.raw.select('select * from agent_operations'), hasLength(1));
    expect(repo.listActive().single.dueDate, isNull);
    expect(call('matrix_analyze', {})['after'], [0, 0, 1, 0]);
    expect(
      () => call('matrix_rules_preview', {
        'expectedRevision': 1,
        'intent': 'restorePrevious',
      }),
      throwsA(isA<AgentToolException>()),
    );
  });
  test('条件句柄绑定草稿内容，模拟日不能提交，移除中优先级保留标签', () {
    final tag = repo.saveTag(projectId: 'inbox', name: '客户');
    final p = call('matrix_rules_preview', {
      'expectedRevision': 0,
      'intent': 'apply',
      'changes': [
        {
          'op': 'addCondition',
          'group': 'importance',
          'value': {
            'type': 'tag',
            'match': 'any',
            'refs': [
              {'tagId': tag.id, 'projectId': 'inbox'},
            ],
          },
        },
      ],
    });
    final handle = (p['handles'] as List).first;
    final updated = call('matrix_rules_preview', {
      'expectedRevision': 0,
      'intent': 'apply',
      'baseDraftRef': p['previewRef'],
      'changes': [
        {'op': 'removeCondition', ...handle as RuleJson},
        {
          'op': 'addCondition',
          'group': 'importance',
          'value': {
            'type': 'priority',
            'values': ['high'],
          },
        },
      ],
    });
    expect(
      (updated['profile']
          as RuleJson)['importance']['include'][0]['refs'][0]['tagId'],
      tag.id,
    );
    expect(
      () => call('matrix_rules_preview', {
        'expectedRevision': 0,
        'intent': 'apply',
        'baseDraftRef': updated['previewRef'],
        'changes': [
          {'op': 'removeCondition', ...handle},
        ],
      }),
      throwsA(isA<AgentToolException>()),
    );
    final simulation = call('matrix_rules_preview', {
      'expectedRevision': 0,
      'intent': 'activate',
      'profileId': MatrixRules.deadlineId,
      'asOf': '2027-01-02',
    });
    expect(simulation['canApply'], isFalse);
    expect(simulation.containsKey('previewRef'), isFalse);
    expect(simulation['inspectionRef'], isA<String>());
    expect(
      () => call('matrix_rules_update', {
        'expectedRevision': 0,
        'previewRef': simulation['inspectionRef'],
      }),
      throwsA(isA<AgentToolException>()),
    );
    expect(repo.matrix.read().exists, isFalse);
  });
  for (final replacement in ['independent', 'simulation', 'invalid', 'same']) {
    test('第二次试算立即撤销旧卡和待批授权：$replacement', () {
      final initial = call('matrix_rules_preview', {
        'expectedRevision': 0,
        'intent': 'activate',
        'profileId': MatrixRules.deadlineId,
      });
      final token = initial['previewRef'] as String;
      tools.matrix.link('first', token);
      final args = tools.matrix.card('first')!.args;
      tools.matrix.approval('card:$token', 'matrix_rules_update', args);
      final next = {
        'expectedRevision': 0,
        'intent': 'activate',
        'profileId': switch (replacement) {
          'same' => MatrixRules.classicId,
          'invalid' => 'missing',
          _ => MatrixRules.priorityId,
        },
        if (replacement == 'simulation') 'asOf': '2027-01-01',
      };
      if (replacement == 'invalid') {
        expect(
          () => call('matrix_rules_preview', next),
          throwsA(isA<AgentToolException>()),
        );
      } else {
        call('matrix_rules_preview', next);
      }
      expect(tools.matrix.card('first'), isNull);
      expect(
        () => tools.matrix.confirmCard(
          'card:$token',
          'matrix_rules_update',
          true,
        ),
        throwsA(isA<AgentToolException>()),
      );
      expect(
        () => call('matrix_rules_update', args),
        throwsA(isA<AgentToolException>()),
      );
      expect(repo.matrix.read().exists, isFalse);
    });
  }
  test('指定范围与模拟日使用该日的选择，读取结果没有范围原词，变更代次后禁止保存', () {
    var generation = 1;
    final tool = MatrixAgentTools(
      repo,
      () => today,
      contextKey: () => 'session-$generation',
      origin: () => (
        space: repo.matrix.space,
        revision: repo.ledger.revision,
        day: isoDate(today),
        selected: null,
        idsForDay: (d) => {if (d == today) repo.listActive().single.id},
      ),
    );
    final sim = tool.execute('matrix_analyze', {
      'scope': 'current',
      'asOf': isoDate(addCalendarDays(today, 1)),
    });
    expect(sim['total'], 0);
    expect(sim['allTotal'], 1);
    final real = tool.execute('matrix_rules_preview', {
      'expectedRevision': 0,
      'scope': 'current',
      'intent': 'activate',
      'profileId': MatrixRules.deadlineId,
    });
    expect(real['total'], 1);
    expect(real['moved'], 1);
    generation++;
    expect(
      () => tool.execute('matrix_rules_update', {
        'expectedRevision': 0,
        'previewRef': real['previewRef'],
      }),
      throwsA(isA<AgentToolException>()),
    );
    expect(repo.matrix.read().exists, isFalse);
  });
  test('过期、任务数据变化和切换日期均不可应用', () {
    RuleJson preview() => call('matrix_rules_preview', {
      'intent': 'activate',
      'expectedRevision': 0,
      'profileId': MatrixRules.deadlineId,
    });
    void reject(RuleJson p) => expect(
      () => call('matrix_rules_update', {
        'expectedRevision': 0,
        'previewRef': p['previewRef'],
      }),
      throwsA(isA<AgentToolException>()),
    );
    final p = preview();
    repo.createTask(const TaskDraft(title: '新任务'));
    reject(p);
    final q = preview();
    today = today.add(const Duration(days: 1));
    reject(q);
    expect(repo.matrix.read().exists, isFalse);
  });
  test('关闭列表时不可通过试算探测任务，单条解释要求详情权限', () {
    final gate = AgentToolGate();
    for (final name in [
      'matrix_analyze',
      'matrix_rules_preview',
      'matrix_explain',
      'matrix_rules_update',
    ]) {
      final response = gate.call(
        enabledTools: {name},
        name: name,
        arguments: {},
        operationId: 'x',
        invoke: () => fail('未授权'),
      );
      expect(response['code'], 'TOOL_DISABLED');
    }
  });
}

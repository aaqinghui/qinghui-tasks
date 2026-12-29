// Personal matrix tools. Only the native host holds executable drafts.
// A proposal belongs to one identity, conversation, rule and input revision.
// Reads return summaries, never tasks, titles, notes or the search expression.
import 'dart:isolate';
import 'package:uuid/uuid.dart';
import '../data/repositories/task_repository.dart';
import '../data/repositories/matrix_rule_repository.dart';
import '../domain/models/agent.dart';
import '../domain/models/task.dart';
import '../domain/services/local_date.dart';
import '../domain/services/matrix.dart';
import 'matrix_agent_patch.dart';

typedef MatrixAgentSource = ({
  String space,
  int revision,
  String day,
  Set<String> Function(DateTime day) idsForDay,
  TaskTarget? selected,
});
typedef MatrixInputStamp = ({
  String scope,
  int input,
  String today,
  String zone,
});
const _expired = AgentToolException('STALE_PREVIEW', '试算已过期，请重新核对矩阵');
const _disabled = AgentToolException('TOOL_DISABLED', '请先开启所需的矩阵或任务读取工具');
const _invalid = AgentToolException('INVALID_ARGUMENT', '矩阵参数无效，请读取当前方案后再试');

/// A detached, short-lived candidate. Only a live writable reference can be approved.
class MatrixProposal {
  MatrixProposal(
    this.original,
    this.next,
    this.profile,
    this.intent,
    this.stamp,
    this.until,
    this.ref,
    this.data,
    this.visibleIds,
  );
  final MatrixState original;
  final MatrixRules next;
  final RuleJson profile;
  final String intent;
  final MatrixInputStamp stamp;
  final DateTime until;
  final String ref;
  final RuleJson data;
  final Set<String>? visibleIds;
  bool get writable => data['canApply'] == true;
  DateTime get day => parseIsoDate(data['date'])!;
  bool get restore => intent.startsWith('restore');
  String get tool => restore ? 'matrix_rules_restore' : 'matrix_rules_update';
  RuleJson get args => {
    'previewRef': ref,
    'expectedRevision': original.revision,
  };
  String get action => switch (intent) {
    'restorePrevious' => '恢复上一份',
    'restoreDefault' => '恢复默认',
    'saveOnly' => '仅保存',
    'activate' => '切换方案',
    _ => '保存并使用',
  };
}

class _Pending {
  _Pending(this.tool, this.stamp, this.expiry);
  final String tool;
  final MatrixInputStamp stamp;
  final DateTime expiry;
  RuleJson? result;
  bool failed = false;
}

RuleJson _calculate(
  List<Task> tasks,
  MatrixEvaluator old,
  MatrixEvaluator proposed,
  Set<String>? selected,
) {
  final diff = MatrixDiff.compare(
    tasks,
    old,
    proposed,
    visible: selected == null ? null : (t) => selected.contains(t.id),
  );
  final totals = List<int>.generate(
    4,
    (i) => diff.visibleCounts.fold<int>(0, (n, r) => n + r[i]),
  );
  return {
    'before': [
      for (final row in diff.visibleCounts) row.reduce((a, b) => a + b),
    ],
    'after': totals,
    'moved': diff.visibleMoved,
    'total': diff.visibleTotal,
    'overlaps': diff.overlaps,
    'warnings': proposed.warnings.length,
    'moves': diff.visibleCounts,
    'allMoved': diff.moves.length,
    'allTotal': diff.before.reduce((a, b) => a + b),
  };
}

Future<RuleJson> _background(
  List<Task> tasks,
  MatrixEvaluator old,
  MatrixEvaluator candidate,
  Set<String>? ids,
) => Isolate.run(() => _calculate(tasks, old, candidate, ids));

/// Host-only draft store. No persisted card or model text grants permission.
class MatrixAgentTools {
  MatrixAgentTools(
    this.repo,
    this.now, {
    this.allowed,
    this.contextKey,
    this.origin,
    this.onCommitted,
  });
  final TaskRepository repo;
  final DateTime Function() now;
  final Set<String> Function()? allowed;
  final String Function()? contextKey;
  final MatrixAgentSource? Function()? origin;
  final void Function(int revision, String message)? onCommitted;
  final _drafts = <String, MatrixProposal>{};
  final _pending = <String, _Pending>{};
  final _refs = <String, String>{};
  final _approval = <String, String>{};
  Set<String> get enabled => allowed?.call() ?? AgentToolCatalog.names;
  String get scope => matrixDigest(
    '${repo.ledger.lease}:${repo.ledger.httpSource}:${contextKey?.call() ?? ''}',
  );
  MatrixInputStamp get stamp {
    final d = now();
    return (
      scope: scope,
      input: repo.ledger.revision,
      today: isoDate(d),
      zone: '${d.timeZoneName}:${d.timeZoneOffset}',
    );
  }

  MatrixCatalog get catalog => MatrixCatalog.from(
    repo.listProjects(),
    repo.listCategories(),
    repo.listTags(),
  );

  /// Invalidate all pending reads, drafts and approvals on a context change.
  void clear() {
    _drafts.clear();
    _pending.clear();
    _refs.clear();
    _approval.clear();
  }

  /// Associate an in-memory proposal with a host-created transcript card.
  void link(String ref, String token) {
    if (_drafts.containsKey(token)) _refs[ref] = token;
  }

  /// Returns null after expiry, supersession, permission loss or input changes.
  MatrixProposal? card(String ref) {
    final p = _drafts[_refs[ref]];
    if (p == null ||
        !_live(p) ||
        !AgentToolCatalog.permitted('matrix_rules_preview', enabled)) {
      return null;
    }
    return p;
  }

  void discard(String token) {
    _drafts.remove(token);
    _refs.removeWhere((_, v) => v == token);
    _approval.removeWhere((_, v) => v == token);
  }

  bool _live(MatrixProposal p) =>
      stamp == p.stamp &&
      now().isBefore(p.until) &&
      repo.matrix.read().revision == p.original.revision;
  MatrixProposal _get(Object? ref) {
    final p = _drafts[ref];
    if (p == null || !_live(p)) throw _expired;
    return p;
  }

  MatrixProposal _writeCandidate(String name, RuleJson args) {
    final p = _get(args['previewRef']);
    if (!p.writable ||
        p.tool != name ||
        matrixCanonical(args) != matrixCanonical(p.args)) {
      throw _invalid;
    }
    if (!AgentToolCatalog.permitted(name, enabled)) throw _disabled;
    return p;
  }

  /// Builds approval copy only from the current native proposal.
  AgentApprovalRequest approval(String operation, String name, RuleJson args) {
    final p = _writeCandidate(name, args);
    if (_approval.containsValue(p.ref) && _approval[operation] != p.ref) {
      throw _expired;
    }
    _approval[operation] = p.ref;
    final c = catalog;
    String describe(RuleJson v) => v['mode'] == 'axes'
        ? '重要 · ${c.groupLabel(v['importance'])}\n紧急 · ${c.groupLabel(v['urgency'])}'
        : [
            for (final tier in ['high', 'medium', 'low', 'none'])
              MatrixQuadrant.values.byName(v['mapping'][tier]).label,
          ].join('、');
    return AgentApprovalRequest(
      operationId: operation,
      name: name,
      label: p.action,
      title: p.action,
      summary: '${p.original.rules.active['name']} → ${p.profile['name']}',
      fields: [
        AgentApprovalField(
          label: '原方案',
          value: describe(p.original.rules.active),
        ),
        AgentApprovalField(label: '调整后', value: describe(p.profile)),
        for (final e in p.profile['exceptions'])
          AgentApprovalField(
            label: e['enabled'] ? '例外' : '已暂停',
            value:
                '${c.groupLabel(e['when'])} → ${MatrixQuadrant.values.byName(e['quadrant']).label}',
          ),
        AgentApprovalField(
          label: p.intent == 'saveOnly' ? '假设变化' : '换格',
          value: '${p.data['allMoved']} 条',
        ),
      ],
      warning: p.intent == 'saveOnly' ? '仅保存备用方案，当前矩阵不变' : '只调整矩阵归类，不改任务或提醒',
    );
  }

  RuleJson? confirmCard(String op, String name, bool approve) {
    final token = _approval.remove(op);
    if (token == null || op != 'card:$token') throw _expired;
    if (!approve) {
      discard(token);
      return null;
    }
    final p = _get(token);
    return execute(name, p.args);
  }

  void release(String op, bool allowed) {
    final token = _approval.remove(op);
    if (token != null && !allowed) discard(token);
  }

  String _operation(Object? token) => 'matrix:$scope:$token';
  RuleJson? receipt(String name, RuleJson args) {
    if (!AgentToolCatalog.permitted(name, enabled)) throw _disabled;
    final token = args['previewRef'];
    if (token is! String ||
        token.length != 36 ||
        !AgentToolCatalog.isWrite(name) ||
        !name.startsWith('matrix_')) {
      throw _invalid;
    }
    final id = _operation(token);
    if (repo.ledger.db.select(
      'SELECT 1 FROM agent_operations WHERE operation_id=?',
      [id],
    ).isEmpty) {
      return null;
    }
    return repo.executeAgentOperation(
      operationId: id,
      toolName: name,
      arguments: args,
      action: () => throw _expired,
    );
  }

  /// Execute through the shared ledger after the host approval gate.
  RuleJson execute(String name, RuleJson args) {
    if (!AgentToolCatalog.permitted(name, enabled)) throw _disabled;
    try {
      if (AgentToolCatalog.isWrite(name)) {
        final saved = receipt(name, args);
        if (saved != null) return saved;
        final p = _writeCandidate(name, args);
        final id = _operation(p.ref);
        final result = repo.executeAgentOperation(
          operationId: id,
          toolName: name,
          arguments: args,
          action: () {
            if (!_live(p)) throw _expired;
            final revision = repo.matrix.save(
              p.next,
              expected: p.original.revision,
              commandId: id,
              inputRevision: p.stamp.input,
              restore: p.intent == 'restorePrevious',
            );
            return {
              'revision': revision,
              'activeId': p.next.activeId,
              'moved': p.intent == 'saveOnly' ? 0 : p.data['allMoved'],
              'saved': true,
              'message': p.intent == 'saveOnly'
                  ? '已保存「${p.profile['name']}」，当前矩阵不变'
                  : '已应用「${p.next.active['name']}」，${p.data['allMoved']} 条任务换格',
            };
          },
        );
        discard(p.ref);
        onCommitted?.call(
          result['revision'] as int,
          result['message'] as String,
        );
        return result;
      }
      return _read(name, args);
    } on FormatException catch (e) {
      throw AgentToolException('INVALID_ARGUMENT', e.message);
    } on TypeError {
      throw _invalid;
    } on ArgumentError {
      throw _invalid;
    }
  }

  RuleJson _read(String name, RuleJson args) {
    final nowDate = now();
    _pending.removeWhere((_, v) => !nowDate.isBefore(v.expiry));
    _drafts.removeWhere((_, v) => !nowDate.isBefore(v.until));
    _refs.removeWhere((_, v) => !_drafts.containsKey(v));
    if (args.containsKey('requestRef')) {
      final key = args['requestRef'];
      final request = _pending[key];
      if (request == null || request.tool != name || request.stamp != stamp) {
        throw _expired;
      }
      if (args['cancel'] == true) {
        _pending.remove(key);
        return {'state': 'cancelled'};
      }
      if (request.failed) {
        _pending.remove(key);
        throw _expired;
      }
      if (request.result == null) {
        return {'state': 'preparing', 'requestRef': key};
      }
      _pending.remove(key);
      return request.result!;
    }
    // Retain just the requested base as a detached input. Even invalid,
    // simulated or no-op replacements supersede previous authorizations.
    MatrixProposal? base;
    if (name == 'matrix_rules_preview') {
      try {
        if (args.containsKey('baseDraftRef')) base = _get(args['baseDraftRef']);
      } finally {
        _drafts.clear();
        _refs.clear();
        _approval.clear();
        _pending.removeWhere((_, v) => v.tool == 'matrix_rules_preview');
      }
    } else if (args.containsKey('baseDraftRef')) {
      base = _get(args['baseDraftRef']);
    }
    final state = repo.matrix.read();
    final rules = state.rules;
    if (state.readOnly) throw _expired;
    final meta = enabled.contains('metadata_list');
    final initial = stamp;
    final keys = switch (name) {
      'matrix_rules_get' => {'profileId'},
      'matrix_explain' => {'taskId', 'occurrenceDate', 'baseDraftRef'},
      'matrix_analyze' => {'scope', 'asOf'},
      _ => {
        'expectedRevision',
        'intent',
        'profileId',
        'baseDraftRef',
        'asOf',
        'scope',
        'changes',
      },
    };
    if (args.keys.any((k) => !keys.contains(k))) throw _invalid;
    final c = catalog;
    final rawDate = args['asOf'];
    final day = rawDate == null ? dateOnly(nowDate) : parseIsoDate(rawDate);
    if (day == null) throw _invalid;
    final source = origin?.call();
    final validSource =
        source != null &&
        source.space == repo.matrix.space &&
        source.revision == initial.input &&
        source.day == initial.today;
    final current = args['scope'] == 'current';
    if (current && !validSource) {
      throw const AgentToolException('SCOPE_REQUIRED', '请从当前矩阵重新进入助手');
    }
    if (![null, 'all', 'current'].contains(args['scope'])) throw _invalid;
    final selected = current ? source!.idsForDay(day) : null;
    final p =
        base?.profile ?? rules.profile(args['profileId'] ?? rules.activeId);
    final result = <String, dynamic>{
      'revision': state.revision,
      'activeId': rules.activeId,
      'date': isoDate(day),
    };
    if (name == 'matrix_rules_get') {
      return {
        ...result,
        'profile': p,
        'handles': matrixHandles(p),
        'profiles': [
          for (final entry in [
            ...MatrixRules.names.entries,
            ...rules.profiles.map(
              (v) => MapEntry(v['id'] as String, v['name'] as String),
            ),
          ])
            {'id': entry.key, 'name': entry.value},
        ],
        'hasSelection': validSource && source.selected != null,
      };
    }
    if (name == 'matrix_explain') {
      final target = validSource ? source.selected : null;
      final taskId = args['taskId'] ?? target?.id;
      if (taskId is! String) {
        throw const AgentToolException('SCOPE_REQUIRED', '请先选择一条矩阵任务');
      }
      final root = repo.findById(taskId);
      final t = root == null ? null : matrixDisplayTask(root, day);
      final key =
          args['occurrenceDate'] ??
          (target?.id == taskId ? target?.occurrenceDate : null);
      if (t == null) {
        return {
          ...result,
          'inMatrix': false,
          'reason': root == null || root.deleted
              ? '任务不存在或已删除'
              : root.completed
              ? '任务已完成'
              : !root.isOpen
              ? '任务已放弃'
              : '没有当前可展示的重复实例',
        };
      }
      if (t.occurrenceDate != key) {
        throw const AgentToolException(
          'SCOPE_REQUIRED',
          '任务或重复实例已改变，请选择当前显示的那一次',
        );
      }
      final decision = MatrixEvaluator(p, c, day).decide(t);
      return {
        ...result,
        'quadrant': decision.quadrant.label,
        'reason': meta
            ? MatrixEvaluator(p, c, day).explanation(t)
            : '符合当前规则，已隐藏关联名称',
        'hits': decision.hits,
      };
    }
    final analysis = name == 'matrix_analyze';
    if (!analysis && name != 'matrix_rules_preview') throw _invalid;
    if (!analysis && args['expectedRevision'] != state.revision) throw _expired;
    final intent = analysis ? 'analyze' : args['intent'] as String;
    if (!analysis && intent == 'analyze') throw _invalid;
    final changes = args['changes'] ?? [];
    if (changes is! List ||
        ![
          'analyze',
          'activate',
          'apply',
          'saveOnly',
          'restoreDefault',
          'restorePrevious',
        ].contains(intent)) {
      throw _invalid;
    }
    MatrixRules next = rules;
    RuleJson proposal = p;
    if (['apply', 'saveOnly'].contains(intent)) {
      if (base != null && base.restore) throw _invalid;
      if (MatrixRules.names.containsKey(p['id']) ||
          (intent == 'saveOnly' && p['id'] == rules.activeId)) {
        proposal = MatrixRules.copyProfile(p, rules.suggest('${p['name']} 副本'));
      }
      proposal = patchMatrixProfile(proposal, changes, metadata: meta);
      next = rules.upsert(proposal, activate: intent == 'apply');
      proposal = next.profile(proposal['id']);
    } else if (!analysis) {
      if (changes.isNotEmpty || base != null) throw _invalid;
      if (intent == 'restorePrevious') {
        final prior = state.previous;
        if (prior == null ||
            rules.profiles.any(
              (p) => !prior.profiles.any((v) => v['id'] == p['id']),
            )) {
          throw const AgentToolException(
            'MANUAL_REQUIRED',
            '恢复可能移除方案或无记录，请到矩阵规则页核对',
          );
        }
        next = prior;
      } else {
        next = rules.activate(
          intent == 'restoreDefault'
              ? MatrixRules.classicId
              : args['profileId'] as String,
        );
      }
      proposal = next.active;
    }
    final currentRule = MatrixEvaluator(rules.active, c, day);
    final candidate = MatrixEvaluator(proposal, c, day);
    if (!analysis &&
        candidate.warnings.isNotEmpty &&
        intent != 'restorePrevious') {
      throw const AgentToolException('AMBIGUOUS_REFERENCE', '关联条件不可用，请重新选择');
    }
    final tasks = repo.listActive();
    RuleJson finish(RuleJson summary) {
      if (stamp != initial) throw _expired;
      final value = <String, dynamic>{
        ...result,
        ...summary,
        'state': 'ready',
        'scope': current ? 'current' : 'all',
      };
      if (analysis) return value;
      value.addAll({
        'intent': intent,
        'profile': proposal,
        'handles': matrixHandles(proposal),
        'canApply': rawDate == null && next.encoded != rules.encoded,
      });
      {
        final token = const Uuid().v4();
        value[value['canApply'] == true ? 'previewRef' : 'inspectionRef'] =
            token;
        _drafts[token] = MatrixProposal(
          state,
          next,
          proposal,
          intent,
          initial,
          now().add(const Duration(minutes: 5)),
          token,
          value,
          selected,
        );
      }
      return value;
    }

    if (tasks.length <= 400 &&
        tasks.where((e) => e.repeats).take(20).length < 20) {
      return finish(_calculate(tasks, currentRule, candidate, selected));
    }
    if (_pending.length >= 2) {
      throw const AgentToolException('BUSY', '请等待上一轮计算');
    }
    final token = const Uuid().v4();
    final request = _Pending(
      name,
      initial,
      nowDate.add(const Duration(seconds: 30)),
    );
    _pending[token] = request;
    _background(tasks, currentRule, candidate, selected)
        .then((v) {
          if (_pending[token] == request && now().isBefore(request.expiry)) {
            request.result = finish(v);
          }
        })
        .catchError((Object error) {
          request.failed = true;
        });
    return {'state': 'preparing', 'requestRef': token};
  }
}

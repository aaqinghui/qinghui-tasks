// A versioned candidate remains local until the user accepts the real-day diff.
// Opening from a filtered matrix retains its scope; all changes still apply to
// the dataset. The same editor accepts a detached assistant draft.
import 'dart:async';
import 'dart:isolate';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:uuid/uuid.dart';
import '../../application/matrix_controller.dart';
import '../../application/matrix_agent_tools.dart';
import '../../application/task_controller.dart';
import '../../data/repositories/matrix_rule_repository.dart';
import '../../data/database/sync_ledger.dart';
import '../../design/material.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/task.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/matrix.dart';
import '../assistant/assistant_page.dart';

part 'matrix_profile_editor.dart';
part 'matrix_condition_editor.dart';
part 'matrix_rule_preview.dart';

typedef MatrixScope = bool Function(Task);
typedef _Saved = ({int revision, String message});

/// Opens a read-only diff. The approval still belongs to the assistant host.
Future<void> inspectMatrixProposal(
  BuildContext context,
  MatrixProposal proposal,
) async {
  await Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => _Preview(
        origin: proposal.original,
        candidate: proposal.next,
        previewId: proposal.intent == 'saveOnly'
            ? proposal.profile['id']
            : null,
        action: proposal.action,
        restore: proposal.intent == 'restorePrevious',
        readOnly: true,
        initialDay: proposal.day,
        visible: proposal.visibleIds == null
            ? null
            : (task) => proposal.visibleIds!.contains(task.id),
      ),
    ),
  );
}

Future<void> openMatrixRules(
  BuildContext context,
  WidgetRef ref, {
  MatrixScope? visible,
  RuleJson? draft,
}) async {
  final repo = ref.read(taskRepositoryProvider).matrix;
  final space = repo.space;
  final saved = await Navigator.of(context).push<_Saved>(
    MaterialPageRoute(
      builder: (_) => MatrixRulesPage(visible: visible, draft: draft),
    ),
  );
  if (!context.mounted ||
      saved == null ||
      space != ref.read(taskRepositoryProvider).matrix.space) {
    return;
  }
  showMatrixFeedback(context, ref, (
    space: space,
    revision: saved.revision,
    message: saved.message,
  ));
}

/// Undo targets the exact committed revision and never the latest remote edit.
void showMatrixFeedback(
  BuildContext context,
  WidgetRef ref,
  MatrixSaveNotice notice,
) {
  final messenger = ScaffoldMessenger.of(context);
  final store = ref.read(taskRepositoryProvider).matrix;
  final scope = store.ledger.lease;
  bool current() =>
      context.mounted &&
      ref.read(taskRepositoryProvider).ledger.lease == scope &&
      scope.dataset == notice.space;
  if (!current()) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      persist: false,
      content: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(notice.message),
          TextButton(
            onPressed: () {
              if (current()) {
                messenger.hideCurrentSnackBar();
                openMatrixRules(context, ref);
              }
            },
            child: Text(
              '查看',
              style: TextStyle(
                color: Theme.of(context).colorScheme.inversePrimary,
              ),
            ),
          ),
        ],
      ),
      action: SnackBarAction(
        label: '撤销',
        onPressed: () {
          if (!current()) return;
          try {
            store.undo(notice.revision);
            ref.invalidate(matrixStateProvider);
            showQhMessage(messenger, '已撤销矩阵调整');
          } on Exception {
            showQhMessage(messenger, '方案已变化，请从矩阵规则查看上一份');
          }
        },
      ),
    ),
  );
}

Future<void> _openAssistant(
  BuildContext context,
  WidgetRef ref,
  MatrixScope? visible, {
  Task? selected,
}) async {
  final holder = ref.read(matrixSourceProvider);
  final rows = ref.read(taskControllerProvider).tasks;
  final day = dateOnly(DateTime.now());
  final repo = ref.read(taskRepositoryProvider);
  holder.value = (
    space: repo.matrix.space,
    revision: repo.ledger.revision,
    day: isoDate(day),
    idsForDay: (simulation) => {
      for (final row in rows)
        if (matrixDisplayTask(row, simulation) case final t?)
          if (visible == null || visible(t)) t.id,
    },
    selected: selected == null
        ? null
        : (id: selected.id, occurrenceDate: selected.occurrenceDate),
  );
  await Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => const Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Align(alignment: Alignment.centerLeft, child: BackButton()),
              Expanded(child: AssistantPage(fromDesktop: true)),
            ],
          ),
        ),
      ),
    ),
  );
  if (context.mounted) {
    holder.value = null;
    ref.read(desktopDraftReturnProvider).value++;
  }
}

Future<void> showMatrixReason(
  BuildContext context,
  WidgetRef ref,
  Task original, {
  MatrixScope? visible,
}) async {
  final store = ref.read(taskControllerProvider);
  final root = store.tasks.where((e) => e.id == original.id).firstOrNull;
  final today = dateOnly(DateTime.now());
  final current = root == null ? null : matrixDisplayTask(root, today);
  if (current == null || current.occurrenceDate != original.occurrenceDate) {
    showQhMessage(ScaffoldMessenger.of(context), '该次任务已不在矩阵，请重新选择');
    return;
  }
  final active = ref.read(matrixStateProvider).rules.active;
  final evaluator = MatrixEvaluator(
    active,
    ref.read(matrixCatalogProvider),
    today,
  );
  final result = evaluator.decide(current);
  final edit = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(result.quadrant.label),
      content: Text(
        '${current.title}\n${active['name']}\n\n${evaluator.explanation(current)}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('调整规则'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('让助手分析'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
  if (edit == false && context.mounted) {
    await _openAssistant(context, ref, visible, selected: current);
    return;
  }
  if (edit == true && context.mounted) {
    await openMatrixRules(context, ref, visible: visible);
  }
}

class MatrixRulesPage extends ConsumerStatefulWidget {
  const MatrixRulesPage({super.key, this.visible, this.draft});
  final MatrixScope? visible;
  final RuleJson? draft;
  @override
  ConsumerState<MatrixRulesPage> createState() => _RulesState();
}

class _RulesState extends ConsumerState<MatrixRulesPage> {
  @override
  void initState() {
    super.initState();
    if (widget.draft != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _edit(widget.draft!);
      });
    }
  }

  Future<void> _preview(
    MatrixState origin,
    MatrixRules candidate,
    String action, {
    bool restore = false,
  }) async {
    if (origin.readOnly || candidate.encoded == origin.rules.encoded) return;
    final result = await Navigator.of(context).push<_Saved>(
      MaterialPageRoute(
        builder: (_) => _Preview(
          origin: origin,
          candidate: candidate,
          action: action,
          restore: restore,
          visible: widget.visible,
        ),
      ),
    );
    if (mounted && result != null) Navigator.pop(context, result);
  }

  Future<void> _edit(
    RuleJson source, {
    bool copy = false,
    String? template,
  }) async {
    final origin = ref.read(matrixStateProvider);
    if (origin.readOnly) return;
    final clone = copy || MatrixRules.names.containsKey(source['id']);
    final p = clone
        ? MatrixRules.copyProfile(
            source,
            origin.rules.suggest(template ?? '${source['name']} 副本'),
          )
        : matrixClone(source);
    if (template != null) {
      p['name'] = origin.rules.suggest(template == '自定义' ? '我的矩阵' : template);
      if (template == '自定义') {
        p['importance'] = matrixGroup([], match: 'never');
        p['urgency'] = matrixGroup([], match: 'never');
      } else {
        p['urgency']['include'][0]['days'] = 1;
        if (template == '标签与分类') {
          p['importance'] = matrixGroup([], match: 'never');
        }
        if (template == '长短期') {
          p['urgency']['include'][0]['long'] = {
            'when': matrixGroup([
              {'type': 'span', 'op': 'gte', 'days': 7},
            ]),
            'days': 7,
          };
        }
      }
    }
    final saved = await Navigator.push<_Saved>(
      context,
      MaterialPageRoute(
        builder: (_) => _ProfileEditor(
          initial: p,
          origin: origin,
          visible: widget.visible,
          template: template,
        ),
      ),
    );
    if (mounted && saved != null) Navigator.pop(context, saved);
  }

  Future<void> _assistant() => _openAssistant(context, ref, widget.visible);
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(matrixStateProvider);
    final rules = state.rules;
    final active = rules.active;
    final catalog = ref.watch(matrixCatalogProvider);
    final evaluator = MatrixEvaluator(
      active,
      catalog,
      ref.watch(matrixTodayProvider),
    );
    final palette = QhPalette.of(context);
    final axes = active['mode'] == 'axes';
    final mine = rules.profiles;
    Widget entry(RuleJson profile) {
      final id = profile['id'] as String;
      final current = rules.activeId == id;
      final personal = !MatrixRules.names.containsKey(id);
      return ListTile(
        title: Text(profile['name']),
        selected: current,
        leading: Icon(
          current ? Symbols.check_circle_rounded : Symbols.circle_rounded,
          fill: current ? 1 : 0,
        ),
        onTap: state.readOnly
            ? null
            : () => current
                  ? _edit(profile)
                  : _preview(state, rules.activate(id), '切换方案'),
        trailing: PopupMenuButton<String>(
          enabled: !state.readOnly,
          tooltip: '方案操作',
          onSelected: (v) {
            if (v == 'delete') {
              _preview(state, rules.remove(id), '删除「${profile['name']}」');
            } else {
              _edit(profile, copy: v == 'copy');
            }
          },
          itemBuilder: (_) => [
            if (personal)
              const PopupMenuItem(value: 'edit', child: Text('编辑与重命名')),
            const PopupMenuItem(value: 'copy', child: Text('复制方案')),
            if (personal)
              const PopupMenuItem(value: 'delete', child: Text('删除方案')),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        title: const Text('矩阵规则'),
        actions: [
          IconButton(
            tooltip: '让助手调整',
            icon: const Icon(Symbols.auto_awesome_rounded),
            onPressed: _assistant,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: QhSpacing.sm),
          children: [
            if (state.readOnly)
              const ListTile(title: Text('规则读取失败，已保留原始数据。当前为只读视图')),
            QhSectionCard(
              children: [
                ListTile(
                  title: Text('正在使用 · ${active['name']}'),
                  trailing: const Icon(Symbols.edit_rounded),
                  onTap: () => _edit(active),
                ),
                if (axes)
                  for (final k in ['importance', 'urgency'])
                    ListTile(
                      title: Text(k == 'importance' ? '什么算重要' : '什么算紧急'),
                      subtitle: Text(
                        catalog.shortLabel(active[k]),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _edit(active),
                    )
                else
                  ListTile(
                    title: const Text('优先级与象限'),
                    subtitle: Text(
                      [
                        for (final p in TaskPriority.values.reversed)
                          '${p.label} → ${MatrixQuadrant.values.byName(active['mapping'][p.wireValue]).label}',
                      ].join(' · '),
                    ),
                    onTap: () => _edit(active),
                  ),
                ListTile(
                  title: Text('指定象限的例外 · ${active['exceptions'].length}'),
                  onTap: () => _edit(active),
                ),
                for (final warning in evaluator.warnings)
                  ListTile(
                    leading: const Icon(Symbols.warning_rounded),
                    title: Text(warning),
                    onTap: () => _edit(active),
                  ),
              ],
            ),
            if (mine.isNotEmpty) ...[
              const _Heading('我的方案'),
              QhSectionCard(children: [for (final p in mine) entry(p)]),
            ],
            const _Heading('内置方案'),
            QhSectionCard(
              children: [
                for (final id in MatrixRules.names.keys)
                  entry(MatrixRules.builtin(id)),
                for (final name in ['标签与分类', '长短期', '自定义'])
                  ListTile(
                    leading: const Icon(Symbols.add_rounded),
                    title: Text(name),
                    trailing: const Icon(Symbols.chevron_right_rounded),
                    onTap: state.readOnly
                        ? null
                        : () => _edit(MatrixRules.deadline, template: name),
                  ),
              ],
            ),
            const SizedBox(height: QhSpacing.md),
            QhSectionCard(
              children: [
                if (state.previous != null)
                  ListTile(
                    title: const Text('查看上一份'),
                    subtitle: Text(state.previous!.active['name']),
                    onTap: state.readOnly
                        ? null
                        : () => _preview(
                            state,
                            state.previous!,
                            '恢复上一份',
                            restore: true,
                          ),
                  ),
                ListTile(
                  title: const Text('恢复默认'),
                  enabled:
                      !state.readOnly &&
                      rules.activeId != MatrixRules.classicId,
                  onTap: () => _preview(
                    state,
                    rules.activate(MatrixRules.classicId),
                    '恢复默认',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      QhSpacing.lg,
      QhSpacing.md,
      QhSpacing.md,
      QhSpacing.xs,
    ),
    child: Text(label, style: Theme.of(context).textTheme.titleSmall),
  );
}

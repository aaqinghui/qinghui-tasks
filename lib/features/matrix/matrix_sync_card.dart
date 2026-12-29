// Per-destination preference grant. The first dialog permits comparison
// only, the second explicitly chooses a reviewed candidate. A stale selection
// never grants a later session or a substituted synchronization target.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/sync_controller.dart';
import '../../application/s3_controller.dart';
import '../../application/matrix_controller.dart';
import '../../application/task_controller.dart';
import '../../data/database/sync_ledger.dart';
import '../../data/sync/matrix_exchange.dart';
import '../../data/sync/sync_protocol.dart';
import '../../data/sync/s3_wire.dart';
import '../../design/material.dart';
import '../../design/qh_components.dart';
import '../../domain/services/matrix.dart';

class MatrixSyncCard extends ConsumerStatefulWidget {
  const MatrixSyncCard({super.key});
  @override
  ConsumerState<MatrixSyncCard> createState() => _MatrixSyncCardState();
}

class _MatrixSyncCardState extends ConsumerState<MatrixSyncCard> {
  bool busy = false;
  Future<MatrixRules?> _choose(MatrixReview r) async {
    if (!mounted) return null;
    final local = r.local;
    final options = <MatrixRules>[
      ?local,
      for (final v in r.remote)
        if (v.encoded != local?.encoded) v,
    ];
    if (options.isEmpty) options.add(MatrixRules.empty);
    final c = ref.read(matrixCatalogProvider);
    final today = DateTime.now();
    final tasks = ref.read(taskControllerProvider).tasks;
    final old = MatrixEvaluator((local ?? MatrixRules.empty).active, c, today);
    final editing = options.length > 1;
    if (editing && local != null) {
      var combined = local;
      try {
        for (final v in r.remote) {
          for (final p in v.profiles) {
            if (combined.profiles.any(
              (x) => matrixCanonical(x) == matrixCanonical(p),
            )) {
              continue;
            }
            combined = combined.upsert(
              MatrixRules.copyProfile(p, combined.suggest(p['name'])),
              activate: false,
            );
          }
        }
        if (combined.encoded != local.encoded) options.add(combined);
      } on FormatException {
        /* A truncated merged document cannot be selected. */
      }
    }
    String name(MatrixRules v) {
      if (identical(v, local)) return editing ? '保留本机' : '以本机方案同步';
      if (r.remote.contains(v)) return '采用远端方案';
      return editing ? '另存远端的不同方案' : '开启矩阵同步';
    }

    return showDialog<MatrixRules>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(r.conflict ? '核对矩阵冲突' : '确认矩阵同步'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (r.collection != null)
              Text('目录集合 · ${r.collection!.substring(0, 8)}'),
            for (final v in options)
              ExpansionTile(
                title: Text(name(v)),
                subtitle: Text(
                  '使用 ${v.active['name']} · ${v.profiles.length} 套个人方案',
                ),
                initiallyExpanded: options.length == 1,
                children: [
                  Text(
                    '当前将有 ${MatrixDiff.compare(tasks, old, MatrixEvaluator(v.active, c, today)).moves.length} 条换格',
                  ),
                  for (final p in v.profiles)
                    ListTile(
                      title: Text(p['name']),
                      subtitle: Text(
                        [
                          if (p['mode'] == 'axes') ...[
                            '重要 · ${c.groupLabel(p['importance'])}',
                            '紧急 · ${c.groupLabel(p['urgency'])}',
                          ] else
                            for (final tier in [
                              'high',
                              'medium',
                              'low',
                              'none',
                            ])
                              MatrixQuadrant.values
                                  .byName(p['mapping'][tier])
                                  .label,
                          for (final e in p['exceptions'])
                            '${e['enabled'] ? '' : '已暂停 · '}${c.groupLabel(e['when'])} → ${MatrixQuadrant.values.byName(e['quadrant']).label}',
                        ].join('\n'),
                      ),
                    ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, v),
                    child: Text(name(v)),
                  ),
                ],
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }

  Future<void> _compare(SyncLease ticket, bool enabled) async {
    if (busy) return;
    final http = ticket.channel == 'http';
    final messenger = ScaffoldMessenger.of(context);
    if (!enabled) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: const Text('比较矩阵方案？'),
          content: Text(
            '本次只读比较，不会上传。确认方案后，当前目标将双向同步个人方案和使用中的选择。${http ? '' : '请仅使用本人独占的目录。能访问目录的人可以读取方案。'}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(http ? '只读比较' : '确认独占并比较'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => busy = true);
    try {
      final control = ref.read(syncControllerProvider.notifier);
      if (http) {
        await control.compareMatrix(ticket, _choose);
      } else {
        final allowed = await control.withFileWriter(
          () async {
            if (!mounted) return;
            if (ticket.channel == 's3') {
              await ref.read(s3ServiceProvider).compareMatrix(ticket, _choose);
            } else {
              await ref
                  .read(webDavServiceProvider)
                  .compareMatrix(ticket, _choose);
            }
          },
          switching: false,
          fileEnabled: true,
        );
        if (!allowed) throw const SyncScopeException('同步进行中，请稍后再试');
      }
    } on Exception catch (e) {
      if (mounted) {
        showQhMessage(messenger, switch (e) {
          SyncScopeException v => v.message,
          SyncApiException v => v.message,
          S3Error v => v.message,
          FormatException v => v.message,
          _ => '矩阵同步未完成，已保留本机方案',
        });
      }
    } finally {
      if (mounted) {
        ref.invalidate(matrixStateProvider);
        setState(() => busy = false);
      }
    }
  }

  Future<void> _archive(MatrixExchange x) async {
    final pending = x.ledger.get(x.target, 'matrix:flight');
    final conflict = x.ledger.get(x.target, 'matrix:conflict');
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('封存旧位置的矩阵记录？'),
        scrollable: true,
        content: const Text(
          '保留本机方案和原位置的未确认记录，暂停传输并允许切换。已发出的请求仍可能送达。再次开启该位置时须重新核对。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认封存'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    try {
      x.archivePending(pending, conflict);
      setState(() {});
    } on Exception {
      showQhMessage(ScaffoldMessenger.of(context), '记录已变化，请重新核对');
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = ref.watch(syncDestinationProvider);
    if (target.lease.source.isEmpty) {
      return const SizedBox.shrink();
    }
    final store = ref.watch(taskRepositoryProvider).matrix;
    final x = MatrixExchange(store, target.lease);
    final state = ref.watch(matrixStateProvider);
    final pending = x.ledger.get(x.target, 'matrix:flight') != null;
    final active = target.phase == 'active';
    final open =
        (pending || x.conflicted) &&
        x.ledger.get(x.target, 'matrix:sealed') == null;
    if (!active && !open) return const SizedBox.shrink();
    return Card(
      child: Column(
        children: [
          if (!active)
            const ListTile(
              title: Text('原同步位置有待核对的矩阵方案'),
              subtitle: Text('可重新连接后核对，或封存后切换位置。'),
            )
          else
            SwitchListTile(
              title: const Text('矩阵方案'),
              subtitle: Text(
                busy
                    ? '正在核对…'
                    : pending
                    ? '有未确认的上传'
                    : x.conflicted
                    ? '存在不同版本'
                    : '${state.rules.active['name']} · ${state.rules.profiles.length} 套个人方案',
              ),
              value: x.enabled,
              onChanged: busy
                  ? null
                  : (v) {
                      if (v) {
                        _compare(target.lease, false);
                      } else {
                        setState(
                          () => MatrixExchange.revoke(store.ledger, x.target),
                        );
                      }
                    },
            ),
          if (active && x.enabled && x.error != null)
            ListTile(title: Text(x.error!)),
          if (open)
            TextButton(
              onPressed: busy ? null : () => _archive(x),
              child: const Text('封存待核对记录'),
            ),
          if (active &&
              x.enabled &&
              (x.conflicted || pending || x.error != null))
            TextButton(
              onPressed: busy ? null : () => _compare(target.lease, true),
              child: const Text('核对矩阵方案'),
            ),
        ],
      ),
    );
  }
}

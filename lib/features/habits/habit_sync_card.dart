// Grants belong to one active destination and credential generation.
// A restored note needs its own batch approval even when journals are enabled.
// Conflict candidates stay local while the user compares complete groups.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/habit_controller.dart';
import '../../application/s3_controller.dart';
import '../../data/sync/habit_exchange.dart';
import '../../domain/models/habit.dart';
import '../../design/material.dart';
import '../../design/qh_components.dart';

class HabitSyncCard extends ConsumerWidget {
  const HabitSyncCard({
    super.key,
    required this.destination,
    required this.secure,
  });
  final String destination;
  final bool secure;
  Future<bool> _confirm(BuildContext c, String label, String details) async =>
      await showDialog<bool>(
        context: c,
        builder: (ctx) => AlertDialog(
          title: Text(label),
          content: Text(details),
          scrollable: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认'),
            ),
          ],
        ),
      ) ??
      false;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = ref.watch(syncDestinationProvider);
    final repo = ref.watch(habitRepositoryProvider);
    ref.watch(habitRevisionProvider);
    if (target.phase != 'active' || target.lease.source.isEmpty) {
      return const SizedBox.shrink();
    }
    final ticket = target.lease;
    bool enabled(String scope) =>
        HabitExchange.enabled(repo, ticket.source, scope);
    final active = enabled('core');
    final count = repo.db
        .select('SELECT COUNT(*) AS n FROM habits')
        .single['n'];
    final journal = HabitExchange(repo, ticket, 'journal');
    final label = {'core': '习惯与打卡', 'journal': '习惯日志', 'preferences': '习惯显示偏好'};
    void commit(void Function() action) {
      if (!context.mounted) return;
      try {
        repo.ledger.guard(ticket);
        action();
        ref.read(habitRevisionProvider.notifier).refresh();
      } catch (_) {
        showQhMessage(ScaffoldMessenger.of(context), '内容或同步目标已变化，请重新核对');
      }
    }

    return Card(
      child: Column(
        children: [
          for (final scope in label.keys)
            if (scope == 'core' || active)
              SwitchListTile(
                title: Text(label[scope]!),
                subtitle: scope == 'core'
                    ? Text('$count 个习惯 · $destination')
                    : scope == 'journal' && !secure
                    ? const Text('日志需要安全连接')
                    : null,
                value: enabled(scope),
                onChanged: scope == 'journal' && !secure && !enabled(scope)
                    ? null
                    : (yes) async {
                        if (yes &&
                            !await _confirm(
                              context,
                              '开启${label[scope]}同步？',
                              '与 $destination 双向交换${scope == 'core'
                                  ? '习惯、提醒计划和打卡，不含日志'
                                  : scope == 'journal'
                                  ? '日志正文。存储为明文，有权限访问该位置的人可以读取。关闭不会删除已有副本'
                                  : '在今天、日历和底栏中的显示设置'}。',
                            )) {
                          return;
                        }
                        commit(
                          () => HabitExchange.authorize(
                            repo,
                            ticket.source,
                            scope,
                            yes,
                          ),
                        );
                      },
              ),
          if (enabled('journal'))
            for (final batch in journal.pendingImports())
              ListTile(
                title: const Text('导入的日志仅存本机'),
                subtitle: Text(
                  '${repo.db.select("SELECT count(*) AS n FROM habit_note_scope WHERE batch=?", [batch]).single["n"]} 篇 · ${batch.substring(0, 8)}',
                ),
                trailing: TextButton(
                  onPressed: () async {
                    if (await _confirm(
                      context,
                      '允许同步这批日志？',
                      '只向 $destination 发送此批日志，远端文件包含明文。',
                    )) {
                      commit(() => journal.grantImport(batch));
                    }
                  },
                  child: const Text('授权'),
                ),
              ),
          for (final scope in label.keys)
            if (enabled(scope))
              Builder(
                builder: (c) {
                  final stream = HabitExchange(repo, ticket, scope);
                  return Column(
                    children: [
                      if (stream.get('flight') != null)
                        ListTile(
                          title: Text('${label[scope]}上次上传未确认'),
                          subtitle: const Text('原文件已停止覆盖。请确认更换写入标识后重新核对。'),
                          onTap: () async {
                            if (await _confirm(
                              context,
                              '更换写入标识？',
                              '保留旧槽和所有本机打卡。在新位置核实后再继续同步。',
                            )) {
                              commit(() {
                                stream.guard();
                                stream.put('rotate', 'yes');
                              });
                            }
                          },
                        ),
                      for (final g in stream.decisions)
                        ListTile(
                          title: Text('${label[scope]}待核对'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            final decision = stream.inspect(g);
                            final seen = decision.seen;
                            String describe(HabitFact? f) {
                              if (f == null) return '无记录';
                              final v = f.value;
                              return switch (f.type) {
                                'habit' =>
                                  '${v['name']} · ${v['period']} · 排序 ${v['sortKey']}${v['deletedOn'] == null ? '' : ' · 已删除'}${v['archivedOn'] == null ? '' : ' · 已归档'}',
                                'note' =>
                                  v['cleared'] == true
                                      ? '已清空'
                                      : v['text'] as String,
                                'day' =>
                                  v['skipState'] == 'skipped'
                                      ? '跳过'
                                      : activeChecks(v).isEmpty
                                      ? '未打卡'
                                      : '已打卡',
                                'entry' => f.voided ? '已撤销' : '${v['amount']}',
                                'rule' =>
                                  f.voided
                                      ? '已撤回'
                                      : '${HabitRule.from(f).frequency} · ${v['target']}',
                                'break' =>
                                  f.voided
                                      ? '已恢复'
                                      : '${v['reason']} · ${v['untilDay'] ?? '持续'}',
                                _ => '${v['value']}',
                              };
                            }

                            final choice = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                scrollable: true,
                                title: const Text('核对整组变更'),
                                content: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (decision.disputedDays.isNotEmpty)
                                      Text(
                                        '以下日期的记录与计划冲突。保留跳过或非计划日将撤销所列打卡，保留打卡将恢复原计划。\n${decision.disputedDays.join('、')}',
                                      ),
                                    for (final key in decision.keys)
                                      SelectableText(
                                        '${repo.find("habit", (decision.local[key] ?? decision.remote[key])!.owner)?.value["name"] ?? ""} ${(decision.local[key] ?? decision.remote[key])!.day}\n本机 · ${describe(decision.local[key])}\n另一端 · ${describe(decision.remote[key])}\n',
                                      ),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('取消'),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('保留本机'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('使用另一端'),
                                  ),
                                ],
                              ),
                            );
                            if (choice != null) {
                              commit(() => stream.resolve(g, choice, seen));
                            }
                          },
                        ),
                    ],
                  );
                },
              ),
        ],
      ),
    );
  }
}

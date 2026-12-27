// A comparison is a read-only draft. Only validated, per-entity decisions
// are returned; the engine rechecks the source and revision before writing.
// Backup and dismiss both cancel the current review.
import 'package:go_router/go_router.dart';
import '../../data/sync/file_sync_service.dart';
import '../../data/sync/http_switch.dart';
import '../../data/sync/s3_codec.dart';
import '../../design/material.dart';
import '../../design/generated/qh_tokens.dart';

String syncDescription(Json value) {
  final title = value['title'] ?? value['name'] ?? value['id'];
  final details = [
    if (value['purgedAt'] != null)
      '已彻底清除'
    else if (value['deletedAt'] != null || value['deleted'] == true)
      '已删除',
    if (value['note'] case final String note when note.isNotEmpty) note,
    if (value['dueDate'] != null) value['dueDate'],
    if (value['dueTimeMinutes'] case final int m)
      '${m ~/ 60}:${(m % 60).toString().padLeft(2, "0")}',
    if (value['status'] == 'completed') '已完成',
  ];
  return [title, ...details].join('\n');
}

typedef _Option = ({String label, bool enabled, void Function() select});
typedef _Decision = ({KeyId key, List<_Option> options});

Future<bool> reviewFileChanges(
  BuildContext context,
  S3Preview p,
  String title,
  String description,
  String action,
) {
  final decisions = <_Decision>[];
  for (final entry in p.conflicts.entries) {
    final conflict = entry.value;
    final options = <_Option>[];
    for (final e in [
      if (conflict.local != null) conflict.local!,
      ...conflict.others,
    ]) {
      options.add((
        label:
            '${e == conflict.local ? '本机' : '远端'} · ${syncDescription(e.payload)}',
        enabled: conflict.canChoose(e),
        select: () => p.choices[entry.key] = e.digest,
      ));
    }
    if (conflict.quarantined && entry.key.$1 == 'task') {
      for (final e in conflict.others.where((e) => !e.deleted)) {
        options.add((
          label: '保留删除并另存 · ${syncDescription(e.payload)}',
          enabled: true,
          select: () => p.choices[entry.key] = 'copy:${e.digest}',
        ));
      }
    }
    decisions.add((key: entry.key, options: options));
  }
  return _review(
    context,
    title,
    '$description\n\n本机快照包含 ${p.total} 项，原队列待发 ${p.pending} 项。${p.habitSummary}',
    action,
    p.sending,
    p.receiving,
    decisions,
  );
}

Future<bool> reviewHttpChanges(
  BuildContext context,
  HttpSwitchPlan p,
  String server,
  String account,
) {
  final decisions = <_Decision>[];
  if (p.replay) {
    return _review(
      context,
      '核对原服务器请求？',
      '目标 · $server\n$account\n\n原服务器可能已经收到上次提交。本机有 ${p.pending} 条待发记录。确认后仅在原目标使用原请求标识核对并继续同步，冲突保留供选择。',
      '核对并继续',
      [],
      [],
      [],
    );
  }
  for (final k in p.conflicts) {
    final local = p.local[k]!, remote = p.remote[k]!;
    decisions.add((
      key: k,
      options: [
        (
          label: '本机 · ${syncDescription(local)}',
          enabled: remote['purgedAt'] == null,
          select: () => p.decisions[k] = true,
        ),
        (
          label: '服务器 · ${syncDescription(remote)}',
          enabled: local['purgedAt'] == null,
          select: () => p.decisions[k] = false,
        ),
      ],
    ));
  }
  final from = switch (p.previous.channel) {
    's3' => 'S3 兼容存储',
    'webdav' => 'WebDAV',
    'http' => '清辉服务器',
    _ => '本机',
  };
  return _review(
    context,
    '确认同步位置？',
    '当前 · $from\n目标 · 清辉服务器\n$server\n$account\n\n本机 ${p.local.length} 项，服务器 ${p.remote.length} 项。待发 ${p.pending} 项，涉及删除 ${p.deletions} 项。${p.habitSummary}',
    '确认并同步',
    [for (final k in p.outbound) syncDescription(p.local[k]!)],
    [for (final k in p.inbound) syncDescription(p.remote[k]!)],
    decisions,
  );
}

Future<bool> _review(
  BuildContext context,
  String title,
  String description,
  String action,
  List<String> send,
  List<String> receive,
  List<_Decision> decisions,
) async {
  final selected = <KeyId, int>{};
  final answer = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (context, set) {
        Widget details(String title, List<String> rows) => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('$title ${rows.length} 项'),
          trailing: rows.isEmpty ? null : const Icon(Icons.chevron_right),
          onTap: rows.isEmpty
              ? null
              : () => showDialog<void>(
                  context: context,
                  builder: (inner) => AlertDialog(
                    title: Text(title),
                    content: SizedBox(
                      width: MediaQuery.sizeOf(inner).width,
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: rows.length,
                        itemBuilder: (_, i) => ListTile(title: Text(rows[i])),
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(inner),
                        child: const Text('返回'),
                      ),
                    ],
                  ),
                ),
        );
        return AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(description),
              details('发往目标', send),
              details('接收到本机', receive),
              if (decisions.isNotEmpty)
                Text(
                  '选择要保留的版本（${selected.length}/${decisions.length}）',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              for (final d in decisions) ...[
                const Divider(),
                for (final (index, option) in d.options.indexed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(option.label),
                    enabled: option.enabled,
                    leading: Icon(
                      selected[d.key] == index
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                    ),
                    onTap: option.enabled
                        ? () => set(() {
                            selected[d.key] = index;
                            option.select();
                          })
                        : null,
                  ),
              ],
              if (selected.length < decisions.length)
                const SizedBox(height: QhSpacing.sm),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'cancel'),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'backup'),
              child: const Text('先导出备份'),
            ),
            FilledButton(
              onPressed: selected.length == decisions.length
                  ? () => Navigator.pop(ctx, 'yes')
                  : null,
              child: Text(action),
            ),
          ],
        );
      },
    ),
  );
  if (context.mounted && answer == 'backup') await context.push('/backup');
  return context.mounted && answer == 'yes';
}

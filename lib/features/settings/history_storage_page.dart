// Historical text is opt-in per destination. A new bucket or HTTP workspace
// never inherits consent. Clearing versions leaves the task itself unchanged.
// The confirmation shows affected versions before irreversible cleanup.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinghui_tasks/design/material.dart';
import '../../application/s3_controller.dart';
import '../../application/sync_controller.dart';
import '../../application/task_controller.dart';
import '../../data/repositories/task_repository.dart';
import '../../data/sync/file_sync_service.dart';
import '../../data/sync/file_store.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';

class HistoryStoragePage extends ConsumerStatefulWidget {
  const HistoryStoragePage({super.key});
  @override
  ConsumerState<HistoryStoragePage> createState() => _HistoryStorageState();
}

class _HistoryStorageState extends ConsumerState<HistoryStoragePage> {
  @override
  void initState() {
    super.initState();
    ref.read(taskRepositoryProvider).cleanHistory();
  }

  Future<bool> _confirm(String title, String body, String button) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(button),
            ),
          ],
        ),
      ) ??
      false;
  String _days(int n) => n == 0 ? '永久' : '$n 天';
  Future<void> _retention(TaskRepository repo, int n) async {
    if (n == repo.historyRetentionDays) return;
    final count = repo.historyExpiring(n);
    if ((count > 0 || n == 0) &&
        !await _confirm(
          '保留${_days(n)}？',
          n == 0
              ? '后续历史文字会持续占用空间。已清理的内容不会恢复。'
              : '将清理 $count 份历史文字，保留任务和操作时间。已清理的文字无法恢复。',
          '确认更改',
        )) {
      return;
    }
    if (!mounted || !identical(repo, ref.read(taskRepositoryProvider))) return;
    setState(() => repo.setHistoryRetention(n));
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(taskRepositoryProvider);
    final sync = ref.watch(syncControllerProvider);
    final destination = ref.watch(syncDestinationProvider);
    final lease = destination.lease;
    final bucket = ref.watch(s3ControllerProvider).config;
    final dav = ref.watch(webDavControllerProvider).config;
    final isDav = lease.channel == 'webdav' && dav?.source == lease.source;
    final isS3 = lease.channel == 's3' && bucket?.source == lease.source;
    final isHttp =
        lease.channel == 'http' &&
        sync.authenticated &&
        repo.ledger.httpSource == lease.source;
    final target = destination.phase == 'active' && (isDav || isS3 || isHttp)
        ? lease.source
        : null;
    final name = isDav
        ? 'WebDAV · ${dav!.target.host}${dav.directory}'
        : isS3
        ? bucket!.bucket
        : sync.serverUrl;
    final FileSyncService<FileLocation>? service = isDav
        ? ref.watch(webDavServiceProvider)
        : isS3
        ? ref.watch(s3ServiceProvider)
        : null;
    final previousWriter = service?.otherCleanupWriter;
    final total = repo.historyStorage;
    final bytes = total.bytes;
    return Scaffold(
      appBar: AppBar(title: const Text('历史记录与存储')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(QhSpacing.md),
          children: [
            Card(
              child: Column(
                children: [
                  ListTile(
                    title: const Text('历史文字'),
                    subtitle: Text(
                      '${total.count} 份版本 · ${bytes < 1024 ? '$bytes B' : '${(bytes / 1024).toStringAsFixed(1)} KiB'}',
                    ),
                  ),
                  ListTile(
                    title: const Text('保留期限'),
                    trailing: DropdownButton<int>(
                      value: repo.historyRetentionDays,
                      items: [
                        for (final d in const [7, 30, 90, 0])
                          DropdownMenuItem(value: d, child: Text(_days(d))),
                      ],
                      onChanged: (v) {
                        if (v != null) _retention(repo, v);
                      },
                    ),
                  ),
                  ListTile(
                    title: const Text('清理历史文字'),
                    subtitle: !repo.historyGcPending
                        ? null
                        : service?.pendingHistoryCleanup == true
                        ? const Text('当前同步位置待清理，请重新同步')
                        : previousWriter != null
                        ? Text(
                            '此位置的设备 ${previousWriter.substring(0, 8)} 有旧稿待清理，请用原设备同步',
                          )
                        : const Text('其他同步位置有待清理的旧稿，请切回原位置核对'),
                    enabled: total.count > 0,
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      if (!await _confirm(
                        '清理历史文字？',
                        '将清除 ${total.count} 份旧文字，保留当前内容和操作记录。清理会同步到已连接的设备，不影响另存的备份。',
                        '确认清理',
                      )) {
                        return;
                      }
                      if (!mounted ||
                          !identical(repo, ref.read(taskRepositoryProvider))) {
                        return;
                      }
                      if (total != repo.historyStorage) {
                        setState(() {});
                        showQhMessage(messenger, '版本已变化，请重新确认');
                        return;
                      }
                      setState(() => repo.cleanHistory(clearText: true));
                      showQhMessage(messenger, '本机已清理，其他设备将在同步后更新');
                    },
                  ),
                ],
              ),
            ),
            Card(
              child: SwitchListTile(
                title: const Text('同步历史文字'),
                subtitle: Text(
                  target == null ? '请先配置同步目的地' : '$name · 关闭后停止传输旧文字，已有副本仍保留',
                ),
                value: target != null && repo.historyTextAllowed(target),
                onChanged: target == null
                    ? null
                    : (enabled) async {
                        if (enabled &&
                            !await _confirm(
                              '同步历史文字？',
                              '允许向 $name 发送历史版本，包括已删改的文字。仅在信任该目的地时开启。',
                              '允许同步',
                            )) {
                          return;
                        }
                        if (!mounted ||
                            !identical(
                              repo,
                              ref.read(taskRepositoryProvider),
                            )) {
                          return;
                        }
                        if (repo.ledger.lease != lease || !repo.ledger.active) {
                          return;
                        }
                        setState(() => repo.allowHistoryText(target, enabled));
                      },
              ),
            ),
            if (target != null)
              Card(
                child: SwitchListTile(
                  title: const Text('同步保留期限'),
                  subtitle: const Text('各设备采用最近一次设置，较短的期限会清理到期版本'),
                  value: repo.historyPolicyAllowed(target),
                  onChanged: (value) async {
                    if (value &&
                        !await _confirm(
                          '同步保留期限？',
                          '将应用最近一次设置。超过期限的历史文字会被清理，已清理的内容无法恢复。',
                          '开启',
                        )) {
                      return;
                    }
                    if (!mounted ||
                        !identical(repo, ref.read(taskRepositoryProvider))) {
                      return;
                    }
                    if (repo.ledger.lease != lease || !repo.ledger.active) {
                      return;
                    }
                    setState(() => repo.allowHistoryPolicy(target, value));
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

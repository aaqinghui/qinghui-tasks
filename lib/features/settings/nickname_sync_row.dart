// Profile permissions are granted to one verified destination only.
// A conflicting initial read may be cancelled with no profile upload.
// Authorization, comparison and retries never update the task sync timestamp.
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinghui_tasks/design/material.dart';
import '../../application/s3_controller.dart';
import '../../application/sync_controller.dart';
import '../../application/sync_overview.dart';
import '../../application/task_controller.dart';
import '../../data/database/sync_ledger.dart';
import '../../data/repositories/nickname_repository.dart';
import '../../data/sync/s3_wire.dart';
import '../../design/qh_components.dart';

class NicknameSyncRow extends ConsumerStatefulWidget {
  const NicknameSyncRow({super.key, required this.target});
  final String target;
  @override
  ConsumerState<NicknameSyncRow> createState() => _NicknameSyncRowState();
}

class _NicknameSyncRowState extends ConsumerState<NicknameSyncRow> {
  bool working = false;
  String? error;
  Future<void> exchange(SyncLease lease) async {
    switch (lease.channel) {
      case 'webdav':
        await ref.read(webDavControllerProvider.notifier).syncNickname(lease);
      case 's3':
        await ref.read(s3ControllerProvider.notifier).syncNickname(lease);
      case 'http':
        await ref.read(syncControllerProvider.notifier).syncNickname(lease);
    }
  }

  Future<void> change(bool? enable) async {
    if (working) return;
    final repo = ref.read(taskRepositoryProvider),
        ledger = repo.ledger,
        lease = ledger.lease;
    final source = lease.source, names = NicknameRepository(repo);
    bool current() => mounted && ledger.lease == lease && ledger.active;
    setState(() {
      working = true;
      error = null;
    });
    try {
      if (enable == false) {
        names.grant(source, false);
        return;
      }
      if (enable == true) {
        final local = names.value;
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            scrollable: true,
            title: const Text('开启昵称同步？'),
            content: Text(
              '与 ${widget.target} 双向同步昵称${local == null || local.isEmpty ? "" : "「$local」"}。',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('开启'),
              ),
            ],
          ),
        );
        if (ok != true || !current()) return;
        if (names.value != local) throw const S3Error('昵称已变化，请重新确认');
        names.grant(source, true);
      }
      if (ledger.get(source, 'nick.conflict') == null || enable == true) {
        await exchange(lease);
      }
      if (!current()) return;
      final conflict = ledger.get(source, 'nick.conflict');
      if (conflict == null) return;
      final values = names.choices(source);
      final review = jsonDecode(conflict);
      final missing = review['missing'] == true,
          invalid = review['invalid'] == true;
      final title = missing
          ? '远端昵称记录缺失，重新建立同步？'
          : invalid
          ? '另一端昵称不符合要求，选择替换值'
          : '选择要保留的昵称';
      if (!mounted) return;
      final choice = await showDialog<int>(
        context: context,
        builder: (c) => SimpleDialog(
          title: Text(title),
          children: [
            for (final (i, v) in values.indexed)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(c, i),
                child: Text(
                  '${v == (names.value ?? "") ? "本机" : "另一端"} · ${v.isEmpty ? "清空昵称" : v}',
                ),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c),
              child: const Text('取消'),
            ),
          ],
        ),
      );
      if (!current()) return;
      if (choice == null) {
        if (enable == true) names.grant(source, false);
        return;
      }
      names.choose(source, values[choice], conflict);
      await exchange(lease);
    } catch (e) {
      if (!current()) return;
      if (enable == true &&
          ledger.get(source, 'nick.flight') == null &&
          ledger.get(source, 'nick.first') != null) {
        names.grant(source, false);
      }
      error = e is S3Error ? e.message : '昵称未同步，请重新核对';
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(profileStatusProvider);
    return Card(
      semanticContainer: false,
      child: Column(
        children: [
          QhSwitchTile(
            title: const Text('昵称'),
            value: status.on,
            onChanged: working ? null : change,
            subtitle: working
                ? const Text('正在核对…')
                : error == null
                ? null
                : Text(error!),
          ),
          if (status.on &&
              (status.conflict != null || status.failed || status.pending))
            TextButton(
              onPressed: working ? null : () => change(null),
              child: Text(status.conflict != null ? '核对昵称' : '同步昵称'),
            ),
        ],
      ),
    );
  }
}

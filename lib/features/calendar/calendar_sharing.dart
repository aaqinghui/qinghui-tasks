// Consent is separate from task sync. Display the same opaque code on both
// devices and never fetch a remote calendar when merely opening this page.
// Revocation removes the grant before dismissing any stale network result.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../application/calendar_gateway.dart';
import '../../application/s3_controller.dart';
import '../../application/transfer_controller.dart';
import '../../design/material.dart';
import '../../design/qh_components.dart';

class CalendarSharing extends ConsumerStatefulWidget {
  const CalendarSharing({super.key});
  @override
  ConsumerState<CalendarSharing> createState() => _SharingState();
}

class _SharingState extends ConsumerState<CalendarSharing> {
  String message = '';
  bool busy = false;
  String code(String id) =>
      id.replaceAll('-', '').substring(0, 10).toUpperCase();
  Future<void> _sync(String? local) async {
    if (busy) return;
    final gate = ref.read(calendarGatewayProvider);
    final data = gate.data;
    final target = data.book.lease;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      var id = local;
      if (id == null) {
        final options = await gate.discover();
        if (!mounted || target != data.book.lease) return;
        if (options.isEmpty) throw const FormatException('该位置还没有可接收的文件日历');
        id = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('选择要接收的日历'),
            children: [
              for (final key in options)
                ListTile(
                  title: Text('核对码 ${code(key)}'),
                  subtitle: Text(key),
                  onTap: () => Navigator.pop(ctx, key),
                ),
            ],
          ),
        );
        if (id == null || !mounted || target != data.book.lease) return;
      }
      final key = id;
      final existing = data.grants.containsKey(key);
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            '${ref.read(calendarDestinationProvider)} · ${code(key)}',
          ),
          content: SingleChildScrollView(
            child: Text(
              existing
                  ? '该文件日历会随任务同步更新。停止同步保留本机和远端已有副本。\n\n$key'
                  : '仅同步所选日历的名称、时间、标题、地点、说明及显示设置。同步位置的访问者可能看到这些内容。\n\n$key',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            if (existing)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'stop'),
                child: const Text('停止同步'),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'sync'),
              child: Text(
                existing
                    ? '立即同步'
                    : local == null
                    ? '确认接收'
                    : '确认同步',
              ),
            ),
          ],
        ),
      );
      if (!mounted || choice == null || target != data.book.lease) return;
      if (choice == 'stop') {
        data.revoke(key);
        message = '已停止同步';
        return;
      }
      if (!existing) data.allow(key);
      try {
        await gate.sync(id: key);
      } on FormatException catch (e) {
        if (!mounted ||
            target != data.book.lease ||
            !e.message.contains('两端')) {
          rethrow;
        }
        final alternatives = data.candidates[key] ?? const [];
        final hasDelete = alternatives.any((h) => h['deleted'] == true);
        final removed = ref
            .read(transferStoreProvider)
            .files
            .every((f) => f.id != key);
        final solution = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('日历两端均有变更'),
            content: const Text('选择保留一端的版本。取消会保留冲突，稍后再处理。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
              if (alternatives.length <= 1)
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 'remote'),
                  child: Text(removed && !hasDelete ? '另存远端副本' : '保留远端'),
                ),
              if (alternatives.length > 1)
                for (final h in alternatives)
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(ctx, 'candidate:${data.candidateKey(h)}'),
                    child: Text(
                      '${h["deleted"] == true
                          ? "确认删除"
                          : hasDelete
                          ? "另存副本"
                          : "保留"} ${h["name"]} · ${data.candidateKey(h).substring(0, 10)}',
                    ),
                  ),
              if (!hasDelete)
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 'local'),
                  child: const Text('保留本机'),
                ),
            ],
          ),
        );
        if (!mounted || target != data.book.lease || solution == null) rethrow;
        await gate.sync(id: key, resolve: solution);
      }
      if (!mounted || target != data.book.lease) return;
      ref.invalidate(fileCalendarsProvider);
      message = '已同步所选日历';
    } on FormatException catch (e) {
      message = e.message;
    } on Object {
      message = '同步未完成，请检查连接、授权和服务版本';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(syncDestinationProvider);
    final exchange = ref.watch(calendarGatewayProvider).data;
    if (!exchange.book.active) return const SizedBox.shrink();
    final files = ref.watch(fileCalendarsProvider), granted = exchange.grants;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const QhSettingsSectionTitle('文件日历同步'),
        for (final f in files)
          ListTile(
            title: Text(f.name),
            subtitle: Text('核对码 ${code(f.id)}\n${f.id}'),
            trailing: Text(granted.containsKey(f.id) ? '已授权' : '仅本机'),
            onTap: busy ? null : () => _sync(f.id),
          ),
        ListTile(
          leading: const Icon(Symbols.cloud_download_rounded),
          title: const Text('接收日历'),
          subtitle: message.isEmpty ? null : Text(message),
          onTap: busy ? null : () => _sync(null),
        ),
        if (busy) const LinearProgressIndicator(),
      ],
    );
  }
}

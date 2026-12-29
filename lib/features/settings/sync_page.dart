// Account, conflict, and personal backup settings page.
// Session tokens persist in platform secure storage; conflicts resolve through
// repository commands and local writes remain authoritative when sync fails.
import 'dart:convert';

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'sync_comparison.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../habits/habit_sync_card.dart';
import '../matrix/matrix_sync_card.dart';
import '../../application/sync_controller.dart';
import '../../application/s3_controller.dart';
import '../../application/task_controller.dart';
import '../../domain/models/sync_state.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import 'history_storage_page.dart';

class SyncPage extends ConsumerStatefulWidget {
  const SyncPage({super.key, this.accountOnly = false});

  final bool accountOnly;

  @override
  ConsumerState<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends ConsumerState<SyncPage> {
  late final TextEditingController _serverController;
  late final TextEditingController _emailController;
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    final sync = ref.read(syncControllerProvider);
    _serverController = TextEditingController(text: sync.serverUrl);
    _emailController = TextEditingController(text: sync.email);
  }

  @override
  void dispose() {
    _serverController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _authenticate({required bool register}) {
    FocusScope.of(context).unfocus();
    ref
        .read(syncControllerProvider.notifier)
        .authenticate(
          serverUrl: _serverController.text,
          email: _emailController.text,
          password: _passwordController.text,
          register: register,
          confirm: (plan) async =>
              mounted &&
              await reviewHttpChanges(
                context,
                plan,
                _serverController.text.trim(),
                _emailController.text.trim(),
              ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final sync = ref.watch(syncControllerProvider);
    final palette = QhPalette.of(context);
    final target = ref.watch(syncDestinationProvider);
    final dav = ref.watch(webDavControllerProvider);
    final s3 = ref.watch(s3ControllerProvider);
    String label(String channel, FileSyncView view) {
      if (view.config == null) return view.status;
      if (target.lease.channel != channel) return '已保存';
      if (target.phase != 'active') return '已暂停';
      return view.message.isEmpty ? '当前使用' : '当前使用 · ${view.message}';
    }

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: Text(widget.accountOnly ? '账号设置' : '同步与备份'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.md,
          QhSpacing.xs,
          QhSpacing.md,
          QhSpacing.xxl,
        ),
        children: [
          if (!sync.authenticated)
            _buildLogin(context, sync, palette)
          else
            _buildSession(context, sync, palette),
          if (sync.error.isNotEmpty) ...[
            const SizedBox(height: QhSpacing.sm),
            _FeedbackBanner(
              icon: Symbols.error_rounded,
              message: sync.error,
              color: palette.highRed,
              background: palette.redSoft,
            ),
          ],
          if (sync.message.isNotEmpty) ...[
            const SizedBox(height: QhSpacing.sm),
            _FeedbackBanner(
              icon: Symbols.sync_rounded,
              message: sync.message,
              color: palette.green,
              background: palette.greenSoft,
            ),
          ],
          if (!widget.accountOnly) ...[
            HabitSyncCard(
              destination: switch (target.lease.channel) {
                's3' => 'S3 · ${s3.config?.bucket ?? ''}',
                'webdav' => 'WebDAV · ${dav.config?.base.host ?? ''}',
                _ => '清辉服务器 · ${Uri.tryParse(sync.serverUrl)?.host ?? ''}',
              },
              secure: switch (target.lease.channel) {
                's3' => s3.config?.origin.scheme == 'https',
                'webdav' => dav.config?.base.scheme == 'https',
                _ => Uri.tryParse(sync.serverUrl)?.scheme == 'https',
              },
            ),
            const SizedBox(height: QhSpacing.sm),
            if (sync.conflicts.isNotEmpty) ...[
              const SizedBox(height: QhSpacing.lg),
              Text('待处理冲突', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: QhSpacing.xs),
              for (final conflict in sync.conflicts)
                Card(
                  margin: const EdgeInsets.only(bottom: QhSpacing.xs),
                  child: ListTile(
                    leading: Icon(
                      Symbols.warning_rounded,
                      color: palette.amber,
                    ),
                    title: Text(_conflictTitle(conflict)),
                    subtitle: Text(
                      '${conflict.createdAt.toLocal().month}月'
                      '${conflict.createdAt.toLocal().day}日 '
                      '${conflict.createdAt.toLocal().hour.toString().padLeft(2, '0')}:'
                      '${conflict.createdAt.toLocal().minute.toString().padLeft(2, '0')}',
                    ),
                    onTap: () => _resolveConflict(conflict),
                  ),
                ),
              Text(
                '冲突不会自动覆盖。冲突期间本地任务保持可用，待解决前对应修改不会再次推送。',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
              ),
            ],
            const MatrixSyncCard(),
            Card(
              child: ListTile(
                leading: const Icon(Symbols.cloud_sync_rounded),
                title: const Text('S3 兼容存储'),
                subtitle: Text(label('s3', s3)),
                trailing: const Icon(Symbols.chevron_right_rounded),
                onTap: () => context.push('/sync/s3'),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Symbols.folder_shared_rounded),
                title: const Text('WebDAV'),
                subtitle: Text(label('webdav', dav)),
                trailing: const Icon(Symbols.chevron_right_rounded),
                onTap: () => context.push('/sync/webdav'),
              ),
            ),
            const SizedBox(height: QhSpacing.lg),
            Card(
              child: ListTile(
                leading: const Icon(Symbols.history_rounded),
                title: const Text('历史记录与存储'),
                trailing: const Icon(Symbols.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const HistoryStoragePage(),
                  ),
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Symbols.backup_rounded),
                title: const Text('个人备份'),
                subtitle: const Text('导出或导入本机 JSON 文件'),
                trailing: const Icon(Symbols.chevron_right_rounded),
                onTap: () => context.push('/backup'),
              ),
            ),
            const SizedBox(height: QhSpacing.xs),
            const _InfoCard(
              icon: Symbols.lock_rounded,
              title: '凭据安全',
              message: '登录令牌、S3 密钥和 WebDAV 密码仅保存在系统安全存储中，不进入个人备份。',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLogin(
    BuildContext context,
    SyncViewState sync,
    QhPalette palette,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('连接你的清辉服务端', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: QhSpacing.xs),
        Text(
          '登录后拉取同一工作区，再推送本机待同步任务。没有账号时也可以完全离线使用。',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
        ),
        const SizedBox(height: QhSpacing.md),
        TextField(
          key: const ValueKey('sync-server'),
          controller: _serverController,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: '服务器地址',
            hintText: 'https://tasks.example.com',
            prefixIcon: Icon(Symbols.cloud_rounded),
          ),
        ),
        const SizedBox(height: QhSpacing.sm),
        TextField(
          key: const ValueKey('sync-email'),
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: '邮箱',
            prefixIcon: Icon(Symbols.mail_rounded),
          ),
        ),
        const SizedBox(height: QhSpacing.sm),
        TextField(
          key: const ValueKey('sync-password'),
          controller: _passwordController,
          obscureText: _obscurePassword,
          decoration: InputDecoration(
            labelText: '密码',
            prefixIcon: const Icon(Symbols.key_rounded),
            suffixIcon: IconButton(
              tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword
                    ? Symbols.visibility_rounded
                    : Symbols.visibility_off_rounded,
              ),
            ),
          ),
        ),
        const SizedBox(height: QhSpacing.md),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                key: const ValueKey('sync-login'),
                onPressed: sync.syncing
                    ? null
                    : () => _authenticate(register: false),
                child: Text(sync.syncing ? '正在连接…' : '登录'),
              ),
            ),
            const SizedBox(width: QhSpacing.sm),
            Expanded(
              child: OutlinedButton(
                onPressed: sync.syncing
                    ? null
                    : () => _authenticate(register: true),
                child: const Text('注册首个账号'),
              ),
            ),
          ],
        ),
        const SizedBox(height: QhSpacing.xs),
        Text(
          '服务器必须使用 HTTPS；本机开发允许 http://127.0.0.1 或 Android 模拟器的 http://10.0.2.2。',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
        ),
      ],
    );
  }

  String _conflictTitle(SyncConflictRecord conflict) {
    final repo = ref.read(taskRepositoryProvider);
    if (conflict.entityType == 'projectFolder') {
      final folder = repo.findProjectFolder(
        conflict.entityId,
        includeDeleted: true,
      );
      return '文件夹：${folder?.name ?? conflict.entityId}';
    }
    if (conflict.entityType == 'project') {
      final project = ref
          .read(taskControllerProvider)
          .project(conflict.entityId);
      return '清单：${project.name}';
    }
    return conflict.entityId;
  }

  Future<void> _resolveConflict(SyncConflictRecord conflict) async {
    final isProject = conflict.entityType == 'project';
    final organizerLabel = switch (conflict.entityType) {
      'projectFolder' => '文件夹',
      'dayPlan' => '每日安排',
      'listTemplate' => '清单模板',
      'boardColumns' => '看板列',
      _ => '',
    };
    final isOrganizer = organizerLabel.isNotEmpty;
    final local = ref
        .read(taskControllerProvider)
        .tasks
        .where((task) => task.id == conflict.entityId)
        .firstOrNull;
    final repo = ref.read(taskRepositoryProvider);
    String destination(Object? id) => id is String && id.isNotEmpty
        ? repo.findProjectFolder(id)?.name ?? '未知文件夹'
        : '根目录';
    var localTitle = '本地：${local?.title ?? '任务已不存在'}';
    if (isProject) {
      final project = ref
          .read(taskControllerProvider)
          .project(conflict.entityId);
      localTitle = '本地：${project.name} · ${destination(project.folderId)}';
    } else if (conflict.entityType == 'projectFolder') {
      final folder = repo.findProjectFolder(conflict.entityId);
      localTitle = '本地：文件夹 · ${folder?.name ?? '已删除'}';
    } else if (isOrganizer) {
      localTitle = '本地：$organizerLabel';
    }
    String serverTitle = '已删除或不可用';
    try {
      final server = jsonDecode(conflict.serverJson);
      if (server is Map && (server['title'] ?? server['name']) is String) {
        serverTitle = (server['title'] ?? server['name']) as String;
        if (isProject && server.containsKey('folderId')) {
          serverTitle += ' · ${destination(server['folderId'])}';
        }
      } else if (server is Map && server['data'] is Map) {
        final data = server['data'] as Map;
        if (data['deleted'] == true) {
          serverTitle = '已删除';
        } else if (data['name'] is String) {
          serverTitle = data['name'] as String;
        } else if (data['items'] is List) {
          serverTitle = '${(data['items'] as List).length} 项安排';
        } else if (data['columns'] is List) {
          serverTitle = '${(data['columns'] as List).length} 个看板列';
        }
      }
    } on FormatException {
      // Keep the fallback label when the preserved server payload is malformed.
    }
    if (!mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('处理同步冲突'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(localTitle),
            const SizedBox(height: QhSpacing.xs),
            Text('服务端：$serverTitle'),
            const SizedBox(height: QhSpacing.sm),
            Text(
              isProject
                  ? '选择服务端会替换本地清单和归属，保留本地会重新推送当前修改。'
                  : isOrganizer
                  ? '选择服务端会替换本地$organizerLabel；保留本地会基于服务端版本重新排队推送。'
                  : '选择服务端会替换本地任务；保留本地会基于服务端版本重新排队推送。',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('server'),
            child: const Text('采用服务端'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('local'),
            child: const Text('保留本地'),
          ),
        ],
      ),
    );
    if (choice == 'server') {
      await ref
          .read(syncControllerProvider.notifier)
          .resolveConflictWithServer(conflict.id);
    } else if (choice == 'local') {
      await ref
          .read(syncControllerProvider.notifier)
          .resolveConflictKeepingLocal(conflict.id);
    }
  }

  Widget _buildSession(
    BuildContext context,
    SyncViewState sync,
    QhPalette palette,
  ) {
    final state = sync.syncState;
    final destination = ref.watch(syncDestinationProvider);
    final active =
        destination.lease.channel == 'http' && destination.phase == 'active';
    final lastSync = state.lastSyncAt?.toLocal();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _InfoCard(
          icon: Symbols.cloud_done_rounded,
          title: sync.email,
          message:
              '${sync.serverUrl}\n工作区 ${sync.workspaceId} · revision ${state.lastRevision}',
          color: palette.green,
        ),
        const SizedBox(height: QhSpacing.md),
        Text(
          lastSync == null
              ? '本机还没有完成过同步'
              : '上次同步：${lastSync.year}年${lastSync.month}月${lastSync.day}日 '
                    '${lastSync.hour.toString().padLeft(2, '0')}:'
                    '${lastSync.minute.toString().padLeft(2, '0')}',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
        ),
        const SizedBox(height: QhSpacing.md),
        FilledButton.icon(
          onPressed: sync.syncing
              ? null
              : () {
                  final controller = ref.read(syncControllerProvider.notifier);
                  if (active) {
                    controller.syncNow();
                  } else {
                    controller.selectHttp(
                      (plan) async =>
                          mounted &&
                          await reviewHttpChanges(
                            context,
                            plan,
                            sync.serverUrl,
                            sync.email,
                          ),
                    );
                  }
                },
          icon: sync.syncing
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Symbols.sync_rounded, size: 19),
          label: Text(
            sync.syncing
                ? '正在同步…'
                : active
                ? '立即同步'
                : '切换到清辉服务器',
          ),
        ),
        const SizedBox(height: QhSpacing.xs),
        OutlinedButton(
          onPressed: () => ref.read(syncControllerProvider.notifier).signOut(),
          child: const Text('退出当前会话'),
        ),
      ],
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({
    required this.icon,
    required this.message,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String message;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(QhSpacing.sm),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(QhRadii.md),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: QhSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.message,
    this.color,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final accent = color ?? palette.primary;
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(QhRadii.lg),
      child: Padding(
        padding: const EdgeInsets.all(QhSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: accent),
            const SizedBox(width: QhSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 3),
                  Text(
                    message,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: palette.mutedStrong,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

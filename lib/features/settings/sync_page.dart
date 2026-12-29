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
import 'navigation_sync_card.dart';
import '../matrix/matrix_sync_card.dart';
import '../../application/sync_controller.dart';
import '../../application/s3_controller.dart';
import '../../application/task_controller.dart';
import '../../domain/models/sync_state.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import 'history_storage_page.dart';
import 'nickname_sync_row.dart';
import '../../application/sync_overview.dart';
import '../../application/subscription_session.dart';
import '../../data/sync/qinghui_sync_client.dart';
import '../../design/qh_components.dart';

class SyncPage extends ConsumerStatefulWidget {
  const SyncPage({
    super.key,
    this.accountOnly = false,
    this.subscriptionOnly = false,
  });

  final bool accountOnly, subscriptionOnly;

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

  bool _connecting = false;
  String _connectionError = '';
  Future<void> _authenticate({required bool register}) async {
    FocusScope.of(context).unfocus();
    if (_connecting) return;
    try {
      QinghuiSyncClient.normalizeServerUrl(_serverController.text);
    } on SyncApiException {
      setState(() => _connectionError = '请使用 https:// 开头的有效地址');
      return;
    }
    setState(() {
      _connectionError = '';
      _connecting = true;
    });
    try {
      if (widget.subscriptionOnly) {
        await ref
            .read(subscriptionLoginProvider.notifier)
            .login(
              address: _serverController.text,
              email: _emailController.text,
              password: _passwordController.text,
              current: () => mounted && ModalRoute.isCurrentOf(context) == true,
            );
        if (mounted && ref.read(subscriptionLoginProvider) != null) {
          Navigator.pop(context);
        }
        return;
      }
      await ref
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
    } on SyncApiException catch (e) {
      if (mounted) setState(() => _connectionError = e.message);
    } catch (_) {
      if (mounted) setState(() => _connectionError = '连接失败，请重试');
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  bool _opening = false;
  Future<void> _open(String route) async {
    if (_opening) return;
    _opening = true;
    try {
      await context.push(route);
    } finally {
      _opening = false;
    }
  }

  void _history() => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const HistoryStoragePage()));
  @override
  Widget build(BuildContext context) {
    final sync = ref.watch(syncControllerProvider);
    final palette = QhPalette.of(context);
    if (widget.subscriptionOnly) {
      return Scaffold(
        appBar: AppBar(title: const Text('登录日历订阅')),
        body: ListView(
          padding: const EdgeInsets.all(QhSpacing.md),
          children: [_buildLogin(context, sync, palette)],
        ),
      );
    }
    if (widget.accountOnly) {
      return Scaffold(
        appBar: AppBar(title: const Text('清辉服务器')),
        body: ListView(
          padding: const EdgeInsets.all(QhSpacing.md),
          children: [
            if (!sync.authenticated)
              _buildLogin(context, sync, palette)
            else
              _buildSession(context, sync, palette),
            if (sync.error.isNotEmpty || sync.message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: QhSpacing.sm),
                child: _FeedbackBanner(
                  icon: sync.error.isEmpty
                      ? Symbols.sync_rounded
                      : Symbols.error_rounded,
                  message: sync.error.isEmpty ? sync.message : sync.error,
                  color: sync.error.isEmpty ? palette.green : palette.highRed,
                  background: sync.error.isEmpty
                      ? palette.greenSoft
                      : palette.redSoft,
                ),
              ),
          ],
        ),
      );
    }
    final view = ref.watch(syncOverviewProvider),
        dav = ref.watch(webDavControllerProvider),
        s3 = ref.watch(s3ControllerProvider);
    final profile = ref.watch(profileStatusProvider);
    final file = view.channel == 'webdav'
        ? dav
        : view.channel == 's3'
        ? s3
        : null;
    String route(String id) => id == 'http' ? '/account' : '/sync/$id';
    Widget channel(String id, IconData icon, String name, bool saved) {
      final current = view.channel == id;
      final value = current
          ? (view.active ? '使用中' : view.status)
          : saved
          ? '已保存'
          : '';
      final large =
          MediaQuery.textScalerOf(context).scale(QhType.bodyLargeSize) >
              QhType.bodyLargeSize * 1.35 ||
          MediaQuery.sizeOf(context).width < 350;
      final status = Text(
        value,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: current && view.active
              ? palette.primaryPressed
              : palette.mutedStrong,
        ),
      );
      final arrow = Icon(
        Symbols.chevron_right_rounded,
        color: palette.mutedStrong,
      );
      if (large) {
        return ListTile(
          leading: Icon(icon),
          title: Text(name),
          subtitle: value.isEmpty ? null : status,
          trailing: arrow,
          onTap: () => _open(route(id)),
        );
      }
      return QhSettingsActionRow(
        icon: icon,
        title: name,
        onTap: () => _open(route(id)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (current && view.active)
              Icon(
                Symbols.check_rounded,
                color: palette.primaryPressed,
                size: QhSpacing.md,
              ),
            if (value.isNotEmpty) ...[
              const SizedBox(width: QhSpacing.xxs),
              status,
              const SizedBox(width: QhSpacing.xxs),
            ],
            arrow,
          ],
        ),
      );
    }

    void primary() {
      if (!view.active || view.conflicts > 0) {
        _open(route(view.channel));
        return;
      }
      ref.read(syncControllerProvider.notifier).pullToRefresh();
    }

    return Scaffold(
      appBar: AppBar(title: const Text('同步与备份')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.md,
          0,
          QhSpacing.md,
          QhSpacing.xxl,
        ),
        children: [
          const QhSettingsSectionTitle('同步方式'),
          Card(
            clipBehavior: Clip.antiAlias,
            semanticContainer: false,
            child: QhSettingsActionGroup(
              children: [
                channel(
                  'http',
                  Symbols.dns_rounded,
                  '清辉服务器',
                  sync.authenticated,
                ),
                channel(
                  'webdav',
                  Symbols.folder_shared_rounded,
                  'WebDAV',
                  dav.config != null,
                ),
                channel(
                  's3',
                  Symbols.storage_rounded,
                  'S3 兼容存储',
                  s3.config != null,
                ),
                if (syncNames.containsKey(view.channel))
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: QhSpacing.md,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          !view.active || view.failed || view.conflicts > 0
                              ? view.status
                              : view.last.isEmpty
                              ? '尚未同步'
                              : '上次同步 ${view.last}',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: palette.mutedStrong),
                        ),
                        TextButton.icon(
                          onPressed: view.busy ? null : primary,
                          icon: const Icon(Symbols.sync_rounded),
                          label: Text(
                            view.busy
                                ? '同步中…'
                                : !view.active
                                ? '核对连接'
                                : view.conflicts > 0
                                ? '查看详情'
                                : view.failed
                                ? '重试同步'
                                : '立即同步',
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (view.active) ...[
            const QhSettingsSectionTitle('同步设置'),
            Card(
              semanticContainer: false,
              child: QhSettingsActionGroup(
                children: [
                  QhSettingsActionRow(
                    icon: Symbols.tune_rounded,
                    title: '同步内容',
                    value: profile.conflict != null
                        ? '昵称待核对'
                        : profile.failed
                        ? '昵称同步失败'
                        : profile.pending
                        ? '昵称待同步'
                        : '',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const _SyncContentPage(),
                      ),
                    ),
                  ),
                  if (file != null)
                    QhSwitchTile(
                      title: const Text('前台自动同步'),
                      value: file.automatic,
                      subtitle: file.last == null
                          ? const Text('完成首次同步后可开启')
                          : null,
                      onChanged: file.busy || file.last == null
                          ? null
                          : (v) {
                              if (view.channel == 'webdav') {
                                ref
                                    .read(webDavControllerProvider.notifier)
                                    .automatic(v);
                              } else {
                                ref
                                    .read(s3ControllerProvider.notifier)
                                    .automatic(v);
                              }
                            },
                    ),
                ],
              ),
            ),
          ],
          if (view.active && view.failed)
            ListTile(
              title: Text(
                file?.transferMessage ?? sync.error,
                style: TextStyle(color: palette.highRed),
              ),
              onTap: () => _open(route(view.channel)),
            ),
          if (dav.conflicts.isNotEmpty || s3.conflicts.isNotEmpty)
            Card(
              child: QhSettingsActionGroup(
                children: [
                  if (dav.conflicts.isNotEmpty)
                    QhSettingsActionRow(
                      icon: Symbols.warning_rounded,
                      title: 'WebDAV 冲突',
                      value: '${dav.conflicts.length}',
                      onTap: () => _open('/sync/webdav'),
                    ),
                  if (s3.conflicts.isNotEmpty)
                    QhSettingsActionRow(
                      icon: Symbols.warning_rounded,
                      title: 'S3 冲突',
                      value: '${s3.conflicts.length}',
                      onTap: () => _open('/sync/s3'),
                    ),
                ],
              ),
            ),
          if (sync.conflicts.isNotEmpty) ...[
            const SizedBox(height: QhSpacing.lg),
            Text('待处理冲突', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: QhSpacing.xs),
            for (final conflict in sync.conflicts)
              Card(
                margin: const EdgeInsets.only(bottom: QhSpacing.xs),
                child: ListTile(
                  leading: Icon(Symbols.warning_rounded, color: palette.amber),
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
          ],
          const MatrixSyncCard(),
          const QhSettingsSectionTitle('数据管理'),
          Card(
            semanticContainer: false,
            child: QhSettingsActionGroup(
              children: [
                QhSettingsActionRow(
                  icon: Symbols.backup_rounded,
                  title: '个人备份',
                  onTap: () => _open('/backup'),
                ),
                QhSettingsActionRow(
                  icon: Symbols.history_rounded,
                  title: '历史记录与存储',
                  onTap: _history,
                ),
              ],
            ),
          ),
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
        if (_connectionError.isNotEmpty)
          Text(_connectionError, style: TextStyle(color: palette.highRed)),
        FilledButton(
          key: const ValueKey('sync-login'),
          onPressed: _connecting ? null : () => _authenticate(register: false),
          child: Text(_connecting ? '正在连接…' : '登录'),
        ),
        if (!widget.subscriptionOnly)
          TextButton(
            onPressed: _connecting ? null : () => _authenticate(register: true),
            child: const Text('注册首个账号'),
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
          message: sync.serverUrl,
          color: palette.green,
        ),
        ExpansionTile(
          title: const Text('连接详情'),
          children: [
            ListTile(
              title: const Text('工作区'),
              subtitle: Text(sync.workspaceId),
            ),
            ListTile(
              title: const Text('数据版本'),
              trailing: Text('${state.lastRevision}'),
            ),
          ],
        ),
        if (lastSync != null)
          Text(
            '上次同步：${lastSync.year}年${lastSync.month}月${lastSync.day}日 '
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

class _SyncContentPage extends ConsumerWidget {
  const _SyncContentPage();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = ref.watch(syncDestinationProvider);
    final sync = ref.watch(syncControllerProvider);
    final dav = ref.watch(webDavControllerProvider);
    final s3 = ref.watch(s3ControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('同步内容')),
      body: ListView(
        padding: const EdgeInsets.all(QhSpacing.md),
        children: [
          if (target.phase != 'active')
            const Text('同步已暂停')
          else ...[
            NicknameSyncRow(
              key: ValueKey(target.lease),
              target: switch (target.lease.channel) {
                's3' => 'S3 · ${s3.config?.bucket ?? ''}',
                'webdav' =>
                  'WebDAV · ${dav.config?.base.host ?? ''}${dav.config?.directory ?? ''}',
                _ =>
                  '清辉服务器 · ${Uri.tryParse(sync.serverUrl)?.host ?? ''} · ${sync.email}',
              },
            ),
            const NavigationSyncCard(),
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
          ],
        ],
      ),
    );
  }
}

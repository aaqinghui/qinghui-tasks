// Lists workspace-owned calendar feeds before any add form.
// Only an authenticated session may change the server. After restart, the
// bound local cache stays readable without persisting an HTTP token.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:go_router/go_router.dart';

import '../../application/external_calendar_controller.dart';
import '../../application/sync_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/external_event.dart';

class ExternalCalendarsPage extends ConsumerStatefulWidget {
  const ExternalCalendarsPage({super.key});

  @override
  ConsumerState<ExternalCalendarsPage> createState() =>
      _ExternalCalendarsPageState();
}

class _ExternalCalendarsPageState extends ConsumerState<ExternalCalendarsPage> {
  bool _working = false;

  Future<void> _add() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      // Drag dismissal bypasses PopScope and could hide a pending creation.
      enableDrag: false,
      builder: (_) => const _AddSubscription(),
    );
    if (mounted && added == true) _feedback('已添加');
  }

  void _feedback(String success) {
    final error = ref.read(externalEventsProvider).error;
    showQhMessage(
      ScaffoldMessenger.of(context),
      error.isEmpty ? '$success，已更新订阅列表' : '$success，但刷新失败，请重试刷新',
    );
  }

  Future<void> _change(
    ExternalCalendarSubscription subscription, {
    bool? enabled,
  }) async {
    if (_working) return;
    final session = ref.read(syncControllerProvider);
    if (enabled == null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('删除外部日历'),
          content: Text('将删除“${subscription.name}”及其服务端只读缓存。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('删除'),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted || _working) return;
    }
    // Confirmation may outlive a session. Never apply an old ID to a new account.
    if (!session.authenticated ||
        !_sameSession(session, ref.read(syncControllerProvider))) {
      return;
    }
    setState(() => _working = true);
    try {
      final controller = ref.read(externalEventsProvider.notifier);
      if (enabled == null) {
        await controller.deleteSubscription(subscription.id);
      } else {
        await controller.setEnabled(subscription.id, enabled);
      }
      if (mounted && _sameSession(session, ref.read(syncControllerProvider))) {
        _feedback(enabled == null ? '已删除' : '已更新');
      }
    } on Exception {
      if (mounted && _sameSession(session, ref.read(syncControllerProvider))) {
        showQhMessage(ScaffoldMessenger.of(context), '日历操作失败，请稍后重试');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = ref.watch(syncControllerProvider);
    final external = ref.watch(externalEventsProvider);
    final palette = QhPalette.of(context);
    final online = sync.authenticated;
    // Tokens are deliberately process-only. The local database is bound to
    // one workspace. Never offer management controls for an offline snapshot.
    final bound =
        sync.syncState.workspaceId.isNotEmpty &&
        sync.syncState.serverUrl.isNotEmpty &&
        sync.serverUrl == sync.syncState.serverUrl &&
        sync.email.isNotEmpty;
    final canRead = online || bound;
    final busy = _working || external.loading;
    final subscriptions = canRead
        ? external.subscriptions
        : const <ExternalCalendarSubscription>[];
    final ids = {for (final item in subscriptions) item.id};
    // A legacy event cache may have no matching subscription record. Surface
    // the origin as a label only, never as a resource that can be deleted.
    final unmatched = {
      if (canRead)
        for (final event in external.events)
          if (!ids.contains(event.subscriptionId) &&
              event.calendarName.trim().isNotEmpty)
            event.calendarName,
    };
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('外部日历订阅'),
        actions: [
          if (online) ...[
            IconButton(
              tooltip: '刷新外部日历',
              onPressed: busy
                  ? null
                  : () => ref.read(externalEventsProvider.notifier).refresh(),
              icon: const Icon(Symbols.refresh_rounded),
            ),
            IconButton(
              tooltip: '添加订阅',
              onPressed: busy ? null : _add,
              icon: const Icon(Symbols.add_rounded),
            ),
          ],
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(QhSpacing.md),
          children: [
            if (busy) const LinearProgressIndicator(),
            if (!online)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  bound && (subscriptions.isNotEmpty || unmatched.isNotEmpty)
                      ? '正在查看本机只读缓存'
                      : '登录后查看和管理订阅',
                ),
                subtitle: const Text('登录同步账号后可刷新、添加和管理外部日历。'),
                trailing: TextButton(
                  onPressed: () => context.push('/account'),
                  child: const Text('去登录'),
                ),
              ),
            if (online && external.error.isNotEmpty)
              Text(external.error, style: TextStyle(color: palette.highRed)),
            if (subscriptions.isNotEmpty) ...[
              Text('已订阅日历', style: Theme.of(context).textTheme.titleLarge),
              for (final item in subscriptions)
                Card(
                  key: ValueKey('subscription-${item.id}'),
                  margin: const EdgeInsets.only(top: QhSpacing.sm),
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(
                          Symbols.calendar_month_rounded,
                          color: colorFromHex(item.color),
                        ),
                        title: Text(item.name),
                        subtitle: Text(
                          '${item.kind == 'caldav' ? 'CalDAV' : 'ICS / WebCal'} · ${item.enabled ? '只读' : '已停用'}',
                        ),
                        trailing: online
                            ? Switch(
                                value: item.enabled,
                                onChanged: busy
                                    ? null
                                    : (enabled) =>
                                          _change(item, enabled: enabled),
                              )
                            : null,
                      ),
                      if (item.syncFailed)
                        ListTile(
                          title: Text(
                            '服务器未能同步此订阅，请检查地址或授权',
                            style: TextStyle(color: palette.highRed),
                          ),
                        ),
                      for (final calendar in item.calendars)
                        ListTile(
                          dense: true,
                          title: Text(calendar.name),
                          trailing: Text(
                            item.enabled && calendar.enabled ? '只读' : '已隐藏',
                          ),
                        ),
                      if (online)
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: IconButton(
                            tooltip: '删除日历',
                            onPressed: busy ? null : () => _change(item),
                            icon: const Icon(Symbols.delete_rounded),
                          ),
                        ),
                    ],
                  ),
                ),
            ] else if (online &&
                !busy &&
                external.error.isEmpty &&
                external.subscriptionsLoaded &&
                unmatched.isEmpty)
              QhEmptyState(
                icon: Symbols.calendar_add_on_rounded,
                title: '还没有订阅日历',
                message: '支持 ICS、WebCal 和 CalDAV。',
                action: FilledButton(
                  onPressed: _add,
                  child: const Text('添加订阅'),
                ),
              ),
            if (unmatched.isNotEmpty) ...[
              const SizedBox(height: QhSpacing.md),
              Text(
                '仅在日程缓存中找到的来源',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final name in unmatched)
                ListTile(
                  title: Text(name),
                  subtitle: const Text('未匹配到订阅，刷新后再查看'),
                ),
            ],
            if (canRead && external.loadedAt != null)
              Padding(
                padding: const EdgeInsets.only(top: QhSpacing.md),
                child: Text('已缓存 ${external.events.length} 条只读日程'),
              ),
          ],
        ),
      ),
    );
  }
}

bool _sameSession(SyncViewState a, SyncViewState b) =>
    a.token == b.token &&
    a.workspaceId == b.workspaceId &&
    a.serverUrl == b.serverUrl &&
    a.email == b.email;

class _AddSubscription extends ConsumerStatefulWidget {
  const _AddSubscription();
  @override
  ConsumerState<_AddSubscription> createState() => _AddSubscriptionState();
}

class _AddSubscriptionState extends ConsumerState<_AddSubscription> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  String _kind = 'ics';
  bool _working = false;
  String _message = '';
  bool _error = false;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  late final SyncViewState _session;

  @override
  void initState() {
    super.initState();
    _session = ref.read(syncControllerProvider);
  }

  Future<void> _create() async {
    if (_working || !_sameSession(_session, ref.read(syncControllerProvider))) {
      return;
    }
    if (_name.text.trim().isEmpty || _url.text.trim().isEmpty) {
      setState(() {
        _error = true;
        _message = '请填写日历名称和地址';
      });
      return;
    }
    setState(() {
      _working = true;
      _message = '';
    });
    try {
      await ref
          .read(externalEventsProvider.notifier)
          .addSubscription(
            kind: _kind,
            name: _name.text,
            url: _url.text,
            username: _kind == 'caldav' ? _username.text : '',
            password: _kind == 'caldav' ? _password.text : '',
          );
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      Navigator.of(
        context,
      ).pop(_sameSession(_session, ref.read(syncControllerProvider)));
    } on Exception {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = true;
        _message = '添加失败，请检查日历地址、账号和网络';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    if (!_sameSession(_session, ref.watch(syncControllerProvider))) {
      return SafeArea(
        child: TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('登录已变更，请重新添加'),
        ),
      );
    }
    return PopScope<bool>(
      canPop: !_working,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            QhSpacing.md,
            QhSpacing.md,
            QhSpacing.md,
            MediaQuery.viewInsetsOf(context).bottom + QhSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('添加只读日历', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: QhSpacing.xs),
              Text(
                '支持 ICS/WebCal 与 CalDAV。外部事件不会进入任务表、完成统计或任务同步。',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
              ),
              const SizedBox(height: QhSpacing.md),
              Wrap(
                spacing: QhSpacing.xs,
                children: [
                  ChoiceChip(
                    label: const Text('ICS / WebCal'),
                    selected: _kind == 'ics',
                    onSelected: (_) => setState(() => _kind = 'ics'),
                  ),
                  ChoiceChip(
                    label: const Text('CalDAV'),
                    selected: _kind == 'caldav',
                    onSelected: (_) => setState(() => _kind = 'caldav'),
                  ),
                ],
              ),
              const SizedBox(height: QhSpacing.sm),
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: '日历名称'),
              ),
              const SizedBox(height: QhSpacing.sm),
              TextField(
                controller: _url,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: '地址',
                  hintText: _kind == 'ics'
                      ? 'https://example.com/calendar.ics'
                      : 'https://dav.example.com',
                ),
              ),
              if (_kind == 'caldav') ...[
                const SizedBox(height: QhSpacing.sm),
                TextField(
                  controller: _username,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: '用户名'),
                ),
                const SizedBox(height: QhSpacing.sm),
                TextField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: '应用专用密码'),
                ),
              ],
              const SizedBox(height: QhSpacing.md),
              FilledButton.icon(
                onPressed: _working ? null : _create,
                icon: _working
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Symbols.add_rounded, size: 19),
                label: const Text('添加并刷新'),
              ),
              if (_message.isNotEmpty) ...[
                const SizedBox(height: QhSpacing.sm),
                Text(
                  _message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: _error ? palette.highRed : palette.green,
                  ),
                ),
              ],

              TextButton(
                onPressed: _working ? null : () => Navigator.pop(context),
                child: const Text('取消'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

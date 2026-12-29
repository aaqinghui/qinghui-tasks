// Lists workspace-owned calendar feeds before any add form.
// Only an authenticated session may change the server. After restart, the
// bound local cache is scoped to the selected subscription identity.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:go_router/go_router.dart';

import 'calendar_sources.dart';
import '../../application/external_calendar_controller.dart';
import '../../application/sync_controller.dart';
import '../../application/subscription_session.dart';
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

  Future<void> _remote(
    Future<void> Function(ExternalEventsController) action,
  ) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await action(ref.read(externalEventsProvider.notifier));
      if (mounted) _feedback('已更新');
    } on Exception {
      if (mounted) {
        showQhMessage(ScaffoldMessenger.of(context), '来源未能更新，保留上次读取的日程');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _add([String kind = 'ics']) async {
    await ref.read(subscriptionLoginProvider.notifier).ready;
    if (!mounted) return;
    if (!ref.read(subscriptionAccessProvider).authenticated) {
      final login = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(kind == 'caldav' ? '添加 CalDAV' : '添加 URL 订阅'),
          content: const Text('在线订阅由清辉同步服务器读取和更新日程。登录后可继续添加。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('去登录'),
            ),
          ],
        ),
      );
      if (!mounted || login != true) return;
      await context.push('/account/subscription');
      if (!mounted || !ref.read(subscriptionAccessProvider).authenticated) {
        return;
      }
    }
    final added = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      // Drag dismissal bypasses PopScope and could hide a pending creation.
      enableDrag: false,
      builder: (_) => _AddSubscription(kind),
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
    final session = ref.read(subscriptionAccessProvider);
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
        !_sameSession(session, ref.read(subscriptionAccessProvider))) {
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
      if (mounted &&
          _sameSession(session, ref.read(subscriptionAccessProvider))) {
        _feedback(enabled == null ? '已删除' : '已更新');
      }
    } on Exception {
      if (mounted &&
          _sameSession(session, ref.read(subscriptionAccessProvider))) {
        showQhMessage(ScaffoldMessenger.of(context), '日历操作失败，请稍后重试');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = ref.watch(subscriptionAccessProvider);
    final external = ref.watch(externalEventsProvider);
    final palette = QhPalette.of(context);
    final online = sync.authenticated;
    // The local subscription cache is bound to
    // one workspace. Never offer management controls for an offline snapshot.
    final canRead = external.cacheReadable;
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
        title: const Text('日历'),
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
            const CalendarSources(),
            if (busy) const LinearProgressIndicator(),
            if (ref.watch(subscriptionLoginProvider) != null)
              ListTile(
                title: Text(sync.email),
                trailing: TextButton(
                  onPressed: busy
                      ? null
                      : () => ref
                            .read(subscriptionLoginProvider.notifier)
                            .disconnect(),
                  child: const Text('退出订阅账号'),
                ),
              ),
            QhSectionCard(
              margin: EdgeInsets.zero,
              children: [
                ListTile(
                  title: const Text('URL 订阅'),
                  leading: const Icon(Symbols.link_rounded),
                  trailing: const Icon(Symbols.chevron_right_rounded),
                  onTap: busy ? null : () => _add('ics'),
                ),
                ListTile(
                  title: const Text('CalDAV'),
                  leading: const Icon(Symbols.cloud_rounded),
                  trailing: const Icon(Symbols.chevron_right_rounded),
                  onTap: busy ? null : () => _add('caldav'),
                ),
              ],
            ),
            if (!online &&
                canRead &&
                (subscriptions.isNotEmpty || unmatched.isNotEmpty))
              const ListTile(title: Text('正在查看本机只读缓存')),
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
                            ? QhSwitch(
                                value: item.enabled,
                                semanticLabel: '启用${item.name}',
                                onChanged: busy
                                    ? null
                                    : (enabled) =>
                                          _change(item, enabled: enabled),
                              )
                            : null,
                      ),
                      if (online || item.lastSyncedAt != null)
                        ListTile(
                          dense: true,
                          title: Text(
                            item.lastSyncedAt == null
                                ? '尚未成功获取来源'
                                : '来源更新于 ${item.lastSyncedAt!.toLocal().toString().substring(0, 16)}',
                          ),
                          trailing: online
                              ? IconButton(
                                  tooltip: '刷新此来源',
                                  icon: const Icon(Symbols.refresh_rounded),
                                  onPressed: busy || !item.enabled
                                      ? null
                                      : () => _remote(
                                          (ctl) => ctl.refreshSource(item.id),
                                        ),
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
                          trailing: online
                              ? Switch.adaptive(
                                  value: calendar.enabled,
                                  onChanged: busy || !item.enabled
                                      ? null
                                      : (enabled) => _remote(
                                          (ctl) => ctl.setCalendarVisible(
                                            item.id,
                                            calendar.id,
                                            enabled,
                                          ),
                                        ),
                                )
                              : Text(
                                  item.enabled && calendar.enabled
                                      ? '只读'
                                      : '已隐藏',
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
            ],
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
  const _AddSubscription(this.kind);
  final String kind;
  @override
  ConsumerState<_AddSubscription> createState() => _AddSubscriptionState();
}

class _AddSubscriptionState extends ConsumerState<_AddSubscription> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  late String _kind = widget.kind;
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
    _session = ref.read(subscriptionAccessProvider);
  }

  Future<void> _create() async {
    if (_working ||
        !_sameSession(_session, ref.read(subscriptionAccessProvider))) {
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
      ).pop(_sameSession(_session, ref.read(subscriptionAccessProvider)));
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
    if (!_sameSession(_session, ref.watch(subscriptionAccessProvider))) {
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

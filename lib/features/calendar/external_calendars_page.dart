import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/external_calendar_controller.dart';
import '../../application/sync_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';

class ExternalCalendarsPage extends ConsumerStatefulWidget {
  const ExternalCalendarsPage({super.key});

  @override
  ConsumerState<ExternalCalendarsPage> createState() =>
      _ExternalCalendarsPageState();
}

class _ExternalCalendarsPageState extends ConsumerState<ExternalCalendarsPage> {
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

  Future<void> _create() async {
    if (_working) return;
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
      _error = false;
    });
    try {
      await ref
          .read(externalEventsProvider.notifier)
          .addSubscription(
            kind: _kind,
            name: _name.text,
            url: _url.text,
            username: _username.text,
            password: _password.text,
          );
      if (!mounted) return;
      setState(() {
        _working = false;
        _message = '已添加并刷新日历';
        _name.clear();
        _url.clear();
        _username.clear();
        _password.clear();
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = true;
        _message = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = ref.watch(syncControllerProvider);
    final external = ref.watch(externalEventsProvider);
    final palette = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('外部日历'),
        actions: [
          if (sync.authenticated)
            IconButton(
              tooltip: '刷新外部日历',
              onPressed: external.loading
                  ? null
                  : () => ref.read(externalEventsProvider.notifier).refresh(),
              icon: const Icon(Symbols.refresh_rounded),
            ),
        ],
      ),
      body: !sync.authenticated
          ? QhEmptyState(
              icon: Symbols.calendar_add_on_rounded,
              title: '需要同步会话',
              message: '登录你的清辉服务端后才能添加外部日历。凭据由服务端加密保存，Flutter 不把日历密码写入本机数据库。',
              action: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('返回日历'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                QhSpacing.xs,
                QhSpacing.md,
                QhSpacing.xxl,
              ),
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
                if (external.error.isNotEmpty) ...[
                  const SizedBox(height: QhSpacing.md),
                  Text(
                    external.error,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.highRed),
                  ),
                ],
                const SizedBox(height: QhSpacing.lg),
                Text(
                  external.loadedAt == null
                      ? '尚未读取外部日程'
                      : '已读取 ${external.events.length} 条只读日程 · '
                            '${external.loadedAt!.hour.toString().padLeft(2, '0')}:'
                            '${external.loadedAt!.minute.toString().padLeft(2, '0')}',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
                ),
              ],
            ),
    );
  }
}

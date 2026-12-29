import '../../design/main_drawer.dart';
import 'dart:io';

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/navigation_controller.dart';
import '../../application/sync_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';

class SettingsHomePage extends ConsumerStatefulWidget {
  const SettingsHomePage({super.key, this.standalone = false});

  final bool standalone;

  @override
  ConsumerState<SettingsHomePage> createState() => _SettingsHomePageState();
}

class _SettingsHomePageState extends ConsumerState<SettingsHomePage> {
  final _focusNodes = <String, FocusNode>{};

  FocusNode _focusFor(String id) {
    return _focusNodes.putIfAbsent(id, FocusNode.new);
  }

  @override
  void dispose() {
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  bool _opening = false;

  Future<void> _pushAndRestoreFocus(String id, String location) async {
    // The root remains mounted during a push and may receive another tap.
    if (_opening) return;
    _opening = true;
    try {
      await context.push(location);
      // Hiding the originating tab resets its root while the child covers us.
      // Dismiss this temporary page only after that child has returned.
      if (mounted &&
          widget.standalone &&
          !ref.read(profileRootProvider).settingsMode) {
        context.pop();
      }
    } finally {
      _opening = false;
      _restoreFocus(id);
    }
  }

  void _restoreFocus(String id) {
    if (!mounted) return;
    final node = _focusFor(id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && node.context != null) node.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final sync = ref.watch(syncControllerProvider);
    final palette = QhPalette.of(context);
    final account = sync.email.trim();
    final workspace = sync.authenticated ? sync.workspaceId.trim() : '';
    final title = widget.standalone ? '设置' : '我的';
    final order = QhAppearanceScope.orderOf(context, 'settings');
    final preferenceItems = <_SettingsShortcut>[
      _SettingsShortcut(
        id: 'appearance',
        icon: Symbols.palette_rounded,
        label: '外观',
        focusNode: _focusFor('appearance'),
        onTap: () => _pushAndRestoreFocus('appearance', '/appearance'),
      ),
      _SettingsShortcut(
        id: 'tabs',
        icon: Symbols.list_rounded,
        label: '底栏页面',
        focusNode: _focusFor('tabs'),
        onTap: () => _pushAndRestoreFocus('tabs', '/settings/tabs'),
      ),
      _SettingsShortcut(
        id: 'calendar',
        icon: Symbols.calendar_month_rounded,
        label: '月视图显示',
        focusNode: _focusFor('calendar'),
        onTap: () => _pushAndRestoreFocus('calendar', '/settings/calendar'),
      ),
      _SettingsShortcut(
        id: 'completed',
        icon: Symbols.task_alt_rounded,
        label: '已完成任务',
        focusNode: _focusFor('completed'),
        onTap: () => _pushAndRestoreFocus('completed', '/settings/completed'),
      ),
      _SettingsShortcut(
        id: 'trash',
        icon: Symbols.delete_outline_rounded,
        label: '最近删除',
        focusNode: _focusFor('trash'),
        onTap: () =>
            _pushAndRestoreFocus('trash', '/settings/recently-deleted'),
      ),
      if (!Platform.isIOS)
        _SettingsShortcut(
          id: 'widgets',
          icon: Symbols.widgets_rounded,
          label: '桌面小组件',
          focusNode: _focusFor('widgets'),
          onTap: () => _pushAndRestoreFocus('widgets', '/settings/widgets'),
        ),
    ];
    final dataItems = <_SettingsShortcut>[
      _SettingsShortcut(
        id: 'sync',
        icon: Symbols.cloud_sync_rounded,
        label: '同步与备份',
        focusNode: _focusFor('sync'),
        onTap: () => _pushAndRestoreFocus('sync', '/sync'),
      ),
      _SettingsShortcut(
        id: 'external',
        icon: Symbols.link_rounded,
        label: '关联与导入导出',
        focusNode: _focusFor('external'),
        onTap: () => _pushAndRestoreFocus('external', '/transfer'),
      ),
      _SettingsShortcut(
        id: 'about',
        icon: Symbols.info_rounded,
        label: '关于清辉清单',
        focusNode: _focusFor('about'),
        onTap: () async {
          await _showAbout(context);
          _restoreFocus('about');
        },
      ),
    ];

    final content = Column(
      children: [
        QhPageHeader(
          page: 'settings',
          title: title,
          leading: IconButton(
            tooltip: widget.standalone ? '返回' : '打开清单导航',
            onPressed: () {
              if (widget.standalone) {
                context.pop();
              } else {
                MainDrawerScope.show(context);
              }
            },
            icon: Icon(
              widget.standalone
                  ? Symbols.arrow_back_rounded
                  : Symbols.menu_rounded,
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              0,
              QhSpacing.md,
              112,
            ),
            children: [
              Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const ValueKey('settings-identity-row'),
                  focusNode: _focusFor('identity'),
                  borderRadius: BorderRadius.circular(QhRadii.md),
                  onTap: () => _pushAndRestoreFocus('identity', '/account'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: QhSpacing.xs,
                      vertical: QhSpacing.md,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: QhControl.minTouch,
                          height: QhControl.minTouch,
                          decoration: BoxDecoration(
                            color: palette.primarySoft,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Symbols.person_outline_rounded,
                            color: palette.primary,
                          ),
                        ),
                        const SizedBox(width: QhSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                account.isEmpty ? '本机工作区' : account,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              if (account.isNotEmpty && workspace.isNotEmpty)
                                Text(
                                  workspace,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(color: palette.mutedStrong),
                                ),
                            ],
                          ),
                        ),
                        Icon(
                          Symbols.chevron_right_rounded,
                          color: palette.mutedStrong,
                          semanticLabel: '账号设置',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              for (final slot in order) ...[
                if (slot == 'display') ...[
                  const QhSettingsSectionTitle('偏好设置'),
                  _SettingsShortcutGrid(items: preferenceItems),
                ],
                if (slot == 'account') ...[
                  const QhSettingsSectionTitle('账号与数据'),
                  _SettingsShortcutGrid(items: dataItems),
                ],
              ],
            ],
          ),
        ),
      ],
    );
    if (!widget.standalone) return content;
    return Scaffold(
      body: SafeArea(
        child: QhAppearancePage(page: 'settings', child: content),
      ),
    );
  }

  Future<void> _showAbout(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('关于清辉清单'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('版本 1.11.0'),
              SizedBox(height: QhSpacing.sm),
              Text(
                '本地优先的个人待办、日历与提醒应用。任务默认保存在本机 SQLite，'
                '无需账号即可离线使用；登录自托管服务端后可进行多设备同步与备份。',
              ),
              SizedBox(height: QhSpacing.xs),
              Text('账号令牌只保存在当前进程；助手 API Key 保存在系统安全存储，不会写入个人备份或日志。'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }
}

class _SettingsShortcut {
  const _SettingsShortcut({
    required this.id,
    required this.icon,
    required this.label,
    required this.focusNode,
    required this.onTap,
  });

  final String id;
  final IconData icon;
  final String label;
  final FocusNode focusNode;
  final VoidCallback onTap;
}

class _SettingsShortcutGrid extends StatelessWidget {
  const _SettingsShortcutGrid({required this.items});

  final List<_SettingsShortcut> items;

  @override
  Widget build(BuildContext context) {
    final columns = QhControl.settingsShortcutColumns.round();
    final palette = QhPalette.of(context);
    // Card consumes the appearance `card` radius from CardTheme; antiAlias
    // clips ripples and semanticContainer: false keeps per-row semantics.
    return Card(
      clipBehavior: Clip.antiAlias,
      semanticContainer: false,
      child: Padding(
        padding: const EdgeInsets.all(QhSpacing.xs),
        child: Column(
          children: [
            for (final line in _chunked(items, columns))
              Row(
                children: [
                  for (final item in line)
                    Expanded(
                      child: InkWell(
                        key: ValueKey('settings-shortcut-${item.id}'),
                        focusNode: item.focusNode,
                        borderRadius: BorderRadius.circular(QhRadii.sm),
                        onTap: item.onTap,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: QhControl.minTouch + 24,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: QhSpacing.xxs,
                              vertical: QhSpacing.sm,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(item.icon, size: 22, color: palette.ink),
                                const SizedBox(height: QhSpacing.xs),
                                Text(
                                  item.label,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.labelLarge,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  for (var index = line.length; index < columns; index++)
                    const Expanded(child: SizedBox()),
                ],
              ),
          ],
        ),
      ),
    );
  }

  List<List<_SettingsShortcut>> _chunked(
    List<_SettingsShortcut> values,
    int size,
  ) {
    final result = <List<_SettingsShortcut>>[];
    for (var index = 0; index < values.length; index += size) {
      result.add(
        values.sublist(
          index,
          index + size > values.length ? values.length : index + size,
        ),
      );
    }
    return result;
  }
}

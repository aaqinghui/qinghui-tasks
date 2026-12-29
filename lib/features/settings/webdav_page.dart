// Private DAV connection editor. Test and compare never activate a profile.
// The password lives only in the transient controller and secure storage.
// All writes are sent through the same foreground controller as task refresh.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'sync_comparison.dart';
import 'package:go_router/go_router.dart';
import '../../application/s3_controller.dart';
import '../../data/sync/s3_codec.dart';
import '../../data/sync/s3_merge.dart';
import '../../data/sync/s3_wire.dart';
import '../../data/sync/webdav_config.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/material.dart';
import '../../design/qh_components.dart';

class WebDavPage extends ConsumerStatefulWidget {
  const WebDavPage({super.key});
  @override
  ConsumerState<WebDavPage> createState() => _WebDavPageState();
}

class _WebDavPageState extends ConsumerState<WebDavPage> {
  final address = TextEditingController(text: WebDavProvider.nutstore.example);
  final username = TextEditingController();
  final password = TextEditingController();
  final directory = TextEditingController(text: '/Qinghui/');
  WebDavProvider provider = WebDavProvider.nutstore;
  bool dirty = false, loaded = false, hidden = true;
  String? error;
  bool stale = false;
  int _editVersion = 0;
  bool _reuseSaved = true;
  bool _submitting = false;
  bool _editing = false;
  bool incremental = false;
  WebDavController get controller =>
      ref.read(webDavControllerProvider.notifier);
  @override
  void initState() {
    super.initState();
    controller.ready.then((_) {
      if (mounted) {
        setState(() => _fill(ref.read(webDavControllerProvider).config));
      }
    });
  }

  void _fill(WebDavConfig? config) {
    incremental = config?.deltaSpace != null;
    provider = config?.provider ?? WebDavProvider.nutstore;
    address.text = config?.base.toString() ?? provider.example;
    username.text = config?.username ?? '';
    directory.text = config?.directory ?? '/Qinghui/';
    password.clear();
    _reuseSaved = true;
    _editing = false;
    hidden = true;
    loaded = true;
    dirty = false;
    stale = false;
    error = null;
  }

  @override
  void dispose() {
    for (final c in [address, username, password, directory]) {
      c.dispose();
    }
    super.dispose();
  }

  void _edit({bool clear = false}) {
    dirty = true;
    stale = true;
    error = null;
    _editVersion++;
    if (clear) {
      if (password.text.isNotEmpty) error = '登录信息已变更，请重新输入密码';
      password.clear();
      hidden = true;
      _reuseSaved = false;
    }
  }

  Future<bool> _confirm(
    String title,
    String message,
    String action, {
    bool backup = false,
  }) async {
    final answer = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('取消'),
          ),
          if (backup)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'backup'),
              child: const Text('先导出备份'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'ok'),
            child: Text(action),
          ),
        ],
      ),
    );
    if (mounted && answer == 'backup') await context.push('/backup');
    return mounted && answer == 'ok';
  }

  Future<void> _submit(bool save, {bool reviewPrior = false}) async {
    if (_submitting) return;
    _submitting = true;
    final version = _editVersion,
        before = ref.read(syncDestinationProvider).lease;
    bool current() =>
        mounted &&
        _editVersion == version &&
        ref.read(syncDestinationProvider).lease == before &&
        ModalRoute.isCurrentOf(context) == true;
    FocusScope.of(context).unfocus();
    setState(() {
      error = null;
      stale = false;
      hidden = true;
    });
    try {
      final c = WebDavConfig(
        address: address.text,
        username: username.text,
        directory: directory.text,
        provider: provider,
      );
      if (!save) {
        final gap = await controller.test(
          c,
          c.username,
          password.text,
          reuseSaved: _reuseSaved,
        );
        if (gap != null && current()) {
          final parents = c.root.sublist(gap, c.root.length - 1);
          final ok = await _confirm(
            '创建同步目录？',
            '未找到「${c.directory}」。要在当前网盘创建这个目录吗？${parents.isEmpty ? "" : "\\n将同时创建上级目录「${parents.join("/")}」。"}',
            '创建并复测',
          );
          if (ok && current()) {
            await controller.createDirectory(
              c,
              password.text,
              gap,
              reuseSaved: _reuseSaved,
              current: current,
            );
          }
        }
        return;
      }
      var committed = false;
      final saved = await controller.save(
        c,
        c.username,
        password.text,
        incremental: incremental,
        reuseSaved: _reuseSaved,
        reviewPrior: reviewPrior,
        current: current,
        installed: () {
          committed = true;
          if (mounted && _editVersion == version) {
            setState(() => _fill(ref.read(webDavServiceProvider).config));
          }
        },
        confirm: (p) async {
          if (!current()) return false;
          final previous = ref.read(syncDestinationProvider).lease.channel;
          final from = switch (previous) {
            'http' => '清辉服务器',
            's3' => 'S3 兼容存储',
            'webdav' => 'WebDAV',
            _ => '本机',
          };
          final service = ref.read(webDavServiceProvider);
          return reviewFileChanges(
            context,
            p,
            '确认同步位置？',
            [
              '当前 · $from',
              '目标 · ${c.provider.label} · ${c.username}\n${c.target}',
              if (!incremental && (service.requiresReview || service.pending))
                '原上传结果待核对。保留原快照并换用新的设备标识。',
              if (service.config != null &&
                  service.config!.storageSource != c.storageSource)
                '将替换本机保存的 WebDAV 配置，原目录中的文件保留。',
              '本机 ${p.local} 项，网盘 ${p.remote} 项。内容不同 ${p.differing} 项，远端删除记录 ${p.deleted} 项。',
              if (p.directoryGap != null) '将创建 ${c.directory} 并上传本机内容。',
              if (incremental)
                '增量同步需所有设备选择同一新目录，旧位置保留。请先同步并停用旧设备，历史原文等资料需要按新位置授权。',
              '任务会以可读文件存放在此目录，请使用私人目录。',
            ].join('\n\n'),
            p.directoryGap != null ? '创建并同步' : '确认并同步',
          );
        },
      );
      if (!mounted) return;
      if (saved != null && !committed && _editVersion == version) {
        setState(() => _fill(saved));
      }
      final result = ref.read(webDavControllerProvider);
      if (committed && result.error) {
        setState(() => error = '已保存，同步未完成。${result.message}');
      }
    } on S3Error catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      _submitting = false;
    }
  }

  Future<void> _clear() async {
    if (!await _confirm(
          '清除 WebDAV 配置？',
          '仅移除本机配置、密码和设备身份。任务和网盘文件保留，未核实的记录需重新连接原位置查看。',
          '清除',
        ) ||
        !mounted) {
      return;
    }
    await controller.clear();
    if (mounted && !ref.read(webDavControllerProvider).error) {
      setState(() => _fill(null));
    }
  }

  String _date(int t) => DateTime.fromMillisecondsSinceEpoch(
    t,
  ).toLocal().toString().split('.').first;
  Widget _card(List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(QhSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
  String _summary(S3Entity e) => [
    if (e.payload['purgedAt'] != null) '已彻底清除' else if (e.deleted) '已删除',
    e.title,
    if (e.payload['note'] case final String note when note.isNotEmpty) note,
    for (final name in ['dueDate', 'endDate', 'status', 'projectId'])
      if (e.payload[name] != null) e.payload[name].toString(),
  ].join('\n');
  Widget _conflict(S3Conflict c, bool enabled) => _card([
    Text(
      c.quarantined ? '旧版本待核对' : '选择要保留的版本',
      style: Theme.of(context).textTheme.titleMedium,
    ),
    if (c.local != null) ...[
      Text('本机 · ${_summary(c.local!)}'),
      TextButton(
        onPressed: enabled ? () => controller.resolve(c, null) : null,
        child: Text(c.quarantined ? '保留删除' : '保留本地'),
      ),
    ],
    for (final e in c.others) ...[
      const Divider(),
      Text('网盘 · ${_summary(e)}'),
      if (c.quarantined && !e.deleted && e.key.$1 == 'task')
        TextButton(
          onPressed: enabled
              ? () async {
                  if (await _confirm('另存为新任务？', _summary(e), '另存') && mounted) {
                    await controller.saveAsCopy(c, e);
                  }
                }
              : null,
          child: const Text('另存为新任务'),
        )
      else
        TextButton(
          onPressed: enabled && c.canChoose(e)
              ? () async {
                  if (await _confirm('采用此版本？', _summary(e), '采用此版本') &&
                      mounted) {
                    await controller.resolve(c, e);
                  }
                }
              : null,
          child: const Text('采用此版本'),
        ),
    ],
  ]);
  @override
  Widget build(BuildContext context) {
    final view = ref.watch(webDavControllerProvider);
    final destination = ref.watch(syncDestinationProvider);
    final saved = view.config;
    final here = saved != null && destination.lease.source == saved.source;
    final active = here && destination.phase == 'active';
    final canRun = here && (active || destination.phase == 'installing');
    final enabled = loaded && !view.busy;
    final same =
        saved != null &&
        _reuseSaved &&
        saved.provider == provider &&
        saved.base.toString() == address.text &&
        saved.directory == directory.text &&
        saved.username == username.text;
    final review = controller.requiresReview;
    Widget field(
      String label,
      TextEditingController input, {
      String? hint,
      bool secret = false,
    }) => Padding(
      padding: const EdgeInsets.only(top: QhSpacing.sm),
      child: TextField(
        controller: input,
        enabled: enabled,
        autocorrect: false,
        enableSuggestions: false,
        obscureText: secret && hidden,
        keyboardType: input == address ? TextInputType.url : TextInputType.text,
        onChanged: (_) => setState(() {
          if (secret) _reuseSaved = false;
          _edit(clear: input == address || input == username);
        }),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          suffixIcon: secret
              ? IconButton(
                  tooltip: hidden ? '显示输入的密码' : '隐藏输入的密码',
                  onPressed: () => setState(() => hidden = !hidden),
                  icon: Icon(
                    hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                )
              : null,
        ),
      ),
    );
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (popped, _) async {
        if (popped || !dirty) return;
        if (await _confirm('放弃未保存的修改？', '返回后不会保存当前输入。', '放弃') && mounted) {
          setState(() => dirty = false);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.pop(context);
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('WebDAV 同步'),
          leading: const BackButton(),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(QhSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (saved != null)
                  _card([
                    Text(
                      active
                          ? '当前使用 · ${saved.provider.label}'
                          : here
                          ? destination.phase == 'installing'
                                ? '同步未完成'
                                : '同步已暂停'
                          : '已保存 · ${saved.provider.label}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (!_editing) ...[
                      Text(saved.username),
                      Text(
                        saved.target.toString(),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    if (view.last != null) Text('上次同步 ${_date(view.last!)}'),
                    if (review) const Text('旧快照已封存，请核对后换用新设备标识。'),
                    if (ref.read(webDavServiceProvider).canReviewPrior && here)
                      TextButton(
                        onPressed: enabled && !dirty
                            ? () => _submit(true, reviewPrior: true)
                            : null,
                        child: const Text('核对原凭据'),
                      ),
                    if (!_editing && (!active || review))
                      FilledButton(
                        onPressed: enabled ? () => _submit(true) : null,
                        child: Text(
                          review
                              ? '核对并更换设备标识'
                              : here
                              ? '恢复同步'
                              : '切换到此位置',
                        ),
                      ),
                    if (active && !review)
                      FilledButton.tonal(
                        onPressed: enabled && !dirty ? controller.sync : null,
                        child: Text(view.error ? '重试同步' : '立即同步'),
                      ),
                    if (active)
                      TextButton(
                        onPressed: enabled ? controller.pause : null,
                        child: const Text('暂停同步'),
                      ),
                  ]),
                if (view.busy &&
                    ModalRoute.isCurrentOf(context) == true &&
                    !MediaQuery.disableAnimationsOf(context))
                  const LinearProgressIndicator(),
                if (saved != null &&
                    !_editing &&
                    (error != null || (!stale && view.message.isNotEmpty)))
                  Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.all(QhSpacing.sm),
                      child: Text(
                        error ?? view.message,
                        style: TextStyle(
                          color: error != null || view.error
                              ? Theme.of(context).colorScheme.error
                              : null,
                        ),
                      ),
                    ),
                  ),
                for (final conflict in view.conflicts)
                  _conflict(conflict, canRun && enabled && !dirty),
                if (saved != null && !_editing)
                  Card(
                    semanticContainer: false,
                    child: QhSettingsActionGroup(
                      children: [
                        QhSettingsActionRow(
                          icon: Icons.edit_outlined,
                          title: '编辑配置',
                          onTap: enabled
                              ? () => setState(() => _editing = true)
                              : null,
                        ),
                        QhSettingsActionRow(
                          icon: Icons.link,
                          title: '测试连接',
                          onTap: enabled ? () => _submit(false) : null,
                        ),
                      ],
                    ),
                  )
                else
                  _card([
                    QhChoiceField<WebDavProvider>(
                      label: '服务商',
                      value: provider,
                      shortMenu: true,
                      choices: {
                        for (final p in WebDavProvider.values) p: p.label,
                      },
                      onChanged: !enabled
                          ? null
                          : (p) {
                              if (p == provider) return;
                              setState(() {
                                if (address.text.trim().isEmpty ||
                                    address.text == provider.example) {
                                  address.text = p == WebDavProvider.nutstore
                                      ? p.example
                                      : '';
                                }
                                provider = p;
                                _edit(clear: true);
                              });
                            },
                    ),
                    field(
                      'WebDAV 地址',
                      address,
                      hint: address.text.isEmpty ? provider.example : null,
                    ),
                    field(
                      provider == WebDavProvider.nutstore ? '坚果云账号邮箱' : '用户名',
                      username,
                    ),
                    field(
                      provider == WebDavProvider.nutstore ? '应用密码' : '密码或应用密码',
                      password,
                      hint: same ? '留空沿用已保存值' : null,
                      secret: true,
                    ),
                    field('同步目录', directory),
                    QhSwitchTile(
                      title: const Text('增量同步'),
                      value: incremental,
                      onChanged: enabled
                          ? (value) => setState(() {
                              incremental = value;
                              _edit();
                            })
                          : null,
                    ),
                    if (error != null ||
                        (!stale && view.message.isNotEmpty && !view.busy))
                      Padding(
                        padding: const EdgeInsets.only(top: QhSpacing.sm),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            error ?? view.message,
                            style: TextStyle(
                              color: error != null || view.error
                                  ? Theme.of(context).colorScheme.error
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: QhSpacing.md),
                    OutlinedButton(
                      onPressed: enabled ? () => _submit(false) : null,
                      child: const Text('测试连接'),
                    ),
                    FilledButton(
                      onPressed: enabled ? () => _submit(true) : null,
                      child: Text(
                        review
                            ? '核对并更换设备标识'
                            : saved == null || dirty
                            ? '保存并同步'
                            : active
                            ? '核对同步位置'
                            : '切换到此位置',
                      ),
                    ),
                  ]),
                if (saved != null)
                  _card([
                    QhSwitchTile(
                      title: const Text('前台自动同步'),
                      value: view.automatic,
                      subtitle: view.last == null
                          ? const Text('完成首次同步后可开启')
                          : null,
                      onChanged:
                          enabled && active && !dirty && view.last != null
                          ? controller.automatic
                          : null,
                    ),
                    TextButton(
                      onPressed: enabled && !dirty
                          ? controller.listDevices
                          : null,
                      child: const Text('查看同步设备'),
                    ),
                    if (view.error && here)
                      TextButton(
                        onPressed: enabled && !dirty
                            ? () => controller.recover(
                                (p) async =>
                                    mounted &&
                                    await reviewFileChanges(
                                      context,
                                      p,
                                      '只读恢复到本机？',
                                      '请先停止其他设备写入。核对全部快照后，将合并到本机并暂停同步。原目录保持不变，恢复后请另选新目录。',
                                      '恢复到本机',
                                    ),
                              )
                            : null,
                        child: const Text('只读核对与恢复'),
                      ),
                    for (final d in view.devices)
                      ListTile(
                        title: Text(
                          '${d.mine ? '本机' : '设备'} · ${d.writer.substring(0, 8)}',
                        ),
                        subtitle: Text(_date(d.time)),
                        trailing: d.mine
                            ? null
                            : IconButton(
                                tooltip: '移除设备快照',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: !enabled || dirty || !active
                                    ? null
                                    : () async {
                                        if (await _confirm(
                                              '移除设备快照？',
                                              '请先停用旧设备。将用临时文件验证网盘的条件删除权限，确认所有修改已合并后移除设备 ${d.writer.substring(0, 8)} 的快照。此操作无法撤销。',
                                              '验证并移除',
                                            ) &&
                                            mounted) {
                                          await controller.remove(d);
                                        }
                                      },
                              ),
                      ),
                    TextButton(
                      onPressed: enabled ? _clear : null,
                      child: const Text('清除配置'),
                    ),
                  ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

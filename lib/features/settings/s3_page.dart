// Settings for the independent S3 channel. Secrets are entered into a
// short-lived draft only. Stored values never populate a text controller.
// Cloud deletion and local reset have separate confirmations and effects.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'sync_comparison.dart';
import '../../application/s3_controller.dart';

import '../../data/sync/s3_codec.dart';
import '../../data/sync/s3_merge.dart';
import '../../data/sync/s3_service.dart';
import '../../data/sync/s3_wire.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/material.dart';

class S3Page extends ConsumerStatefulWidget {
  const S3Page({super.key});
  @override
  ConsumerState<S3Page> createState() => _S3PageState();
}

class _S3PageState extends ConsumerState<S3Page> {
  final endpoint = TextEditingController(),
      region = TextEditingController(),
      bucket = TextEditingController(),
      key = TextEditingController(),
      access = TextEditingController(),
      secret = TextEditingController();
  S3Style style = S3Style.auto;
  S3Provider provider = S3Provider.custom;
  final _addresses =
      <S3Provider, ({String endpoint, String region, S3Style style})>{};
  bool hidden = true, dirty = false, loaded = false;
  String? error;
  bool allowInsecure = false;
  bool _editing = false;
  bool _reuseSaved = false;
  bool incremental = false;
  S3Controller get controller => ref.read(s3ControllerProvider.notifier);
  @override
  void initState() {
    super.initState();
    controller.ready.then((_) {
      if (mounted) setState(() => _fill(ref.read(s3ControllerProvider).config));
    });
  }

  void _fill(S3Config? c) {
    incremental = c?.deltaSpace != null;
    _addresses.clear();
    _editing = false;
    _reuseSaved = c != null;
    provider = c?.provider ?? S3Provider.custom;
    endpoint.text = c?.origin.toString() ?? '';
    region.text = c?.region ?? '';
    bucket.text = c?.bucket ?? '';
    key.text = c?.key ?? 'qinghui/tasks.json';
    style = c?.style ?? S3Style.auto;
    allowInsecure = c?.origin.scheme == 'http';
    access.clear();
    secret.clear();
    hidden = true;
    dirty = false;
    loaded = true;
    error = null;
  }

  void _resetKeys() {
    _reuseSaved = false;
    access.clear();
    secret.clear();
    hidden = true;
    error = null;
    dirty = true;
  }

  void _updateRegion(String value) {
    _resetKeys();
    final generated = provider.endpointFor(value.trim());
    if (generated != null) {
      endpoint.text = value.trim().isEmpty ? '' : 'https://$generated';
    }
  }

  void _selectProvider(S3Provider next) {
    if (provider == next) return;
    setState(() {
      // Keep manually entered addresses for this page only. Never cache
      // credentials or consent to an insecure transport in a draft.
      _addresses[provider] = (
        endpoint: endpoint.text,
        region: region.text,
        style: style,
      );
      provider = next;
      style = next.defaultStyle;
      allowInsecure = false;
      final previous = _addresses[next];
      if (previous != null) {
        endpoint.text = previous.endpoint;
        region.text = previous.region;
        style = previous.style;
      } else if (next.regions.isNotEmpty) {
        region.text = next.regions.first;
      } else if (next == S3Provider.minio) {
        endpoint.clear();
        region.text = 'us-east-1';
      }
      _updateRegion(region.text);
    });
  }

  @override
  void dispose() {
    for (final field in [endpoint, region, bucket, key, access, secret]) {
      field.dispose();
    }
    super.dispose();
  }

  S3Config _draft() => S3Config(
    provider: provider,
    endpoint: endpoint.text,
    region: region.text,
    bucket: bucket.text,
    key: key.text,
    style: style,
    allowInsecure: allowInsecure,
  );
  bool _canReuse(S3Config? c) {
    if (!_reuseSaved || c == null || provider != c.provider) return false;
    try {
      return _draft().storageSource == c.storageSource &&
          access.text.isEmpty &&
          secret.text.isEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          scrollable: true,
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> _submit(bool save) async {
    FocusScope.of(context).unfocus();
    setState(() => error = null);
    try {
      final draft = _draft();
      final old = ref.read(s3ControllerProvider).config;
      if (save) {
        String location(S3Config c) =>
            '${c.origin} · ${c.region}\n${c.bucket}/${c.key}';
        final saved = await controller.save(
          draft,
          access.text,
          secret.text,
          reuseSaved: _canReuse(old),
          incremental: incremental,
          confirm: (preview) async {
            if (!mounted) return false;
            return reviewFileChanges(
              context,
              preview,
              old == null ? '确认同步位置？' : '切换同步位置？',
              [
                if (old != null) '原位置\n${location(old)}',
                '目标位置\n${location(draft)}',
                '本机 ${preview.local} 项，云端 ${preview.remote} 项（含删除记录 ${preview.deleted} 项），同一条目内容不同 ${preview.differing} 项。',
                '确认后将本机数据与目标位置双向合并。请使用私有桶。',
                if (incremental)
                  '增量同步需所有设备选择同一新路径，旧位置保留。请先同步并停用旧设备，历史原文等资料需要按新位置授权。'
                else
                  '如包含彻底清除记录，将使用独立的新版快照。请先停用旧版设备同步。',
              ].join('\n\n'),
              old == null ? '确认并同步' : '切换并同步',
            );
          },
        );
        if (!mounted) return;
        if (saved != null) setState(() => _fill(saved));
      } else {
        await controller.test(
          draft,
          access.text,
          secret.text,
          reuseSaved: _canReuse(old),
        );
      }
    } on S3Error catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _clear() async {
    if (!await _confirm(
          '清除配置？',
          '删除本机 S3 配置、密钥和设备身份。未核对的冲突记录保留。不会删除本地任务或云端对象。再次配置需重新输入密钥。',
          '清除',
        ) ||
        !mounted) {
      return;
    }
    await controller.clear();
    if (mounted && !ref.read(s3ControllerProvider).error) {
      setState(() => _fill(null));
    }
  }

  Future<void> _remove(DeviceSlot slot) async {
    if (await _confirm(
          '移除设备快照？',
          '将删除设备 ${slot.writer.substring(0, 8)} 的云端快照。请先确认旧设备已停止同步，尚未合并的修改可能丢失。此操作无法撤销。',
          '移除',
        ) &&
        mounted) {
      await controller.remove(slot);
    }
  }

  String _date(int ms) => DateTime.fromMillisecondsSinceEpoch(
    ms,
  ).toLocal().toString().split('.').first;
  String _summary(S3Entity e) {
    final note = e.payload['note'];
    return [
      if (e.deleted) '已删除',
      e.title,
      if (note is String && note.isNotEmpty) note,
      if (e.payload['updatedAt'] is int) _date(e.payload['updatedAt']),
    ].join('\n');
  }

  Widget _conflict(S3Conflict c, bool disabled) {
    const kinds = {
      'task': '任务',
      'category': '分类',
      'project': '清单',
      'projectFolder': '文件夹',
      'tag': '标签',
      'taskFilter': '筛选器',
      'dayPlan': '每日安排',
      'listTemplate': '模板',
      'boardColumns': '看板列',
    };
    return _card([
      Text(
        '${kinds[c.key.$1]} · ${_date(c.created)}',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      if (c.quarantined) const Text('旧版本待核对，不能直接恢复原任务'),
      if (c.cycle) const Text('上级关系存在循环，请先调整后同步'),
      if (c.local != null) ...[
        Text('本地 · ${_summary(c.local!)}'),
        TextButton(
          onPressed: disabled ? null : () => controller.resolve(c, null),
          child: const Text('保留本地'),
        ),
      ],
      for (final e in c.others) ...[
        const Divider(),
        Text('远端 · ${_summary(e)}'),
        if (c.quarantined && !e.deleted && e.key.$1 == 'task')
          TextButton(
            onPressed: disabled
                ? null
                : () async {
                    if (await _confirm('另存为新任务？', _summary(e), '另存') &&
                        mounted) {
                      await controller.saveAsCopy(c, e);
                    }
                  },
            child: const Text('另存为新任务'),
          )
        else
          TextButton(
            onPressed: disabled || !c.canChoose(e)
                ? null
                : () async {
                    if (await _confirm('采用远端版本？', _summary(e), '采用远端') &&
                        mounted) {
                      await controller.resolve(c, e);
                    }
                  },
            child: const Text('采用远端'),
          ),
      ],
    ]);
  }

  Widget _card(List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(QhSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final view = ref.watch(s3ControllerProvider);
    final target = ref.watch(syncDestinationProvider);
    final paused =
        view.config != null &&
        (target.lease.source != view.config!.source ||
            target.phase == 'paused' ||
            target.phase == 'unconfirmed');
    final enabled = loaded && !view.busy;
    final canSync = enabled && !paused;
    final reuse = _canReuse(view.config);
    Widget field(
      String label,
      TextEditingController input, {
      String? hint,
      bool sensitive = false,
      bool readOnly = false,
      Widget? suffix,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: QhSpacing.sm),
      child: TextField(
        controller: input,
        readOnly: readOnly,
        enabled: enabled,
        autocorrect: false,
        enableSuggestions: false,
        obscureText: sensitive && hidden,
        onChanged: (_) => setState(() {
          dirty = true;
          _reuseSaved = false;
          if (input == endpoint) {
            allowInsecure = false;
            _resetKeys();
          }
          if (input == region) _updateRegion(region.text);
          error = null;
        }),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          suffixIcon: input == secret
              ? IconButton(
                  tooltip: hidden ? '显示访问密钥' : '隐藏访问密钥',
                  onPressed: () => setState(() => hidden = !hidden),
                  icon: Icon(
                    hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                )
              : suffix,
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
          leading: const BackButton(),
          title: const Text('S3 兼容存储'),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(QhSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (view.config != null && !_editing)
                  _card([
                    Text(
                      view.config!.provider.label,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(view.config!.bucket),
                    Text(
                      view.config!.key,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    if (paused)
                      FilledButton(
                        onPressed: enabled ? () => _submit(true) : null,
                        child: Text(
                          target.lease.source == view.config!.source
                              ? '恢复同步'
                              : '切换到此位置',
                        ),
                      ),
                    if (!paused && view.config != null)
                      TextButton(
                        onPressed: enabled ? controller.pause : null,
                        child: const Text('暂停同步'),
                      ),
                    if (view.busy) const LinearProgressIndicator(),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error ?? view.status,
                        style: TextStyle(
                          color: error != null || view.error
                              ? Theme.of(context).colorScheme.error
                              : null,
                        ),
                      ),
                    ),
                    if (view.last != null) Text('上次同步 ${_date(view.last!)}'),
                    if (!paused)
                      FilledButton.tonal(
                        onPressed: canSync && !dirty ? controller.sync : null,
                        child: Text(view.error ? '重试同步' : '立即同步'),
                      ),
                  ]),
                if (view.conflicts.isNotEmpty) ...[
                  Text(
                    '待处理冲突（${view.conflicts.length}）',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final c in view.conflicts)
                    _conflict(c, !canSync || dirty),
                ],
                if (view.config != null && !_editing)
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
                    QhChoiceField<S3Provider>(
                      key: ValueKey(provider),
                      value: provider,
                      label: '存储服务商',
                      choices: {for (final p in S3Provider.values) p: p.label},
                      shortMenu: true,
                      onChanged: enabled ? _selectProvider : null,
                    ),
                    const SizedBox(height: QhSpacing.sm),
                    field(
                      'Region',
                      region,
                      hint: provider.regions.firstOrNull ?? '签名地域',
                      suffix: provider.regions.isEmpty
                          ? null
                          : QhMenuButton<String>(
                              icon: const Icon(Icons.keyboard_arrow_down),
                              tooltip: '选择常用地域',
                              enabled: enabled,
                              position: PopupMenuPosition.under,
                              onSelected: (value) => setState(() {
                                if (region.text == value) return;
                                region.text = value;
                                _updateRegion(value);
                              }),
                              itemBuilder: (_) => [
                                for (final r in provider.regions)
                                  PopupMenuItem(value: r, child: Text(r)),
                              ],
                            ),
                    ),
                    field(
                      'Endpoint',
                      endpoint,
                      readOnly: provider.regions.isNotEmpty,
                      hint: provider.regions.isEmpty
                          ? 'https://storage.example.org:9000'
                          : '根据 Region 生成',
                    ),
                    if (endpoint.text.trim().toLowerCase().startsWith(
                      'http://',
                    ))
                      CheckboxListTile(
                        title: const Text('允许局域网明文传输'),
                        subtitle: const Text('仅限受信任的内网 IP。网络中的其他人可能读取或篡改任务。'),
                        value: allowInsecure,
                        onChanged: !enabled
                            ? null
                            : (v) => setState(() {
                                allowInsecure = v == true;
                                dirty = true;
                              }),
                      ),
                    field(
                      provider == S3Provider.kodo ? 'S3 空间名' : 'Bucket',
                      bucket,
                      hint: provider == S3Provider.cos ? '桶名-APPID' : null,
                    ),
                    ExpansionTile(
                      title: const Text('高级设置'),
                      maintainState: true,
                      children: [
                        field('对象路径', key),
                        QhChoiceField<S3Style>(
                          key: ValueKey(style),
                          label: '寻址方式',
                          value: style,
                          shortMenu: true,
                          choices: const {
                            S3Style.auto: '自动',
                            S3Style.virtual: '虚拟主机式',
                            S3Style.path: '路径式',
                          },
                          onChanged: !enabled || provider.virtualOnly
                              ? null
                              : (v) => setState(() {
                                  style = v;
                                  dirty = true;
                                }),
                        ),
                      ],
                    ),
                    const SizedBox(height: QhSpacing.md),
                    field(
                      'Access Key ID',
                      access,
                      sensitive: true,
                      hint: reuse ? '留空沿用已保存值' : null,
                    ),
                    field(
                      'Secret Access Key',
                      secret,
                      sensitive: true,
                      hint: reuse ? '留空沿用已保存值' : null,
                    ),

                    QhSwitchTile(
                      title: const Text('增量同步'),
                      value: incremental,
                      onChanged: enabled
                          ? (value) => setState(() {
                              incremental = value;
                              dirty = true;
                            })
                          : null,
                    ),
                    const SizedBox(height: QhSpacing.sm),
                    OutlinedButton(
                      onPressed: enabled ? () => _submit(false) : null,
                      child: const Text('测试连接'),
                    ),
                    FilledButton(
                      onPressed: enabled ? () => _submit(true) : null,
                      child: Text(paused && !dirty ? '切换到此位置' : '保存并同步'),
                    ),
                    if (error != null || view.message.isNotEmpty)
                      Text(error ?? view.message),
                  ]),
                if (view.config != null) ...[
                  QhSwitchTile(
                    title: const Text('前台自动同步'),
                    subtitle: view.last == null
                        ? const Text('完成首次同步后可开启')
                        : null,
                    value: view.automatic,
                    onChanged: canSync && !dirty && view.last != null
                        ? controller.automatic
                        : null,
                  ),
                  OutlinedButton(
                    onPressed: enabled && !dirty
                        ? controller.listDevices
                        : null,
                    child: const Text('查看同步设备'),
                  ),
                  for (final d in view.devices)
                    _card([
                      Text(
                        '${d.mine ? '本机' : '设备'} · ${d.writer.substring(0, 8)}',
                      ),
                      Text(_date(d.time)),
                      if (!d.mine)
                        TextButton(
                          onPressed: canSync && !dirty
                              ? () => _remove(d)
                              : null,
                          child: const Text('移除设备快照'),
                        ),
                    ]),
                ],
                if (view.config != null || view.error)
                  TextButton(
                    onPressed: enabled ? _clear : null,
                    child: const Text('清除配置'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

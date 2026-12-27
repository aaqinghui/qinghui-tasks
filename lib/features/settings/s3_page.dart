// Settings for the independent S3 channel. Secrets are entered into a
// short-lived draft only. Stored values never populate a text controller.
// Cloud deletion and local reset have separate confirmations and effects.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/s3_controller.dart';
import '../../application/sync_controller.dart';
import '../../data/sync/s3_codec.dart';
import '../../data/sync/s3_merge.dart';
import '../../data/sync/s3_service.dart';
import '../../data/sync/s3_wire.dart';
import '../../design/generated/qh_tokens.dart';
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
  bool hidden = true, dirty = false, loaded = false;
  String? error;
  bool allowInsecure = false;
  S3Controller get controller => ref.read(s3ControllerProvider.notifier);
  @override
  void initState() {
    super.initState();
    controller.ready.then((_) {
      if (mounted) setState(() => _fill(ref.read(s3ControllerProvider).config));
    });
  }

  void _fill(S3Config? c) {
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

  @override
  void dispose() {
    for (final field in [endpoint, region, bucket, key, access, secret]) {
      field.dispose();
    }
    super.dispose();
  }

  S3Config _draft() => S3Config(
    endpoint: endpoint.text,
    region: region.text,
    bucket: bucket.text,
    key: key.text,
    style: style,
    allowInsecure: allowInsecure,
  );
  bool _canReuse(S3Config? c) {
    if (c == null) return false;
    try {
      return _draft().service == c.service && access.text.trim().isEmpty;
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
        if (old != null &&
            old.source != draft.source &&
            !await _confirm(
              '切换同步位置？',
              '将清除原位置的本机同步记录和未处理冲突，并把本机数据合并到新位置。原云端对象会保留。',
              '切换并同步',
            )) {
          return;
        }
        if (!mounted) return;
        await controller.save(draft, access.text, secret.text);
        if (!mounted) return;
        final saved = ref.read(s3ControllerProvider).config;
        if (identical(saved, draft)) setState(() => _fill(saved));
      } else {
        await controller.test(draft, access.text, secret.text);
      }
    } on S3Error catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _clear() async {
    if (!await _confirm(
          '清除配置？',
          '删除本机 S3 配置、密钥、设备身份和冲突记录。不会删除本地任务或云端对象。再次配置需重新输入密钥。',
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
        TextButton(
          onPressed: disabled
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
    final paused = ref.watch(
      syncControllerProvider.select((v) => v.authenticated),
    );
    final enabled = loaded && !view.busy;
    final canSync = enabled && !paused;
    final reuse = _canReuse(view.config);
    Widget field(
      String label,
      TextEditingController input, {
      String? hint,
      bool sensitive = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: QhSpacing.sm),
      child: TextField(
        controller: input,
        enabled: enabled,
        autocorrect: false,
        enableSuggestions: false,
        obscureText: sensitive && hidden,
        onChanged: (_) => setState(() {
          dirty = true;
          if (input == endpoint) allowInsecure = false;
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
          leading: const BackButton(),
          title: const Text('S3 兼容存储'),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(QhSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _card([
                  if (paused) const Text('服务器账号已登录，S3 同步已暂停。仍可测试连接。'),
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
                  if (view.config != null)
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
                _card([
                  field(
                    'Endpoint',
                    endpoint,
                    hint: 'https://cos.ap-shanghai.myqcloud.com',
                  ),
                  if (endpoint.text.trim().toLowerCase().startsWith('http://'))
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
                  field('Region', region, hint: 'ap-shanghai'),
                  field('Bucket', bucket, hint: '桶名-APPID'),
                  field('对象路径', key),
                  DropdownButtonFormField<S3Style>(
                    key: ValueKey(style),
                    initialValue: style,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '寻址方式'),
                    items: const [
                      DropdownMenuItem(value: S3Style.auto, child: Text('自动')),
                      DropdownMenuItem(
                        value: S3Style.virtual,
                        child: Text('虚拟主机式'),
                      ),
                      DropdownMenuItem(value: S3Style.path, child: Text('路径式')),
                    ],
                    onChanged: !enabled
                        ? null
                        : (v) => setState(() {
                            style = v!;
                            dirty = true;
                          }),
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
                  if (view.last == null)
                    const Text('请使用私有桶。首次同步会读取旧版备份，不会覆盖它。迁移后请停用旧版同步。'),
                  const SizedBox(height: QhSpacing.sm),
                  OutlinedButton(
                    onPressed: enabled ? () => _submit(false) : null,
                    child: const Text('测试连接'),
                  ),
                  FilledButton(
                    onPressed: canSync ? () => _submit(true) : null,
                    child: const Text('保存并同步'),
                  ),
                  if (error != null || view.message.isNotEmpty)
                    Text(error ?? view.message),
                ]),
                if (view.config != null) ...[
                  SwitchListTile(
                    title: const Text('前台自动同步'),
                    subtitle: Text(
                      view.last == null ? '请先完成一次手动同步' : '打开应用、回到前台或修改后同步',
                    ),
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/agent_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/agent.dart';
import '../../platform/agent_connectivity.dart';

const _thinkingOptions = <(String, String)>[
  ('off', '关闭'),
  ('minimal', '最小'),
  ('low', '低'),
  ('medium', '中'),
  ('high', '高'),
  ('xhigh', '极高'),
  ('max', '最大'),
];

const _protocolLabels = <String, String>{
  'openai-completions': 'OpenAI Completions',
  'openai-responses': 'OpenAI Responses',
  'anthropic-messages': 'Anthropic Messages',
  'google-generative-ai': 'Google Gemini',
};

String _protocolLabel(String api) => _protocolLabels[api] ?? api;

AgentProviderProfileConfig? _findProfile(
  List<AgentProviderProfileConfig> profiles,
  String id,
) {
  for (final profile in profiles) {
    if (profile.id == id) return profile;
  }
  return null;
}

class AgentSettingsPage extends ConsumerStatefulWidget {
  const AgentSettingsPage({super.key, this.profileId});

  final String? profileId;

  @override
  ConsumerState<AgentSettingsPage> createState() => _AgentSettingsPageState();
}

class _AgentSettingsPageState extends ConsumerState<AgentSettingsPage> {
  late String _profileId;
  late final AgentProviderProfile _template;
  late String _api;
  late final TextEditingController _name;
  late final TextEditingController _baseUrl;
  late final TextEditingController _apiKey;
  late final TextEditingController _search;
  late List<AgentProfileModel> _models;
  late String _selectedModel;
  late String _thinking;
  bool _saving = false;
  bool _probing = false;

  Future<void> _checkEndpoint() async {
    final url = AgentProviderCatalog.chatBaseUrl(_baseUrl.text, _api);
    setState(() => _probing = true);
    final reachable = await const AgentConnectivityProbe(
      timeout: Duration(seconds: 8),
    ).isReachable(url);
    if (!mounted) return;
    setState(() => _probing = false);
    if (url != AgentProviderCatalog.chatBaseUrl(_baseUrl.text, _api)) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(reachable ? '服务器端口可达，尚未验证密钥和模型' : '无法连接服务器，请检查地址和网络'),
      ),
    );
  }

  bool _apiKeyVisible = false;
  bool _searchOpen = false;
  String _localError = '';

  @override
  void initState() {
    super.initState();
    final state = ref.read(agentHostControllerProvider);
    final requestedId = widget.profileId ?? state.activeProfileId;
    final profile = _findProfile(state.providerProfiles, requestedId);
    _profileId = profile?.id ?? requestedId;
    _template = AgentProviderCatalog.find(
      profile?.preset ?? state.settings.provider,
    );
    _name = TextEditingController(text: profile?.name ?? '');
    _api = profile?.api ?? _template.defaultApi;
    _baseUrl = TextEditingController(
      text: profile?.baseUrl ?? _template.baseUrlFor(_api),
    );
    _apiKey = TextEditingController();
    _search = TextEditingController();
    _models = [...?profile?.models];
    _selectedModel = profile?.selectedModel ?? '';
    _thinking = state.settings.thinkingLevel;
  }

  @override
  void dispose() {
    _name.dispose();
    _baseUrl.dispose();
    _apiKey.dispose();
    _search.dispose();
    super.dispose();
  }

  void _selectApi(String value) {
    setState(() {
      _api = value;
      final current = _baseUrl.text.trim();
      final defaults = _template.baseUrls.values.toSet();
      if (current.isEmpty || defaults.contains(current)) {
        _baseUrl.text = _template.baseUrlFor(value);
      }
      _localError = '';
    });
  }

  Future<bool> _save({bool close = true}) async {
    final state = ref.read(agentHostControllerProvider);
    final profile = _findProfile(state.providerProfiles, _profileId);
    if (profile == null) {
      setState(() => _localError = '提供商不存在');
      return false;
    }
    final name = _name.text.trim();
    final url = _baseUrl.text.trim();
    if (name.isEmpty) {
      setState(() => _localError = '名称不能为空');
      return false;
    }
    if (name.length > 30) {
      setState(() => _localError = '名称不能超过 30 个字符');
      return false;
    }
    if (!url.toLowerCase().startsWith('http://') &&
        !url.toLowerCase().startsWith('https://')) {
      setState(() => _localError = '模型 API 地址格式不正确');
      return false;
    }
    if (_models.isEmpty) {
      setState(() => _localError = '请先添加至少一个模型');
      return false;
    }
    final keyStored =
        state.keyProfileIds.contains(_profileId) ||
        (_profileId == state.activeProfileId && state.settings.hasApiKey);
    if (!keyStored && _apiKey.text.trim().isEmpty) {
      setState(() => _localError = '请填写 API Key');
      return false;
    }
    setState(() {
      _saving = true;
      _localError = '';
    });
    final controller = ref.read(agentHostControllerProvider.notifier);
    final ok = await controller.updateProviderProfile(
      profileId: _profileId,
      name: name,
      api: _api,
      baseUrl: url,
      model: _selectedModel,
      models: _models,
      apiKey: _apiKey.text,
    );
    if (!mounted) return false;
    if (!ok) {
      final message = ref.read(agentHostControllerProvider).error;
      setState(() {
        _saving = false;
        _localError = message;
      });
      return false;
    }
    if (profile.enabled && state.activeProfileId != _profileId) {
      final activated = await controller.selectProviderProfile(_profileId);
      if (!mounted) return false;
      if (!activated) {
        setState(() => _saving = false);
        return false;
      }
    }
    await controller.saveThinking(_thinking);
    if (!mounted) return false;
    _apiKey.clear();
    if (close) {
      Navigator.of(context).pop();
      return true;
    }
    setState(() => _saving = false);
    return true;
  }

  Future<void> _openProviders() async {
    final selectedId = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const AgentProvidersPage()),
    );
    if (!mounted || selectedId == null) return;
    if (selectedId != _profileId) {
      await Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          builder: (_) => AgentSettingsPage(profileId: selectedId),
        ),
      );
    }
  }

  Future<void> _addModel() async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _AddModelDialog(),
    );
    if (result == null || !mounted) return;
    final (id, name) = result;
    setState(() {
      if (_models.every((model) => model.id != id)) {
        _models.add(AgentProfileModel(id: id, name: name));
      }
      if (_selectedModel.isEmpty) _selectedModel = id;
      _localError = '';
    });
  }

  Future<void> _refreshRemoteModels() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('刷新远端模型？'),
        content: const Text('将使用当前 API 地址和密钥向提供商读取模型列表。只有确认后才会发起这次请求。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认刷新'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _localError = '';
    });
    final controller = ref.read(agentHostControllerProvider.notifier);
    final ok = await controller.updateProviderProfile(
      profileId: _profileId,
      name: _name.text,
      api: _api,
      baseUrl: _baseUrl.text,
      model: _selectedModel,
      models: _models,
      apiKey: _apiKey.text,
      allowEmptyModels: true,
    );
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _saving = false;
        _localError = ref.read(agentHostControllerProvider).error;
      });
      return;
    }
    await controller.saveThinking(_thinking);
    if (!mounted) return;
    _apiKey.clear();
    setState(() => _saving = false);
    await controller.requestModels();
  }

  void _addRemoteModel(({String id, String name}) remote) {
    setState(() {
      if (_models.every((model) => model.id != remote.id)) {
        _models.add(
          AgentProfileModel(
            id: remote.id,
            name: remote.name.trim().isEmpty ? remote.id : remote.name.trim(),
          ),
        );
      }
      if (_selectedModel.isEmpty) _selectedModel = remote.id;
      _localError = '';
    });
  }

  void _removeModel(AgentProfileModel model) {
    setState(() {
      _models.removeWhere((item) => item.id == model.id);
      if (_selectedModel == model.id) {
        _selectedModel = _models.isEmpty ? '' : _models.first.id;
      }
      _localError = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(agentHostControllerProvider);
    final profile = _findProfile(state.providerProfiles, _profileId);
    if (profile == null) {
      return Scaffold(
        appBar: AppBar(
          leadingWidth: 76,
          leading: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          title: const Text('助手设置'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(QhSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('还没有提供商', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: QhSpacing.xs),
                const Text(
                  '先添加一个提供商，再填写接口地址、API Key 和模型。',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: QhSpacing.md),
                FilledButton(
                  onPressed: _openProviders,
                  child: const Text('添加提供商'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final palette = QhPalette.of(context);
    final keyStored =
        state.keyProfileIds.contains(_profileId) ||
        (_profileId == state.activeProfileId && state.settings.hasApiKey);
    final query = _search.text.trim().toLowerCase();
    final visibleModels = query.isEmpty
        ? _models
        : _models
              .where(
                (model) =>
                    model.id.toLowerCase().contains(query) ||
                    model.name.toLowerCase().contains(query),
              )
              .toList(growable: false);
    final remoteModels = state.activeProfileId == _profileId
        ? _remoteModelsFor(state, _template.id, _api)
        : const <({String id, String name})>[];
    final selected = _models.where((model) => model.id == _selectedModel);
    final shownError = _localError.isNotEmpty ? _localError : state.error;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: 76,
        leading: TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        title: const Text('助手设置'),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => _save(),
            child: Text(
              _saving
                  ? '保存中…'
                  : profile.enabled && state.activeProfileId != _profileId
                  ? '保存并使用'
                  : '保存',
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: QhSpacing.xxl),
        children: [
          if (shownError.isNotEmpty) _ErrorBanner(shownError),
          _sectionTitle(context, '提供商'),
          QhSectionCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(QhSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Symbols.swap_horiz_rounded),
                      title: const Text('提供商列表'),
                      subtitle: Text(_template.name),
                      trailing: const Icon(Symbols.chevron_right_rounded),
                      onTap: _openProviders,
                    ),
                    const SizedBox(height: QhSpacing.xs),
                    TextField(
                      key: const ValueKey('agent-provider-name'),
                      controller: _name,
                      maxLength: 30,
                      decoration: const InputDecoration(
                        labelText: '显示名称',
                        counterText: '',
                      ),
                      onChanged: (_) => setState(() => _localError = ''),
                    ),
                    const SizedBox(height: QhSpacing.xs),
                    DropdownButtonFormField<String>(
                      key: ValueKey('agent-api-$_api'),
                      initialValue: _api,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: '接口协议'),
                      items: [
                        for (final api in _template.apis)
                          DropdownMenuItem(
                            value: api,
                            child: Text(
                              _protocolLabel(api),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) _selectApi(value);
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          _sectionTitle(context, '接口'),
          QhSectionCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(QhSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _baseUrl,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'API 地址',
                        hintText: 'https://',
                      ),
                      onChanged: (_) => setState(() => _localError = ''),
                    ),
                    if (AgentProviderCatalog.chatBaseUrl(_baseUrl.text, _api) !=
                        _baseUrl.text.trim())
                      const Text(
                        'System One 用于分类。保存后将使用 OpenCode Go 的 openai/v1 对话接口。',
                      ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _probing || _saving ? null : _checkEndpoint,
                        child: Text(_probing ? '正在连接…' : '检查服务器连接'),
                      ),
                    ),
                    TextField(
                      key: const ValueKey('agent-api-key'),
                      controller: _apiKey,
                      obscureText: !_apiKeyVisible,
                      enableSuggestions: false,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: 'API Key',
                        hintText: keyStored ? '已安全保存，留空不修改' : '请输入 API Key',
                        suffixIcon: IconButton(
                          tooltip: _apiKeyVisible ? '隐藏 API Key' : '显示 API Key',
                          onPressed: () =>
                              setState(() => _apiKeyVisible = !_apiKeyVisible),
                          icon: Icon(
                            _apiKeyVisible
                                ? Symbols.visibility_off_rounded
                                : Symbols.visibility_rounded,
                          ),
                        ),
                      ),
                      onChanged: (_) => setState(() => _localError = ''),
                    ),
                    if (keyStored)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed:
                              _saving ||
                                  _profileId != state.activeProfileId ||
                                  !state.settings.hasApiKey
                              ? null
                              : () async {
                                  final ok = await ref
                                      .read(
                                        agentHostControllerProvider.notifier,
                                      )
                                      .clearApiKey();
                                  if (!mounted || ok) return;
                                  setState(() {
                                    _localError = ref
                                        .read(agentHostControllerProvider)
                                        .error;
                                  });
                                },
                          child: const Text('清除已保存的 API Key'),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          _sectionTitle(context, '模型'),
          QhSectionCard(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.md,
                  QhSpacing.sm,
                  QhSpacing.md,
                  QhSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '当前：${selected.isEmpty ? '未选择' : selected.first.displayName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: palette.mutedStrong),
                          ),
                        ),
                        IconButton(
                          tooltip: '搜索模型',
                          onPressed: () {
                            setState(() {
                              _searchOpen = !_searchOpen;
                              if (!_searchOpen) _search.clear();
                            });
                          },
                          icon: const Icon(Symbols.search_rounded),
                        ),
                        IconButton(
                          tooltip: '刷新远端模型',
                          onPressed: _saving ? null : _refreshRemoteModels,
                          icon: const Icon(Symbols.refresh_rounded),
                        ),
                        IconButton(
                          tooltip: '添加模型',
                          onPressed: _saving ? null : _addModel,
                          icon: const Icon(Symbols.add_rounded),
                        ),
                      ],
                    ),
                    if (_searchOpen) ...[
                      const SizedBox(height: QhSpacing.xs),
                      TextField(
                        controller: _search,
                        decoration: const InputDecoration(
                          hintText: '搜索模型',
                          prefixIcon: Icon(Symbols.search_rounded),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                    if (visibleModels.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: QhSpacing.sm,
                        ),
                        child: Text(
                          _models.isEmpty ? '还没有模型，点加号添加' : '没有匹配的模型',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: palette.muted),
                        ),
                      ),
                    for (final model in visibleModels)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          model.id == _selectedModel
                              ? Symbols.radio_button_checked_rounded
                              : Symbols.radio_button_unchecked_rounded,
                          color: model.id == _selectedModel
                              ? palette.primary
                              : palette.mutedStrong,
                        ),
                        title: Text(model.displayName),
                        subtitle: model.displayName == model.id
                            ? null
                            : Text(model.id),
                        trailing: IconButton(
                          tooltip: '移除模型',
                          onPressed: _saving ? null : () => _removeModel(model),
                          icon: const Icon(
                            Symbols.delete_outline_rounded,
                            size: 20,
                          ),
                        ),
                        onTap: () {
                          setState(() {
                            _selectedModel = model.id;
                            _localError = '';
                          });
                        },
                      ),
                    if (state.modelsLoading) ...[
                      const SizedBox(height: QhSpacing.sm),
                      Text(
                        '正在从远端拉取模型…',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: palette.mutedStrong,
                        ),
                      ),
                    ],
                    if (state.modelsError.isNotEmpty) ...[
                      const SizedBox(height: QhSpacing.xs),
                      Text(
                        state.modelsError,
                        style: TextStyle(color: palette.highRed, fontSize: 12),
                      ),
                    ],
                    if (remoteModels.isNotEmpty) ...[
                      const SizedBox(height: QhSpacing.sm),
                      Text(
                        '远端模型',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: QhSpacing.xs),
                      for (final remote in remoteModels)
                        if (_models.every((model) => model.id != remote.id))
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              remote.name.isEmpty ? remote.id : remote.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle:
                                remote.name.isEmpty || remote.name == remote.id
                                ? null
                                : Text(
                                    remote.id,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                            trailing: IconButton(
                              tooltip:
                                  '添加 ${remote.name.isEmpty ? remote.id : remote.name}',
                              onPressed: () => _addRemoteModel(remote),
                              icon: Icon(
                                Symbols.add_rounded,
                                color: palette.primary,
                              ),
                            ),
                          ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          _sectionTitle(context, '生成'),
          QhSectionCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(QhSpacing.md),
                child: DropdownButtonFormField<String>(
                  key: ValueKey('agent-thinking-$_thinking'),
                  initialValue: _thinking,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: '思考程度'),
                  items: [
                    for (final option in _thinkingOptions)
                      DropdownMenuItem(
                        value: option.$1,
                        child: Text(option.$2),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _thinking = value);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AddModelDialog extends StatefulWidget {
  const _AddModelDialog();

  @override
  State<_AddModelDialog> createState() => _AddModelDialogState();
}

class _AddModelDialogState extends State<_AddModelDialog> {
  final _id = TextEditingController();
  final _name = TextEditingController();
  String _error = '';

  @override
  void dispose() {
    _id.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return AlertDialog(
      title: const Text('添加模型'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _id,
              autofocus: true,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: '模型 ID',
                counterText: '',
              ),
              onChanged: (_) => setState(() => _error = ''),
            ),
            const SizedBox(height: QhSpacing.xs),
            TextField(
              controller: _name,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: '显示名称（可选）',
                counterText: '',
              ),
            ),
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: QhSpacing.xs),
                child: Text(
                  _error,
                  style: TextStyle(color: palette.highRed, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final id = _id.text.trim();
            if (id.isEmpty) {
              setState(() => _error = '模型 ID 不能为空');
              return;
            }
            final name = _name.text.trim();
            Navigator.of(context).pop((id, name.isEmpty ? id : name));
          },
          child: const Text('添加'),
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.xs,
        QhSpacing.md,
        0,
      ),
      child: Container(
        padding: const EdgeInsets.all(QhSpacing.sm),
        decoration: BoxDecoration(
          color: palette.redSoft,
          borderRadius: BorderRadius.circular(QhRadii.md),
        ),
        child: Text(message, style: TextStyle(color: palette.highRed)),
      ),
    );
  }
}

Widget _sectionTitle(BuildContext context, String title) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(
      QhSpacing.md,
      QhSpacing.md,
      QhSpacing.md,
      QhSpacing.xs,
    ),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}

List<({String id, String name})> _remoteModelsFor(
  AgentHostState state,
  String provider,
  String api,
) {
  final providers = state.models['providers'];
  if (providers is! List) return const [];
  for (final raw in providers.whereType<Map>()) {
    if (raw['id'] != provider) continue;
    final models = raw['models'];
    if (models is! List) return const [];
    final result = <({String id, String name})>[];
    for (final value in models.whereType<Map>()) {
      final modelApi = value['api'] as String? ?? api;
      if (modelApi != api) continue;
      final id = value['id'] as String? ?? '';
      if (id.isEmpty) continue;
      final rawName = value['name'] as String? ?? id;
      result.add((id: id, name: rawName.isEmpty ? id : rawName));
    }
    return result;
  }
  return const [];
}

class AgentProvidersPage extends ConsumerStatefulWidget {
  const AgentProvidersPage({super.key});

  @override
  ConsumerState<AgentProvidersPage> createState() => _AgentProvidersPageState();
}

class _AgentProvidersPageState extends ConsumerState<AgentProvidersPage> {
  String _error = '';

  Future<void> _addProvider() async {
    final draft =
        await showModalBottomSheet<({String preset, String api, String name})>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          builder: (_) => const _AddProviderSheet(),
        );
    if (draft == null || !mounted) return;
    final created = await ref
        .read(agentHostControllerProvider.notifier)
        .addProviderProfile(
          preset: draft.preset,
          api: draft.api,
          name: draft.name,
        );
    if (!mounted) return;
    if (created == null) {
      setState(() {
        _error = ref.read(agentHostControllerProvider).error;
      });
      return;
    }
    Navigator.of(context).pop(created.id);
  }

  Future<void> _toggle(AgentProviderProfileConfig profile, bool enabled) async {
    final ok = await ref
        .read(agentHostControllerProvider.notifier)
        .setProviderEnabled(profile.id, enabled);
    if (!mounted) return;
    setState(() {
      _error = ok ? '' : ref.read(agentHostControllerProvider).error;
    });
  }

  Future<void> _select(AgentProviderProfileConfig profile) async {
    final controller = ref.read(agentHostControllerProvider.notifier);
    final ok = await controller.selectProviderProfile(profile.id);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _error = ref.read(agentHostControllerProvider).error;
      });
      return;
    }
    Navigator.of(context).pop(profile.id);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(agentHostControllerProvider);
    final shownError = _error.isNotEmpty ? _error : state.error;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('提供商'),
        actions: [
          IconButton(
            tooltip: '添加提供商',
            onPressed: _addProvider,
            icon: const Icon(Symbols.add_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          if (shownError.isNotEmpty) _ErrorBanner(shownError),
          Expanded(
            child: state.providerProfiles.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(QhSpacing.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '还没有添加提供商',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: QhSpacing.xs),
                          const Text(
                            '点右上角加号，从预置提供商中选择或创建自定义提供商。',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: QhSpacing.md),
                          FilledButton(
                            onPressed: _addProvider,
                            child: const Text('添加提供商'),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.md,
                      QhSpacing.sm,
                      QhSpacing.md,
                      QhSpacing.xl,
                    ),
                    itemCount: state.providerProfiles.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: QhSpacing.xs),
                    itemBuilder: (context, index) {
                      final profile = state.providerProfiles[index];
                      return _ProviderProfileRow(
                        profile: profile,
                        active: profile.id == state.activeProfileId,
                        onOpen: () => _select(profile),
                        onToggle: (enabled) => _toggle(profile, enabled),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ProviderProfileRow extends StatelessWidget {
  const _ProviderProfileRow({
    required this.profile,
    required this.active,
    required this.onOpen,
    required this.onToggle,
  });

  final AgentProviderProfileConfig profile;
  final bool active;
  final VoidCallback onOpen;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final initial = profile.name.trim().isEmpty
        ? '?'
        : profile.name.trim().substring(0, 1).toUpperCase();
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(QhRadii.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: profile.enabled ? onOpen : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: QhSpacing.md,
            vertical: QhSpacing.xs,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.primarySoft,
                  borderRadius: BorderRadius.circular(QhRadii.sm),
                ),
                child: Text(
                  initial,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(color: palette.primary),
                ),
              ),
              const SizedBox(width: QhSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            profile.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(width: QhSpacing.xs),
                          Text(
                            '当前',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: palette.primary),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      _protocolLabel(profile.api),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: QhSpacing.xs),
              Switch(value: profile.enabled, onChanged: onToggle),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddProviderSheet extends StatefulWidget {
  const _AddProviderSheet();

  @override
  State<_AddProviderSheet> createState() => _AddProviderSheetState();
}

class _AddProviderSheetState extends State<_AddProviderSheet> {
  String _preset = 'opencode-go';
  late String _api;
  late final TextEditingController _name;
  String _error = '';

  @override
  void initState() {
    super.initState();
    final template = AgentProviderCatalog.find(_preset);
    _api = template.defaultApi;
    _name = TextEditingController(text: template.name);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _selectPreset(String id) {
    final template = AgentProviderCatalog.find(id);
    setState(() {
      _preset = id;
      _api = template.defaultApi;
      _name.text = template.name;
      _error = '';
    });
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '名称不能为空');
      return;
    }
    if (name.length > 30) {
      setState(() => _error = '名称不能超过 30 个字符');
      return;
    }
    Navigator.of(context).pop((preset: _preset, api: _api, name: name));
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final template = AgentProviderCatalog.find(_preset);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Material(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(QhRadii.lg),
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.lg,
                QhSpacing.sm,
                QhSpacing.lg,
                QhSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '添加提供商',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Symbols.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: QhSpacing.sm),
                  DropdownButtonFormField<String>(
                    key: ValueKey('provider-preset-$_preset'),
                    initialValue: _preset,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '预置提供商'),
                    items: [
                      for (final provider in AgentProviderCatalog.providers)
                        DropdownMenuItem(
                          value: provider.id,
                          child: Text(
                            provider.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) _selectPreset(value);
                    },
                  ),
                  const SizedBox(height: QhSpacing.sm),
                  DropdownButtonFormField<String>(
                    key: ValueKey('provider-api-$_preset-$_api'),
                    initialValue: _api,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '接口协议'),
                    items: [
                      for (final api in template.apis)
                        DropdownMenuItem(
                          value: api,
                          child: Text(
                            _protocolLabel(api),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() {
                          _api = value;
                          _error = '';
                        });
                      }
                    },
                  ),
                  const SizedBox(height: QhSpacing.sm),
                  TextField(
                    key: const ValueKey('provider-name-input'),
                    controller: _name,
                    maxLength: 30,
                    decoration: const InputDecoration(
                      labelText: '名称',
                      hintText: '给这个提供商起个名字',
                      counterText: '',
                    ),
                    onChanged: (_) => setState(() => _error = ''),
                  ),
                  if (_error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: QhSpacing.xs),
                      child: Text(
                        _error,
                        style: TextStyle(color: palette.highRed, fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: QhSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('取消'),
                      ),
                      const SizedBox(width: QhSpacing.xs),
                      FilledButton(onPressed: _submit, child: const Text('添加')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AgentPromptManagerPage extends ConsumerStatefulWidget {
  const AgentPromptManagerPage({super.key});

  @override
  ConsumerState<AgentPromptManagerPage> createState() =>
      _AgentPromptManagerPageState();
}

class _AgentPromptManagerPageState
    extends ConsumerState<AgentPromptManagerPage> {
  Future<void> _openEditor(AgentPromptItem? prompt) async {
    final controller = ref.read(agentHostControllerProvider.notifier);
    await showDialog<void>(
      context: context,
      builder: (_) => _PromptEditorDialog(
        initial: prompt,
        onSave: (label, content) => prompt == null
            ? controller.addPrompt(label, content)
            : controller.updatePrompt(prompt.id, label, content),
      ),
    );
  }

  Future<void> _delete(AgentPromptItem prompt) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除提示词？'),
        content: const Text('删除后不会再显示在助手空态。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref
          .read(agentHostControllerProvider.notifier)
          .deletePrompt(prompt.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prompts = ref.watch(agentHostControllerProvider).prompts;
    final palette = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text(
          '自定义提示词',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: '新建提示词',
            onPressed: () => _openEditor(null),
            icon: const Icon(Symbols.add_rounded),
          ),
        ],
      ),
      body: prompts.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(QhSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Symbols.chat_bubble_outline_rounded,
                      size: 40,
                      color: palette.muted,
                    ),
                    const SizedBox(height: QhSpacing.sm),
                    Text(
                      '暂无提示词',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: QhSpacing.md),
                    FilledButton(
                      onPressed: () => _openEditor(null),
                      child: const Text('新建提示词'),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                QhSpacing.sm,
                QhSpacing.md,
                QhSpacing.xl,
              ),
              itemCount: prompts.length,
              separatorBuilder: (_, _) => const SizedBox(height: QhSpacing.xs),
              itemBuilder: (context, index) {
                final prompt = prompts[index];
                return Material(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(QhRadii.lg),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: ValueKey('agent-prompt-${prompt.id}'),
                    contentPadding: const EdgeInsets.only(
                      left: QhSpacing.md,
                      right: QhSpacing.xxs,
                    ),
                    title: Text(
                      prompt.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      prompt.content,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => _openEditor(prompt),
                    trailing: PopupMenuButton<String>(
                      tooltip: '提示词 ${prompt.label} 的操作',
                      onSelected: (value) {
                        if (value == 'edit') {
                          _openEditor(prompt);
                        } else if (value == 'delete') {
                          _delete(prompt);
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'edit', child: Text('编辑')),
                        PopupMenuItem(value: 'delete', child: Text('删除')),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _PromptEditorDialog extends StatefulWidget {
  const _PromptEditorDialog({required this.initial, required this.onSave});

  final AgentPromptItem? initial;
  final Future<String?> Function(String label, String content) onSave;

  @override
  State<_PromptEditorDialog> createState() => _PromptEditorDialogState();
}

class _PromptEditorDialogState extends State<_PromptEditorDialog> {
  late final TextEditingController _label;
  late final TextEditingController _content;
  bool _saving = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.initial?.label ?? '');
    _content = TextEditingController(text: widget.initial?.content ?? '');
  }

  @override
  void dispose() {
    _label.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final validation = AgentPromptRules.validate(_label.text, _content.text);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    final error = await widget.onSave(_label.text, _content.text);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return AlertDialog(
      title: Text(widget.initial == null ? '新建提示词' : '编辑提示词'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('agent-prompt-label'),
              controller: _label,
              autofocus: widget.initial == null,
              maxLength: AgentPromptRules.labelMaxLength,
              decoration: const InputDecoration(
                labelText: '标签',
                hintText: '请输入提示词标签',
              ),
              onChanged: (_) => setState(() => _error = ''),
            ),
            const SizedBox(height: QhSpacing.xs),
            TextField(
              key: const ValueKey('agent-prompt-content'),
              controller: _content,
              minLines: 4,
              maxLines: 8,
              maxLength: AgentPromptRules.contentMaxLength,
              decoration: const InputDecoration(
                labelText: '内容',
                hintText: '请输入提示词内容',
              ),
              onChanged: (_) => setState(() => _error = ''),
            ),
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: QhSpacing.xs),
                child: Text(
                  _error,
                  style: TextStyle(color: palette.highRed, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中…' : '保存'),
        ),
      ],
    );
  }
}

class AgentSystemPromptPage extends ConsumerStatefulWidget {
  const AgentSystemPromptPage({super.key});

  @override
  ConsumerState<AgentSystemPromptPage> createState() =>
      _AgentSystemPromptPageState();
}

class _AgentSystemPromptPageState extends ConsumerState<AgentSystemPromptPage> {
  late final TextEditingController _prompt;
  bool _saving = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _prompt = TextEditingController(
      text: ref.read(agentHostControllerProvider).settings.promptTemplate,
    );
  }

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    if (value.length > AgentPromptTemplate.maxLength) {
      final truncated = value.substring(0, AgentPromptTemplate.maxLength);
      _prompt.value = TextEditingValue(
        text: truncated,
        selection: TextSelection.collapsed(offset: truncated.length),
      );
    }
    setState(() => _error = '');
  }

  void _insertVariable(String name) {
    final macro = '{{$name}}';
    final text = _prompt.text;
    final selection = _prompt.selection;
    final start = selection.isValid
        ? selection.start.clamp(0, text.length)
        : text.length;
    final end = selection.isValid
        ? selection.end.clamp(start, text.length)
        : start;
    final before = text.substring(0, start);
    final after = text.substring(end);
    final prefix = before.isNotEmpty && !RegExp(r'\s$').hasMatch(before)
        ? ' '
        : '';
    final suffix = after.isNotEmpty && !RegExp(r'^\s').hasMatch(after)
        ? ' '
        : '';
    final insertion = '$prefix$macro$suffix';
    final next = '$before$insertion$after';
    if (next.length > AgentPromptTemplate.maxLength) {
      setState(() => _error = '提示词不能超过 ${AgentPromptTemplate.maxLength} 个字符');
      return;
    }
    final cursor = before.length + insertion.length;
    _prompt.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: cursor),
    );
    setState(() => _error = '');
  }

  Future<void> _save() async {
    final validation = AgentPromptTemplate.validate(_prompt.text);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    final saved = await ref
        .read(agentHostControllerProvider.notifier)
        .savePromptTemplate(_prompt.text);
    if (!mounted) return;
    if (!saved) {
      setState(() {
        _saving = false;
        _error = ref.read(agentHostControllerProvider).error;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 76,
        leading: TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        title: const Text(
          '自定义系统提示词',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中…' : '保存'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.md,
          QhSpacing.sm,
          QhSpacing.md,
          QhSpacing.xl,
        ),
        children: [
          Text(
            '追加在系统规则之后，不能覆盖时间、审批和工具规则；仅保存在本机。',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
          ),
          const SizedBox(height: QhSpacing.sm),
          QhSectionCard(
            margin: EdgeInsets.zero,
            children: [
              Padding(
                padding: const EdgeInsets.all(QhSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('agent-system-prompt'),
                      controller: _prompt,
                      minLines: 6,
                      maxLines: 14,
                      decoration: InputDecoration(
                        labelText: '指令',
                        hintText: '例如：回答先给结论，再给必要步骤。',
                        helper: Text(
                          '${_prompt.text.length}/${AgentPromptTemplate.maxLength}',
                        ),
                      ),
                      onChanged: _onChanged,
                    ),
                    const SizedBox(height: QhSpacing.xs),
                    Wrap(
                      spacing: QhSpacing.xs,
                      runSpacing: QhSpacing.xs,
                      children: [
                        for (final variable in AgentPromptTemplate.variables)
                          ActionChip(
                            key: ValueKey(
                              'agent-system-variable-${variable.$1}',
                            ),
                            label: Text('{{${variable.$1}}}'),
                            onPressed: () => _insertVariable(variable.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: QhSpacing.sm),
                    for (final variable in AgentPromptTemplate.variables)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          '{{${variable.$1}}}：${variable.$2}',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: palette.muted),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.sm),
              child: Text(
                _error,
                style: TextStyle(color: palette.highRed, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}

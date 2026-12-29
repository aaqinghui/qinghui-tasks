// Agent settings pages for providers, credentials, tools and prompt library.
// Credentials are written only through the platform secure store; endpoint
// binding and provider profile changes invalidate stale runtime sessions.
import 'dart:async';
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/agent_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/agent.dart';
import '../../platform/agent_connectivity.dart';

part 'assistant_add_model.dart';
part 'assistant_connection_fields.dart';
part 'assistant_model_picker.dart';
part 'assistant_prompt_settings.dart';
part 'assistant_provider_settings.dart';
part 'assistant_settings_overview.dart';
part 'assistant_tool_settings_page.dart';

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
  bool _saving = false;
  bool _probing = false;
  bool? _reachable;

  int _probeEpoch = 0;
  String? _keyOrigin;
  bool _needsKey = false;
  bool _needsReconnect = false;
  final _nameFocus = FocusNode();
  final _scroll = ScrollController();

  String get _endpoint => AgentProviderCatalog.chatBaseUrl(_baseUrl.text, _api);
  String? get _origin => AgentProviderCatalog.credentialOrigin(_endpoint);

  // Returning to the saved origin may reuse its trusted credential. Never
  // resurrect the discarded draft, even when the URL returns to its old value.
  bool _requiresReplacement(
    AgentHostState state,
    AgentProviderProfileConfig profile,
  ) {
    if (!state.keyProfileIds.contains(profile.id)) return _needsKey;
    return _origin != AgentProviderCatalog.credentialOrigin(profile.baseUrl);
  }

  void _connectionEdited() {
    _probeEpoch++;
    _probing = false;
    _reachable = null;
    _localError = '';
    _needsReconnect = false;
    // Only discard a draft secret. An address edit must never touch the vault.
    if (_apiKey.text.isNotEmpty && (_origin == null || _origin != _keyOrigin)) {
      _apiKey.clear();
      _keyOrigin = null;
      _apiKeyVisible = false;
      _needsKey = true;
    }
  }

  Future<void> _checkEndpoint() async {
    if (_probing || _saving) return;
    final epoch = ++_probeEpoch;
    setState(() {
      _probing = true;
      _reachable = null;
    });
    final probe = ref.read(agentAddressProbeProvider);
    final reachable = await probe(_endpoint);
    if (!mounted || epoch != _probeEpoch) return;
    setState(() {
      _probing = false;
      _reachable = reachable;
    });
  }

  bool _apiKeyVisible = false;
  bool _searchOpen = false;
  bool _advancedOpen = false;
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
  }

  @override
  void dispose() {
    _nameFocus.dispose();
    _scroll.dispose();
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
      _connectionEdited();
    });
  }

  Future<bool> _save({bool forRefresh = false}) async {
    if (_saving) return false;
    if (!forRefresh) FocusScope.of(context).unfocus();
    final state = ref.read(agentHostControllerProvider);
    final profile = _findProfile(state.providerProfiles, _profileId);
    if (profile == null) {
      setState(() => _localError = '提供商不存在');
      return false;
    }
    final name = _name.text.trim();
    final url = _baseUrl.text.trim();
    if (name.isEmpty || name.length > 30) {
      setState(() {
        _advancedOpen = true;
        _localError = name.isEmpty ? '名称不能为空' : '名称不能超过 30 个字符';
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
      if (!forRefresh) _nameFocus.requestFocus();
      return false;
    }
    if (_origin == null) {
      setState(() => _localError = '模型 API 地址格式不正确');
      return false;
    }
    if ((_apiKey.text.trim().isEmpty && _requiresReplacement(state, profile)) ||
        (_apiKey.text.trim().isNotEmpty && _keyOrigin != _origin)) {
      setState(() => _localError = '模型 API 地址已变更，请重新填写 API Key');
      return false;
    }
    if (_models.isEmpty && !forRefresh) {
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
      _needsReconnect = false;
    });
    final controller = ref.read(agentHostControllerProvider.notifier);
    try {
      final ok = await controller.updateProviderProfile(
        profileId: _profileId,
        name: name,
        api: _api,
        baseUrl: url,
        model: _selectedModel,
        models: _models,
        apiKey: _apiKey.text,
        allowEmptyModels: forRefresh,
      );
      if (!mounted) return false;
      if (!ok) {
        setState(
          () => _localError = ref.read(agentHostControllerProvider).error,
        );
        return false;
      }
      _apiKey.clear();
      _apiKeyVisible = false;
      _keyOrigin = null;
      _baseUrl.text = _endpoint;
      if (profile.enabled && state.activeProfileId != _profileId) {
        final activated = await controller.selectProviderProfile(_profileId);
        if (!mounted) return false;
        if (!activated) {
          setState(() => _localError = '配置已保存，切换提供商失败，请重试');
          return false;
        }
      }
      final current = ref.read(agentHostControllerProvider);
      if (current.activeProfileId == _profileId &&
          current.started &&
          !current.ready) {
        setState(() {
          _needsReconnect = true;
          _localError = '配置已保存，重连后生效';
        });
        return false;
      }
      if (!forRefresh && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
      return true;
    } catch (_) {
      if (mounted) setState(() => _localError = '保存失败，请重试');
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _hasDraft(AgentProviderProfileConfig profile) =>
      _apiKey.text.isNotEmpty ||
      _name.text != profile.name ||
      _api != profile.api ||
      _baseUrl.text != profile.baseUrl ||
      _selectedModel != profile.selectedModel ||
      _models.length != profile.models.length ||
      _models.asMap().entries.any(
        (e) =>
            e.value.id != profile.models[e.key].id ||
            e.value.name != profile.models[e.key].name,
      );

  Future<void> _openProviders() async {
    final profile = _findProfile(
      ref.read(agentHostControllerProvider).providerProfiles,
      _profileId,
    );
    if (profile != null && _hasDraft(profile)) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('有未保存的改动'),
          content: const Text('切换或新增提供商将放弃这些改动。直接返回会保留输入。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('继续编辑'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('查看提供商'),
            ),
          ],
        ),
      );
      if (!mounted || proceed != true) return;
    }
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
    final selected = await showModalBottomSheet<AgentProfileModel>(
      context: context,
      useSafeArea: true,
      enableDrag: false,
      isScrollControlled: true,
      sheetAnimationStyle: qhSheetMotion(context),
      backgroundColor: QhPalette.of(context).surface,
      builder: (_) => _ModelPicker(
        profileId: _profileId,
        provider: _template.id,
        api: _api,
        endpoint: AgentProviderCatalog.chatBaseUrl(_baseUrl.text, _api),
        // A new key can identify a different account at the same endpoint.
        // Keep the key in the form and expose only whether it is unsaved.
        hasPendingKey: () => !mounted || _apiKey.text.trim().isNotEmpty,
        added: {for (final model in _models) model.id},
        onRefresh: _refreshRemoteModels,
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      if (_models.every((model) => model.id != selected.id)) {
        _models.add(selected);
      }
      if (_selectedModel.isEmpty) _selectedModel = selected.id;
      _search.clear();
      _searchOpen = false;
      _localError = '';
    });
  }

  Future<String> _refreshRemoteModels() async {
    // The transport reads the saved active profile. Only the picker's explicit
    // confirmation may persist a draft before the first model is available.
    if (!mounted ||
        ref.read(agentHostControllerProvider).activeProfileId != _profileId) {
      return '请先切换到此提供商';
    }
    if (!await _save(forRefresh: true)) return _localError;
    if (!mounted ||
        ref.read(agentHostControllerProvider).activeProfileId != _profileId) {
      return '提供商已更改，请重新打开';
    }
    // Catalog loading is cancellable navigation; only the local commit locks the sheet.
    unawaited(ref.read(agentHostControllerProvider.notifier).requestModels());
    return '';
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
          leadingWidth: QhControl.minTouch + QhSpacing.xxl,
          leading: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          title: const Text('模型与连接'),
        ),
        body: Center(
          child: SingleChildScrollView(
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
    final text = Theme.of(context).textTheme;
    final secondary = text.bodySmall?.copyWith(color: palette.mutedStrong);
    final shownError = _localError.isNotEmpty ? _localError : state.error;
    final editingActive = profile.id == state.activeProfileId;
    final connection = editingActive
        ? _overviewConnectionStatus(context, state)
        : (
            label: profile.enabled ? '已启用' : '未启用',
            color: profile.enabled ? palette.green : palette.muted,
            showError: false,
          );

    final edited =
        _api != profile.api ||
        _endpoint != profile.baseUrl ||
        _apiKey.text.isNotEmpty;
    final requiresReplacement = _requiresReplacement(state, profile);
    return _SubmissionGuard(
      busy: _saving,
      child: Scaffold(
        appBar: AppBar(
          leadingWidth: QhControl.minTouch + QhSpacing.xxl,
          leading: TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          title: const Text('模型与连接'),
          actions: [
            TextButton(
              onPressed: _saving
                  ? null
                  : () async {
                      final saved = await _save();
                      if (!saved && mounted && _scroll.hasClients) {
                        _scroll.jumpTo(0);
                      }
                    },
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
        body: SafeArea(
          top: false,
          child: ListTileTheme(
            data: ListTileTheme.of(context).copyWith(
              titleTextStyle: text.bodyLarge?.copyWith(color: palette.ink),
              subtitleTextStyle: secondary,
              iconColor: palette.mutedStrong,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.md,
              ),
            ),
            child: ListView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                0,
                QhSpacing.md,
                QhSpacing.xxl,
              ),
              children: [
                if (shownError.isNotEmpty) _ErrorBanner(shownError),
                if (_needsReconnect)
                  TextButton(
                    onPressed: () async {
                      if (_saving) return;
                      setState(() => _saving = true);
                      try {
                        await ref
                            .read(agentHostControllerProvider.notifier)
                            .reconnect();
                        if (mounted &&
                            ref.read(agentHostControllerProvider).ready) {
                          setState(() {
                            _needsReconnect = false;
                            _localError = '';
                          });
                        }
                      } finally {
                        if (mounted) setState(() => _saving = false);
                      }
                    },
                    child: const Text('重连'),
                  ),
                const QhSettingsSectionTitle('模型提供商'),
                QhSectionCard(
                  margin: EdgeInsets.zero,
                  children: [
                    Tooltip(
                      message: '提供商列表',
                      child: ListTile(
                        title: Text(
                          _name.text.trim().isEmpty
                              ? profile.name
                              : _name.text.trim(),
                        ),
                        subtitle: Text(
                          edited ? '未保存' : connection.label,
                          style: secondary?.copyWith(
                            color: edited
                                ? palette.mutedStrong
                                : connection.color,
                          ),
                        ),
                        trailing: const Icon(Symbols.chevron_right_rounded),
                        onTap: _saving ? null : _openProviders,
                      ),
                    ),
                    _ProtocolSection(
                      expanded: _advancedOpen,
                      label: _protocolLabel(_api),
                      onTap: () {
                        if (_advancedOpen) FocusScope.of(context).unfocus();
                        setState(() => _advancedOpen = !_advancedOpen);
                      },
                      child: Column(
                        children: [
                          TextField(
                            key: const ValueKey('agent-provider-name'),
                            controller: _name,
                            focusNode: _nameFocus,
                            maxLength: 30,
                            decoration: const InputDecoration(
                              labelText: '显示名称',
                              counterText: '',
                            ),
                            onChanged: (_) => setState(() => _localError = ''),
                          ),
                          const SizedBox(height: QhSpacing.xs),
                          QhChoiceField<String>(
                            key: ValueKey('agent-api-$_api'),
                            value: _api,
                            label: '接口协议',
                            shortMenu: true,
                            choices: {
                              for (final api in _template.apis)
                                api: _protocolLabel(api),
                            },
                            onChanged: _selectApi,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const QhSettingsSectionTitle('接口与密钥'),
                QhSectionCard(
                  margin: EdgeInsets.zero,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(QhSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _baseUrl,
                            keyboardType: TextInputType.url,
                            decoration: _connectionDecoration(context).copyWith(
                              labelText: 'API 地址',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              hintText: 'https://',
                            ),
                            onChanged: (_) => setState(_connectionEdited),
                          ),
                          if (AgentProviderCatalog.chatBaseUrl(
                                _baseUrl.text,
                                _api,
                              ) !=
                              _baseUrl.text.trim())
                            Text(
                              'System One 用于分类。保存后将使用 OpenCode Go 的 openai/v1 对话接口。',
                              style: secondary,
                            ),
                          const Divider(height: QhSpacing.lg),
                          TextField(
                            key: const ValueKey('agent-api-key'),
                            controller: _apiKey,
                            obscureText: !_apiKeyVisible,
                            enableSuggestions: false,
                            autocorrect: false,
                            decoration: _connectionDecoration(context).copyWith(
                              labelText: 'API Key',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              hintText: requiresReplacement
                                  ? '请重新填写 API Key'
                                  : keyStored
                                  ? '已保存，留空不修改'
                                  : '请输入 API Key',
                              suffixIcon: IconButton(
                                tooltip: _apiKeyVisible
                                    ? '隐藏 API Key'
                                    : '显示 API Key',
                                onPressed: () => setState(
                                  () => _apiKeyVisible = !_apiKeyVisible,
                                ),
                                icon: Icon(
                                  _apiKeyVisible
                                      ? Symbols.visibility_off_rounded
                                      : Symbols.visibility_rounded,
                                ),
                              ),
                            ),
                            onChanged: (value) => setState(() {
                              _keyOrigin = _origin;
                              if (value.trim().isNotEmpty) _needsKey = false;
                              _localError = '';
                            }),
                          ),
                          const SizedBox(height: QhSpacing.sm),
                          _AddressTest(
                            probing: _probing,
                            reachable: _reachable,
                            onTest: _checkEndpoint,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const Expanded(child: QhSettingsSectionTitle('已添加模型')),
                    if (_models.isNotEmpty)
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
                      tooltip: '添加模型',
                      onPressed: _saving ? null : _addModel,
                      icon: const Icon(Symbols.add_rounded),
                    ),
                  ],
                ),
                QhSectionCard(
                  margin: EdgeInsets.zero,
                  children: [
                    if (_searchOpen && _models.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(QhSpacing.sm),
                        child: TextField(
                          controller: _search,
                          autofocus: true,
                          decoration: const InputDecoration(
                            hintText: '搜索模型',
                            prefixIcon: Icon(Symbols.search_rounded),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    if (visibleModels.isEmpty)
                      ListTile(
                        title: Text(
                          _models.isEmpty ? '还没有模型' : '没有匹配的模型',
                          style: secondary,
                        ),
                      ),
                    for (final model in visibleModels)
                      ListTile(
                        selected: model.id == _selectedModel,
                        selectedColor: palette.primary,
                        leading: Icon(
                          model.id == _selectedModel
                              ? Symbols.check_circle_rounded
                              : Symbols.radio_button_unchecked_rounded,
                        ),
                        title: Text(model.displayName),
                        subtitle: model.displayName == model.id
                            ? null
                            : Text(model.id),
                        trailing: IconButton(
                          tooltip: '移除模型',
                          onPressed: _saving ? null : () => _removeModel(model),
                          icon: Icon(
                            Symbols.delete_outline_rounded,
                            color: palette.mutedStrong,
                          ),
                        ),
                        onTap: _saving
                            ? null
                            : () {
                                setState(() {
                                  _selectedModel = model.id;
                                  _localError = '';
                                });
                              },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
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

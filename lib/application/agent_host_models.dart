// Runtime refresh for model catalogs.
// The host retains workspace ownership, credentials and lifecycle.
// Public commands still dispatch through AgentHostController.
part of 'agent_controller.dart';

extension _AgentHostModels on AgentHostController {
  Future<void> _implRequestModels() async {
    await ensureStarted();
    if (!_hostRef.mounted) return;
    if (!_hostState.settings.hasApiKey) {
      _hostState = _hostState.copyWith(
        modelsLoading: false,
        modelsError: '请先保存 API Key，再刷新模型列表',
      );
      return;
    }
    _modelsTimeout?.cancel();
    _hostState = _hostState.copyWith(modelsLoading: true, modelsError: '');
    // Event callbacks already check the generation. The request Future and
    // its timer can independently complete after a connection change.
    final generation = _generation;
    bool current() =>
        _hostRef.mounted &&
        generation == _generation &&
        _hostState.modelsLoading;
    try {
      await _transport?.requestModels();
    } catch (_) {
      if (current()) {
        _hostState = _hostState.copyWith(
          modelsLoading: false,
          modelsError: '无法发起模型列表请求，请重试',
        );
      }
      return;
    }
    if (!current()) return;
    _modelsTimeout = Timer(const Duration(seconds: 20), () {
      if (!current()) return;
      _hostState = _hostState.copyWith(
        modelsLoading: false,
        modelsError: '模型列表刷新超时，请检查网络后重试',
      );
    });
  }

  List<AgentCustomModel> _readLegacyCustomModels() {
    final raw = _preferences.getString(_customModelsKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final models = <AgentCustomModel>[];
      for (final value in decoded) {
        final model = AgentCustomModel.fromJson(value);
        if (model != null) models.add(model);
      }
      return _normalizeCustomModels(models);
    } on FormatException {
      return const [];
    }
  }

  List<AgentCustomModel> _normalizeCustomModels(List<AgentCustomModel> source) {
    final result = <AgentCustomModel>[];
    final seen = <String>{};
    for (final model in source) {
      final profile = AgentProviderCatalog.providers
          .where((item) => item.id == model.provider)
          .firstOrNull;
      final id = model.id.trim();
      if (profile == null || !profile.apis.contains(model.api) || id.isEmpty) {
        continue;
      }
      final key = '${model.provider}\u0000${model.api}\u0000$id';
      if (!seen.add(key)) continue;
      final name = model.name.trim().isEmpty ? id : model.name.trim();
      result.add(
        AgentCustomModel(
          provider: model.provider,
          api: model.api,
          id: id,
          name: name,
        ),
      );
      if (result.length >= 200) break;
    }
    return result;
  }

  List<AgentProfileModel> _normalizeProfileModels(
    Iterable<AgentProfileModel> source,
  ) {
    final result = <AgentProfileModel>[];
    final seen = <String>{};
    for (final model in source) {
      final id = _truncate(model.id.trim(), 100);
      if (id.isEmpty || !seen.add(id)) continue;
      final name = _truncate(model.name.trim(), 100);
      result.add(AgentProfileModel(id: id, name: name.isEmpty ? id : name));
      if (result.length >= 200) break;
    }
    return result;
  }

  List<AgentProfileModel> _modelsFromCustom(
    List<AgentCustomModel> source, {
    required String preset,
    required String api,
    String selectedModel = '',
  }) {
    final result = <AgentProfileModel>[];
    final seen = <String>{};
    for (final model in source) {
      if (model.provider != preset || model.api != api) continue;
      final id = _truncate(model.id.trim(), 100);
      if (id.isEmpty || !seen.add(id)) continue;
      final name = _truncate(model.name.trim(), 100);
      result.add(AgentProfileModel(id: id, name: name.isEmpty ? id : name));
      if (result.length >= 200) break;
    }
    final selected = _truncate(selectedModel.trim(), 100);
    if (selected.isNotEmpty && seen.add(selected) && result.length < 200) {
      result.add(AgentProfileModel(id: selected, name: selected));
    }
    return result;
  }

  Uri? _parseApiUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return null;
    return uri;
  }

  String? _endpointOrNull(String raw) {
    final uri = _parseApiUrl(raw);
    return uri == null ? null : _credentialEndpoint(uri);
  }

  String _nextProfileId(
    String preset,
    List<AgentProviderProfileConfig> profiles,
  ) {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    var suffix = 0;
    var candidate = 'profile-$preset-$stamp';
    while (profiles.any((profile) => profile.id == candidate)) {
      suffix++;
      candidate = 'profile-$preset-$stamp-$suffix';
    }
    return candidate;
  }

  String _uniqueProfileName(
    List<AgentProviderProfileConfig> profiles,
    String base,
  ) {
    final wanted = base.trim().isEmpty ? '提供商' : _truncate(base.trim(), 30);
    bool exists(String name) => profiles.any(
      (profile) => profile.name.toLowerCase() == name.toLowerCase(),
    );
    if (!exists(wanted)) return wanted;
    var index = 2;
    while (true) {
      final suffix = ' $index';
      final candidate = '${_truncate(wanted, 30 - suffix.length)}$suffix';
      if (!exists(candidate)) return candidate;
      index++;
    }
  }

  String _truncate(String value, int maxLength) {
    if (maxLength <= 0) return '';
    return value.length <= maxLength ? value : value.substring(0, maxLength);
  }

  String _encodeProfiles(List<AgentProviderProfileConfig> profiles) {
    return jsonEncode([for (final profile in profiles) profile.toJson()]);
  }

  String _encodeLegacyModels(AgentProviderProfileConfig profile) {
    return jsonEncode([
      for (final model in profile.models)
        AgentCustomModel(
          provider: profile.preset,
          api: profile.api,
          id: model.id,
          name: model.displayName,
        ).toJson(),
    ]);
  }

  void _writeProfilesSync(
    List<AgentProviderProfileConfig> profiles,
    String activeId,
    AgentProviderProfileConfig active,
  ) {
    unawaited(_preferences.setString(_profilesKey, _encodeProfiles(profiles)));
    unawaited(_preferences.setString(_activeProfileKey, activeId));
    _writeLegacyProfileSync(active);
  }

  void _syncLegacyFromProfileSync(
    List<AgentProviderProfileConfig> profiles,
    String activeId,
    AgentProviderProfileConfig active,
  ) {
    _writeProfilesSync(profiles, activeId, active);
  }

  void _writeLegacyProfileSync(AgentProviderProfileConfig profile) {
    unawaited(_preferences.setString(_providerKey, profile.preset));
    unawaited(_preferences.setString(_providerNameKey, profile.name));
    unawaited(_preferences.setString(_apiKey, profile.api));
    unawaited(_preferences.setString(_baseUrlKey, profile.baseUrl));
    unawaited(_preferences.setString(_modelKey, profile.selectedModel));
    unawaited(
      _preferences.setString(_customModelsKey, _encodeLegacyModels(profile)),
    );
  }

  Future<void> _writeProfilesAsync(
    List<AgentProviderProfileConfig> profiles,
    String activeId,
    AgentProviderProfileConfig active,
  ) async {
    await _preferences.setString(_profilesKey, _encodeProfiles(profiles));
    await _preferences.setString(_activeProfileKey, activeId);
    await _preferences.setString(_providerKey, active.preset);
    await _preferences.setString(_providerNameKey, active.name);
    await _preferences.setString(_apiKey, active.api);
    await _preferences.setString(_baseUrlKey, active.baseUrl);
    await _preferences.setString(_modelKey, active.selectedModel);
    await _preferences.setString(_customModelsKey, _encodeLegacyModels(active));
  }

  ({Set<String> profiles, Set<String> providers}) _keySets(
    List<AgentProviderProfileConfig> profiles,
    Set<String> keyProfileIds,
  ) {
    final availableProfiles = <String>{};
    final availableProviders = <String>{};
    for (final profile in profiles) {
      if (!keyProfileIds.contains(profile.id)) continue;
      availableProfiles.add(profile.id);
      availableProviders.add(profile.preset);
    }
    return (profiles: availableProfiles, providers: availableProviders);
  }

  void _invalidateProfileKeyState(String profileId) {
    if (!_hostRef.mounted) return;
    final nextIds = {..._hostState.keyProfileIds}..remove(profileId);
    final keys = _keySets(_hostState.providerProfiles, nextIds);
    _hostState = _hostState.copyWith(
      keyProfileIds: keys.profiles,
      keyProviders: keys.providers,
      settings: _hostState.activeProfileId == profileId
          ? _hostState.settings.copyWith(hasApiKey: false)
          : _hostState.settings,
    );
  }

  Future<void> _mirrorLegacyKey(AgentProviderProfileConfig profile) async {
    try {
      final key = await _credentials.read(_profileCredentialKey(profile.id));
      if (key == null || key.isEmpty) return;
      await _credentials.write(_legacyCredentialKey(profile.preset), key);
      final endpoint = _preferences.getString(_profileEndpointKey(profile.id));
      if (endpoint != null) {
        await _preferences.setString(
          _legacyEndpointKey(profile.preset),
          endpoint,
        );
      }
    } catch (_) {
      // The profile-specific entry remains authoritative for runtime reads.
    }
  }
}

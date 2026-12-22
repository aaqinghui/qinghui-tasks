// Provider profile initialization and active profile resolution.
// The host retains workspace ownership, credentials and lifecycle.
// Public commands still dispatch through AgentHostController.
part of 'agent_controller.dart';

extension _AgentHostProfiles on AgentHostController {
  List<AgentProviderProfileConfig> _initializeProfiles() {
    final raw = _preferences.getString(_profilesKey);
    if (_preferences.containsKey(_profilesKey)) {
      var profiles = _decodeProfiles(raw);
      if (profiles.isEmpty) {
        if ((raw ?? '').trim() == '[]' || !_hasLegacyConfig()) {
          unawaited(_preferences.remove(_legacyMigrationKey));
          return const [];
        }
      } else {
        if (!profiles.any((profile) => profile.enabled)) {
          profiles = [
            profiles.first.copyWith(enabled: true),
            ...profiles.skip(1),
          ];
        }
        var activeId = _preferences.getString(_activeProfileKey) ?? '';
        var active = _profileById(profiles, activeId);
        if (active == null || !active.enabled) {
          active = _selectActiveProfile(profiles, activeId);
        }
        activeId = active.id;
        final migrationMarker =
            _preferences.getString(_legacyMigrationKey) ?? '';
        if (migrationMarker.isNotEmpty) {
          if (_profileById(profiles, migrationMarker) != null) {
            _legacyMigrationProfileId = migrationMarker;
          } else {
            unawaited(_preferences.remove(_legacyMigrationKey));
          }
        }
        if (raw == null ||
            _preferences.getString(_activeProfileKey) != activeId ||
            raw != _encodeProfiles(profiles)) {
          _writeProfilesSync(profiles, activeId, active);
        } else {
          _syncLegacyFromProfileSync(profiles, activeId, active);
        }
        return profiles;
      }
    }

    if (!_hasLegacyConfig()) {
      unawaited(_preferences.setString(_profilesKey, '[]'));
      unawaited(_preferences.setString(_activeProfileKey, ''));
      unawaited(_preferences.remove(_legacyMigrationKey));
      return const [];
    }

    final template = AgentProviderCatalog.find(
      _preferences.getString(_providerKey) ?? 'opencode-go',
    );
    final storedApi = _preferences.getString(_apiKey) ?? template.defaultApi;
    final api = template.apis.contains(storedApi)
        ? storedApi
        : template.defaultApi;
    final storedUrl = (_preferences.getString(_baseUrlKey) ?? '').trim();
    final baseUrl = storedUrl.isEmpty ? template.baseUrlFor(api) : storedUrl;
    final storedModel = _preferences.getString(_modelKey);
    final model = storedModel == null
        ? _defaultModelFor(template.id)
        : storedModel.trim();
    final storedName = (_preferences.getString(_providerNameKey) ?? '').trim();
    final name = storedName.isEmpty ? template.name : _truncate(storedName, 30);
    final models = _modelsFromCustom(
      _readLegacyCustomModels(),
      preset: template.id,
      api: api,
      selectedModel: model,
    );
    final profile = AgentProviderProfileConfig(
      id: _nextProfileId(template.id, const []),
      preset: template.id,
      name: name,
      api: api,
      baseUrl: AgentProviderCatalog.chatBaseUrl(baseUrl, api),
      selectedModel: model,
      models: models,
      enabled: true,
    );
    _legacyMigrationProfileId = profile.id;
    unawaited(_preferences.setString(_legacyMigrationKey, profile.id));
    final next = [profile];
    _writeProfilesSync(next, profile.id, profile);
    return next;
  }

  bool _hasLegacyConfig() {
    return const [
      _providerKey,
      _providerNameKey,
      _apiKey,
      _baseUrlKey,
      _modelKey,
      _customModelsKey,
    ].any(_preferences.containsKey);
  }

  List<AgentProviderProfileConfig> _decodeProfiles(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const [];
    }
    if (decoded is! List) return const [];
    final result = <AgentProviderProfileConfig>[];
    final seen = <String>{};
    for (final value in decoded) {
      final profile = AgentProviderProfileConfig.fromJson(value);
      if (profile == null || !seen.add(profile.id)) continue;
      final models = _normalizeProfileModels(profile.models);
      var selected = profile.selectedModel.trim();
      if (selected.isNotEmpty &&
          models.every((model) => model.id != selected)) {
        selected = '';
      }
      result.add(
        AgentProviderProfileConfig(
          id: profile.id,
          preset: profile.preset,
          name: profile.name,
          api: profile.api,
          baseUrl: AgentProviderCatalog.chatBaseUrl(
            profile.baseUrl,
            profile.api,
          ),
          selectedModel: selected,
          models: models,
          enabled: profile.enabled,
        ),
      );
      if (result.length >= 100) break;
    }
    return result;
  }

  AgentProviderProfileConfig _selectActiveProfile(
    List<AgentProviderProfileConfig> profiles, [
    String? requestedId,
  ]) {
    if (profiles.isEmpty) {
      throw StateError('助手提供商配置为空');
    }
    final requested = _profileById(profiles, requestedId ?? '');
    if (requested != null && requested.enabled) return requested;
    for (final profile in profiles) {
      if (profile.enabled) return profile;
    }
    return profiles.first;
  }

  String _activeProfileIdFrom(
    List<AgentProviderProfileConfig> profiles,
    String requestedId,
  ) {
    return _selectActiveProfile(profiles, requestedId).id;
  }

  AgentProviderProfileConfig? _profileById(
    List<AgentProviderProfileConfig> profiles,
    String id,
  ) {
    for (final profile in profiles) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  AgentProviderProfileConfig? _activeProfile() {
    final active = _profileById(
      _hostState.providerProfiles,
      _hostState.activeProfileId,
    );
    return active ??
        (_hostState.providerProfiles.isEmpty
            ? null
            : _selectActiveProfile(_hostState.providerProfiles));
  }
}

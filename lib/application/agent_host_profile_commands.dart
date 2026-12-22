// Provider profile mutation and model selection through the host state.
// The host retains workspace ownership, credentials and lifecycle.
// Public commands still dispatch through AgentHostController.
part of 'agent_controller.dart';

extension _AgentHostProfileCommands on AgentHostController {
  AgentModelSettings _settingsForProfile(
    AgentProviderProfileConfig profile, {
    required bool hasApiKey,
  }) {
    final enabledRaw = _preferences.getStringList(_enabledToolsKey);
    final enabled = enabledRaw == null
        ? AgentToolCatalog.names
        : enabledRaw.where(AgentToolCatalog.names.contains).toSet();
    return AgentModelSettings(
      provider: profile.preset,
      providerName: profile.name,
      api: profile.api,
      baseUrl: profile.baseUrl,
      model: profile.selectedModel,
      thinkingLevel: _normalizedThinking(_preferences.getString(_thinkingKey)),
      promptTemplate: _preferences.getString(_promptKey) ?? '',
      enabledTools: enabled,
      customModels: [
        for (final model in profile.models)
          AgentCustomModel(
            provider: profile.preset,
            api: profile.api,
            id: model.id,
            name: model.displayName,
          ),
      ],
      hasApiKey: hasApiKey,
    );
  }

  AgentModelSettings _emptySettings() {
    final enabledRaw = _preferences.getStringList(_enabledToolsKey);
    final enabled = enabledRaw == null
        ? AgentToolCatalog.names
        : enabledRaw.where(AgentToolCatalog.names.contains).toSet();
    return AgentModelSettings(
      providerName: '',
      baseUrl: '',
      model: '',
      thinkingLevel: _normalizedThinking(_preferences.getString(_thinkingKey)),
      promptTemplate: _preferences.getString(_promptKey) ?? '',
      enabledTools: enabled,
      customModels: const [],
      hasApiKey: false,
    );
  }

  String _defaultModelFor(String provider) {
    return provider == 'opencode-go' ? 'deepseek-v4.1-flash' : '';
  }

  String _normalizedThinking(String? value) {
    return value != null && _thinkingLevels.contains(value) ? value : 'medium';
  }

  Future<bool> _implSaveSettings({
    required String provider,
    required String api,
    required String baseUrl,
    required String model,
    required String thinkingLevel,
    required String promptTemplate,
    String apiKey = '',
    List<AgentCustomModel>? customModels,
  }) async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!_hostRef.mounted) return false;
    final template = AgentProviderCatalog.find(provider);
    if (!template.apis.contains(api)) {
      _hostState = _hostState.copyWith(error: '接口协议不受当前提供商支持');
      return false;
    }
    if (!_thinkingLevels.contains(thinkingLevel)) {
      _hostState = _hostState.copyWith(error: '思考程度参数无效');
      return false;
    }
    final normalizedUrl = AgentProviderCatalog.chatBaseUrl(baseUrl, api);
    final uri = _parseApiUrl(normalizedUrl);
    if (uri == null) {
      _hostState = _hostState.copyWith(error: '模型 API 地址格式不正确');
      return false;
    }
    final normalizedModel = model.trim();
    if (normalizedModel.isEmpty) {
      _hostState = _hostState.copyWith(error: '模型 ID 不能为空');
      return false;
    }
    final promptError = AgentPromptTemplate.validate(promptTemplate);
    if (promptError != null) {
      _hostState = _hostState.copyWith(error: promptError);
      return false;
    }
    final normalizedPrompt = promptTemplate.trim();
    final normalizedCustom = _normalizeCustomModels(
      customModels ?? _hostState.settings.customModels,
    );
    final profiles = _hostState.providerProfiles;
    final previousActiveId = _hostState.activeProfileId;
    AgentProviderProfileConfig? existing;
    for (final candidate in profiles) {
      if (candidate.preset != template.id || !candidate.enabled) continue;
      if (candidate.id == previousActiveId) {
        existing = candidate;
        break;
      }
      existing ??= candidate;
    }
    final targetId = existing?.id ?? _nextProfileId(template.id, profiles);
    final List<AgentProfileModel> targetModels;
    if (customModels != null ||
        existing == null ||
        existing.id == previousActiveId) {
      targetModels = _modelsFromCustom(
        normalizedCustom,
        preset: template.id,
        api: api,
        selectedModel: normalizedModel,
      );
    } else {
      targetModels = _normalizeProfileModels([
        ...existing.models,
        ..._modelsFromCustom(
          normalizedCustom,
          preset: template.id,
          api: api,
          selectedModel: normalizedModel,
        ),
      ]);
    }
    final previous = _hostState.settings;
    final credentialKey = _profileCredentialKey(targetId);
    final trimmedKey = apiKey.trim();
    final trustedKey = _hostState.keyProfileIds.contains(targetId);
    final endpoint = _credentialEndpoint(uri);
    final storedEndpoint = _preferences.getString(
      _profileEndpointKey(targetId),
    );
    if (trimmedKey.isNotEmpty) {
      await _preferences.setString(_profileEndpointKey(targetId), endpoint);
      try {
        await _credentials.write(credentialKey, trimmedKey);
      } catch (_) {
        _invalidateProfileKeyState(targetId);
        if (_hostRef.mounted) {
          _hostState = _hostState.copyWith(error: '无法写入安全凭据，请重试');
        }
        return false;
      }
    }
    final bool hasKey;
    try {
      hasKey = (await _credentials.read(credentialKey))?.isNotEmpty == true;
    } catch (_) {
      if (trimmedKey.isNotEmpty) _invalidateProfileKeyState(targetId);
      if (_hostRef.mounted) {
        _hostState = _hostState.copyWith(error: '无法读取安全凭据，请重试');
      }
      return false;
    }
    if (trimmedKey.isEmpty && hasKey && storedEndpoint != endpoint) {
      if (_hostRef.mounted) {
        _hostState = _hostState.copyWith(error: '模型 API 地址已变更，请重新填写 API Key');
      }
      return false;
    }
    if (trimmedKey.isEmpty && hasKey && !trustedKey) {
      if (_hostRef.mounted) {
        _hostState = _hostState.copyWith(error: '请重新填写 API Key');
      }
      return false;
    }
    final AgentProviderProfileConfig target;
    if (existing == null) {
      target = AgentProviderProfileConfig(
        id: targetId,
        preset: template.id,
        name: template.name,
        api: api,
        baseUrl: normalizedUrl,
        selectedModel: normalizedModel,
        models: targetModels,
        enabled: true,
      );
    } else {
      target = existing.copyWith(
        api: api,
        baseUrl: normalizedUrl,
        selectedModel: normalizedModel,
        models: targetModels,
      );
    }
    final profilesNext = existing == null
        ? [...profiles, target]
        : [
            for (final profile in profiles)
              if (profile.id == target.id) target else profile,
          ];
    await _writeProfilesAsync(profilesNext, target.id, target);
    await _preferences.setString(_thinkingKey, thinkingLevel);
    await _preferences.setString(_promptKey, normalizedPrompt);
    if (hasKey) {
      await _mirrorLegacyKey(target);
    } else {
      await _preferences.remove(_profileEndpointKey(target.id));
    }
    if (!_hostRef.mounted) return false;
    _modelsTimeout?.cancel();
    final keyProfileIds = {..._hostState.keyProfileIds};
    if (hasKey) {
      keyProfileIds.add(target.id);
    } else {
      keyProfileIds.remove(target.id);
    }
    final keys = _keySets(profilesNext, keyProfileIds);
    _hostState = _hostState.copyWith(
      settings: _settingsForProfile(target, hasApiKey: hasKey),
      providerProfiles: profilesNext,
      activeProfileId: target.id,
      keyProfileIds: keys.profiles,
      keyProviders: keys.providers,
      error: '',
      approval: null,
      modelsLoading: false,
      modelsError: '',
    );
    if (_transport != null) {
      final identityChanged =
          previousActiveId != target.id ||
          previous.provider != target.preset ||
          previous.api != target.api ||
          previous.baseUrl != target.baseUrl ||
          trimmedKey.isNotEmpty;
      if (identityChanged) {
        await _replaceTransport();
      } else {
        await _configureRuntime();
      }
    }
    return true;
  }

  Future<AgentProviderProfileConfig?> _implAddProviderProfile({
    required String preset,
    required String api,
    required String name,
  }) async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!_hostRef.mounted) return null;
    AgentProviderProfile? template;
    for (final provider in AgentProviderCatalog.providers) {
      if (provider.id == preset) {
        template = provider;
        break;
      }
    }
    if (template == null) {
      _hostState = _hostState.copyWith(error: '提供商模板不存在');
      return null;
    }
    if (!template.apis.contains(api)) {
      _hostState = _hostState.copyWith(error: '接口协议不受当前提供商支持');
      return null;
    }
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      _hostState = _hostState.copyWith(error: '名称不能为空');
      return null;
    }
    if (trimmedName.length > 30) {
      _hostState = _hostState.copyWith(error: '名称不能超过 30 个字符');
      return null;
    }
    final uniqueName = _uniqueProfileName(
      _hostState.providerProfiles,
      trimmedName,
    );
    final profile = AgentProviderProfileConfig(
      id: _nextProfileId(template.id, _hostState.providerProfiles),
      preset: template.id,
      name: uniqueName,
      api: api,
      baseUrl: template.baseUrlFor(api),
      selectedModel: '',
      models: const [],
      enabled: true,
    );
    final profilesNext = [..._hostState.providerProfiles, profile];
    await _writeProfilesAsync(profilesNext, profile.id, profile);
    if (!_hostRef.mounted) return null;
    final keys = _keySets(profilesNext, _hostState.keyProfileIds);
    _hostState = _hostState.copyWith(
      settings: _settingsForProfile(profile, hasApiKey: false),
      providerProfiles: profilesNext,
      activeProfileId: profile.id,
      keyProviders: keys.providers,
      keyProfileIds: keys.profiles,
      error: '',
      approval: null,
      models: const {},
      modelsLoading: false,
      modelsError: '',
    );
    if (_transport != null) await _replaceTransport();
    return profile;
  }

  Future<bool> _implUpdateProviderProfile({
    required String profileId,
    required String name,
    required String api,
    required String baseUrl,
    required String model,
    required List<AgentProfileModel> models,
    String apiKey = '',
    bool allowEmptyModels = false,
  }) async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!_hostRef.mounted) return false;
    final existing = _profileById(_hostState.providerProfiles, profileId);
    if (existing == null) {
      _hostState = _hostState.copyWith(error: '提供商不存在');
      return false;
    }
    final template = AgentProviderCatalog.find(existing.preset);
    final normalizedName = name.trim();
    if (normalizedName.isEmpty || normalizedName.length > 30) {
      _hostState = _hostState.copyWith(
        error: normalizedName.isEmpty ? '名称不能为空' : '名称不能超过 30 个字符',
      );
      return false;
    }
    if (!template.apis.contains(api)) {
      _hostState = _hostState.copyWith(error: '接口协议不受当前提供商支持');
      return false;
    }
    final normalizedUrl = AgentProviderCatalog.chatBaseUrl(baseUrl, api);
    final uri = _parseApiUrl(normalizedUrl);
    if (uri == null) {
      _hostState = _hostState.copyWith(error: '模型 API 地址格式不正确');
      return false;
    }
    final cleanModels = _normalizeProfileModels(models);
    if (cleanModels.isEmpty && !allowEmptyModels) {
      _hostState = _hostState.copyWith(error: '请先添加至少一个模型');
      return false;
    }
    var selected = '';
    if (cleanModels.isNotEmpty) {
      selected = model.trim();
      if (selected.isEmpty ||
          cleanModels.every((item) => item.id != selected)) {
        selected = cleanModels.first.id;
      }
    }
    final credentialKey = _profileCredentialKey(profileId);
    final trimmedKey = apiKey.trim();
    final trustedKey = _hostState.keyProfileIds.contains(profileId);
    final endpoint = _credentialEndpoint(uri);
    final storedEndpoint = _preferences.getString(
      _profileEndpointKey(profileId),
    );
    if (trimmedKey.isNotEmpty) {
      await _preferences.setString(_profileEndpointKey(profileId), endpoint);
      try {
        await _credentials.write(credentialKey, trimmedKey);
      } catch (_) {
        _invalidateProfileKeyState(profileId);
        if (_hostRef.mounted) {
          _hostState = _hostState.copyWith(error: '无法写入安全凭据，请重试');
        }
        return false;
      }
    }
    final bool hasKey;
    try {
      hasKey = (await _credentials.read(credentialKey))?.isNotEmpty == true;
    } catch (_) {
      if (trimmedKey.isNotEmpty) _invalidateProfileKeyState(profileId);
      if (_hostRef.mounted) {
        _hostState = _hostState.copyWith(error: '无法读取安全凭据，请重试');
      }
      return false;
    }
    if (!hasKey) {
      _hostState = _hostState.copyWith(error: '请填写 API Key');
      return false;
    }
    if (trimmedKey.isEmpty && storedEndpoint != endpoint) {
      _hostState = _hostState.copyWith(error: '模型 API 地址已变更，请重新填写 API Key');
      return false;
    }
    if (trimmedKey.isEmpty && !trustedKey) {
      _hostState = _hostState.copyWith(error: '请重新填写 API Key');
      return false;
    }
    final updated = existing.copyWith(
      name: normalizedName,
      api: api,
      baseUrl: normalizedUrl,
      selectedModel: selected,
      models: cleanModels,
    );
    final profilesNext = [
      for (final profile in _hostState.providerProfiles)
        if (profile.id == profileId) updated else profile,
    ];
    final activeId = _hostState.activeProfileId;
    final activeProfile = activeId == profileId
        ? updated
        : _selectActiveProfile(profilesNext, activeId);
    await _writeProfilesAsync(profilesNext, activeId, activeProfile);
    if (activeId == profileId) await _mirrorLegacyKey(updated);
    if (!_hostRef.mounted) return false;
    final keyProfileIds = {..._hostState.keyProfileIds, profileId};
    final keys = _keySets(profilesNext, keyProfileIds);
    final previous = _hostState.settings;
    if (activeId == profileId) {
      _modelsTimeout?.cancel();
      _hostState = _hostState.copyWith(
        settings: _settingsForProfile(updated, hasApiKey: true),
        providerProfiles: profilesNext,
        keyProviders: keys.providers,
        keyProfileIds: keys.profiles,
        error: '',
        approval: null,
        modelsLoading: false,
        modelsError: '',
      );
      if (_transport != null) {
        final identityChanged =
            previous.provider != updated.preset ||
            previous.api != updated.api ||
            previous.baseUrl != updated.baseUrl ||
            trimmedKey.isNotEmpty;
        if (identityChanged) {
          await _replaceTransport();
        } else {
          await _configureRuntime();
        }
      }
    } else {
      _hostState = _hostState.copyWith(
        providerProfiles: profilesNext,
        keyProviders: keys.providers,
        keyProfileIds: keys.profiles,
        error: '',
      );
    }
    return true;
  }

  Future<bool> _implSelectProviderProfile(String profileId) async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!_hostRef.mounted) return false;
    final target = _profileById(_hostState.providerProfiles, profileId);
    if (target == null) {
      _hostState = _hostState.copyWith(error: '提供商不存在');
      return false;
    }
    if (!target.enabled) {
      _hostState = _hostState.copyWith(error: '请先启用该提供商');
      return false;
    }
    if (_hostState.activeProfileId == profileId) {
      _hostState = _hostState.copyWith(error: '');
      return true;
    }
    await _writeProfilesAsync(_hostState.providerProfiles, profileId, target);
    if (!_hostRef.mounted) return false;
    final hasKey = _hostState.keyProfileIds.contains(profileId);
    _modelsTimeout?.cancel();
    _hostState = _hostState.copyWith(
      settings: _settingsForProfile(target, hasApiKey: hasKey),
      activeProfileId: profileId,
      error: '',
      approval: null,
      models: const {},
      modelsLoading: false,
      modelsError: '',
    );
    if (hasKey) await _mirrorLegacyKey(target);
    if (_transport != null) await _replaceTransport();
    return true;
  }

  Future<bool> _implSelectProfileModel(String profileId, String modelId) async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!_hostRef.mounted) return false;
    final target = _profileById(_hostState.providerProfiles, profileId);
    if (target == null) {
      _hostState = _hostState.copyWith(error: '提供商不存在');
      return false;
    }
    if (!target.enabled) {
      _hostState = _hostState.copyWith(error: '该提供商已停用');
      return false;
    }
    final normalized = modelId.trim();
    if (normalized.isEmpty || target.model(normalized) == null) {
      _hostState = _hostState.copyWith(error: '模型不在当前提供商列表中');
      return false;
    }
    final updatedTarget = target.selectedModel == normalized
        ? target
        : target.copyWith(selectedModel: normalized);
    final previousActiveId = _hostState.activeProfileId;
    final profilesNext = [
      for (final profile in _hostState.providerProfiles)
        if (profile.id == profileId) updatedTarget else profile,
    ];
    final hasKey = _hostState.keyProfileIds.contains(profileId);
    if (previousActiveId != profileId) {
      await _writeProfilesAsync(profilesNext, profileId, updatedTarget);
      if (!_hostRef.mounted) return false;
      _modelsTimeout?.cancel();
      _hostState = _hostState.copyWith(
        settings: _settingsForProfile(updatedTarget, hasApiKey: hasKey),
        providerProfiles: profilesNext,
        activeProfileId: profileId,
        error: '',
        approval: null,
        models: const {},
        modelsLoading: false,
        modelsError: '',
      );
      if (hasKey) await _mirrorLegacyKey(updatedTarget);
      if (_transport != null) await _replaceTransport();
    } else {
      await _writeProfilesAsync(profilesNext, profileId, updatedTarget);
      if (!_hostRef.mounted) return false;
      _hostState = _hostState.copyWith(
        settings: _hostState.settings.copyWith(model: normalized),
        providerProfiles: profilesNext,
        error: '',
      );
      if (_transport != null) await _configureRuntime();
    }
    if (!hasKey) {
      if (_hostRef.mounted) {
        _hostState = _hostState.copyWith(
          error: '「${updatedTarget.name}」还没有填写 API Key',
        );
      }
      return false;
    }
    return true;
  }

  Future<bool> _implSetProviderEnabled(String profileId, bool enabled) async {
    final target = _profileById(_hostState.providerProfiles, profileId);
    if (target == null) {
      _hostState = _hostState.copyWith(error: '提供商不存在');
      return false;
    }
    if (!enabled &&
        target.enabled &&
        _hostState.providerProfiles
                .where((profile) => profile.enabled)
                .length <=
            1) {
      _hostState = _hostState.copyWith(error: '至少保留一个启用的提供商');
      return false;
    }
    final profilesNext = [
      for (final profile in _hostState.providerProfiles)
        if (profile.id == profileId)
          profile.copyWith(enabled: enabled)
        else
          profile,
    ];
    var nextActiveId = _hostState.activeProfileId;
    if (!enabled && nextActiveId == profileId) {
      nextActiveId = _selectActiveProfile(profilesNext, '').id;
    }
    final currentActive = _profileById(profilesNext, nextActiveId);
    if (currentActive == null || !currentActive.enabled) {
      nextActiveId = _selectActiveProfile(profilesNext, '').id;
    }
    final activeProfile = _selectActiveProfile(profilesNext, nextActiveId);
    await _writeProfilesAsync(profilesNext, activeProfile.id, activeProfile);
    if (!_hostRef.mounted) return false;
    final activeChanged = _hostState.activeProfileId != activeProfile.id;
    _hostState = _hostState.copyWith(
      settings: activeChanged
          ? _settingsForProfile(
              activeProfile,
              hasApiKey: _hostState.keyProfileIds.contains(activeProfile.id),
            )
          : _hostState.settings,
      providerProfiles: profilesNext,
      activeProfileId: activeProfile.id,
      error: '',
      approval: activeChanged ? null : _hostState.approval,
      models: activeChanged ? const {} : _hostState.models,
      modelsLoading: activeChanged ? false : _hostState.modelsLoading,
      modelsError: activeChanged ? '' : _hostState.modelsError,
    );
    if (activeChanged) {
      if (_hostState.keyProfileIds.contains(activeProfile.id)) {
        await _mirrorLegacyKey(activeProfile);
      }
      if (_transport != null) await _replaceTransport();
    }
    return true;
  }

  Future<void> _implSaveThinking(String level) async {
    if (!_thinkingLevels.contains(level)) return;
    await _preferences.setString(_thinkingKey, level);
    if (!_hostRef.mounted) return;
    _hostState = _hostState.copyWith(
      settings: _hostState.settings.copyWith(thinkingLevel: level),
    );
    if (_transport != null) await _configureRuntime();
  }

  Future<void> _implSelectModel(String model) async {
    final normalized = model.trim();
    if (normalized.isEmpty) return;
    final profile = _activeProfile();
    if (profile != null) {
      final models = profile.model(normalized) == null
          ? _normalizeProfileModels([
              ...profile.models,
              AgentProfileModel(id: normalized, name: normalized),
            ])
          : profile.models;
      final updated = profile.copyWith(
        selectedModel: normalized,
        models: models,
      );
      final profilesNext = [
        for (final item in _hostState.providerProfiles)
          if (item.id == updated.id) updated else item,
      ];
      await _writeProfilesAsync(profilesNext, updated.id, updated);
      if (!_hostRef.mounted) return;
      _hostState = _hostState.copyWith(
        settings: _hostState.settings.copyWith(model: normalized),
        providerProfiles: profilesNext,
        error: '',
      );
      if (_transport != null) await _configureRuntime();
      return;
    }
    await _preferences.setString(_modelKey, normalized);
    if (!_hostRef.mounted) return;
    _hostState = _hostState.copyWith(
      settings: _hostState.settings.copyWith(model: normalized),
      error: '',
    );
    if (_transport != null) await _configureRuntime();
  }
}

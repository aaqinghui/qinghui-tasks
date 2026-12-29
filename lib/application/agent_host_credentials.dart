// Credential endpoint binding, status checks and runtime configuration.
// The host retains workspace ownership, credentials and lifecycle.
// Public commands still dispatch through AgentHostController.
part of 'agent_controller.dart';

extension _AgentHostCredentials on AgentHostController {
  String _profileCredentialKey(String profileId) =>
      'agent.apiKey.profile.$profileId';

  String _profileEndpointKey(String profileId) =>
      'agent.apiKeyEndpoint.profile.$profileId';

  String _legacyCredentialKey(String provider) => 'agent.apiKey.$provider';

  String _legacyEndpointKey(String provider) =>
      'agent.apiKeyEndpoint.$provider';

  String _credentialEndpoint(Uri uri) =>
      AgentProviderCatalog.credentialOrigin(uri.toString())!;

  Future<bool> _configureRuntime() async {
    final transport = _transport;
    if (transport == null) return false;
    final generation = _generation;
    final timezone = systemTimezoneId();
    try {
      await transport.configure(
        _hostState.settings.toRuntimeConfig(
          timezone: timezone,
          hasApiKey: _hostState.settings.hasApiKey,
          databaseName: _runtimeDatabaseName(_workspaceKey),
          extraPrompt: _agentCardPromptSuffix,
        ),
      );
      if (!_hostRef.mounted || generation != _generation) return false;
      _hostState = _hostState.copyWith(ready: true);
      return true;
    } catch (_) {
      if (!_hostRef.mounted || generation != _generation) return false;
      _hostState = _hostState.copyWith(
        ready: false,
        agentReady: false,
        error: '助手运行时加载失败，请重试',
      );
      return false;
    }
  }

  Future<void> _syncKeyAvailability() async {
    final profiles = _hostState.providerProfiles;
    if (profiles.isEmpty) {
      _legacyMigrationProfileId = '';
      if (!_hostRef.mounted) return;
      final previousCredentialError = _hostState.error == '无法读取安全凭据，请重试';
      _hostState = _hostState.copyWith(
        settings: _hostState.settings.copyWith(hasApiKey: false),
        keyProviders: const {},
        keyProfileIds: const {},
        error: previousCredentialError ? '' : _hostState.error,
      );
      return;
    }
    final available = <String>{};
    var failed = false;
    var legacyResolved = false;
    final migratingId = _legacyMigrationProfileId;
    for (final profile in profiles) {
      try {
        var value = await _credentials.read(_profileCredentialKey(profile.id));
        if ((value == null || value.isEmpty) && profile.id == migratingId) {
          final legacy = await _credentials.read(
            _legacyCredentialKey(profile.preset),
          );
          if (legacy == null || legacy.isEmpty) {
            legacyResolved = true;
          } else {
            final expectedUrl = AgentProviderCatalog.find(
              profile.preset,
            ).baseUrlFor(profile.api);
            final currentEndpoint = _endpointOrNull(profile.baseUrl);
            final expectedEndpoint = _endpointOrNull(expectedUrl);
            final legacyEndpoint = _preferences.getString(
              _legacyEndpointKey(profile.preset),
            );
            final canBindLegacy =
                currentEndpoint != null &&
                ((expectedEndpoint != null &&
                        expectedEndpoint == currentEndpoint) ||
                    (legacyEndpoint != null &&
                        legacyEndpoint == currentEndpoint));
            if (canBindLegacy) {
              try {
                if (!await _writeAgentStrings({
                  _profileEndpointKey(profile.id):
                      legacyEndpoint ?? currentEndpoint,
                })) {
                  failed = true;
                  continue;
                }
                await _credentials.write(
                  _profileCredentialKey(profile.id),
                  legacy,
                );
                value = legacy;
                legacyResolved = true;
              } catch (_) {
                failed = true;
              }
            } else {
              legacyResolved = true;
            }
          }
        } else if (value != null &&
            value.isNotEmpty &&
            profile.id == migratingId) {
          legacyResolved = true;
        }
        if (value != null && value.isNotEmpty) {
          final storedEndpoint = _preferences.getString(
            _profileEndpointKey(profile.id),
          );
          final currentEndpoint = _endpointOrNull(profile.baseUrl);
          if (storedEndpoint != null &&
              currentEndpoint != null &&
              storedEndpoint == currentEndpoint) {
            available.add(profile.id);
          }
        }
      } catch (_) {
        failed = true;
      }
    }
    if (migratingId.isNotEmpty && legacyResolved) {
      await _preferences.remove(_legacyMigrationKey);
      _legacyMigrationProfileId = '';
    }
    if (!_hostRef.mounted) return;
    final activeId = _activeProfileIdFrom(profiles, _hostState.activeProfileId);
    final activeProfile = _profileById(profiles, activeId);
    final hasKey = available.contains(activeId);
    final keys = _keySets(profiles, available);
    if (activeProfile != null && hasKey) {
      await _mirrorLegacyKey(activeProfile);
    }
    if (!_hostRef.mounted) return;
    final previousCredentialError = _hostState.error == '无法读取安全凭据，请重试';
    _hostState = _hostState.copyWith(
      settings: _hostState.settings.copyWith(hasApiKey: hasKey),
      keyProviders: keys.providers,
      keyProfileIds: keys.profiles,
      error: failed
          ? '无法读取安全凭据，请重试'
          : previousCredentialError
          ? ''
          : _hostState.error,
    );
  }

  // Keep the previous value inside the host until the profile commit. A
  // platform exception cannot distinguish a rejected write from a lost reply.
  Future<({String? previous, bool hasKey})?> _prepareProfileCredential(
    String profileId,
    String endpoint,
    String? oldEndpoint,
    String replacement,
  ) async {
    final credential = _profileCredentialKey(profileId);
    final String? previous;
    try {
      previous = await _credentials.read(credential);
    } catch (_) {
      if (_hostRef.mounted) {
        _hostState = _hostState.copyWith(
          error: replacement.isEmpty ? '无法读取安全凭据，请重试' : '无法写入安全凭据，请重试',
        );
      }
      return null;
    }
    if (replacement.isEmpty) {
      return (previous: null, hasKey: previous?.isNotEmpty == true);
    }
    if (!await _writeAgentStrings({_profileEndpointKey(profileId): endpoint})) {
      return null;
    }
    try {
      await _credentials.write(credential, replacement);
      if (await _credentials.read(credential) == replacement) {
        return (previous: previous, hasKey: true);
      }
    } catch (_) {
      // A write without a confirmed read-back must also be compensated.
    }
    final restored = await _restoreProfileCredential(
      profileId,
      previous,
      oldEndpoint,
    );
    if (restored && _hostRef.mounted) {
      _hostState = _hostState.copyWith(error: '无法写入安全凭据，请重试');
    }
    return null;
  }

  // Restore the secret first. Restoring the old marker before the vault
  // would expose a replacement key to the previous endpoint on interruption.
  Future<bool> _restoreProfileCredential(
    String profileId,
    String? priorKey,
    String? priorEndpoint,
  ) async {
    final credential = _profileCredentialKey(profileId);
    final marker = _profileEndpointKey(profileId);
    try {
      if (priorKey == null) {
        await _credentials.delete(credential);
      } else {
        await _credentials.write(credential, priorKey);
      }
      final restored = priorEndpoint == null
          ? await _preferences.remove(marker)
          : await _preferences.setString(marker, priorEndpoint);
      if (restored) return true;
    } catch (_) {
      // The next attempt must supply a key if either store is uncertain.
    }
    _invalidateProfileKeyState(profileId);
    if (_hostRef.mounted) {
      _hostState = _hostState.copyWith(error: '保存未完成，请重新填写 API Key');
    }
    return false;
  }

  Future<bool> _implClearApiKey() async {
    await (_bootstrapFuture ?? Future<void>.value());
    if (!_hostRef.mounted) return false;
    final profile = _activeProfile();
    if (profile == null) {
      _hostState = _hostState.copyWith(error: '提供商不存在');
      return false;
    }
    try {
      await _credentials.delete(_profileCredentialKey(profile.id));
      await _credentials.delete(_legacyCredentialKey(profile.preset));
    } catch (_) {
      if (_hostRef.mounted) {
        _hostState = _hostState.copyWith(error: '无法清除安全凭据，请重试');
      }
      return false;
    }
    await _preferences.remove(_profileEndpointKey(profile.id));
    await _preferences.remove(_legacyEndpointKey(profile.preset));
    if (!_hostRef.mounted) return false;
    final keyProfileIds = {..._hostState.keyProfileIds}..remove(profile.id);
    final keys = _keySets(_hostState.providerProfiles, keyProfileIds);
    _hostState = _hostState.copyWith(
      settings: _hostState.settings.copyWith(hasApiKey: false),
      keyProviders: keys.providers,
      keyProfileIds: keys.profiles,
      error: '',
      approval: null,
    );
    if (_transport != null) await _replaceTransport();
    return true;
  }
}

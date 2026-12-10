// HarmonyOS model/assistant settings store. Extends the pre-profile configuration with
// multiple provider profiles while keeping the legacy single-provider keys readable by the
// runtime; API keys live in the Asset Store, never in Preferences. Android counterpart:
// app/src/main/java/com/qinghui/tasks/agent/AgentModelConfigStore.kt; migration rules:
// docs/AGENT_PAGE_OVERHAUL.md 11.1-11.3. Defaults come from design/parity/control-policy.json.
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  AgentPromptTemplate,
  AgentToolCatalog,
  AgentCustomModel,
  AgentSettingsDraft,
} from './AgentSettingsModels';
import {
  AgentModelCatalog,
  AgentProviderTable,
  AgentThinkingLevels,
} from './AgentModelCatalog';
import {
  AgentConfigDefaults,
  AgentModelConfigLogic,
  AgentRawConfig,
  AgentStoredConfig,
} from './AgentModelConfigModels';
import {
  AgentModelEntry,
  AgentProviderProfile,
  AgentProviderProfileLogic,
} from './AgentProviderProfiles';

const STORE_NAME: string = 'agent_model';
// The Asset Store holds ONE secret: a JSON map profileId -> key. The same alias also held a
// bare key before profiles existed; that shape is migrated into the first profile.
const KEY_ALIAS: string = 'qinghui_agent_model_key';
const NOT_FOUND_CODE: number = 24000002;
// `getSync` cannot distinguish "missing" from an empty string; the sentinel preserves the
// difference for enabledTools/customModels, where empty is meaningful.
const MISSING: string = '__missing__';

const PREF_PROVIDER: string = 'provider';
const PREF_API: string = 'api';
const PREF_BASE_URL: string = 'base_url';
const PREF_MODEL: string = 'model';
const PREF_KEY_PROVIDER: string = 'key_provider';
const PREF_THINKING_LEVEL: string = 'thinking_level';
const PREF_CUSTOM_MODELS: string = 'custom_models';
const PREF_ENABLED_TOOLS: string = 'enabled_tools';
const PREF_TOOLS_VERSION: string = 'tools_version';
const PREF_PROMPT_TEMPLATE: string = 'prompt_template';
const PREF_SESSION_ID: string = 'session_id';
const PREF_PROVIDERS: string = 'providers';
const PREF_ACTIVE_PROVIDER: string = 'active_provider';

function aliasBytes(alias: string): Uint8Array {
  return util.TextEncoder.create('utf-8').encodeInto(alias);
}

function keySelector(alias: string): asset.AssetMap {
  const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
  query.set(asset.Tag.ALIAS, aliasBytes(alias));
  return query;
}

function keyQuery(alias: string): asset.AssetMap {
  const query = keySelector(alias);
  query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
  return query;
}

function errorCode(error: Object): number {
  const businessError = error as BusinessError;
  return typeof businessError.code === 'number' ? businessError.code : -1;
}

/**
 * Model and assistant settings. Provider profiles own the provider, protocol, address and
 * user-added model list; the API keys stay encrypted in the Asset Store as one JSON map from
 * profile id to secret. The legacy single-key secret is migrated into the first profile.
 */
export class AgentModelConfigStore {
  private store: preferences.Preferences | undefined = undefined;
  private providerKeys: Map<string, string> = new Map<string, string>();
  private legacyKey: string = '';
  private initialized: boolean = false;

  async initialize(context: common.Context): Promise<void> {
    // Initialization is a one-time migration chain: read the single secret, decide whether a
    // pre-profile config exists, normalize legacy keys, create the first profile, then move
    // the bare key into it. It is idempotent because every step checks stored state first.
    if (this.initialized) {
      return;
    }
    this.store = preferences.getPreferencesSync(context, { name: STORE_NAME });
    let secret = '';
    try {
      const values = await asset.query(keyQuery(KEY_ALIAS));
      if (values.length > 0) {
        const value = values[0].get(asset.Tag.SECRET);
        if (value instanceof Uint8Array) {
          secret = util.TextDecoder.create('utf-8').decodeToString(value);
        }
      }
    } catch (error) {
      if (errorCode(error) !== NOT_FOUND_CODE) {
        secret = '';
      }
    }
    if (secret.length > 0) {
      const keyMap = AgentProviderProfileLogic.decodeKeyMap(secret);
      if (keyMap !== undefined) {
        this.providerKeys = keyMap;
      } else {
        this.legacyKey = secret;
      }
    }
    const freshInstall = !this.hasLegacyConfig();
    if (!freshInstall) {
      this.migrateIfNeeded();
    }
    const migrated = this.ensureProfiles(freshInstall);
    let keysChanged = migrated;
    if (this.legacyKey.length > 0) {
      const first = this.profiles()[0];
      if (first !== undefined && !this.providerKeys.has(first.id)) {
        this.providerKeys.set(first.id, this.legacyKey);
        this.legacyKey = '';
        keysChanged = true;
      }
    }
    if (keysChanged) {
      await this.persistProviderKeys();
    }
    this.initialized = true;
  }

  private requireStore(): preferences.Preferences {
    if (this.store === undefined) {
      throw new Error('模型设置尚未初始化');
    }
    return this.store;
  }

  private readString(key: string, fallback: string): string {
    if (this.store === undefined) {
      return fallback;
    }
    const value = this.store.getSync(key, fallback);
    return typeof value === 'string' ? value : fallback;
  }

  private readRawConfig(): AgentRawConfig {
    const customRaw = this.readString(PREF_CUSTOM_MODELS, MISSING);
    const customPresent = customRaw !== MISSING;
    return new AgentRawConfig(
      this.readString(PREF_PROVIDER, ''),
      this.readString(PREF_API, ''),
      this.readString(PREF_BASE_URL, ''),
      this.readString(PREF_MODEL, AgentConfigDefaults.MODEL),
      this.readString(PREF_KEY_PROVIDER, ''),
      this.readString(PREF_THINKING_LEVEL, ''),
      customPresent ? customRaw : '',
      customPresent,
    );
  }

  private migrateIfNeeded(): void {
    // Pure rule from AgentModelConfigLogic; only writes when the normalized value differs,
    // so repeated launches do not churn Preferences.
    const result = AgentModelConfigLogic.migrate(this.readRawConfig());
    if (!result.changed) {
      return;
    }
    this.writeConfig(result.config);
    this.store?.flushSync();
  }

  private writeConfig(config: AgentStoredConfig): void {
    const store = this.store;
    if (store === undefined) {
      return;
    }
    store.putSync(PREF_PROVIDER, config.provider);
    store.putSync(PREF_API, config.api);
    store.putSync(PREF_BASE_URL, config.baseUrl);
    store.putSync(PREF_MODEL, config.model);
    store.putSync(PREF_KEY_PROVIDER, config.keyProvider);
    store.putSync(PREF_THINKING_LEVEL, config.thinkingLevel);
    store.putSync(PREF_CUSTOM_MODELS, JSON.stringify(config.customModels));
  }

  /** User-created provider profiles, in creation order. */
  profiles(): AgentProviderProfile[] {
    this.ensureProfiles();
    return AgentProviderProfileLogic.decode(this.readString(PREF_PROVIDERS, ''));
  }

  activeProfileId(): string {
    this.ensureProfiles();
    const stored = this.readString(PREF_ACTIVE_PROVIDER, '');
    const all = this.profiles();
    // A stored id can be missing or refer to a now-disabled profile; the pure rule falls back
    // to the first enabled profile (or the first profile) and we repair the stored value.
    const active = AgentProviderProfileLogic.active(all, stored);
    if (active !== undefined && active.id !== stored) {
      this.store?.putSync(PREF_ACTIVE_PROVIDER, active.id);
      this.store?.flushSync();
    }
    return active === undefined ? '' : active.id;
  }

  activeProfile(): AgentProviderProfile | undefined {
    return AgentProviderProfileLogic.active(this.profiles(), this.activeProfileId());
  }

  profile(profileId: string): AgentProviderProfile | undefined {
    return this.profiles().find((profile: AgentProviderProfile) => profile.id === profileId);
  }

  hasKeyForProfile(profileId: string): boolean {
    return this.profileKey(profileId).length > 0;
  }

  profileKey(profileId: string): string {
    this.ensureProfiles();
    const key = this.providerKeys.get(profileId);
    return key === undefined ? '' : key;
  }

  /**
   * Adds a provider from a preset and makes it active. The new profile starts without a key,
   * so the settings page can collect one before the first request.
   */
  addProvider(preset: string, api: string, name: string): AgentProviderProfile | undefined {
    this.ensureProfiles();
    const rawPreset = preset.trim().toLowerCase();
    if (!AgentProviderTable.isKnown(rawPreset)) {
      return undefined;
    }
    const normalizedApi = AgentProviderProfileLogic.normalizeApi(rawPreset, api);
    const all = this.profiles();
    const normalizedName = AgentProviderProfileLogic.normalizeName(name);
    const profile = new AgentProviderProfile(
      `profile-${util.generateRandomUUID()}`,
      rawPreset,
      AgentProviderProfileLogic.uniqueName(
        all,
        normalizedName.length > 0 ? normalizedName : AgentProviderTable.providerName(rawPreset),
      ),
      normalizedApi,
      AgentProviderTable.defaultBaseUrl(rawPreset, normalizedApi),
      true,
      [],
      '',
    );
    this.writeProfiles(all.concat([profile]), profile.id);
    this.syncLegacy(profile);
    return profile;
  }

  /**
   * Saves the editable fields of one provider. A blank `apiKey` keeps the stored key.
   * Returns false for invalid names/URLs, unsupported protocols, missing models or keys.
   * The profile is written only after the key persists, so a failed Asset Store write cannot
   * leave the UI pointing at a provider that has no credential.
   */
  async updateProvider(
    profileId: string,
    name: string,
    api: string,
    baseUrl: string,
    model: string,
    models: AgentModelEntry[],
    apiKey: string,
  ): Promise<boolean> {
    this.ensureProfiles();
    const all = this.profiles();
    const existing = all.find((profile: AgentProviderProfile) => profile.id === profileId);
    if (existing === undefined) {
      return false;
    }
    const normalizedName = AgentProviderProfileLogic.normalizeName(name);
    if (normalizedName.length === 0) {
      return false;
    }
    const normalizedApi = AgentProviderProfileLogic.normalizeApi(existing.preset, api);
    const normalizedUrl = baseUrl.trim();
    const scheme = normalizedUrl.toLowerCase();
    if (!scheme.startsWith('http://') && !scheme.startsWith('https://')) {
      return false;
    }
    const cleanModels: AgentModelEntry[] = [];
    const seen: string[] = [];
    for (const entry of models) {
      const normalized = AgentProviderProfileLogic.normalizeModel(entry.id, entry.name);
      if (normalized === undefined || seen.indexOf(normalized.id) >= 0) {
        continue;
      }
      seen.push(normalized.id);
      cleanModels.push(normalized);
    }
    if (cleanModels.length === 0) {
      return false;
    }
    const selectedCandidate = model.trim();
    const selected = cleanModels.some((entry: AgentModelEntry) => entry.id === selectedCandidate)
      ? selectedCandidate : cleanModels[0].id;
    const updated = new AgentProviderProfile(
      existing.id,
      existing.preset,
      normalizedName,
      normalizedApi,
      normalizedUrl,
      existing.enabled,
      cleanModels,
      selected,
    );
    const key = apiKey.trim();
    if (key.length > 0) {
      this.providerKeys.set(profileId, key);
      const persisted = await this.persistProviderKeys();
      if (!persisted) {
        return false;
      }
    } else if (!this.hasKeyForProfile(profileId)) {
      return false;
    }
    this.writeProfiles(all.map((profile: AgentProviderProfile) =>
      profile.id === profileId ? updated : profile), this.activeProfileId());
    if (profileId === this.activeProfileId()) {
      this.syncLegacy(updated);
    }
    return true;
  }

  setProviderEnabled(profileId: string, enabled: boolean): boolean {
    this.ensureProfiles();
    const all = this.profiles();
    const next = AgentProviderProfileLogic.setEnabled(all, profileId, enabled);
    if (next === undefined) {
      return false;
    }
    const active = this.activeProfileId();
    let nextActive = active;
    if (!enabled && active === profileId) {
      // Disabling the active profile must hand the runtime a working provider; otherwise the
      // next send would use a disabled profile with no key path.
      const fallback = next.find((profile: AgentProviderProfile) => profile.enabled);
      nextActive = fallback === undefined ? '' : fallback.id;
    }
    this.writeProfiles(next, nextActive);
    const activeProfile = next.find((profile: AgentProviderProfile) => profile.id === nextActive);
    if (activeProfile !== undefined) {
      this.syncLegacy(activeProfile);
    }
    return true;
  }

  /** Makes an enabled profile active; returns false when the profile cannot be selected. */
  selectProvider(profileId: string): boolean {
    this.ensureProfiles();
    const all = this.profiles();
    const profile = all.find((item: AgentProviderProfile) => item.id === profileId);
    if (profile === undefined || !profile.enabled) {
      return false;
    }
    this.writeProfiles(all, profile.id);
    this.syncLegacy(profile);
    return true;
  }

  addModelToProvider(profileId: string, modelId: string, name: string): boolean {
    const model = AgentProviderProfileLogic.normalizeModel(modelId, name);
    if (model === undefined) {
      return false;
    }
    return this.mutateProfile(profileId, (profile: AgentProviderProfile) => {
      if (profile.models.some((entry: AgentModelEntry) => entry.id === model.id)) {
        return undefined;
      }
      return AgentProviderProfileLogic.withModel(profile, model);
    });
  }

  removeModelFromProvider(profileId: string, modelId: string): boolean {
    return this.mutateProfile(profileId, (profile: AgentProviderProfile) => {
      if (!profile.models.some((entry: AgentModelEntry) => entry.id === modelId)) {
        return undefined;
      }
      return AgentProviderProfileLogic.withoutModel(profile, modelId);
    });
  }

  selectModel(profileId: string, modelId: string): boolean {
    return this.mutateProfile(profileId, (profile: AgentProviderProfile) => {
      const target = profile.models.find((entry: AgentModelEntry) => entry.id === modelId);
      if (target === undefined) {
        return undefined;
      }
      return new AgentProviderProfile(profile.id, profile.preset, profile.name, profile.api,
        profile.baseUrl, profile.enabled, profile.models, target.id);
    });
  }

  /** Adds fetched models without changing the current selection. Returns how many were new. */
  mergeRemoteModels(profileId: string, models: AgentModelEntry[]): number {
    this.ensureProfiles();
    const all = this.profiles();
    const existing = all.find((profile: AgentProviderProfile) => profile.id === profileId);
    if (existing === undefined) {
      return 0;
    }
    const merged = AgentProviderProfileLogic.mergeModels(existing, models);
    const added = merged.models.length - existing.models.length;
    if (added <= 0) {
      return 0;
    }
    this.writeProfiles(all.map((profile: AgentProviderProfile) =>
      profile.id === profileId ? merged : profile), this.activeProfileId());
    if (profileId === this.activeProfileId()) {
      this.syncLegacy(merged);
    }
    return added;
  }

  private mutateProfile(
    profileId: string,
    transform: (profile: AgentProviderProfile) => AgentProviderProfile | undefined,
  ): boolean {
    this.ensureProfiles();
    const all = this.profiles();
    const existing = all.find((profile: AgentProviderProfile) => profile.id === profileId);
    if (existing === undefined) {
      return false;
    }
    const updated = transform(existing);
    if (updated === undefined) {
      return false;
    }
    this.writeProfiles(all.map((profile: AgentProviderProfile) =>
      profile.id === profileId ? updated : profile), this.activeProfileId());
    if (profileId === this.activeProfileId()) {
      this.syncLegacy(updated);
    }
    return true;
  }

  private writeProfiles(profiles: AgentProviderProfile[], activeId: string): void {
    const store = this.store;
    if (store === undefined) {
      return;
    }
    store.putSync(PREF_PROVIDERS, AgentProviderProfileLogic.encode(profiles));
    store.putSync(PREF_ACTIVE_PROVIDER, activeId);
    store.flushSync();
  }

  /**
   * Keeps the pre-profile keys usable for the runtime and older readers. The active profile
   * is mirrored into provider/api/base_url/model/key_provider/custom_models. Both stores are
   * written so a runtime that only reads legacy keys and a page that reads profiles agree.
   */
  private syncLegacy(profile: AgentProviderProfile): void {
    const store = this.store;
    if (store === undefined) {
      return;
    }
    const customModels = profile.models.map((entry: AgentModelEntry) =>
      new AgentCustomModel(profile.preset, profile.api, entry.id, entry.name));
    store.putSync(PREF_PROVIDER, profile.preset);
    store.putSync(PREF_API, profile.api);
    store.putSync(PREF_BASE_URL, profile.baseUrl);
    store.putSync(PREF_MODEL, profile.selectedModel);
    store.putSync(PREF_KEY_PROVIDER, profile.preset);
    store.putSync(PREF_CUSTOM_MODELS, JSON.stringify(customModels));
    store.putSync(PREF_ACTIVE_PROVIDER, profile.id);
    store.flushSync();
  }

  /** Whether this install carries a pre-profile single-provider configuration. */
  private hasLegacyConfig(): boolean {
    if (this.legacyKey.length > 0 || this.providerKeys.size > 0) {
      return true;
    }
    const store = this.store;
    if (store === undefined) {
      return false;
    }
    const keys: string[] = [
      PREF_PROVIDER, PREF_API, PREF_BASE_URL, PREF_MODEL, PREF_KEY_PROVIDER,
      PREF_THINKING_LEVEL, PREF_CUSTOM_MODELS,
    ];
    return keys.some((key: string) => store.hasSync(key));
  }

  /** Creates the first profile from the legacy single-provider configuration. */
  private ensureProfiles(freshInstall: boolean = false): boolean {
    // The profiles key is written by every save path, so its presence means migration already
    // ran. A fresh install gets an explicit empty list instead of synthesizing the default
    // provider (the settings page starts from presets).
    const store = this.store;
    if (store === undefined) {
      return false;
    }
    const rawProviders = store.getSync(PREF_PROVIDERS, MISSING);
    if (typeof rawProviders === 'string' && rawProviders !== MISSING) {
      return false;
    }
    if (freshInstall) {
      store.putSync(PREF_PROVIDERS, '[]');
      store.putSync(PREF_ACTIVE_PROVIDER, '');
      store.flushSync();
      return false;
    }
    const provider = AgentProviderProfileLogic.normalizePreset(
      this.readString(PREF_PROVIDER, AgentConfigDefaults.PROVIDER),
    );
    const api = AgentProviderProfileLogic.normalizeApi(
      provider,
      this.readString(PREF_API, ''),
    );
    let baseUrl = this.readString(PREF_BASE_URL, '').trim();
    if (baseUrl.length === 0) {
      baseUrl = AgentProviderTable.defaultBaseUrl(provider, api);
    }
    let model = this.readString(PREF_MODEL, '').trim();
    if (model.length === 0) {
      model = AgentConfigDefaults.MODEL;
    }
    const customModels = AgentModelConfigLogic.normalizeCustomModels(
      this.parsedCustomModels(),
    );
    const models = AgentProviderProfileLogic.modelsFor(customModels, provider, api, model);
    const keyProviderRaw = this.readString(PREF_KEY_PROVIDER, '').trim().toLowerCase();
    const keyProvider = keyProviderRaw.length > 0
      ? (AgentProviderTable.isKnown(keyProviderRaw) ? keyProviderRaw : 'custom')
      : provider;
    const profileId = `profile-${util.generateRandomUUID()}`;
    const profile = new AgentProviderProfile(
      profileId,
      provider,
      AgentProviderTable.providerName(provider),
      api,
      baseUrl,
      true,
      models,
      model,
    );
    store.putSync(PREF_PROVIDERS, AgentProviderProfileLogic.encode([profile]));
    store.putSync(PREF_ACTIVE_PROVIDER, profileId);
    store.flushSync();
    if (this.legacyKey.length > 0 && keyProvider === provider) {
      this.providerKeys.set(profileId, this.legacyKey);
      this.legacyKey = '';
    }
    return true;
  }

  private parsedCustomModels(): AgentCustomModel[] {
    return AgentModelConfigLogic.parseCustomModels(this.readString(PREF_CUSTOM_MODELS, ''));
  }

  private async persistProviderKeys(): Promise<boolean> {
    // One encrypted asset for all profiles: overwrite keeps the alias stable, and
    // DEVICE_FIRST_UNLOCKED lets background sync read settings before the first unlock UI.
    try {
      const attributes: asset.AssetMap = new Map<asset.Tag, asset.Value>();
      attributes.set(asset.Tag.ALIAS, aliasBytes(KEY_ALIAS));
      attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
      attributes.set(asset.Tag.SECRET,
        util.TextEncoder.create('utf-8').encodeInto(
          AgentProviderProfileLogic.encodeKeyMap(this.providerKeys),
        ));
      attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      await asset.add(attributes);
      return true;
    } catch (_) {
      return false;
    }
  }

  provider(): string {
    const profile = this.activeProfile();
    if (profile !== undefined) {
      return profile.preset;
    }
    return AgentProviderProfileLogic.normalizePreset(
      this.readString(PREF_PROVIDER, AgentConfigDefaults.PROVIDER),
    );
  }

  api(): string {
    const profile = this.activeProfile();
    if (profile !== undefined) {
      return profile.api;
    }
    const provider = this.provider();
    return AgentProviderProfileLogic.normalizeApi(provider, this.readString(PREF_API, ''));
  }

  /** Provider the active profile uses; kept for the runtime config contract. */
  keyProvider(): string {
    const profile = this.activeProfile();
    if (profile !== undefined) {
      return profile.preset;
    }
    const raw = this.readString(PREF_KEY_PROVIDER, '').trim().toLowerCase();
    return raw.length > 0 ? raw : this.provider();
  }

  thinkingLevel(): string {
    const raw = this.readString(PREF_THINKING_LEVEL, '').trim().toLowerCase();
    return AgentThinkingLevels.isKnown(raw) ? raw : AgentConfigDefaults.THINKING_LEVEL;
  }

  customModels(): AgentCustomModel[] {
    const profile = this.activeProfile();
    if (profile !== undefined) {
      return profile.models.map((entry: AgentModelEntry) =>
        new AgentCustomModel(profile.preset, profile.api, entry.id, entry.name));
    }
    return AgentModelConfigLogic.normalizeCustomModels(this.parsedCustomModels());
  }

  /** Whether any provider has a stored key. */
  hasStoredKey(): boolean {
    this.ensureProfiles();
    let found = this.legacyKey.length > 0;
    this.providerKeys.forEach((value: string) => {
      if (value.length > 0) {
        found = true;
      }
    });
    return found;
  }

  /** Whether a profile with `providerValue` as its preset has a stored key. */
  hasKeyFor(providerValue: string): boolean {
    this.ensureProfiles();
    const target = AgentProviderProfileLogic.normalizePreset(providerValue);
    return this.profiles().some((profile: AgentProviderProfile) =>
      profile.preset === target && this.hasKeyForProfile(profile.id));
  }

  hasAnyStoredKey(): boolean {
    return this.hasStoredKey();
  }

  hasConfig(): boolean {
    const profile = this.activeProfile();
    if (profile === undefined) {
      return false;
    }
    return profile.selectedModel.trim().length > 0 && this.hasKeyForProfile(profile.id);
  }

  enabledTools(): string[] {
    if (this.store === undefined) {
      return AgentToolCatalog.names();
    }
    const raw = this.store.getSync(PREF_ENABLED_TOOLS, MISSING) as string;
    const present = raw !== MISSING;
    const parsed = AgentToolCatalog.parseEnabled(present ? raw : '', present);
    const versionRaw = this.store.getSync(PREF_TOOLS_VERSION, MISSING) as string;
    const storedVersion = versionRaw === MISSING ? 0 : Number(versionRaw);
    if (storedVersion >= AgentToolCatalog.version()) {
      return parsed;
    }
    // Tools introduced after the stored version default on once; an explicit save records
    // the current version so turning the tool off later stays off. An explicit all-off
    // selection stays off instead of gaining the new tool.
    const explicitAllOff = present && parsed.length === 0;
    const upgraded = AgentToolCatalog.upgradeEnabled(parsed, storedVersion, !explicitAllOff);
    if (present) {
      const known = AgentToolCatalog.names().filter((name: string) => upgraded.indexOf(name) >= 0);
      this.store.putSync(PREF_ENABLED_TOOLS, JSON.stringify(known));
    }
    this.store.putSync(PREF_TOOLS_VERSION, AgentToolCatalog.version().toString());
    this.store.flushSync();
    return upgraded;
  }

  promptTemplate(): string {
    return this.readString(PREF_PROMPT_TEMPLATE, '');
  }

  timezone(): string {
    try {
      const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
      return zone !== undefined && zone.length > 0 ? zone : 'Asia/Shanghai';
    } catch (_) {
      return 'Asia/Shanghai';
    }
  }

  baseUrl(): string {
    const profile = this.activeProfile();
    if (profile !== undefined) {
      return profile.baseUrl;
    }
    const raw = this.readString(PREF_BASE_URL, '').trim();
    if (raw.length > 0) {
      return raw;
    }
    return AgentProviderTable.defaultBaseUrl(this.provider(), this.api());
  }

  model(): string {
    const profile = this.activeProfile();
    if (profile !== undefined) {
      return profile.selectedModel.length > 0
        ? profile.selectedModel : AgentConfigDefaults.MODEL;
    }
    const raw = this.readString(PREF_MODEL, '').trim();
    return raw.length > 0 ? raw : AgentConfigDefaults.MODEL;
  }

  sessionId(): string {
    if (this.store === undefined) {
      return '';
    }
    const existing = this.store.getSync(PREF_SESSION_ID, '') as string;
    if (existing.length > 0) {
      return existing;
    }
    const next = util.generateRandomUUID();
    this.store.putSync(PREF_SESSION_ID, next);
    this.store.flushSync();
    return next;
  }

  draft(): AgentSettingsDraft {
    this.ensureProfiles();
    const profile = this.activeProfile();
    if (profile === undefined) {
      return new AgentSettingsDraft(
        AgentConfigDefaults.PROVIDER,
        AgentConfigDefaults.API,
        AgentConfigDefaults.BASE_URL,
        AgentConfigDefaults.MODEL,
        false,
        AgentConfigDefaults.PROVIDER,
        this.thinkingLevel(),
        [],
        this.enabledTools(),
        this.promptTemplate(),
      );
    }
    return new AgentSettingsDraft(
      profile.preset,
      profile.api,
      profile.baseUrl,
      profile.selectedModel,
      this.hasKeyForProfile(profile.id),
      profile.preset,
      this.thinkingLevel(),
      this.customModels(),
      this.enabledTools(),
      this.promptTemplate(),
    );
  }

  configJson(): string {
    // This is exactly QhHost.getConfig() (docs/AGENT_PAGE_OVERHAUL.md 12.1): the runtime
    // re-reads it before every send, so `now`/sessionId are resolved per call, not cached.
    this.ensureProfiles();
    const profile = this.activeProfile();
    const provider = profile === undefined ? this.provider() : profile.preset;
    const providerName = profile === undefined
      ? AgentProviderTable.providerName(provider) : profile.name;
    const api = profile === undefined ? this.api() : profile.api;
    const baseUrl = profile === undefined ? this.baseUrl() : profile.baseUrl;
    const model = profile === undefined ? this.model() : profile.selectedModel;
    const apiKey = profile === undefined ? '' : this.profileKey(profile.id);
    const customModels = profile === undefined ? this.customModels()
      : profile.models.map((entry: AgentModelEntry) =>
        new AgentCustomModel(profile.preset, profile.api, entry.id, entry.name));
    const value: Record<string, Object> = {
      'provider': provider,
      'providerName': providerName,
      'api': api,
      'baseUrl': baseUrl,
      'model': model,
      'apiKey': apiKey,
      'keyProvider': provider,
      'thinkingLevel': this.thinkingLevel(),
      'customModels': customModels,
      'sessionId': this.sessionId(),
      'timezone': this.timezone(),
      'now': new Date().toISOString(),
      'enabledTools': this.enabledTools(),
      'promptTemplate': this.promptTemplate(),
    };
    return JSON.stringify(value);
  }

  async save(baseUrl: string, model: string, apiKey: string): Promise<void> {
    await this.saveSettings(baseUrl, model, apiKey, this.enabledTools(), this.promptTemplate());
  }

  /**
   * Persists the settings form against the active profile.
   *
   * The existing string call shape keeps working. A blank API key keeps the stored key only
   * when the active profile already has one.
   */
  async saveSettings(
    draftOrBaseUrl: AgentSettingsDraft | string,
    second: string,
    third?: string,
    fourth?: string[],
    fifth?: string,
  ): Promise<void> {
    let draft: AgentSettingsDraft;
    let keyInput: string;
    if (typeof draftOrBaseUrl === 'string') {
      const current = this.draft();
      draft = new AgentSettingsDraft(
        current.provider,
        current.api,
        draftOrBaseUrl,
        second,
        current.hasApiKey,
        current.keyProvider,
        current.thinkingLevel,
        current.customModels,
        fourth === undefined ? current.enabledTools : fourth,
        fifth === undefined ? current.promptTemplate : fifth,
      );
      keyInput = third === undefined ? '' : third;
    } else {
      draft = draftOrBaseUrl as AgentSettingsDraft;
      keyInput = second;
    }
    await this.persistDraft(draft, keyInput);
  }

  private async persistDraft(draft: AgentSettingsDraft, keyInput: string): Promise<void> {
    this.requireStore();
    this.ensureProfiles();
    const profile = this.activeProfile();
    if (profile === undefined) {
      throw new Error('没有可保存的提供商');
    }
    const baseUrlError = AgentModelConfigLogic.validateBaseUrl(draft.baseUrl);
    if (baseUrlError.length > 0) {
      throw new Error(baseUrlError);
    }
    const model = draft.model.trim();
    if (model.length === 0) {
      throw new Error('模型不能为空');
    }
    const templateError = AgentPromptTemplate.validate(draft.promptTemplate);
    if (templateError.length > 0) {
      throw new Error(templateError);
    }
    const models: AgentModelEntry[] = [];
    const seen: string[] = [];
    for (const entry of draft.customModels) {
      if (entry.provider !== draft.provider || entry.api !== draft.api) {
        continue;
      }
      const normalized = AgentProviderProfileLogic.normalizeModel(entry.id, entry.name);
      if (normalized === undefined || seen.indexOf(normalized.id) >= 0) {
        continue;
      }
      seen.push(normalized.id);
      models.push(normalized);
    }
    if (seen.indexOf(model) < 0) {
      models.push(new AgentModelEntry(model, model));
    }
    const saved = await this.updateProvider(
      profile.id,
      profile.name,
      draft.api,
      draft.baseUrl,
      model,
      models,
      keyInput,
    );
    if (!saved) {
      // Provider/api/baseUrl/model/key must save atomically from the user's perspective;
      // throwing here aborts tools/prompt/session updates so the page keeps the old values.
      throw new Error('保存失败，请检查接口地址、模型和 API Key');
    }
    this.saveTools(draft.enabledTools);
    if (!this.savePromptTemplate(draft.promptTemplate)) {
      throw new Error('系统提示词保存失败');
    }
    this.sessionId();
  }

  /** Model-only change: the next message uses it without rebuilding the runtime.
   * Requires an enabled profile that already lists the model and has a stored key. */
  saveModel(providerValue: string, apiValue: string, modelValue: string): boolean {
    this.ensureProfiles();
    const provider = AgentProviderProfileLogic.normalizePreset(providerValue);
    const api = AgentProviderProfileLogic.normalizeApi(provider, apiValue);
    const model = modelValue.trim();
    if (model.length === 0) {
      return false;
    }
    const target = this.profiles().find((profile: AgentProviderProfile) =>
      profile.enabled && profile.preset === provider && profile.api === api &&
      profile.models.some((entry: AgentModelEntry) => entry.id === model));
    if (target === undefined || !this.hasKeyForProfile(target.id)) {
      return false;
    }
    if (!this.selectProvider(target.id)) {
      return false;
    }
    return this.selectModel(target.id, model);
  }

  saveThinkingLevel(level: string): boolean {
    const trimmed = level.trim().toLowerCase();
    if (!AgentThinkingLevels.isKnown(trimmed) || this.store === undefined) {
      return false;
    }
    this.ensureProfiles();
    this.store.putSync(PREF_THINKING_LEVEL, trimmed);
    this.store.flushSync();
    return true;
  }

  saveTools(enabled: string[]): void {
    const store = this.store;
    if (store === undefined) {
      return;
    }
    const selected = AgentToolCatalog.names().filter((name: string) => enabled.indexOf(name) >= 0);
    store.putSync(PREF_ENABLED_TOOLS, JSON.stringify(selected));
    store.putSync(PREF_TOOLS_VERSION, AgentToolCatalog.version().toString());
    store.flushSync();
  }

  savePromptTemplate(template: string): boolean {
    if (AgentPromptTemplate.validate(template).length > 0 || this.store === undefined) {
      return false;
    }
    this.ensureProfiles();
    this.store.putSync(PREF_PROMPT_TEMPLATE, template.trim());
    this.store.flushSync();
    return true;
  }

  saveCustomModels(list: AgentCustomModel[]): void {
    const store = this.store;
    if (store === undefined) {
      return;
    }
    this.ensureProfiles();
    const profile = this.activeProfile();
    if (profile !== undefined) {
      const models = AgentProviderProfileLogic.modelsFor(list, profile.preset, profile.api,
        profile.selectedModel);
      this.mutateProfile(profile.id, (_current: AgentProviderProfile) =>
        new AgentProviderProfile(profile.id, profile.preset, profile.name, profile.api,
          profile.baseUrl, profile.enabled, models,
          models.some((entry: AgentModelEntry) => entry.id === profile.selectedModel)
            ? profile.selectedModel
            : (models.length > 0 ? models[0].id : '')));
      return;
    }
    const normalized = AgentModelConfigLogic.normalizeCustomModels(list);
    store.putSync(PREF_CUSTOM_MODELS, JSON.stringify(normalized));
    store.flushSync();
  }

  /**
   * Appends the saved model to the active profile when the live directory does not contain it.
   * Call this after an `agentModels` event so a model from an older configuration stays
   * selectable. Returns true when the stored list changed.
   */
  reconcileModelCatalog(catalog: AgentModelCatalog): boolean {
    this.ensureProfiles();
    const profile = this.activeProfile();
    if (profile === undefined || profile.selectedModel.length === 0 ||
      catalog.find(profile.preset, profile.api, profile.selectedModel) !== undefined) {
      return false;
    }
    if (profile.models.some((entry: AgentModelEntry) =>
      entry.id === profile.selectedModel)) {
      return false;
    }
    const next = AgentProviderProfileLogic.mergeModels(profile,
      [new AgentModelEntry(profile.selectedModel, profile.selectedModel)]);
    this.writeProfiles(this.profiles().map((item: AgentProviderProfile) =>
      item.id === profile.id ? next : item), this.activeProfileId());
    if (profile.id === this.activeProfileId()) {
      this.syncLegacy(next);
    }
    return true;
  }
}

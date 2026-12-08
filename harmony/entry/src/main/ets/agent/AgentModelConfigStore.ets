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

const STORE_NAME: string = 'agent_model';
const KEY_ALIAS: string = 'qinghui_agent_model_key';
const NOT_FOUND_CODE: number = 24000002;
const MISSING: string = '__missing__';

const PREF_PROVIDER: string = 'provider';
const PREF_API: string = 'api';
const PREF_BASE_URL: string = 'base_url';
const PREF_MODEL: string = 'model';
const PREF_KEY_PROVIDER: string = 'key_provider';
const PREF_THINKING_LEVEL: string = 'thinking_level';
const PREF_CUSTOM_MODELS: string = 'custom_models';
const PREF_ENABLED_TOOLS: string = 'enabled_tools';
const PREF_PROMPT_TEMPLATE: string = 'prompt_template';
const PREF_SESSION_ID: string = 'session_id';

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
 * Model and assistant settings. The API key stays encrypted in the Asset Store; its
 * `key_provider` binding keeps a key from one provider out of another provider's requests.
 */
export class AgentModelConfigStore {
  private store: preferences.Preferences | undefined = undefined;
  private apiKey: string = '';
  private initialized: boolean = false;

  async initialize(context: common.Context): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.store = preferences.getPreferencesSync(context, { name: STORE_NAME });
    try {
      const values = await asset.query(keyQuery(KEY_ALIAS));
      if (values.length > 0) {
        const secret = values[0].get(asset.Tag.SECRET);
        if (secret instanceof Uint8Array) {
          this.apiKey = util.TextDecoder.create('utf-8').decodeToString(secret);
        }
      }
    } catch (error) {
      if (errorCode(error) !== NOT_FOUND_CODE) {
        this.apiKey = '';
      }
    }
    this.migrateIfNeeded();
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

  provider(): string {
    const raw = this.readString(PREF_PROVIDER, AgentConfigDefaults.PROVIDER)
      .trim().toLowerCase();
    if (raw.length === 0) {
      return AgentConfigDefaults.PROVIDER;
    }
    return AgentProviderTable.isKnown(raw) ? raw : 'custom';
  }

  api(): string {
    const provider = this.provider();
    const raw = this.readString(PREF_API, '').trim().toLowerCase();
    if (raw.length > 0 && AgentProviderTable.supports(provider, raw)) {
      return raw;
    }
    return AgentProviderTable.defaultApi(provider);
  }

  /** Provider the stored key belongs to; empty keys keep the current provider. */
  keyProvider(): string {
    const raw = this.readString(PREF_KEY_PROVIDER, '').trim().toLowerCase();
    return raw.length > 0 ? raw : this.provider();
  }

  thinkingLevel(): string {
    const raw = this.readString(PREF_THINKING_LEVEL, '').trim().toLowerCase();
    return AgentThinkingLevels.isKnown(raw) ? raw : AgentConfigDefaults.THINKING_LEVEL;
  }

  customModels(): AgentCustomModel[] {
    return AgentModelConfigLogic.normalizeCustomModels(
      AgentModelConfigLogic.parseCustomModels(this.readString(PREF_CUSTOM_MODELS, '')),
    );
  }

  private activeKey(): string {
    return this.keyProvider() === this.provider() ? this.apiKey : '';
  }

  /** Whether any provider has a stored key. */
  hasStoredKey(): boolean {
    return this.apiKey.length > 0;
  }

  /** Whether the stored key belongs to [provider] and may be used for it. */
  hasKeyFor(providerValue: string): boolean {
    if (this.apiKey.length === 0) {
      return false;
    }
    const raw = providerValue.trim().toLowerCase();
    const target = AgentProviderTable.isKnown(raw) ? raw : 'custom';
    return this.keyProvider() === target;
  }

  hasAnyStoredKey(): boolean {
    return this.apiKey.length > 0;
  }

  hasConfig(): boolean {
    return this.hasKeyFor(this.provider());
  }

  enabledTools(): string[] {
    if (this.store === undefined) {
      return AgentToolCatalog.names();
    }
    const raw = this.store.getSync(PREF_ENABLED_TOOLS, MISSING) as string;
    return AgentToolCatalog.parseEnabled(raw === MISSING ? '' : raw, raw !== MISSING);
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
    const raw = this.readString(PREF_BASE_URL, '').trim();
    if (raw.length > 0) {
      return raw;
    }
    return AgentProviderTable.defaultBaseUrl(this.provider(), this.api());
  }

  model(): string {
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
    const stored = new AgentStoredConfig(
      this.provider(),
      this.api(),
      this.baseUrl(),
      this.model(),
      this.keyProvider(),
      this.thinkingLevel(),
      this.customModels(),
    );
    return AgentModelConfigLogic.draft(
      stored,
      this.apiKey.length > 0,
      this.enabledTools(),
      this.promptTemplate(),
    );
  }

  configJson(): string {
    const provider = this.provider();
    const value: Record<string, Object> = {
      'provider': provider,
      'providerName': AgentProviderTable.providerName(provider),
      'api': this.api(),
      'baseUrl': this.baseUrl(),
      'model': this.model(),
      'apiKey': this.activeKey(),
      'keyProvider': this.keyProvider(),
      'thinkingLevel': this.thinkingLevel(),
      'customModels': this.customModels(),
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
   * Persists the settings form.
   *
   * New pages call `saveSettings(draft, apiKey)`; the form fields come from `draft()`.
   * The existing `saveSettings(baseUrl, model, apiKey, enabledTools, promptTemplate)` call
   * shape keeps working and leaves provider, protocol, thinking and custom models untouched.
   * A blank API key keeps the stored key only when it belongs to the target provider.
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

  /** Model-only change: the next message uses it without rebuilding the runtime. */
  saveModel(providerValue: string, apiValue: string, modelValue: string): boolean {
    const store = this.store;
    if (store === undefined) {
      return false;
    }
    const rawProvider = providerValue.trim().toLowerCase();
    const provider = rawProvider.length === 0 ? AgentConfigDefaults.PROVIDER :
      (AgentProviderTable.isKnown(rawProvider) ? rawProvider : 'custom');
    let api = apiValue.trim().toLowerCase();
    if (api.length === 0) {
      api = AgentProviderTable.defaultApi(provider);
    }
    if (!AgentProviderTable.supports(provider, api)) {
      return false;
    }
    const model = modelValue.trim();
    if (model.length === 0 || !this.hasKeyFor(provider)) {
      return false;
    }
    const previousProvider = this.provider();
    const previousApi = this.api();
    store.putSync(PREF_PROVIDER, provider);
    store.putSync(PREF_API, api);
    store.putSync(PREF_MODEL, model);
    if (provider !== previousProvider || api !== previousApi) {
      const defaultUrl = AgentProviderTable.defaultBaseUrl(provider, api);
      if (defaultUrl.length > 0) {
        store.putSync(PREF_BASE_URL, defaultUrl);
      }
    }
    store.flushSync();
    return true;
  }

  saveThinkingLevel(level: string): boolean {
    const trimmed = level.trim().toLowerCase();
    if (!AgentThinkingLevels.isKnown(trimmed) || this.store === undefined) {
      return false;
    }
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
    store.flushSync();
  }

  savePromptTemplate(template: string): boolean {
    if (AgentPromptTemplate.validate(template).length > 0 || this.store === undefined) {
      return false;
    }
    this.store.putSync(PREF_PROMPT_TEMPLATE, template.trim());
    this.store.flushSync();
    return true;
  }

  saveCustomModels(list: AgentCustomModel[]): void {
    const store = this.store;
    if (store === undefined) {
      return;
    }
    const normalized = AgentModelConfigLogic.normalizeCustomModels(list);
    store.putSync(PREF_CUSTOM_MODELS, JSON.stringify(normalized));
    store.flushSync();
  }

  /**
   * Appends the saved model to `customModels` when the live directory does not contain it.
   * Call this after an `agentModels` event so a model from an older configuration stays
   * selectable. Returns true when the stored list changed.
   */
  reconcileModelCatalog(catalog: AgentModelCatalog): boolean {
    if (this.store === undefined) {
      return false;
    }
    const provider = this.provider();
    const api = this.api();
    const model = this.model();
    if (model.length === 0 || catalog.find(provider, api, model) !== undefined) {
      return false;
    }
    const customModels = this.customModels();
    if (AgentModelConfigLogic.containsCustomModel(customModels, provider, api, model)) {
      return false;
    }
    const next = AgentModelConfigLogic.normalizeCustomModels(
      customModels.concat([new AgentCustomModel(provider, api, model, model)]),
    );
    this.store.putSync(PREF_CUSTOM_MODELS, JSON.stringify(next));
    this.store.flushSync();
    return true;
  }

  private async persistDraft(draft: AgentSettingsDraft, keyInput: string): Promise<void> {
    const store = this.requireStore();
    const rawProvider = draft.provider.trim().toLowerCase();
    const provider = rawProvider.length === 0 ? AgentConfigDefaults.PROVIDER :
      (AgentProviderTable.isKnown(rawProvider) ? rawProvider : 'custom');
    let api = draft.api.trim().toLowerCase();
    if (api.length === 0) {
      api = AgentProviderTable.defaultApi(provider);
    }
    if (!AgentProviderTable.supports(provider, api)) {
      throw new Error('该提供商不支持此接口协议');
    }
    let baseUrl = draft.baseUrl.trim();
    if (baseUrl.length === 0) {
      baseUrl = AgentProviderTable.defaultBaseUrl(provider, api);
    }
    const baseUrlError = AgentModelConfigLogic.validateBaseUrl(baseUrl);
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
    const thinkingRaw = draft.thinkingLevel.trim().toLowerCase();
    const thinkingLevel = AgentThinkingLevels.isKnown(thinkingRaw)
      ? thinkingRaw : AgentConfigDefaults.THINKING_LEVEL;
    const customModels = AgentModelConfigLogic.normalizeCustomModels(draft.customModels);
    const selectedTools = AgentToolCatalog.names()
      .filter((name: string) => draft.enabledTools.indexOf(name) >= 0);

    const resolution = AgentModelConfigLogic.resolveKey(
      this.apiKey,
      this.keyProvider(),
      provider,
      keyInput,
    );
    if (resolution.error.length > 0) {
      throw new Error(resolution.error);
    }
    if (resolution.persist) {
      await this.writeKey(resolution.key);
    }
    this.apiKey = resolution.key;

    store.putSync(PREF_PROVIDER, provider);
    store.putSync(PREF_API, api);
    store.putSync(PREF_BASE_URL, baseUrl);
    store.putSync(PREF_MODEL, model);
    store.putSync(PREF_KEY_PROVIDER, resolution.keyProvider);
    store.putSync(PREF_THINKING_LEVEL, thinkingLevel);
    store.putSync(PREF_CUSTOM_MODELS, JSON.stringify(customModels));
    store.putSync(PREF_ENABLED_TOOLS, JSON.stringify(selectedTools));
    store.putSync(PREF_PROMPT_TEMPLATE, draft.promptTemplate.trim());
    this.sessionId();
    store.flushSync();
  }

  private async writeKey(value: string): Promise<void> {
    const attributes: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    attributes.set(asset.Tag.ALIAS, aliasBytes(KEY_ALIAS));
    attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    attributes.set(asset.Tag.SECRET, util.TextEncoder.create('utf-8').encodeInto(value));
    attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    await asset.add(attributes);
  }
}

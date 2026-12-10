// Pure model-configuration rules: defaults, pre-profile migration, custom model normalization
// and API-key resolution. Shared by AgentModelConfigStore, the settings page and unit tests;
// no persistence or network here. Android counterpart:
// app/src/main/java/com/qinghui/tasks/agent/AgentModelConfigStore.kt (same migration rules in
// docs/AGENT_PAGE_OVERHAUL.md 11.2). Defaults come from design/parity/control-policy.json.
import { AgentCustomModel, AgentSettingsDraft } from './AgentSettingsModels';
import { AgentApis, AgentProviderTable, AgentThinkingLevels } from './AgentModelCatalog';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

/** Defaults from the shared assistant settings contract (docs/AGENT_PAGE_OVERHAUL.md 11.1). */
export class AgentConfigDefaults {
  static readonly PROVIDER: string = QhControlPolicy.agentDefaultProvider;
  static readonly API: string = QhControlPolicy.agentDefaultApi;
  static readonly BASE_URL: string = QhControlPolicy.agentDefaultBaseUrl;
  static readonly MODEL: string = QhControlPolicy.agentDefaultModel;
  static readonly THINKING_LEVEL: string = QhControlPolicy.agentDefaultThinking;
}

/** Persisted values before migration; empty strings mean the key was not written yet. */
export class AgentRawConfig {
  provider: string;
  api: string;
  baseUrl: string;
  model: string;
  keyProvider: string;
  thinkingLevel: string;
  customModelsJson: string;
  customModelsPresent: boolean;

  constructor(
    provider: string,
    api: string,
    baseUrl: string,
    model: string,
    keyProvider: string,
    thinkingLevel: string,
    customModelsJson: string,
    customModelsPresent: boolean,
  ) {
    this.provider = provider;
    this.api = api;
    this.baseUrl = baseUrl;
    this.model = model;
    this.keyProvider = keyProvider;
    this.thinkingLevel = thinkingLevel;
    this.customModelsJson = customModelsJson;
    this.customModelsPresent = customModelsPresent;
  }
}

export class AgentStoredConfig {
  provider: string;
  api: string;
  baseUrl: string;
  model: string;
  keyProvider: string;
  thinkingLevel: string;
  customModels: AgentCustomModel[];

  constructor(
    provider: string,
    api: string,
    baseUrl: string,
    model: string,
    keyProvider: string,
    thinkingLevel: string,
    customModels: AgentCustomModel[],
  ) {
    this.provider = provider;
    this.api = api;
    this.baseUrl = baseUrl;
    this.model = model;
    this.keyProvider = keyProvider;
    this.thinkingLevel = thinkingLevel;
    this.customModels = customModels;
  }
}

export class AgentMigrationResult {
  config: AgentStoredConfig;
  changed: boolean;

  constructor(config: AgentStoredConfig, changed: boolean) {
    this.config = config;
    this.changed = changed;
  }
}

export class AgentKeyResolution {
  key: string;
  keyProvider: string;
  persist: boolean;
  error: string;

  constructor(key: string, keyProvider: string, persist: boolean, error: string) {
    this.key = key;
    this.keyProvider = keyProvider;
    this.persist = persist;
    this.error = error;
  }
}

/** Pure rules shared by the store, the settings page and the local unit tests. */
export class AgentModelConfigLogic {
  /** Infers a provider from a saved base URL; an empty URL keeps the shipped default. */
  static inferProvider(baseUrl: string): string {
    const value = baseUrl.trim().toLowerCase();
    if (value.length === 0) {
      return AgentConfigDefaults.PROVIDER;
    }
    if (value.indexOf('opencode.ai') >= 0) {
      return 'opencode-go';
    }
    if (value.indexOf('api.deepseek.com') >= 0) {
      return 'deepseek';
    }
    if (value.indexOf('api.openai.com') >= 0) {
      return 'openai';
    }
    if (value.indexOf('api.anthropic.com') >= 0) {
      return 'anthropic';
    }
    if (value.indexOf('generativelanguage.googleapis.com') >= 0) {
      return 'google';
    }
    return 'custom';
  }

  /**
   * Fills provider/api/keyProvider/thinkingLevel for configurations written before the
   * provider contract existed, keeping the saved baseUrl, model and key usable.
   *
   * Rules follow docs/AGENT_PAGE_OVERHAUL.md 11.2: infer provider from baseUrl, keep an
   * unknown provider as custom, choose a protocol the preset supports, and default the
   * missing keyProvider/thinking level. The legacy saved model is appended to customModels
   * when it is not a known built-in so it stays selectable after migration.
   */
  static migrate(raw: AgentRawConfig): AgentMigrationResult {
    const originalProvider = raw.provider.trim();
    const originalApi = raw.api.trim();
    const originalBaseUrl = raw.baseUrl.trim();
    const originalModel = raw.model.trim();
    const originalKeyProvider = raw.keyProvider.trim();
    const originalThinking = raw.thinkingLevel.trim();
    const providerKey = originalProvider.toLowerCase();
    const apiKey = originalApi.toLowerCase();

    let provider = providerKey;
    if (provider.length === 0) {
      provider = AgentModelConfigLogic.inferProvider(originalBaseUrl);
    } else if (!AgentProviderTable.isKnown(provider)) {
      provider = 'custom';
    }

    let api = apiKey;
    if (api.length === 0 || !AgentProviderTable.supports(provider, api)) {
      api = AgentProviderTable.defaultApi(provider);
    }

    let baseUrl = originalBaseUrl;
    if (baseUrl.length === 0) {
      baseUrl = AgentProviderTable.defaultBaseUrl(provider, api);
    }

    const model = originalModel.length > 0 ? originalModel : AgentConfigDefaults.MODEL;
    const keyProvider = originalKeyProvider.length > 0
      ? originalKeyProvider.toLowerCase() : provider;
    const thinkingLevel = AgentThinkingLevels.isKnown(originalThinking.toLowerCase())
      ? originalThinking.toLowerCase() : AgentConfigDefaults.THINKING_LEVEL;

    const parsedCustom = AgentModelConfigLogic.parseCustomModels(raw.customModelsJson);
    const customModels = AgentModelConfigLogic.normalizeCustomModels(parsedCustom);
    let customChanged = JSON.stringify(customModels) !== JSON.stringify(parsedCustom);

    // A configuration from before the provider contract cannot be checked against the live
    // directory, so keep its current model selectable as a custom model. Without this, a
    // working model would disappear from the model menu on first launch after upgrade.
    const legacy = originalProvider.length === 0 || originalApi.length === 0;
    if (legacy && !AgentProviderTable.isBuiltinModel(provider, model) &&
      !AgentModelConfigLogic.containsCustomModel(customModels, provider, api, model)) {
      customModels.push(new AgentCustomModel(provider, api, model, model));
      customChanged = true;
    }

    const changed = provider !== originalProvider || api !== originalApi ||
      baseUrl !== originalBaseUrl || model !== originalModel ||
      keyProvider !== originalKeyProvider || thinkingLevel !== originalThinking ||
      customChanged || (!raw.customModelsPresent && customModels.length > 0);

    return new AgentMigrationResult(
      new AgentStoredConfig(provider, api, baseUrl, model, keyProvider, thinkingLevel, customModels),
      changed,
    );
  }

  static parseCustomModels(raw: string): AgentCustomModel[] {
    if (raw.trim().length === 0) {
      return [];
    }
    let rawValue: Object;
    try {
      rawValue = JSON.parse(raw) as Object;
    } catch (_) {
      return [];
    }
    if (!rawValue || !Array.isArray(rawValue)) {
      return [];
    }
    const items: Object[] = rawValue as Object[];
    const result: AgentCustomModel[] = [];
    for (const candidate of items) {
      if (!candidate || Array.isArray(candidate) || typeof candidate !== 'object') {
        continue;
      }
      const item = candidate as Record<string, Object>;
      const provider = typeof item['provider'] === 'string' ? item['provider'] as string : '';
      const api = typeof item['api'] === 'string' ? item['api'] as string : '';
      const id = typeof item['id'] === 'string' ? item['id'] as string : '';
      const name = typeof item['name'] === 'string' ? item['name'] as string : '';
      if (provider.length === 0 || api.length === 0 || id.length === 0) {
        continue;
      }
      result.push(new AgentCustomModel(provider, api, id, name));
    }
    return result;
  }

  static normalizeCustomModels(list: AgentCustomModel[]): AgentCustomModel[] {
    const result: AgentCustomModel[] = [];
    const seen: string[] = [];
    for (const item of list) {
      const rawProvider = item.provider.trim().toLowerCase();
      if (rawProvider.length === 0) {
        continue;
      }
      const provider = AgentProviderTable.isKnown(rawProvider) ? rawProvider : 'custom';
      const api = item.api.trim().toLowerCase();
      const id = item.id.trim();
      const name = item.name.trim();
      if (api.length === 0 || id.length === 0 || !AgentApis.isKnown(api)) {
        continue;
      }
      const key = AgentCustomModel.key(provider, api, id);
      if (seen.indexOf(key) >= 0) {
        continue;
      }
      seen.push(key);
      result.push(new AgentCustomModel(provider, api, id, name));
    }
    return result;
  }

  static containsCustomModel(
    list: AgentCustomModel[],
    provider: string,
    api: string,
    id: string,
  ): boolean {
    return list.some((item: AgentCustomModel) =>
      item.provider === provider && item.api === api && item.id === id);
  }

  /**
   * A blank input keeps the stored key only when that key is bound to the target provider.
   * A key entered for another provider is persisted and rebound to that provider. This
   * prevents silently sending provider A's key to provider B after a settings switch.
   */
  static resolveKey(
    storedKey: string,
    storedKeyProvider: string,
    provider: string,
    inputKey: string,
  ): AgentKeyResolution {
    const trimmed = inputKey.trim();
    if (trimmed.length > 0) {
      return new AgentKeyResolution(trimmed, provider, true, '');
    }
    if (storedKey.length > 0 && storedKeyProvider === provider) {
      return new AgentKeyResolution(storedKey, provider, false, '');
    }
    return new AgentKeyResolution('', storedKeyProvider, false, 'API Key 不能为空');
  }

  static validateBaseUrl(value: string): string {
    const trimmed = value.trim();
    if (trimmed.length === 0) {
      return 'API 地址不能为空';
    }
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return 'API 地址必须以 http:// 或 https:// 开头';
    }
    return '';
  }

  static draft(
    config: AgentStoredConfig,
    anyStoredKey: boolean,
    enabledTools: string[],
    promptTemplate: string,
  ): AgentSettingsDraft {
    const hasApiKey = anyStoredKey && config.keyProvider === config.provider;
    return new AgentSettingsDraft(
      config.provider,
      config.api,
      config.baseUrl,
      config.model,
      hasApiKey,
      config.keyProvider,
      config.thinkingLevel,
      config.customModels,
      enabledTools,
      promptTemplate,
    );
  }
}

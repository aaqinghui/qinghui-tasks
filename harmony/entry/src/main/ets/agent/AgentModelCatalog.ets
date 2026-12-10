// Pure provider/model directory for the assistant settings page. Protocol strings mirror
// tools/agent-runtime/src/config.mjs; the `agentModels` event shape is
// docs/AGENT_PAGE_OVERHAUL.md 12.4. The offline table answers provider questions before the
// runtime directory arrives. Android counterpart:
// app/src/main/java/com/qinghui/tasks/agent/AgentModelCatalog.kt.
import { AgentCustomModel } from './AgentSettingsModels';

/** Protocol ids shared with the Pi runtime; keep the strings identical to `agentModels`. */
export class AgentApis {
  static readonly OPENAI_COMPLETIONS: string = 'openai-completions';
  static readonly OPENAI_RESPONSES: string = 'openai-responses';
  static readonly ANTHROPIC_MESSAGES: string = 'anthropic-messages';
  static readonly GOOGLE_GENERATIVE_AI: string = 'google-generative-ai';

  static all(): string[] {
    return [
      AgentApis.OPENAI_COMPLETIONS,
      AgentApis.OPENAI_RESPONSES,
      AgentApis.ANTHROPIC_MESSAGES,
      AgentApis.GOOGLE_GENERATIVE_AI,
    ];
  }

  static isKnown(api: string): boolean {
    return AgentApis.all().indexOf(api) >= 0;
  }

  /** Short label used by the settings page. */
  static shortName(api: string): string {
    if (api === AgentApis.OPENAI_COMPLETIONS) {
      return 'Completions';
    }
    if (api === AgentApis.OPENAI_RESPONSES) {
      return 'Responses';
    }
    if (api === AgentApis.ANTHROPIC_MESSAGES) {
      return 'Messages';
    }
    if (api === AgentApis.GOOGLE_GENERATIVE_AI) {
      return 'Gemini';
    }
    return api;
  }
}

/** Ordered thinking levels: off < minimal < low < medium < high < xhigh < max. */
export class AgentThinkingLevels {
  static readonly OFF: string = 'off';
  static readonly MINIMAL: string = 'minimal';
  static readonly LOW: string = 'low';
  static readonly MEDIUM: string = 'medium';
  static readonly HIGH: string = 'high';
  static readonly XHIGH: string = 'xhigh';
  static readonly MAX: string = 'max';

  static all(): string[] {
    return [
      AgentThinkingLevels.OFF,
      AgentThinkingLevels.MINIMAL,
      AgentThinkingLevels.LOW,
      AgentThinkingLevels.MEDIUM,
      AgentThinkingLevels.HIGH,
      AgentThinkingLevels.XHIGH,
      AgentThinkingLevels.MAX,
    ];
  }

  static isKnown(level: string): boolean {
    return AgentThinkingLevels.all().indexOf(level) >= 0;
  }

  static rank(level: string): number {
    return AgentThinkingLevels.all().indexOf(level);
  }

  /**
   * Mirrors Pi's `clampThinkingLevel`: exact match first, then the nearest higher supported
   * level, then the nearest lower one. A model without supported levels keeps the requested
   * level; the runtime still clamps it against the real model before a request.
   */
  static clamp(level: string, supported: string[]): string {
    if (supported.length === 0) {
      return level;
    }
    const available: string[] = [];
    for (const item of supported) {
      const normalized = item.trim().toLowerCase();
      if (AgentThinkingLevels.isKnown(normalized) && available.indexOf(normalized) < 0) {
        available.push(normalized);
      }
    }
    if (available.length === 0) {
      return level;
    }
    const requestedRaw = level.trim().toLowerCase();
    if (!AgentThinkingLevels.isKnown(requestedRaw)) {
      return available[0];
    }
    if (available.indexOf(requestedRaw) >= 0) {
      return requestedRaw;
    }
    const requested = AgentThinkingLevels.rank(requestedRaw);
    const order = AgentThinkingLevels.all();
    for (let index = requested; index < order.length; index += 1) {
      if (available.indexOf(order[index]) >= 0) {
        return order[index];
      }
    }
    for (let index = requested - 1; index >= 0; index -= 1) {
      if (available.indexOf(order[index]) >= 0) {
        return order[index];
      }
    }
    return available[0];
  }
}

export class AgentProviderDefinition {
  id: string;
  name: string;
  apis: string[];
  baseUrls: Record<string, string>;

  constructor(id: string, name: string, apis: string[], baseUrls: Record<string, string>) {
    this.id = id;
    this.name = name;
    this.apis = apis;
    this.baseUrls = baseUrls;
  }
}

export class AgentModelInfo {
  id: string;
  name: string;
  api: string;
  reasoning: boolean;
  thinkingLevels: string[];
  contextWindow: number;
  maxTokens: number;
  custom: boolean;

  constructor(
    id: string,
    name: string,
    api: string,
    reasoning: boolean,
    thinkingLevels: string[],
    contextWindow: number,
    maxTokens: number,
    custom: boolean = false,
  ) {
    this.id = id;
    this.name = name;
    this.api = api;
    this.reasoning = reasoning;
    this.thinkingLevels = thinkingLevels;
    this.contextWindow = contextWindow;
    this.maxTokens = maxTokens;
    this.custom = custom;
  }

  displayName(): string {
    return this.name.length > 0 ? this.name : this.id;
  }
}

export class AgentProviderInfo {
  id: string;
  name: string;
  apis: string[];
  baseUrls: Record<string, string>;
  models: AgentModelInfo[];

  constructor(
    id: string,
    name: string,
    apis: string[],
    baseUrls: Record<string, string>,
    models: AgentModelInfo[],
  ) {
    this.id = id;
    this.name = name;
    this.apis = apis;
    this.baseUrls = baseUrls;
    this.models = models;
  }
}

const BUILTIN_PROVIDERS: AgentProviderDefinition[] = [
  new AgentProviderDefinition('opencode-go', 'OpenCode Go',
    AgentApis.all(), {
      'openai-completions': 'https://opencode.ai/inference/go/openai/v1',
      'openai-responses': 'https://opencode.ai/inference/go/openai/v1',
      'anthropic-messages': 'https://opencode.ai/inference/go/anthropic',
      'google-generative-ai': 'https://opencode.ai/inference/go/google/v1beta',
    }),
  new AgentProviderDefinition('deepseek', 'DeepSeek',
    [AgentApis.OPENAI_COMPLETIONS], {
      'openai-completions': 'https://api.deepseek.com',
    }),
  new AgentProviderDefinition('openai', 'OpenAI',
    [AgentApis.OPENAI_RESPONSES], {
      'openai-responses': 'https://api.openai.com/v1',
    }),
  new AgentProviderDefinition('anthropic', 'Anthropic',
    [AgentApis.ANTHROPIC_MESSAGES], {
      'anthropic-messages': 'https://api.anthropic.com',
    }),
  new AgentProviderDefinition('google', 'Google',
    [AgentApis.GOOGLE_GENERATIVE_AI], {
      'google-generative-ai': 'https://generativelanguage.googleapis.com/v1beta',
    }),
  new AgentProviderDefinition('custom', '自定义',
    AgentApis.all(), {}),
];

// Only the models the app can guarantee offline; migration uses this to decide whether a
// saved pre-profile model needs a custom-model fallback entry.
const BUILTIN_MODEL_IDS: Record<string, string[]> = {
  'opencode-go': ['deepseek-v4.1-flash', 'deepseek-v4-pro'],
};

/** Offline provider table from the shared settings contract, used before `agentModels` arrives. */
export class AgentProviderTable {
  static all(): AgentProviderDefinition[] {
    return BUILTIN_PROVIDERS.slice();
  }

  static find(id: string): AgentProviderDefinition | undefined {
    const key = id.trim().toLowerCase();
    return BUILTIN_PROVIDERS.find((provider: AgentProviderDefinition) => provider.id === key);
  }

  static isKnown(id: string): boolean {
    return AgentProviderTable.find(id) !== undefined;
  }

  static providerName(id: string): string {
    const provider = AgentProviderTable.find(id);
    return provider !== undefined ? provider.name : id.trim();
  }

  static apis(id: string): string[] {
    const provider = AgentProviderTable.find(id);
    return provider !== undefined ? provider.apis : [];
  }

  static defaultApi(id: string): string {
    const apis = AgentProviderTable.apis(id);
    return apis.length > 0 ? apis[0] : AgentApis.OPENAI_COMPLETIONS;
  }

  static supports(id: string, api: string): boolean {
    return AgentProviderTable.apis(id).indexOf(api.trim().toLowerCase()) >= 0;
  }

  static defaultBaseUrl(id: string, api: string): string {
    const provider = AgentProviderTable.find(id);
    if (provider === undefined) {
      return '';
    }
    const value = provider.baseUrls[api.trim().toLowerCase()];
    return typeof value === 'string' ? value : '';
  }

  static isBuiltinModel(provider: string, id: string): boolean {
    const ids = BUILTIN_MODEL_IDS[provider.trim().toLowerCase()];
    return ids !== undefined && ids.indexOf(id.trim()) >= 0;
  }
}

interface AgentModelJson {
  id?: string;
  name?: string;
  api?: string;
  reasoning?: boolean;
  thinkingLevels?: string[];
  contextWindow?: number;
  maxTokens?: number;
}

interface AgentProviderJson {
  id?: string;
  name?: string;
  apis?: string[];
  baseUrls?: Record<string, string>;
  models?: AgentModelJson[];
}

interface AgentCustomModelJson {
  provider?: string;
  api?: string;
  id?: string;
  name?: string;
}

interface AgentModelsEventJson {
  providers?: AgentProviderJson[];
  customModels?: AgentCustomModelJson[];
}

function stringValue(value: Object | undefined, fallback: string): string {
  return typeof value === 'string' ? value as string : fallback;
}

function numberValue(value: Object | undefined, fallback: number): number {
  return typeof value === 'number' ? value as number : fallback;
}

function booleanValue(value: Object | undefined, fallback: boolean): boolean {
  return typeof value === 'boolean' ? value as boolean : fallback;
}

function stringArray(value: string[] | undefined): string[] {
  const items: string[] = Array.isArray(value) ? value : [];
  const result: string[] = [];
  for (const item of items) {
    if (typeof item === 'string' && item.length > 0 && result.indexOf(item) < 0) {
      result.push(item);
    }
  }
  return result;
}

function apiArray(value: string[] | undefined): string[] {
  const result: string[] = [];
  for (const item of stringArray(value)) {
    const api = item.trim().toLowerCase();
    if (api.length > 0 && result.indexOf(api) < 0) {
      result.push(api);
    }
  }
  return result;
}

function thinkingArray(value: string[] | undefined): string[] {
  const result: string[] = [];
  for (const item of stringArray(value)) {
    const level = item.trim().toLowerCase();
    if (AgentThinkingLevels.isKnown(level) && result.indexOf(level) < 0) {
      result.push(level);
    }
  }
  return result;
}

function baseUrlMap(value: Record<string, string> | undefined): Record<string, string> {
  const result: Record<string, string> = {};
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    return result;
  }
  for (const key of Object.keys(value)) {
    const item = value[key];
    if (typeof item === 'string' && item.length > 0) {
      result[key.trim().toLowerCase()] = item;
    }
  }
  return result;
}

/**
 * Parsed `agentModels` directory. Parsing never throws: malformed or empty input yields an
 * empty catalog while the offline provider table still answers provider metadata questions.
 */
export class AgentModelCatalog {
  private providerList: AgentProviderInfo[] = [];
  private customList: AgentCustomModel[] = [];

  static parse(json: string): AgentModelCatalog {
    const catalog = new AgentModelCatalog();
    if (json.trim().length === 0) {
      return catalog;
    }
    let rawValue: Object;
    try {
      rawValue = JSON.parse(json) as Object;
    } catch (_) {
      return catalog;
    }
    if (!rawValue || Array.isArray(rawValue) || typeof rawValue !== 'object') {
      return catalog;
    }
    const event = rawValue as AgentModelsEventJson;
    const rawProviders: Object[] = Array.isArray(event.providers)
      ? event.providers as Object[] : [];
    for (const candidate of rawProviders) {
      if (!candidate || Array.isArray(candidate) || typeof candidate !== 'object') {
        continue;
      }
      const raw = candidate as AgentProviderJson;
      const id = stringValue(raw.id, '').trim().toLowerCase();
      if (id.length === 0) {
        continue;
      }
      const def = AgentProviderTable.find(id);
      const name = stringValue(raw.name, def !== undefined ? def.name : id).trim();
      const apis = apiArray(raw.apis);
      const providerApis = apis.length > 0 ? apis : AgentProviderTable.apis(id);
      const models: AgentModelInfo[] = [];
      const rawModels: Object[] = Array.isArray(raw.models)
        ? raw.models as Object[] : [];
      for (const modelCandidate of rawModels) {
        if (!modelCandidate || Array.isArray(modelCandidate) ||
          typeof modelCandidate !== 'object') {
          continue;
        }
        const rawModel = modelCandidate as AgentModelJson;
        const modelId = stringValue(rawModel.id, '').trim();
        if (modelId.length === 0) {
          continue;
        }
        const reasoning = booleanValue(rawModel.reasoning, false);
        let levels: string[];
        if (!reasoning) {
          levels = [AgentThinkingLevels.OFF];
        } else {
          const parsedLevels = thinkingArray(rawModel.thinkingLevels);
          levels = parsedLevels.length > 0 ? parsedLevels : AgentThinkingLevels.all();
        }
        models.push(new AgentModelInfo(
          modelId,
          stringValue(rawModel.name, modelId).trim(),
          stringValue(rawModel.api, AgentProviderTable.defaultApi(id)).trim().toLowerCase(),
          reasoning,
          levels,
          numberValue(rawModel.contextWindow, 0),
          numberValue(rawModel.maxTokens, 0),
        ));
      }
      catalog.providerList.push(new AgentProviderInfo(id, name, providerApis,
        baseUrlMap(raw.baseUrls), models));
    }
    catalog.customList = AgentModelCatalog.parseCustomModels(event.customModels);
    catalog.mergeCustomModels();
    return catalog;
  }

  private static parseCustomModels(raw: AgentCustomModelJson[] | undefined): AgentCustomModel[] {
    const result: AgentCustomModel[] = [];
    const seen: string[] = [];
    const items: Object[] = Array.isArray(raw) ? raw as Object[] : [];
    for (const candidate of items) {
      if (!candidate || Array.isArray(candidate) || typeof candidate !== 'object') {
        continue;
      }
      const item = candidate as AgentCustomModelJson;
      const provider = stringValue(item.provider, '').trim().toLowerCase();
      const api = stringValue(item.api, '').trim().toLowerCase();
      const id = stringValue(item.id, '').trim();
      if (provider.length === 0 || api.length === 0 || id.length === 0) {
        continue;
      }
      const key = AgentCustomModel.key(provider, api, id);
      if (seen.indexOf(key) >= 0) {
        continue;
      }
      seen.push(key);
      result.push(new AgentCustomModel(provider, api, id, stringValue(item.name, '').trim()));
    }
    return result;
  }

  private mergeCustomModels(): void {
    for (const provider of this.providerList) {
      for (const custom of this.customList) {
        if (custom.provider !== provider.id) {
          continue;
        }
        const exists = provider.models.some((model: AgentModelInfo) =>
          model.id === custom.id && model.api === custom.api);
        if (!exists) {
          provider.models.push(new AgentModelInfo(
            custom.id, custom.displayName(), custom.api, false,
            [AgentThinkingLevels.OFF], 0, 0, true,
          ));
        }
      }
    }
  }

  providers(): AgentProviderInfo[] {
    return this.providerList;
  }

  /** Parsed provider, or the offline definition with an empty model list.
   * An unknown provider returns undefined; callers must not invent a provider row. */
  provider(id: string): AgentProviderInfo | undefined {
    const key = id.trim().toLowerCase();
    const parsed = this.providerList.find((provider: AgentProviderInfo) => provider.id === key);
    if (parsed !== undefined) {
      return parsed;
    }
    const def = AgentProviderTable.find(key);
    if (def === undefined) {
      return undefined;
    }
    return new AgentProviderInfo(def.id, def.name, def.apis, def.baseUrls, []);
  }

  models(provider: string, api: string): AgentModelInfo[] {
    // A model id is unique per api within a provider; custom entries never replace a known
    // model with richer metadata, they only fill gaps.
    const providerId = provider.trim().toLowerCase();
    const apiId = api.trim().toLowerCase();
    const parsed = this.providerList.find((item: AgentProviderInfo) => item.id === providerId);
    const result: AgentModelInfo[] = [];
    const seen: string[] = [];
    if (parsed !== undefined) {
      for (const model of parsed.models) {
        if (model.api !== apiId || seen.indexOf(model.id) >= 0) {
          continue;
        }
        seen.push(model.id);
        result.push(model);
      }
    }
    for (const custom of this.customList) {
      if (custom.provider !== providerId || custom.api !== apiId ||
        seen.indexOf(custom.id) >= 0) {
        continue;
      }
      seen.push(custom.id);
      result.push(new AgentModelInfo(custom.id, custom.displayName(), custom.api, false,
        [AgentThinkingLevels.OFF], 0, 0, true));
    }
    return result;
  }

  find(provider: string, api: string, id: string): AgentModelInfo | undefined {
    const modelId = id.trim();
    if (modelId.length === 0) {
      return undefined;
    }
    return this.models(provider, api).find((model: AgentModelInfo) => model.id === modelId);
  }

  /** Case-insensitive match on model id and display name; an empty query returns the list. */
  search(provider: string, api: string, query: string): AgentModelInfo[] {
    const needle = query.trim().toLowerCase();
    const models = this.models(provider, api);
    if (needle.length === 0) {
      return models;
    }
    return models.filter((model: AgentModelInfo) =>
      model.id.toLowerCase().indexOf(needle) >= 0 ||
      model.name.toLowerCase().indexOf(needle) >= 0);
  }

  providerName(id: string): string {
    const key = id.trim().toLowerCase();
    if (AgentProviderTable.isKnown(key)) {
      return AgentProviderTable.providerName(key);
    }
    const parsed = this.providerList.find((provider: AgentProviderInfo) => provider.id === key);
    return parsed !== undefined ? parsed.name : id.trim();
  }

  defaultBaseUrl(provider: string, api: string): string {
    // Runtime-reported baseUrls win, because a proxy or regional endpoint may differ from the
    // static table; the table is only the offline fallback.
    const providerId = provider.trim().toLowerCase();
    const apiId = api.trim().toLowerCase();
    const parsed = this.providerList.find((item: AgentProviderInfo) => item.id === providerId);
    if (parsed !== undefined) {
      const value = parsed.baseUrls[apiId];
      if (typeof value === 'string' && value.length > 0) {
        return value;
      }
    }
    return AgentProviderTable.defaultBaseUrl(providerId, apiId);
  }

  providerApis(provider: string): string[] {
    const providerId = provider.trim().toLowerCase();
    const parsed = this.providerList.find((item: AgentProviderInfo) => item.id === providerId);
    if (parsed !== undefined && parsed.apis.length > 0) {
      const result: string[] = [];
      for (const api of parsed.apis) {
        const value = api.trim().toLowerCase();
        if (value.length > 0 && result.indexOf(value) < 0) {
          result.push(value);
        }
      }
      if (result.length > 0) {
        return result;
      }
    }
    return AgentProviderTable.apis(providerId);
  }

  customModels(): AgentCustomModel[] {
    return this.customList;
  }

  static clampThinking(level: string, supported: string[]): string {
    return AgentThinkingLevels.clamp(level, supported);
  }
}

// Provider profile model and pure list rules shared by the settings pages, the store and
// tests. A profile is a user-added provider instance (preset + display name + api + baseUrl
// + model list); presets are templates only and are never rows by themselves. Android
// counterpart: app/src/main/java/com/qinghui/tasks/agent/AgentProviderProfiles.kt.
import { AgentCustomModel } from './AgentSettingsModels';
import { AgentApis, AgentProviderTable } from './AgentModelCatalog';

/** One model the user explicitly added to a provider profile. */
export class AgentModelEntry {
  id: string;
  name: string;

  constructor(id: string, name: string = '') {
    this.id = id;
    this.name = name;
  }

  displayName(): string {
    return this.name.trim().length > 0 ? this.name.trim() : this.id;
  }
}

/**
 * A user-created provider entry. `preset` selects the platform factory; `name` is the
 * user-visible provider name and may differ from the preset name.
 */
export class AgentProviderProfile {
  id: string;
  preset: string;
  name: string;
  api: string;
  baseUrl: string;
  enabled: boolean;
  models: AgentModelEntry[];
  selectedModel: string;

  constructor(
    id: string,
    preset: string,
    name: string,
    api: string,
    baseUrl: string,
    enabled: boolean = true,
    models: AgentModelEntry[] = [],
    selectedModel: string = '',
  ) {
    this.id = id;
    this.preset = preset;
    this.name = name;
    this.api = api;
    this.baseUrl = baseUrl;
    this.enabled = enabled;
    this.models = models;
    this.selectedModel = selectedModel;
  }

  model(id: string): AgentModelEntry | undefined {
    return this.models.find((item: AgentModelEntry) => item.id === id);
  }
}

interface AgentModelEntryJson {
  id?: string;
  name?: string;
}

interface AgentProviderProfileJson {
  id?: string;
  preset?: string;
  name?: string;
  api?: string;
  baseUrl?: string;
  enabled?: boolean;
  models?: AgentModelEntryJson[];
  model?: string;
}

class AgentModelEntryOut {
  id: string;
  name: string;

  constructor(id: string, name: string) {
    this.id = id;
    this.name = name;
  }
}

class AgentProviderProfileOut {
  id: string;
  preset: string;
  name: string;
  api: string;
  baseUrl: string;
  enabled: boolean;
  models: AgentModelEntryOut[];
  model: string;

  constructor(profile: AgentProviderProfile) {
    this.id = profile.id;
    this.preset = profile.preset;
    this.name = profile.name;
    this.api = profile.api;
    this.baseUrl = profile.baseUrl;
    this.enabled = profile.enabled;
    this.model = profile.selectedModel;
    this.models = profile.models.map((entry: AgentModelEntry) =>
      new AgentModelEntryOut(entry.id, entry.name));
  }
}

function stringValue(value: Object | undefined, fallback: string): string {
  return typeof value === 'string' ? value as string : fallback;
}

/**
 * Pure profile list rules shared by the settings pages, the store and local tests.
 *
 * The list only contains providers the user added. Presets are templates used when adding,
 * never rows in the list by themselves.
 */
export class AgentProviderProfileLogic {
  static readonly NAME_MAX_LENGTH: number = 30;
  static readonly MODEL_ID_MAX_LENGTH: number = 100;

  static normalizePreset(value: string): string {
    // An unknown/migrated provider id must still run, and the runtime treats unknown ids as
    // custom; normalize here so the settings UI and runtime agree before building a request.
    const raw = value.trim().toLowerCase();
    return AgentProviderTable.isKnown(raw) ? raw : 'custom';
  }

  static normalizeApi(preset: string, value: string): string {
    const raw = value.trim().toLowerCase();
    if (raw.length > 0 && AgentApis.isKnown(raw) && AgentProviderTable.supports(preset, raw)) {
      return raw;
    }
    return AgentProviderTable.defaultApi(preset);
  }

  static displayProviderName(preset: string): string {
    return AgentProviderTable.providerName(preset);
  }

  static decode(raw: string): AgentProviderProfile[] {
    // Decoding tolerates corrupt/partial JSON because this string is user-scoped storage:
    // invalid profiles are skipped, ids are deduped, and missing name/baseUrl/model falls
    // back to preset defaults so an old list still opens.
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
    const profiles: AgentProviderProfile[] = [];
    const seen: string[] = [];
    for (const candidate of items) {
      if (!candidate || Array.isArray(candidate) || typeof candidate !== 'object') {
        continue;
      }
      const item = candidate as AgentProviderProfileJson;
      const id = stringValue(item.id, '').trim();
      if (id.length === 0 || seen.indexOf(id) >= 0) {
        continue;
      }
      seen.push(id);
      const preset = AgentProviderProfileLogic.normalizePreset(stringValue(item.preset, ''));
      const api = AgentProviderProfileLogic.normalizeApi(preset, stringValue(item.api, ''));
      const rawName = stringValue(item.name, '').trim();
      const name = rawName.length > 0 ? rawName
        : AgentProviderProfileLogic.displayProviderName(preset);
      const rawBaseUrl = stringValue(item.baseUrl, '').trim();
      const baseUrl = rawBaseUrl.length > 0 ? rawBaseUrl
        : AgentProviderTable.defaultBaseUrl(preset, api);
      const models = AgentProviderProfileLogic.decodeModels(item.models);
      const selectedCandidate = stringValue(item.model, '').trim();
      const selected = models.some((entry: AgentModelEntry) => entry.id === selectedCandidate)
        ? selectedCandidate : '';
      profiles.push(new AgentProviderProfile(
        id,
        preset,
        name,
        api,
        baseUrl,
        item.enabled === undefined ? true : item.enabled === true,
        models,
        selected,
      ));
    }
    return profiles;
  }

  static encode(profiles: AgentProviderProfile[]): string {
    return JSON.stringify(profiles.map((profile: AgentProviderProfile) =>
      new AgentProviderProfileOut(profile)));
  }

  static active(profiles: AgentProviderProfile[], activeId: string): AgentProviderProfile | undefined {
    // Fallback order matters for the runtime: stored id, then any enabled profile, then the
    // first profile (so a user who disabled everything can still re-enable and edit).
    const stored = profiles.find((profile: AgentProviderProfile) => profile.id === activeId);
    if (stored !== undefined) {
      return stored;
    }
    const enabled = profiles.find((profile: AgentProviderProfile) => profile.enabled);
    return enabled !== undefined ? enabled : profiles[0];
  }

  static uniqueName(profiles: AgentProviderProfile[], base: string): string {
    const trimmed = base.trim();
    const wanted = trimmed.length > 0 ? trimmed : '提供商';
    const exists = (candidate: string): boolean => profiles.some((profile: AgentProviderProfile) =>
      profile.name.toLowerCase() === candidate.toLowerCase());
    if (!exists(wanted)) {
      return wanted;
    }
    let index = 2;
    while (exists(`${wanted} ${index}`)) {
      index += 1;
    }
    return `${wanted} ${index}`;
  }

  static normalizeName(value: string): string {
    return value.trim().substring(0, AgentProviderProfileLogic.NAME_MAX_LENGTH);
  }

  static normalizeModel(id: string, name: string): AgentModelEntry | undefined {
    const trimmedId = id.trim().substring(0, AgentProviderProfileLogic.MODEL_ID_MAX_LENGTH);
    if (trimmedId.length === 0) {
      return undefined;
    }
    const trimmedName = name.trim().substring(0, AgentProviderProfileLogic.MODEL_ID_MAX_LENGTH);
    return new AgentModelEntry(trimmedId, trimmedName);
  }

  static withModel(profile: AgentProviderProfile, model: AgentModelEntry): AgentProviderProfile {
    // Adding a model keeps the existing selection; an empty selection adopts the new model so
    // the profile cannot end up with models but no selected model.
    const models = profile.models.filter((entry: AgentModelEntry) => entry.id !== model.id);
    models.push(model);
    const selected = profile.selectedModel.length > 0 ? profile.selectedModel : model.id;
    return new AgentProviderProfile(profile.id, profile.preset, profile.name, profile.api,
      profile.baseUrl, profile.enabled, models, selected);
  }

  static withoutModel(profile: AgentProviderProfile, modelId: string): AgentProviderProfile {
    // Removing the selected model must move the selection to a remaining model, otherwise
    // the runtime would request a model that is no longer listed.
    const models = profile.models.filter((entry: AgentModelEntry) => entry.id !== modelId);
    let selected = profile.selectedModel;
    if (profile.selectedModel === modelId) {
      selected = models.length > 0 ? models[0].id : '';
    }
    return new AgentProviderProfile(profile.id, profile.preset, profile.name, profile.api,
      profile.baseUrl, profile.enabled, models, selected);
  }

  static mergeModels(
    profile: AgentProviderProfile,
    incoming: AgentModelEntry[],
  ): AgentProviderProfile {
    const seen: string[] = profile.models.map((entry: AgentModelEntry) => entry.id);
    const merged: AgentModelEntry[] = profile.models.slice();
    for (const model of incoming) {
      const normalized = AgentProviderProfileLogic.normalizeModel(model.id, model.name);
      if (normalized === undefined || seen.indexOf(normalized.id) >= 0) {
        continue;
      }
      seen.push(normalized.id);
      merged.push(normalized);
    }
    return new AgentProviderProfile(profile.id, profile.preset, profile.name, profile.api,
      profile.baseUrl, profile.enabled, merged, profile.selectedModel);
  }

  /** Enables or disables one profile. The last enabled profile cannot be disabled. */
  static setEnabled(
    profiles: AgentProviderProfile[],
    id: string,
    enabled: boolean,
  ): AgentProviderProfile[] | undefined {
    const target = profiles.find((profile: AgentProviderProfile) => profile.id === id);
    if (target === undefined) {
      return undefined;
    }
    const enabledCount = profiles.filter((profile: AgentProviderProfile) => profile.enabled).length;
    if (!enabled && target.enabled && enabledCount <= 1) {
      return undefined;
    }
    return profiles.map((profile: AgentProviderProfile) =>
      profile.id === id
        ? new AgentProviderProfile(profile.id, profile.preset, profile.name, profile.api,
          profile.baseUrl, enabled, profile.models, profile.selectedModel)
        : profile);
  }

  /** Models migrated from the pre-profile custom model list. */
  static modelsFor(
    customModels: AgentCustomModel[],
    preset: string,
    api: string,
    selectedModel: string,
  ): AgentModelEntry[] {
    const models: AgentModelEntry[] = [];
    const seen: string[] = [];
    for (const custom of customModels) {
      if (custom.provider !== preset || custom.api !== api) {
        continue;
      }
      const normalized = AgentProviderProfileLogic.normalizeModel(custom.id, custom.name);
      if (normalized === undefined || seen.indexOf(normalized.id) >= 0) {
        continue;
      }
      seen.push(normalized.id);
      models.push(normalized);
    }
    const selected = selectedModel.trim();
    if (selected.length > 0 && seen.indexOf(selected) < 0) {
      models.push(new AgentModelEntry(selected, selected));
    }
    return models;
  }

  /** Provider key map stored inside the encrypted Asset Store secret.
   * Strict on purpose: if any value is not a string the blob is treated as the pre-profile
   * bare key (`undefined`), which the store then migrates to the first profile. */
  static decodeKeyMap(raw: string): Map<string, string> | undefined {
    if (raw.trim().length === 0) {
      return undefined;
    }
    let rawValue: Object;
    try {
      rawValue = JSON.parse(raw) as Object;
    } catch (_) {
      return undefined;
    }
    if (!rawValue || Array.isArray(rawValue) || typeof rawValue !== 'object') {
      return undefined;
    }
    const record = rawValue as Record<string, Object>;
    const map: Map<string, string> = new Map<string, string>();
    for (const key of Object.keys(record)) {
      const value = record[key];
      if (typeof value !== 'string') {
        return undefined;
      }
      if (value.length > 0) {
        map.set(key, value as string);
      }
    }
    return map;
  }

  static encodeKeyMap(keys: Map<string, string>): string {
    const record: Record<string, string> = {};
    keys.forEach((value: string, key: string) => {
      if (value.length > 0) {
        record[key] = value;
      }
    });
    return JSON.stringify(record);
  }

  private static decodeModels(raw: AgentModelEntryJson[] | undefined): AgentModelEntry[] {
    const items: Object[] = Array.isArray(raw) ? raw as Object[] : [];
    const models: AgentModelEntry[] = [];
    const seen: string[] = [];
    for (const candidate of items) {
      if (!candidate || Array.isArray(candidate) || typeof candidate !== 'object') {
        continue;
      }
      const item = candidate as AgentModelEntryJson;
      const normalized = AgentProviderProfileLogic.normalizeModel(
        stringValue(item.id, ''),
        stringValue(item.name, ''),
      );
      if (normalized === undefined || seen.indexOf(normalized.id) >= 0) {
        continue;
      }
      seen.push(normalized.id);
      models.push(normalized);
    }
    return models;
  }
}

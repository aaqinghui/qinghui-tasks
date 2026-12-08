import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { AgentToolCatalog } from './AgentSettingsModels';

const STORE_NAME: string = 'agent_model';
const KEY_ALIAS: string = 'qinghui_agent_model_key';
const NOT_FOUND_CODE: number = 24000002;
const DEFAULT_BASE_URL: string = 'https://opencode.ai/inference/go/openai/v1';
const DEFAULT_MODEL: string = 'deepseek-v4.1-flash';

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
    this.initialized = true;
  }

  hasConfig(): boolean {
    return this.apiKey.length > 0;
  }

  hasStoredKey(): boolean {
    return this.apiKey.length > 0;
  }

  enabledTools(): string[] {
    if (this.store === undefined) {
      return AgentToolCatalog.names();
    }
    const raw = this.store.getSync('enabled_tools', '__missing__') as string;
    if (raw === '__missing__') {
      return AgentToolCatalog.names();
    }
    if (raw.length === 0) {
      return [];
    }
    try {
      const parsed = JSON.parse(raw) as string[];
      const selected: string[] = [];
      parsed.forEach((name: string) => {
        if (AgentToolCatalog.isKnown(name) && selected.indexOf(name) < 0) {
          selected.push(name);
        }
      });
      return AgentToolCatalog.names().filter((name: string) => selected.indexOf(name) >= 0);
    } catch (_) {
      const selected: string[] = raw.split(',').map((name: string) => name.trim());
      return AgentToolCatalog.names().filter((name: string) => selected.indexOf(name) >= 0);
    }
  }

  promptTemplate(): string {
    return this.store?.getSync('prompt_template', '') as string || '';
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
    return this.store?.getSync('base_url', DEFAULT_BASE_URL) as string || DEFAULT_BASE_URL;
  }

  model(): string {
    return this.store?.getSync('model', DEFAULT_MODEL) as string || DEFAULT_MODEL;
  }

  sessionId(): string {
    if (this.store === undefined) {
      return '';
    }
    const existing = this.store.getSync('session_id', '') as string;
    if (existing.length > 0) {
      return existing;
    }
    const next = util.generateRandomUUID();
    this.store.putSync('session_id', next);
    this.store.flushSync();
    return next;
  }

  configJson(): string {
    const value: Record<string, Object> = {
      'baseUrl': this.baseUrl(),
      'model': this.model(),
      'apiKey': this.apiKey,
      'sessionId': this.sessionId(),
      'timezone': this.timezone(),
      'now': new Date().toISOString(),
      'enabledTools': this.enabledTools(),
      'promptTemplate': this.promptTemplate()
    };
    return JSON.stringify(value);
  }

  async save(baseUrl: string, model: string, apiKey: string): Promise<void> {
    await this.saveSettings(baseUrl, model, apiKey, this.enabledTools(), this.promptTemplate());
  }

  /**
   * Persists the whole settings form. A blank API key keeps the stored key, so changing
   * tools or instructions does not require re-entering it.
   */
  async saveSettings(
    baseUrl: string,
    model: string,
    apiKey: string,
    enabledTools: string[],
    promptTemplate: string,
  ): Promise<void> {
    if (this.store === undefined) {
      throw new Error('模型设置尚未初始化');
    }
    const trimmedKey = apiKey.trim();
    const effectiveKey = trimmedKey.length > 0 ? trimmedKey : this.apiKey;
    if (effectiveKey.length === 0) {
      throw new Error('API Key 不能为空');
    }
    if (trimmedKey.length > 0) {
      const attributes: asset.AssetMap = new Map<asset.Tag, asset.Value>();
      attributes.set(asset.Tag.ALIAS, aliasBytes(KEY_ALIAS));
      attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
      attributes.set(asset.Tag.SECRET, util.TextEncoder.create('utf-8').encodeInto(trimmedKey));
      attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      await asset.add(attributes);
      this.apiKey = trimmedKey;
    }
    const selected = AgentToolCatalog.names().filter((name: string) => enabledTools.indexOf(name) >= 0);
    this.store.putSync('base_url', baseUrl.trim().length > 0 ? baseUrl.trim() : DEFAULT_BASE_URL);
    this.store.putSync('model', model.trim().length > 0 ? model.trim() : DEFAULT_MODEL);
    this.store.putSync('enabled_tools', JSON.stringify(selected));
    this.store.putSync('prompt_template', promptTemplate.trim());
    this.sessionId();
    this.store.flushSync();
  }
}

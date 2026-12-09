import { autoSyncPreference } from './BackgroundSyncPolicy';
import {
  remoteEndpoint,
  remoteScope,
  remoteSecret,
  sha256,
  S3Config
} from './RemoteStoreTransport';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREFERENCES_NAME: string = 'qinghui_s3_ui';
const ENDPOINT_KEY: string = 'endpoint';
const BUCKET_KEY: string = 'bucket';
const OBJECT_KEY: string = 'object_key';
const REGION_KEY: string = 'region';
const ACCESS_KEY_ID_KEY: string = 'access_key_id';
const AUTO_SYNC_ENABLED_KEY: string = 'auto_sync_enabled';
const LAST_SYNC_AT_KEY: string = 'last_sync_at';
const LAST_SYNC_STATUS_KEY: string = 'last_sync_status';

export class S3Preferences {
  private static instance: S3Preferences | undefined = undefined;
  private scope: string = '';
  private store: preferences.Preferences | undefined = undefined;

  static shared(): S3Preferences {
    if (S3Preferences.instance === undefined) {
      S3Preferences.instance = new S3Preferences();
    }
    return S3Preferences.instance;
  }

  async initialize(context: common.Context): Promise<void> {
    const scope = await remoteScope();
    if (this.store !== undefined && this.scope === scope) {
      return;
    }
    this.store = await preferences.getPreferences(context, scope === 'local' ? PREFERENCES_NAME : `${PREFERENCES_NAME}_${await sha256(scope)}`);
    this.scope = scope;
  }

  private async value(key: string, fallback: string): Promise<string> {
    if (this.store === undefined) {
      return fallback;
    }
    const stored = await this.store.get(key, fallback);
    return typeof stored === 'string' ? stored : fallback;
  }

  async getEndpoint(): Promise<string> {
    return this.value(ENDPOINT_KEY, '');
  }

  async getBucket(): Promise<string> {
    return this.value(BUCKET_KEY, '');
  }

  async getObjectKey(): Promise<string> {
    return this.value(OBJECT_KEY, 'qinghui/tasks.json');
  }

  async getRegion(): Promise<string> {
    return this.value(REGION_KEY, 'us-east-1');
  }

  async getAccessKeyId(): Promise<string> {
    return this.value(ACCESS_KEY_ID_KEY, '');
  }

  async getAutoSyncEnabled(): Promise<boolean> {
    if (this.store === undefined) {
      return autoSyncPreference(undefined);
    }
    const stored = await this.store.get(AUTO_SYNC_ENABLED_KEY, true);
    return autoSyncPreference(typeof stored === 'boolean' ? stored : undefined);
  }

  async setAutoSyncEnabled(enabled: boolean): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(AUTO_SYNC_ENABLED_KEY, enabled);
    await this.store.flush();
  }

  async getLastSyncAt(): Promise<number> {
    if (this.store === undefined) {
      return 0;
    }
    const stored = await this.store.get(LAST_SYNC_AT_KEY, 0);
    return typeof stored === 'number' && Number.isFinite(stored) && stored > 0
      ? Math.floor(stored)
      : 0;
  }

  async setLastSyncAt(value: number): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(LAST_SYNC_AT_KEY, Math.max(0, Math.floor(value)));
    await this.store.flush();
  }

  async getLastSyncStatus(): Promise<string> {
    return this.value(LAST_SYNC_STATUS_KEY, '');
  }

  async setLastSyncStatus(value: string): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(LAST_SYNC_STATUS_KEY, value);
    await this.store.flush();
  }

  /** True when the user has filled every S3 field, even if the secret is temporarily unreadable. */
  async hasStoredConfig(): Promise<boolean> {
    try {
      const endpoint = (await this.getEndpoint()).trim();
      const bucket = (await this.getBucket()).trim();
      const objectKey = (await this.getObjectKey()).trim().replace(/^\/+/, '');
      const region = (await this.getRegion()).trim();
      const accessKeyId = (await this.getAccessKeyId()).trim();
      return endpoint.length > 0 && bucket.length > 0 && objectKey.length > 0 &&
        region.length > 0 && accessKeyId.length > 0;
    } catch (error) {
      return false;
    }
  }

  async loadConfig(): Promise<S3Config | undefined> {
    try {
      const endpoint = (await this.getEndpoint()).trim();
      const bucket = (await this.getBucket()).trim();
      const objectKey = (await this.getObjectKey()).trim().replace(/^\/+/, '');
      const region = (await this.getRegion()).trim();
      const accessKeyId = (await this.getAccessKeyId()).trim();
      if (!endpoint || !bucket || !objectKey || !region || !accessKeyId) {
        return undefined;
      }
      const normalized = remoteEndpoint(endpoint).href.replace(/\/+$/, '');
      const secret = await (await remoteSecret('s3', normalized, accessKeyId)).read();
      if (!secret.found || secret.error.length > 0 || secret.token.length === 0) {
        return undefined;
      }
      return {
        endpoint: normalized,
        bucket: bucket,
        key: objectKey,
        region: region,
        id: accessKeyId,
        secret: secret.token
      };
    } catch (error) {
      return undefined;
    }
  }

  async save(
    endpoint: string,
    bucket: string,
    objectKey: string,
    region: string,
    accessKeyId: string
  ): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(ENDPOINT_KEY, endpoint.trim());
    await this.store.put(BUCKET_KEY, bucket.trim());
    await this.store.put(OBJECT_KEY, objectKey.trim());
    await this.store.put(REGION_KEY, region.trim());
    await this.store.put(ACCESS_KEY_ID_KEY, accessKeyId.trim());
    await this.store.flush();
  }

  async clear(): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.delete(ENDPOINT_KEY);
    await this.store.delete(BUCKET_KEY);
    await this.store.delete(OBJECT_KEY);
    await this.store.delete(REGION_KEY);
    await this.store.delete(ACCESS_KEY_ID_KEY);
    await this.store.delete(AUTO_SYNC_ENABLED_KEY);
    await this.store.delete(LAST_SYNC_AT_KEY);
    await this.store.delete(LAST_SYNC_STATUS_KEY);
    await this.store.flush();
  }
}

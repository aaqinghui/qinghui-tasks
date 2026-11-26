import { remoteScope, sha256 } from './RemoteStoreTransport';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREFERENCES_NAME: string = 'qinghui_s3_ui';
const ENDPOINT_KEY: string = 'endpoint';
const BUCKET_KEY: string = 'bucket';
const OBJECT_KEY: string = 'object_key';
const REGION_KEY: string = 'region';
const ACCESS_KEY_ID_KEY: string = 'access_key_id';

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
    await this.store.flush();
  }
}

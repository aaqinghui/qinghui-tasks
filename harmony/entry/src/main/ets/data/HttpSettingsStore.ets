import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { SyncAccount } from './HttpSyncModels';

const PREFERENCES_NAME: string = 'qinghui_http_sync';
const SERVER_URL_KEY: string = 'server_url';
const DEVICE_ID_KEY: string = 'device_id';
const DEVICE_NAME_KEY: string = 'device_name';
const ACCOUNT_JSON_KEY: string = 'account_json';
const AUTHENTICATED_KEY: string = 'authenticated';
const LAST_REVISION_KEY: string = 'last_revision';
const LAST_SYNC_AT_KEY: string = 'last_sync_at';
const LAST_SYNC_STATUS_KEY: string = 'last_sync_status';
const AUTO_SYNC_ENABLED_KEY: string = 'auto_sync_enabled';

interface StoredAccountJson {
  userId?: string;
  email?: string;
  displayName?: string;
  workspaceId?: string;
  workspaceName?: string;
  revision?: number;
}

function randomHex(length: number): string {
  const alphabet = '0123456789abcdef';
  let value = '';
  for (let index = 0; index < length; index += 1) {
    value += alphabet.charAt(Math.floor(Math.random() * alphabet.length));
  }
  return value;
}

function newDeviceId(): string {
  return `harmony_${Date.now().toString(36)}_${randomHex(12)}`;
}

export class HttpSettingsStore {
  private static instance: HttpSettingsStore | undefined = undefined;
  private store: preferences.Preferences | undefined = undefined;

  static shared(): HttpSettingsStore {
    if (HttpSettingsStore.instance === undefined) {
      HttpSettingsStore.instance = new HttpSettingsStore();
    }
    return HttpSettingsStore.instance;
  }

  async initialize(context: common.Context): Promise<void> {
    if (this.store !== undefined) {
      return;
    }
    this.store = await preferences.getPreferences(context, PREFERENCES_NAME);
  }

  private async getString(key: string, fallback: string): Promise<string> {
    if (this.store === undefined) {
      return fallback;
    }
    const value = await this.store.get(key, fallback);
    return typeof value === 'string' ? value : fallback;
  }

  private async setString(key: string, value: string): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(key, value);
    await this.store.flush();
  }

  async getServerUrl(): Promise<string> {
    return this.getString(SERVER_URL_KEY, '');
  }

  async setServerUrl(value: string): Promise<void> {
    await this.setString(SERVER_URL_KEY, value);
  }

  async getDeviceId(): Promise<string> {
    const existing = await this.getString(DEVICE_ID_KEY, '');
    if (existing.length > 0) {
      return existing;
    }
    const created = newDeviceId().substring(0, 64);
    await this.setString(DEVICE_ID_KEY, created);
    return created;
  }

  async getDeviceName(): Promise<string> {
    const existing = await this.getString(DEVICE_NAME_KEY, '');
    if (existing.length > 0) {
      return existing;
    }
    const deviceId = await this.getDeviceId();
    const suffix = deviceId.length > 6 ? deviceId.substring(deviceId.length - 6) : deviceId;
    const created = `HarmonyOS ${suffix}`;
    await this.setString(DEVICE_NAME_KEY, created);
    return created;
  }

  async getAccount(): Promise<SyncAccount | undefined> {
    const raw = await this.getString(ACCOUNT_JSON_KEY, '');
    if (raw.length === 0) {
      return undefined;
    }
    try {
      const decoded = JSON.parse(raw) as StoredAccountJson;
      const account = new SyncAccount(
        typeof decoded.userId === 'string' ? decoded.userId : '',
        typeof decoded.email === 'string' ? decoded.email : '',
        typeof decoded.displayName === 'string' ? decoded.displayName : '',
        typeof decoded.workspaceId === 'string' ? decoded.workspaceId : '',
        typeof decoded.workspaceName === 'string' ? decoded.workspaceName : '',
        typeof decoded.revision === 'number' ? decoded.revision : 0
      );
      return account.isValid() ? account : undefined;
    } catch (error) {
      return undefined;
    }
  }

  async setAccount(account: SyncAccount, authenticated: boolean): Promise<void> {
    const stored: StoredAccountJson = {
      userId: account.userId,
      email: account.email,
      displayName: account.displayName,
      workspaceId: account.workspaceId,
      workspaceName: account.workspaceName,
      revision: account.revision
    };
    await this.setString(ACCOUNT_JSON_KEY, JSON.stringify(stored));
    if (this.store !== undefined) {
      await this.store.put(AUTHENTICATED_KEY, authenticated);
      await this.store.flush();
    }
  }

  async isAuthenticated(): Promise<boolean> {
    if (this.store === undefined) {
      return false;
    }
    const value = await this.store.get(AUTHENTICATED_KEY, false);
    return value === true;
  }

  async markSessionExpired(): Promise<void> {
    if (this.store !== undefined) {
      await this.store.put(AUTHENTICATED_KEY, false);
      await this.store.flush();
    }
  }

  async getLastRevision(): Promise<number> {
    if (this.store === undefined) {
      return 0;
    }
    const value = await this.store.get(LAST_REVISION_KEY, 0);
    return typeof value === 'number' && Number.isFinite(value) && value >= 0
      ? Math.floor(value)
      : 0;
  }

  async setLastRevision(value: number): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(LAST_REVISION_KEY, Math.max(0, Math.floor(value)));
    await this.store.flush();
  }

  async getLastSyncAt(): Promise<number> {
    if (this.store === undefined) {
      return 0;
    }
    const value = await this.store.get(LAST_SYNC_AT_KEY, 0);
    return typeof value === 'number' && Number.isFinite(value) && value > 0
      ? Math.floor(value)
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
    return this.getString(LAST_SYNC_STATUS_KEY, '');
  }

  async setLastSyncStatus(value: string): Promise<void> {
    await this.setString(LAST_SYNC_STATUS_KEY, value);
  }

  async getAutoSyncEnabled(): Promise<boolean> {
    if (this.store === undefined) {
      return true;
    }
    const value = await this.store.get(AUTO_SYNC_ENABLED_KEY, true);
    return typeof value === 'boolean' ? value : true;
  }

  async setAutoSyncEnabled(value: boolean): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(AUTO_SYNC_ENABLED_KEY, value);
    await this.store.flush();
  }

  async clearActiveAccount(resetRevision: boolean = true): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.delete(ACCOUNT_JSON_KEY);
    await this.store.put(AUTHENTICATED_KEY, false);
    if (resetRevision) {
      await this.store.put(LAST_REVISION_KEY, 0);
      await this.store.put(LAST_SYNC_AT_KEY, 0);
      await this.store.put(LAST_SYNC_STATUS_KEY, '');
    }
    await this.store.flush();
  }
}

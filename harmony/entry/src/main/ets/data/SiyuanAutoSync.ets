import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { exchangeSiyuan } from './SiyuanExchange';
import { TaskRepository } from './TaskRepository';
import {
  remoteEndpoint,
  remoteScope,
  remoteSecret,
  sha256
} from './RemoteStoreTransport';

const AUTO_SYNC_ENABLED_KEY: string = 'auto_sync_enabled';
const AUTO_SYNC_DEBOUNCE_MS: number = 700;

export class SiyuanAutoSync {
  private static instance: SiyuanAutoSync | undefined = undefined;
  private context: common.Context | undefined = undefined;
  private timer: number = -1;
  private running: boolean = false;

  static shared(): SiyuanAutoSync {
    if (SiyuanAutoSync.instance === undefined) {
      SiyuanAutoSync.instance = new SiyuanAutoSync();
    }
    return SiyuanAutoSync.instance;
  }

  initialize(context: common.Context): void {
    this.context = context;
  }

  schedule(context?: common.Context): void {
    if (context !== undefined) {
      this.context = context;
    }
    if (this.context === undefined || this.running) {
      return;
    }
    if (this.timer >= 0) {
      clearTimeout(this.timer);
    }
    this.timer = setTimeout(() => {
      this.timer = -1;
      this.run();
    }, AUTO_SYNC_DEBOUNCE_MS);
  }

  private async run(): Promise<void> {
    const context = this.context;
    if (context === undefined || this.running) {
      return;
    }
    this.running = true;
    const generation = TaskRepository.shared().accountGeneration;
    try {
      const store = await preferences.getPreferences(
        context,
        `qh_siyuan_settings_${await sha256(await remoteScope())}`
      );
      const enabled = await store.get(AUTO_SYNC_ENABLED_KEY, true);
      const address = String(await store.get('address', ''));
      if (enabled !== true || address.trim().length === 0 ||
        generation !== TaskRepository.shared().accountGeneration) {
        return;
      }
      const base = remoteEndpoint(address).href.replace(/\/+$/, '');
      const saved = await (await remoteSecret('siyuan', base, '')).read();
      if (!saved.found || saved.error.length > 0 || saved.token.length === 0) {
        return;
      }
      await exchangeSiyuan(context, base, saved.token, false);
    } catch (error) {
      // Automatic sync keeps the last successful local and remote snapshots.
    } finally {
      this.running = false;
    }
  }
}

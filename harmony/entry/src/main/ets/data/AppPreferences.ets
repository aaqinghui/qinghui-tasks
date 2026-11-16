import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREFERENCES_NAME: string = 'qinghui_settings';
const THEME_MODE_KEY: string = 'theme_mode';

export class ThemeMode {
  static readonly system: string = 'system';
  static readonly light: string = 'light';
  static readonly dark: string = 'dark';
}

export class AppPreferences {
  private static instance: AppPreferences | undefined = undefined;
  private store: preferences.Preferences | undefined = undefined;

  static shared(): AppPreferences {
    if (AppPreferences.instance === undefined) {
      AppPreferences.instance = new AppPreferences();
    }
    return AppPreferences.instance;
  }

  async initialize(context: common.UIAbilityContext): Promise<void> {
    if (this.store !== undefined) {
      return;
    }
    this.store = await preferences.getPreferences(context, PREFERENCES_NAME);
  }

  async getThemeMode(): Promise<string> {
    if (this.store === undefined) {
      return ThemeMode.system;
    }
    const value = await this.store.get(THEME_MODE_KEY, ThemeMode.system);
    return typeof value === 'string' ? value : ThemeMode.system;
  }

  async setThemeMode(value: string): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(THEME_MODE_KEY, value);
    await this.store.flush();
  }
}

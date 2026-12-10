// Persistence for the v2 appearance profile. Rules and the effective device
// display preferences are stored together so every reader resolves the same
// theme; a missing or invalid value is the signal to fall back to legacy
// AppPreferences and default catalog values.
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import {
  AppearanceDevicePreferences, AppearanceRules, appearanceDevicePreferences, parseAppearanceRules
} from './AppearanceRules';

const STORE: string = 'qinghui_appearance';
// Versioned key: older payloads are revalidated and may be dropped, never trusted.
const KEY: string = 'profile_v2';

export class AppearanceProfile {
  rules: AppearanceRules;
  display: AppearanceDevicePreferences;

  constructor(rules: AppearanceRules, display: AppearanceDevicePreferences) {
    this.rules = rules;
    this.display = display;
  }
}

async function appearanceStore(context: common.Context): Promise<preferences.Preferences> {
  return preferences.getPreferences(context, { name: STORE, storageType: preferences.StorageType.GSKV });
}

export async function readAppearanceProfile(context: common.Context): Promise<AppearanceProfile | undefined> {
  try {
    const store = await appearanceStore(context);
    const value = await store.get(KEY, '');
    if (typeof value !== 'string' || value.length === 0) {
      return undefined;
    }
    const raw = JSON.parse(value) as AppearanceProfile;
    // Stored JSON crosses an app upgrade boundary and may be hand-edited;
    // revalidate the rules and recompute effective display instead of trusting
    // the cached display block.
    const rules = parseAppearanceRules(JSON.stringify(raw.rules));
    return new AppearanceProfile(rules,
      appearanceDevicePreferences(rules, raw.display.mode, raw.display.brand, raw.display.dynamic === true));
  } catch (error) {
    return undefined;
  }
}

export async function persistAppearanceProfile(context: common.Context, rules: AppearanceRules,
  mode: string, brand: string, dynamic: boolean): Promise<AppearanceProfile> {
  const validated = parseAppearanceRules(JSON.stringify(rules));
  const profile = new AppearanceProfile(validated, appearanceDevicePreferences(validated, mode, brand, dynamic));
  const store = await appearanceStore(context);
  // One GSKV write commits the rules and the effective device display together.
  await store.put(KEY, JSON.stringify(profile));
  return profile;
}

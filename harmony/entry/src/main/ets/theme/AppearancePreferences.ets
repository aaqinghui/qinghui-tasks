import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { AppearanceRules, parseAppearanceRules, restoreAppearanceRules } from './AppearanceRules';

const STORE: string = 'qinghui_appearance';
const KEY: string = 'rules_v2';

async function appearanceStore(context: common.Context): Promise<preferences.Preferences> {
  return preferences.getPreferences(context, { name: STORE, storageType: preferences.StorageType.GSKV });
}

export async function readAppearanceRules(context: common.Context): Promise<AppearanceRules> {
  try {
    const store = await appearanceStore(context);
    const value = await store.get(KEY, '');
    return restoreAppearanceRules(typeof value === 'string' ? value : '');
  } catch (error) {
    return new AppearanceRules();
  }
}

export async function persistAppearanceRules(context: common.Context, rules: AppearanceRules): Promise<AppearanceRules> {
  const validated = parseAppearanceRules(JSON.stringify(rules));
  const store = await appearanceStore(context);
  // A GSKV put persists the complete appearance in one operation.
  await store.put(KEY, JSON.stringify(validated));
  return validated;
}

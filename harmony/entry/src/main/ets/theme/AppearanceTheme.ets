// Runtime holder for the applied appearance rules. setQhAppearance invalidates
// all derived caches; qhAppearance/qhOrder read the observed snapshot first so
// retained pages see rule changes without rebuilding their whole tree.
import { AppearanceRole, AppearanceRules, ResolvedAppearancePage, appearanceOrder } from './AppearanceRules';
import { QhColors, activePalette, activeSystemAccent, qhColors } from './QinghuiTheme';

@ObservedV2
class AppearanceSnapshot {
  @Trace rules: AppearanceRules = new AppearanceRules();
}

const snapshot = new AppearanceSnapshot();
let pages: Map<string, ResolvedAppearancePage> = new Map();
const sceneOrders: Map<string, string[]> = new Map();
const distinctColors: Map<string, QhColors> = new Map();

export function setQhAppearance(rules: AppearanceRules): void {
  pages = new Map();
  distinctColors.clear();
  sceneOrders.clear();
  snapshot.rules = rules;
}

export function qhAppearance(page: string): ResolvedAppearancePage {
  // Observe the applied rules before taking the cache hit, including for retained views.
  const rules = snapshot.rules;
  let value = pages.get(page);
  if (value === undefined) {
    value = new ResolvedAppearancePage(rules, page);
    pages.set(page, value);
  }
  return value;
}

export function qhRole(page: string, role: string): AppearanceRole {
  return qhAppearance(page).role(role);
}

export function qhOrder(scene: string): string[] {
  const rules = snapshot.rules;
  let value = sceneOrders.get(scene);
  if (value === undefined) {
    value = appearanceOrder(rules, scene);
    sceneOrders.set(scene, value);
  }
  return value;
}

export function qhRoleColors(dark: boolean, page: string, role: string, palette: string = activePalette()): QhColors {
  const accent = qhRole(page, role).accent || activeSystemAccent();
  const key = `${dark}:${palette}:${accent}`;
  let value = distinctColors.get(key);
  if (value === undefined) {
    value = qhColors(dark, palette, accent);
    distinctColors.set(key, value);
  }
  return value;
}

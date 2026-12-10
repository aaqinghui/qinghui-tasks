// Strict v2 appearance codec and resolver. Rules come from user-editable JSON
// (or migrated v1 :root CSS), so every key, choice and size is validated before
// use. Resolution precedence is page component > page style > global component
// > global style > preset/catalog default. The format and 64 KiB limit mirror
// app/src/main/java/com/qinghui/tasks/appearance/AppearanceCodec.kt; keep both
// in sync. Catalog entries are generated from design/layout-v2.json and
// design/tokens.json.
import {
  APPEARANCE_LAYOUTS, APPEARANCE_PAGES, APPEARANCE_PRESETS, APPEARANCE_PRESET_ORDERS,
  APPEARANCE_ROLES, APPEARANCE_SCENES, APPEARANCE_ROLE_RADIUS, APPEARANCE_RHYTHM_GAP,
  APPEARANCE_COMPACT_RADIUS_REDUCTION
} from './AppearanceCatalog';

// 64 KiB bounds the profile stored in Preferences and keeps a pathological
// paste from freezing the settings page; the Android codec enforces the same cap.
export const APPEARANCE_LIMIT: number = 64 * 1024;
export const APPEARANCE_MODES: string[] = ['system', 'light', 'dark'];
export const APPEARANCE_BRANDS: string[] = ['qinghui', 'ocean', 'amber', 'rose'];
const RHYTHMS: string[] = Array.from(APPEARANCE_RHYTHM_GAP.keys());
const STYLE_KEYS: string[] = ['radius', 'rhythm', 'accent'];
const LAYER_KEYS: string[] = ['style', 'components', 'layout'];
const ROOT_KEYS: string[] = ['version', 'preset', 'mode', 'brand', 'pages'].concat(LAYER_KEYS);
const PAGE_KEYS: string[] = ['orders'].concat(LAYER_KEYS);
const SCENE_KEYS: Set<string> = new Set(Object.keys(APPEARANCE_SCENES));


export class AppearanceStyle {
  radius?: number;
  rhythm?: string;
  accent?: string;
}

export class AppearanceLayer {
  style?: AppearanceStyle;
  components?: Record<string, AppearanceStyle>;
  layout?: Record<string, string>;
}

export class AppearancePageRules extends AppearanceLayer {
  orders?: Record<string, string[]>;
}

export class AppearanceRules extends AppearanceLayer {
  // Version 2 is the only accepted schema; unknown keys are rejected rather
  // than ignored so a typo cannot appear saved while doing nothing.
  readonly version: number = 2;
  preset: string = 'calm';
  mode?: string;
  brand?: string;
  pages?: Record<string, AppearancePageRules>;
}

export class AppearanceRole {
  readonly radius: number;
  readonly gap: number;
  readonly accent: string;

  readonly customRadius: boolean;

  constructor(radius: number, gap: number, accent: string, customRadius: boolean = false) {
    this.customRadius = customRadius;
    this.radius = radius;
    this.gap = gap;
    this.accent = accent;
  }
}

export class AppearanceDevicePreferences {
  readonly mode: string;
  readonly brand: string;
  readonly dynamic: boolean;

  constructor(mode: string, brand: string, dynamic: boolean) {
    this.mode = mode;
    this.brand = brand;
    this.dynamic = dynamic;
  }
}

export function appearanceDevicePreferences(rules: AppearanceRules, mode: string, brand: string,
  dynamic: boolean): AppearanceDevicePreferences {
  // Explicit profile mode/brand override device preferences. Dynamic color is
  // only honored when the profile does not pin a brand, so an imported theme is
  // not repainted by the system accent.
  return new AppearanceDevicePreferences(
    rules.mode ?? (APPEARANCE_MODES.indexOf(mode) >= 0 ? mode : 'system'),
    rules.brand ?? (APPEARANCE_BRANDS.indexOf(brand) >= 0 ? brand : 'qinghui'),
    rules.brand === undefined && dynamic
  );
}

function utf8Size(text: string): number {
  let size = 0;
  for (let index = 0; index < text.length; index++) {
    const unit = text.charCodeAt(index);
    if (unit <= 0x7f) {
      size++;
    } else if (unit <= 0x7ff) {
      size += 2;
    } else if (unit >= 0xd800 && unit <= 0xdbff && index + 1 < text.length &&
      text.charCodeAt(index + 1) >= 0xdc00 && text.charCodeAt(index + 1) <= 0xdfff) {
      size += 4;
      index++;
    } else {
      size += 3;
    }
  }
  return size;
}

function checkedObject(value: Object, allowed: string[], label: string): Record<string, Object> {
  // Reject unknown keys in every layer, including nested page rules; otherwise a
  // renamed key would look saved but silently have no effect.
  if (value === null || typeof value !== 'object' || Array.isArray(value)) {
    throw new Error(`${label}应为 JSON 对象。`);
  }
  for (const key of Object.keys(value)) {
    if (allowed.indexOf(key) < 0) {
      throw new Error(`${label}有未登记的键 ${key.slice(0, 48)}。`);
    }
  }
  return value as Record<string, Object>;
}

function checkedChoice(value: Object, choices: string[], label: string): string {
  if (typeof value !== 'string' || choices.indexOf(value) < 0) {
    throw new Error(`${label}取值无效。`);
  }
  return value;
}

export function validAppearanceAccent(value: string): boolean {
  return /^#[a-f0-9]{6}$/i.test(value);
}

function checkedStyle(value: Object): AppearanceStyle {
  const source = checkedObject(value, STYLE_KEYS, '控件样式');
  const style = new AppearanceStyle();
  const radius = source['radius'];
  if (radius !== undefined) {
    if (typeof radius !== 'number' || !Number.isInteger(radius) || radius < 0 || radius > 32) {
      throw new Error('圆角范围为 0 至 32 的整数。');
    }
    style.radius = radius;
  }
  if (source['rhythm'] !== undefined) {
    style.rhythm = checkedChoice(source['rhythm'], RHYTHMS, '间距');
  }
  const accent = source['accent'];
  if (accent !== undefined) {
    if (typeof accent !== 'string' || !validAppearanceAccent(accent)) {
      throw new Error('强调色需填写六位 #RRGGBB 色值。');
    }
    style.accent = accent.toUpperCase();
  }
  return style;
}

function readLayer(source: Record<string, Object>, layer: AppearanceLayer): void {
  if (source['style'] !== undefined) {
    layer.style = checkedStyle(source['style']);
  }
  if (source['components'] !== undefined) {
    const raw = checkedObject(source['components'], Object.keys(APPEARANCE_ROLES), '控件类型');
    const components: Record<string, AppearanceStyle> = {};
    for (const key of Object.keys(raw)) {
      components[key] = checkedStyle(raw[key]);
    }
    layer.components = components;
  }
  if (source['layout'] !== undefined) {
    const raw = checkedObject(source['layout'], Object.keys(APPEARANCE_LAYOUTS), '页面排布');
    const layout: Record<string, string> = {};
    for (const key of Object.keys(raw)) {
      layout[key] = checkedChoice(raw[key], Object.keys(APPEARANCE_LAYOUTS[key].choices),
        APPEARANCE_LAYOUTS[key].label);
    }
    layer.layout = layout;
  }
}

function checkedOrder(value: Object, scene: string): string[] {
  const keys = Object.keys(APPEARANCE_SCENES[scene].slots);
  if (!Array.isArray(value) || value.length !== keys.length) {
    throw new Error(`${APPEARANCE_SCENES[scene].label}的顺序必须包含该场景的每个区块一次。`);
  }
  const order: string[] = [];
  for (const slot of value as Object[]) {
    if (typeof slot !== 'string' || keys.indexOf(slot) < 0 || order.indexOf(slot) >= 0) {
      throw new Error(`${APPEARANCE_SCENES[scene].label}的顺序必须包含该场景的每个区块一次。`);
    }
    order.push(slot);
  }
  return order;
}

function readPage(value: Object, pageKey: string): AppearancePageRules {
  const source = checkedObject(value, PAGE_KEYS, '页面规则');
  const page = new AppearancePageRules();
  readLayer(source, page);
  if (source['orders'] !== undefined) {
    const scenes = Object.keys(APPEARANCE_SCENES).filter((scene: string) => APPEARANCE_SCENES[scene].page === pageKey);
    const raw = checkedObject(source['orders'], scenes, '页面区块');
    const orders: Record<string, string[]> = {};
    for (const key of Object.keys(raw)) {
      orders[key] = checkedOrder(raw[key], key);
    }
    page.orders = orders;
  }
  return page;
}

function checkedRules(value: Object): AppearanceRules {
  const source = checkedObject(value, ROOT_KEYS, '主题');
  if (source['version'] !== 2) {
    throw new Error('主题规则版本应为 2。');
  }
  const rules = new AppearanceRules();
  if (source['preset'] !== undefined) {
    rules.preset = checkedChoice(source['preset'], Object.keys(APPEARANCE_PRESETS), '预设');
  }
  if (source['mode'] !== undefined) {
    rules.mode = checkedChoice(source['mode'], APPEARANCE_MODES, '显示模式');
  }
  if (source['brand'] !== undefined) {
    rules.brand = checkedChoice(source['brand'], APPEARANCE_BRANDS, '品牌');
  }
  readLayer(source, rules);
  if (source['pages'] !== undefined) {
    const raw = checkedObject(source['pages'], Object.keys(APPEARANCE_PAGES), '页面');
    const pages: Record<string, AppearancePageRules> = {};
    for (const key of Object.keys(raw)) {
      pages[key] = readPage(raw[key], key);
    }
    rules.pages = pages;
  }
  return rules;
}

function checkedLegacy(text: string): AppearanceRules {
  // Migrate the old :root CSS variables once into v2 rules. Only documented keys
  // are accepted; unsupported declarations fail loudly instead of being dropped
  // because the user may still be editing that original profile.
  const root = /^:root\s*\{([^{}]*)\}$/.exec(text);
  if (root === null) {
    throw new Error('请填写 v2 JSON 或 v1 的 :root 变量。');
  }
  const rules = new AppearanceRules();
  const style = new AppearanceStyle();
  const components: Record<string, AppearanceStyle> = {};
  const layout: Record<string, string> = {};
  const seen: Set<string> = new Set();
  for (const declaration of root[1].split(';')) {
    const line = declaration.trim();
    if (line.length === 0) {
      continue;
    }
    const match = /^--qh-([a-z-]+)\s*:\s*(.+)$/.exec(line);
    if (match === null || seen.has(match[1])) {
      throw new Error('v1 样式项无效或重复。');
    }
    const key = match[1];
    const value = match[2];
    seen.add(key);
    if (key === 'accent') {
      style.accent = value;
    } else if (key === 'row-density' && (value === 'comfortable' || value === 'compact')) {
      style.rhythm = value === 'compact' ? 'compact' : 'regular';
    } else if (key === 'list-divider') {
      layout['divider'] = value;
    } else if (['card-radius', 'button-radius', 'sheet-radius'].indexOf(key) >= 0 && /^\d+px$/.test(value)) {
      const shape = new AppearanceStyle();
      shape.radius = Number(value.slice(0, -2));
      components[key.split('-')[0]] = shape;
    } else {
      throw new Error(`不支持的 v1 样式 ${key}。`);
    }
  }
  rules.style = style;
  rules.components = components;
  rules.layout = layout;
  return checkedRules(rules);
}

export function parseAppearanceRules(text: string): AppearanceRules {
  // Check both JS length and UTF-8 bytes: the stored profile limit is
  // byte-based, and CJK theme labels can exceed it while string length looks
  // small.
  if (text.length > APPEARANCE_LIMIT || utf8Size(text) > APPEARANCE_LIMIT) {
    throw new Error('主题文本超过 64 KiB。');
  }
  const input = text.trim();
  if (input.startsWith(':root')) {
    return checkedLegacy(input);
  }
  let value: Object;
  try {
    value = JSON.parse(input) as Object;
  } catch (error) {
    throw new Error('JSON 无效，请检查括号、逗号和双引号。');
  }
  return checkedRules(value);
}

export function exportAppearanceRules(rules: AppearanceRules): string {
  // Pretty output is easier to edit, but fall back to compact JSON when the
  // indented text would exceed the stored profile limit.
  const indented = JSON.stringify(rules, null, 2);
  return utf8Size(indented) > APPEARANCE_LIMIT ? JSON.stringify(rules) : indented;
}

export function restoreAppearanceRules(text: string): AppearanceRules {
  // Startup restore must never throw; a corrupt or older profile falls back to
  // defaults instead of blocking app launch.
  try {
    return parseAppearanceRules(text);
  } catch (error) {
    return new AppearanceRules();
  }
}

export function appearancePageForScene(scene: string): string {
  return SCENE_KEYS.has(scene) ? APPEARANCE_SCENES[scene].page : '';
}

export function appearanceOrder(rules: AppearanceRules, scene: string): string[] {
  // Page scene order > preset scene order > catalog slot order. Unknown scenes
  // return empty so callers can treat "no customization" uniformly.
  const page = appearancePageForScene(scene);
  if (page.length === 0) {
    return [];
  }
  return rules.pages?.[page]?.orders?.[scene] ?? APPEARANCE_PRESET_ORDERS[rules.preset]?.[scene] ??
    Object.keys(APPEARANCE_SCENES[scene].slots);
}

export class ResolvedAppearancePage {
  readonly compact: boolean;
  private readonly roles: Map<string, AppearanceRole> = new Map();
  private readonly page: AppearancePageRules | undefined;

  private readonly rules: AppearanceRules;

  constructor(rules: AppearanceRules, page: string) {
    this.rules = rules;
    this.compact = rules.preset === 'compact';
    this.page = rules.pages?.[page];
  }

  explicitMonthLeft(): boolean {
    return (this.page?.layout?.['month'] ?? this.rules.layout?.['month']) === 'left';
  }

  layout(key: string): string {
    return this.page?.layout?.[key] ?? this.rules.layout?.[key] ?? APPEARANCE_PRESETS[this.rules.preset][key] ?? '';
  }

  role(key: string): AppearanceRole {
    // Resolution order is page component, page style, global component, global
    // style, then the catalog default (shrunk by the compact preset). Changing
    // this order changes every themed control, so keep it aligned with Android
    // QhAppearance.kt.
    const cached = this.roles.get(key);
    if (cached !== undefined) {
      return cached;
    }
    const highest = this.page?.components?.[key];
    const page = this.page?.style;
    const component = this.rules.components?.[key];
    const global = this.rules.style;
    const radius = highest?.radius ?? page?.radius ?? component?.radius ?? global?.radius ??
      Math.max(0, (APPEARANCE_ROLE_RADIUS.get(key) ?? 0) - (this.compact ? APPEARANCE_COMPACT_RADIUS_REDUCTION : 0));
    const rhythm = highest?.rhythm ?? page?.rhythm ?? component?.rhythm ?? global?.rhythm ??
      (this.compact ? 'compact' : 'regular');
    const accent = highest?.accent ?? page?.accent ?? component?.accent ?? global?.accent ?? '';
    const style = new AppearanceRole(radius, APPEARANCE_RHYTHM_GAP.get(rhythm) ?? 10, accent,
      (highest?.radius ?? page?.radius ?? component?.radius ?? global?.radius) !== undefined);
    this.roles.set(key, style);
    return style;
  }
}

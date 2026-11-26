import {
  APPEARANCE_LAYOUTS, APPEARANCE_PAGES, APPEARANCE_PRESETS, APPEARANCE_PRESET_ORDERS,
  APPEARANCE_ROLES, APPEARANCE_SCENES
} from './AppearanceCatalog';

export const APPEARANCE_LIMIT: number = 64 * 1024;
export const APPEARANCE_MODES: string[] = ['system', 'light', 'dark'];
export const APPEARANCE_BRANDS: string[] = ['qinghui', 'ocean', 'amber', 'rose'];
const RHYTHMS: string[] = ['compact', 'regular', 'roomy'];
const STYLE_KEYS: string[] = ['radius', 'rhythm', 'accent'];
const LAYER_KEYS: string[] = ['style', 'components', 'layout'];
const ROOT_KEYS: string[] = ['version', 'preset', 'mode', 'brand', 'pages'].concat(LAYER_KEYS);
const PAGE_KEYS: string[] = ['orders'].concat(LAYER_KEYS);
const ROLE_RADIUS: Map<string, number> = new Map();
ROLE_RADIUS.set('button', 12);
ROLE_RADIUS.set('icon', 12);
ROLE_RADIUS.set('fab', 18);
ROLE_RADIUS.set('top', 0);
ROLE_RADIUS.set('nav', 12);
ROLE_RADIUS.set('heading', 0);
ROLE_RADIUS.set('input', 12);
ROLE_RADIUS.set('segment', 12);
ROLE_RADIUS.set('chip', 10);
ROLE_RADIUS.set('check', 7);
ROLE_RADIUS.set('radio', 10);
ROLE_RADIUS.set('toggle', 16);
ROLE_RADIUS.set('card', 14);
ROLE_RADIUS.set('row', 8);
ROLE_RADIUS.set('menu', 16);
ROLE_RADIUS.set('sheet', 22);
ROLE_RADIUS.set('dialog', 20);
ROLE_RADIUS.set('feedback', 10);
ROLE_RADIUS.set('progress', 4);
ROLE_RADIUS.set('empty', 10);
ROLE_RADIUS.set('date', 8);
ROLE_RADIUS.set('time', 10);
ROLE_RADIUS.set('event', 5);
ROLE_RADIUS.set('quadrant', 14);
ROLE_RADIUS.set('column', 14);
ROLE_RADIUS.set('drawer', 12);
ROLE_RADIUS.set('widget', 16);
ROLE_RADIUS.set('line', 2);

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

  constructor(radius: number, gap: number, accent: string) {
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
  if (value === null || typeof value !== 'object' || Array.isArray(value)) {
    throw new Error(`${label}应为 JSON 对象。`);
  }
  for (const key of Object.keys(value)) {
    if (allowed.indexOf(key) < 0) {
      throw new Error(`${label}有未登记的键 ${key}。`);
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

export function restoreAppearanceRules(text: string): AppearanceRules {
  try {
    return parseAppearanceRules(text);
  } catch (error) {
    return new AppearanceRules();
  }
}

export function appearancePageForScene(scene: string): string {
  return Object.keys(APPEARANCE_SCENES).indexOf(scene) >= 0 ? APPEARANCE_SCENES[scene].page : '';
}

export function appearanceOrder(rules: AppearanceRules, scene: string): string[] {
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

  layout(key: string): string {
    return this.page?.layout?.[key] ?? this.rules.layout?.[key] ?? APPEARANCE_PRESETS[this.rules.preset][key] ?? '';
  }

  role(key: string): AppearanceRole {
    const cached = this.roles.get(key);
    if (cached !== undefined) {
      return cached;
    }
    const highest = this.page?.components?.[key];
    const page = this.page?.style;
    const component = this.rules.components?.[key];
    const global = this.rules.style;
    const radius = highest?.radius ?? page?.radius ?? component?.radius ?? global?.radius ??
      Math.max(0, (ROLE_RADIUS.get(key) ?? 0) - (this.compact ? 4 : 0));
    const rhythm = highest?.rhythm ?? page?.rhythm ?? component?.rhythm ?? global?.rhythm ??
      (this.compact ? 'compact' : 'regular');
    const accent = highest?.accent ?? page?.accent ?? component?.accent ?? global?.accent ?? '';
    const style = new AppearanceRole(radius, rhythm === 'compact' ? 6 : rhythm === 'roomy' ? 14 : 10, accent);
    this.roles.set(key, style);
    return style;
  }
}

// HarmonyOS implementation of the design tokens. Palette seeds and semantic
// colors must stay aligned with design/tokens.json and the Android tokens in
// app/src/main/java/com/qinghui/tasks/design/QinghuiTokens.kt. Pages read these
// helpers instead of literal colors; check_qh_visual_ownership rejects new raw
// visual values. Keep action fills separate from contrast-adjusted text roles.
import { QhInteractionRules } from '../interaction/QhInteractionRules';

const QH_MIN_TEXT_CONTRAST: number = 4.5;

export class QhPaletteSeed {
  key: string;
  primary: string;
  pressed: string;
  softLight: string;
  softDark: string;

  constructor(key: string, primary: string, pressed: string, softLight: string, softDark: string) {
    this.key = key;
    this.primary = primary;
    this.pressed = pressed;
    this.softLight = softLight;
    this.softDark = softDark;
  }
}

// Seed keys are persisted in appearance profiles; renaming one silently resets
// existing users to the qinghui default, so keys are part of the API.
export const QH_PALETTE_SEEDS: QhPaletteSeed[] = [
  new QhPaletteSeed('qinghui', '#4D6EF5', '#3D5DDC', '#EDF1FF', '#232C4C'),
  new QhPaletteSeed('ocean', '#0F7C83', '#08656B', '#E1F4F3', '#163434'),
  new QhPaletteSeed('amber', '#B86A18', '#96530E', '#FFF1DF', '#3A2B1B'),
  new QhPaletteSeed('rose', '#C65567', '#A64050', '#FFECEF', '#3C2228')
];

@ObservedV2
class QhThemeState {
  @Trace palette: string = 'qinghui';
  @Trace accent: string = '';
}

// Global palette/accent state written when preferences load; qhColors defaults
// to it so pages never thread the palette through every component.
const themeState = new QhThemeState();

export function setThemePalette(palette: string): void {
  themeState.palette = QH_PALETTE_SEEDS.some((seed: QhPaletteSeed) => seed.key === palette)
    ? palette
    : 'qinghui';
}

export function setSystemAccent(accent: string): void { themeState.accent = accent; }
export function activeSystemAccent(): string { return themeState.accent; }

export function activePalette(): string {
  return themeState.palette;
}

export function paletteSeed(key: string): QhPaletteSeed {
  for (let index = 0; index < QH_PALETTE_SEEDS.length; index += 1) {
    if (QH_PALETTE_SEEDS[index].key === key) {
      return QH_PALETTE_SEEDS[index];
    }
  }
  return QH_PALETTE_SEEDS[0];
}

export class QhColors {
  primary: string;
  primaryPressed: string;
  primarySoft: string;
  actionFill: string;
  actionPressedFill: string;
  onActionFill: string;
  ink: string;
  canvas: string;
  surface: string;
  controlSurface: string;
  muted: string;
  mutedStrong: string;
  line: string;
  interactiveOutline: string;
  green: string;
  greenSoft: string;
  highRed: string;
  holidayRed: string;
  redSoft: string;
  amber: string;
  amberSoft: string;
  violet: string;
  violetSoft: string;
  onPrimary: string;
  scrim: string;
  shadowSoft: string;
  shadowMedium: string;
  shadowStrong: string;
  drawerScrim: string;
  transparent: string;

  constructor(dark: boolean, palette: string = activePalette(), accent: string = '') {
    const seed = paletteSeed(palette);
    this.primary = seed.primary;
    this.primaryPressed = seed.pressed;
    this.primarySoft = dark ? seed.softDark : seed.softLight;
    this.ink = dark ? '#E7EBF5' : '#182033';
    this.canvas = dark ? '#0E1118' : '#F7F8FB';
    this.surface = dark ? '#171B24' : '#FFFFFF';
    this.muted = dark ? '#929CB1' : '#8B93A7';
    this.mutedStrong = dark ? '#BCC5D5' : '#6F778A';
    this.line = dark ? '#2A3040' : '#E8EBF2';
    this.controlSurface = mixQhColor(hexChannels(this.surface), this.line, 0.32);
    this.interactiveOutline = dark ? this.muted : this.mutedStrong;
    this.green = dark ? '#66C7AB' : '#4FAF91';
    this.greenSoft = dark ? '#17362E' : '#EAF7F2';
    this.highRed = dark ? '#FF8F8C' : '#E26966';
    this.holidayRed = dark ? '#FF9A96' : '#C43D3A';
    this.redSoft = dark ? '#3B2022' : '#FFF1F0';
    this.amber = dark ? '#F0B65A' : '#E0A23E';
    this.amberSoft = dark ? '#3B2E1A' : '#FFF7E8';
    this.violet = dark ? '#A99AF0' : '#7B6DD8';
    this.violetSoft = dark ? '#2D2943' : '#F1EFFF';
    this.scrim = qhScrimColor('dialog');
    this.shadowSoft = dark ? 'rgba(0, 0, 0, 0.24)' : 'rgba(24, 32, 51, 0.08)';
    this.shadowMedium = dark ? 'rgba(0, 0, 0, 0.34)' : 'rgba(24, 32, 51, 0.16)';
    this.shadowStrong = dark ? 'rgba(0, 0, 0, 0.44)' : 'rgba(0, 0, 0, 0.18)';
    this.drawerScrim = qhScrimColor('drawer');
    this.transparent = '#00000000';
    // A brand may use its pressed shade at rest if that is needed to keep white readable.
    this.actionFill = qhContrast('#FFFFFF', this.primary) < QH_MIN_TEXT_CONTRAST &&
      qhContrast('#FFFFFF', this.primaryPressed) >= QH_MIN_TEXT_CONTRAST ? this.primaryPressed : this.primary;
    this.actionPressedFill = this.primaryPressed;
    if (accent.length > 0) {
      const seedChannels = hexChannels(accent);
      this.actionFill = accent;
      this.primarySoft = mixQhColor(hexChannels(this.surface), accent, 0.12);
      this.primary = accent;
      // Match Android's role semantics: adjust text, but keep the selected button fill.
      for (let step = 1; step <= 16; step++) {
        if (Math.min(qhContrast(this.primary, this.canvas), qhContrast(this.primary, this.primarySoft)) >=
          QH_MIN_TEXT_CONTRAST) { break; }
        this.primary = mixQhColor(seedChannels, this.ink, step / 16);
      }
      this.primaryPressed = this.primary;
      this.actionPressedFill = this.primary;
    }
    this.onPrimary = qhActionForeground(this.primary);
    this.onActionFill = qhActionForeground(this.actionFill);
  }
}

export function qhColors(dark: boolean, palette?: string, accent: string = ''): QhColors {
  return new QhColors(dark, palette, accent || activeSystemAccent());
}

export function qhWithAlpha(color: string, alphaHex: string): string {
  if (/^#[0-9a-fA-F]{6}$/.test(color)) {
    return `#${alphaHex}${color.substring(1)}`;
  }
  return color;
}

export function qhAccentContent(colors: QhColors, dark: boolean): string {
  if (!dark) {
    return colors.primaryPressed;
  }
  return mixQhColor(hexChannels(colors.primary), colors.ink, 0.35);
}

export function qhSecondaryContent(colors: QhColors, dark: boolean): string {
  return dark ? colors.mutedStrong : mixQhColor(hexChannels(colors.mutedStrong), colors.ink, 0.14);
}

function hexChannels(color: string): number[] {
  return [parseInt(color.substring(1, 3), 16), parseInt(color.substring(3, 5), 16),
    parseInt(color.substring(5, 7), 16)];
}

function qhLuminance(color: string): number {
  const values = hexChannels(color).map((value: number) => {
    const channel = value / 255;
    return channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4);
  });
  return 0.2126 * values[0] + 0.7152 * values[1] + 0.0722 * values[2];
}

export function qhContrast(first: string, second: string): number {
  const a = qhLuminance(first);
  const b = qhLuminance(second);
  return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
}

export function qhActionForeground(fill: string): string {
  return qhContrast('#FFFFFF', fill) >= QH_MIN_TEXT_CONTRAST ? '#FFFFFF' : '#000000';
}

export function qhReadableText(preferred: string, background: string, ink: string): string {
  return qhContrast(preferred, background) >= QH_MIN_TEXT_CONTRAST ? preferred : ink;
}

export function qhScrimColor(surface: string): string {
  return `rgba(0, 0, 0, ${QhInteractionRules.scrimAlpha(surface)})`;
}

export function qhSwitchTrack(accent: string): string {
  // Switch tracks need 3:1 against white; darken the user's accent in steps
  // rather than discarding it when it is too light.
  if (qhContrast(accent, '#FFFFFF') >= 3) { return accent; }
  const base = hexChannels(accent);
  for (let step = 1; step <= 10; step++) {
    const candidate = mixQhColor(base, '#000000', step / 10);
    if (qhContrast(candidate, '#FFFFFF') >= 3) { return candidate; }
  }
  return '#000000';
}

export function qhScrimOver(surface: string, alpha: number): string {
  return mixQhColor(hexChannels(surface), '#000000', alpha);
}

function mixQhColor(base: number[], overlay: string, strength: number): string {
  const other = hexChannels(overlay);
  const ratio = Math.max(0, Math.min(1, strength));
  const channels = base.map((value: number, index: number) =>
    Math.round(value + (other[index] - value) * ratio));
  return `#${channels.map((value: number) =>
    value < 16 ? `0${value.toString(16)}` : value.toString(16)).join('')}`;
}

// Spacing, radius, control and type scales are layout tokens shared with
// Android QhSpacing/QhRadius/QhControl and QinghuiTypography; add values there
// and in design/tokens.json instead of introducing page-local constants.
export class QhSpacing {
  static readonly xxs: number = 4;
  static readonly xs: number = 8;
  static readonly sm: number = 12;
  static readonly md: number = 16;
  static readonly editorDocument: number = 18;
  static readonly lg: number = 20;
  static readonly xl: number = 24;
  static readonly xxl: number = 32;
}

export class QhRadius {
  static readonly sm: number = 8;
  static readonly md: number = 12;
  static readonly lg: number = 16;
  static readonly card: number = 18;
  static readonly xl: number = 22;
  static readonly chip: number = 20;
  static readonly input: number = 14;
  static readonly button: number = 14;
  static readonly pill: number = 28;
}

export class QhControl {
  static readonly minTouch: number = 48;
  static readonly menuWidth: number = 216;
  static readonly menuMaxWidth: number = 304;
  static readonly topBarHeight: number = 56;
  static readonly matrixHeaderHeight: number = 64;
  static readonly taskFilterRailHeight: number = 46;
  static readonly compactChipHeight: number = 40;
  static readonly bottomBarHeight: number = 64;
  static readonly taskRowMinHeight: number = 56;
  static readonly calendarCellMinHeight: number = 78;
  static readonly taskScheduleToolMaxWidth: number = 132;
  static readonly boardColumnWidth: number = 205;
  static readonly boardModeWidth: number = 148;
  static readonly taskCheckTouch: number = 40;
  static readonly taskCheckInner: number = 21;
  static readonly sheetHandleWidth: number = 36;
  static readonly sheetHandleHeight: number = 4;
  static readonly iconSm: number = 16;
  static readonly iconMd: number = 20;
  static readonly iconLg: number = 24;
  static readonly iconXl: number = 28;
}

export class QhType {
  static readonly displayLargeSize: number = 28;
  static readonly displayLargeLine: number = 34;
  static readonly displayMediumSize: number = 24;
  static readonly displayMediumLine: number = 30;
  static readonly headlineSize: number = 21;
  static readonly headlineLine: number = 27;
  static readonly titleLargeSize: number = 19;
  static readonly titleLargeLine: number = 25;
  static readonly titleMediumSize: number = 16;
  static readonly titleMediumLine: number = 22;
  static readonly titleSmallSize: number = 14;
  static readonly titleSmallLine: number = 20;
  static readonly bodyLargeSize: number = 15;
  static readonly bodyLargeLine: number = 22;
  static readonly bodyMediumSize: number = 13.5;
  static readonly bodyMediumLine: number = 19;
  static readonly bodySmallSize: number = 12;
  static readonly bodySmallLine: number = 17;
  static readonly labelLargeSize: number = 13;
  static readonly labelLargeLine: number = 18;
  static readonly labelMediumSize: number = 11;
  static readonly labelMediumLine: number = 15;
}

export class QhWeights {
  static readonly bold: FontWeight = FontWeight.Bold;
  static readonly semibold: FontWeight = FontWeight.Medium;
  static readonly medium: FontWeight = FontWeight.Medium;
  static readonly regular: FontWeight = FontWeight.Normal;
}

export class QhMotion {
  static readonly pressMs: number = 100;
  static readonly quickMs: number = 140;
  static readonly standardMs: number = 180;
  static readonly emphasizedMs: number = 260;
  static readonly sheetMs: number = 280;
  static readonly pressedScale: number = 0.97;
  static readonly iconPressedScale: number = 0.9;
}

export class QhOpacity {
  static readonly disabled: number = 0.38;
  static readonly pressed: number = 0.12;
  static readonly overlay: number = 0.32;
}

export class QhBorder {
  static readonly hairline: number = 1;
  static readonly focus: number = 1.5;
  static readonly selected: number = 2;
}

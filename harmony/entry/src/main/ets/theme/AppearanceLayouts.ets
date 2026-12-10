// Layout breakpoints shared by HarmonyOS pages. Width breakpoints are page-local (350 for the
// year grid, 345 for inline fields); callers pass largeFont from QhControlPolicy.largeFontScale.
// These are not all control-policy values, so do not describe them as mirrored policy.
export function appearanceTimelineHourHeight(value: string): number {
  return value === 'dense' ? 48 : 64;
}

export function appearanceTimelineMinute(offset: number, hourHeight: number): number {
  return offset / hourHeight * 60;
}

export function appearanceYearColumns(value: string, width: number, largeFont: boolean): number {
  // Year view drops to two columns on narrow or large-font layouts so month
  // labels and dots remain readable.
  return value === 'left' || width < 350 || largeFont ? 2 : 3;
}

export function appearanceInlineField(value: string, width: number, largeFont: boolean): boolean {
  // Inline fields only fit beside their label from 345px; this is a page-local exception to the
  // shared inline-search width (350), and large fonts always stack.
  return value === 'inline' && width >= 345 && !largeFont;
}

export function appearanceMatrixSections(value: string, width: number, largeFont: boolean): boolean {
  // Narrow screens and large fonts stack quadrants instead of squeezing a 2x2
  // grid below a usable card width.
  return value === 'sections' || width < 320 || largeFont;
}

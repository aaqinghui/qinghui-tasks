export function appearanceTimelineHourHeight(value: string): number {
  return value === 'dense' ? 48 : 64;
}

export function appearanceTimelineMinute(offset: number, hourHeight: number): number {
  return offset / hourHeight * 60;
}

export function appearanceYearColumns(value: string, width: number, largeFont: boolean): number {
  return value === 'left' || width < 350 || largeFont ? 2 : 3;
}

export function appearanceInlineSearch(value: string, width: number, largeFont: boolean): boolean {
  return value === 'inline' && width >= 345 && !largeFont;
}

export function appearanceInlineQuick(value: string, width: number, largeFont: boolean): boolean {
  return value === 'inline' && width >= 345 && !largeFont;
}

export function appearanceMatrixSections(value: string, width: number, largeFont: boolean): boolean {
  return value === 'sections' || width < 320 || largeFont;
}

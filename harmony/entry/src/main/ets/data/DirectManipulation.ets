// Absolute vp displacement also handles a held or reversed pointer.
export function dragFraction(start: number, distance: number, range: number): number {
  return range > 0 ? Math.max(0, Math.min(1, start + distance / range)) : 0;
}

export function monthPageDelta(slot: number, center: number): number {
  return (slot - center + 4) % 3 - 1;
}

// The viewport already excludes the IME. Only the gap above the reading sheet needs revealing.
export function editSheetHeight(visible: number, readingTop: number, reveal: number): number {
  return Math.max(0, visible - Math.max(0, readingTop) * (1 - Math.max(0, Math.min(1, reveal))));
}

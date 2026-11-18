export const TIME_WHEEL_COPIES: number = 7;

export function normalizeWheelIndex(index: number, count: number): number {
  if (count <= 0) {
    return 0;
  }
  const normalized = index % count;
  return normalized < 0 ? normalized + count : normalized;
}

export function wheelCycleOffset(count: number, copies: number = TIME_WHEEL_COPIES): number {
  if (count <= 0 || copies <= 0) {
    return 0;
  }
  return Math.floor(copies / 2) * count;
}

export function wheelVirtualIndex(
  selected: number,
  count: number,
  copies: number = TIME_WHEEL_COPIES
): number {
  return wheelCycleOffset(count, copies) + normalizeWheelIndex(selected, count);
}

export function repeatWheelValues(
  values: string[],
  copies: number = TIME_WHEEL_COPIES
): string[] {
  const result: string[] = [];
  const safeCopies = Math.max(1, copies);
  for (let copy = 0; copy < safeCopies; copy += 1) {
    for (let index = 0; index < values.length; index += 1) {
      result.push(values[index]);
    }
  }
  return result;
}

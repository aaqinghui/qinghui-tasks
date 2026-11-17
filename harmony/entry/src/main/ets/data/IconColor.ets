export class QhRgba {
  red: number;
  green: number;
  blue: number;
  alpha: number;

  constructor(red: number, green: number, blue: number, alpha: number = 255) {
    this.red = red;
    this.green = green;
    this.blue = blue;
    this.alpha = alpha;
  }
}

export function parseQhHexColor(value: string): QhRgba {
  const normalized = value.trim();
  if (/^#[0-9a-fA-F]{6}$/.test(normalized)) {
    return new QhRgba(
      Number.parseInt(normalized.substring(1, 3), 16),
      Number.parseInt(normalized.substring(3, 5), 16),
      Number.parseInt(normalized.substring(5, 7), 16)
    );
  }
  if (/^#[0-9a-fA-F]{8}$/.test(normalized)) {
    return new QhRgba(
      Number.parseInt(normalized.substring(1, 3), 16),
      Number.parseInt(normalized.substring(3, 5), 16),
      Number.parseInt(normalized.substring(5, 7), 16),
      Number.parseInt(normalized.substring(7, 9), 16)
    );
  }
  return new QhRgba(24, 32, 51);
}

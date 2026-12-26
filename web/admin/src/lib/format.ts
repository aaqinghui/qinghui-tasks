import dayjs from "dayjs";

export function formatDateTime(value: string | null | undefined): string {
  if (!value) {
    return "—";
  }
  return dayjs(value).format("YYYY-MM-DD HH:mm");
}

export function formatDate(value: string | null | undefined): string {
  if (!value) {
    return "—";
  }
  return dayjs(value).format("YYYY-MM-DD");
}

export function formatPercent(value: number): string {
  return `${(value * 100).toFixed(1)}%`;
}

export function formatDuration(value: number): string {
  if (value < 1) {
    return "<1 ms";
  }
  if (value < 1000) {
    return `${value} ms`;
  }
  return `${(value / 1000).toFixed(2)} s`;
}

export function shortID(value: string): string {
  return value.length > 16 ? `${value.slice(0, 8)}…${value.slice(-4)}` : value;
}

import { QhInteractionRules } from '../interaction/QhInteractionRules';

export class TrashLifecycle {
  static normalizeRetentionDays(days: number): number {
    return QhInteractionRules.trashRetentionDays.indexOf(days) >= 0
      ? days : QhInteractionRules.trashRetentionDefaultDays;
  }

  static retentionCutoff(now: number, retentionDays: number): number | undefined {
    const days = TrashLifecycle.normalizeRetentionDays(retentionDays);
    if (days === 0) {
      return undefined;
    }
    return now - days * 24 * 60 * 60 * 1000;
  }

  static expired(deletedAt: number, updatedAt: number, now: number, retentionDays: number): boolean {
    const cutoff = TrashLifecycle.retentionCutoff(now, retentionDays);
    if (cutoff === undefined) {
      return false;
    }
    return (deletedAt > 0 ? deletedAt : updatedAt) <= cutoff;
  }

  static deletedAtLabel(timestamp: number): string {
    const date = new Date(timestamp);
    if (Number.isNaN(date.getTime())) {
      return '';
    }
    return `${date.getFullYear()}-${TrashLifecycle.pad2(date.getMonth() + 1)}-` +
      `${TrashLifecycle.pad2(date.getDate())} ${TrashLifecycle.pad2(date.getHours())}:` +
      `${TrashLifecycle.pad2(date.getMinutes())}`;
  }

  private static pad2(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }
}

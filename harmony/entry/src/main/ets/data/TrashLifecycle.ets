import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { Task } from './TaskModels';

export class TrashPurgeReceipt {
  readonly generation: number;
  readonly rows: Task[];

  constructor(generation: number, rows: Task[]) {
    this.generation = generation;
    this.rows = rows.slice();
  }
}

export class TrashLifecycle {
  static matchesPurgeReceipt(task: Task, purged: Task): boolean {
    // Both snapshots describe tombstones. Check the purge stamp and the local and
    // server revisions, including an acknowledgement that only changes sync state.
    return task.id === purged.id && task.createdAt === purged.createdAt && task.deleted && purged.deleted &&
      task.deletedAt === purged.deletedAt && task.purgedAt > 0 && task.purgedAt === purged.purgedAt &&
      task.updatedAt === purged.updatedAt && task.version === purged.version && task.dirty === purged.dirty &&
      task.serverVersion === purged.serverVersion && task.serverRevision === purged.serverRevision &&
      task.serverDeleted === purged.serverDeleted && task.updatedBy === purged.updatedBy &&
      task.conflictJson === purged.conflictJson && task.restoreJson === purged.restoreJson;
  }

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

  static toggleSelected(selected: string[], id: string): string[] {
    return selected.indexOf(id) >= 0
      ? selected.filter((value: string) => value !== id)
      : selected.concat([id]);
  }

  static toggleAllSelected(selected: string[], available: string[]): string[] {
    return available.length > 0 && TrashLifecycle.allSelected(selected, available) ? [] : available.slice();
  }

  static allSelected(selected: string[], available: string[]): boolean {
    return available.length > 0 && available.every((id: string) => selected.indexOf(id) >= 0);
  }

  static availableSelected(selected: string[], available: string[]): string[] {
    return selected.filter((id: string) => available.indexOf(id) >= 0);
  }

  private static pad2(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }
}

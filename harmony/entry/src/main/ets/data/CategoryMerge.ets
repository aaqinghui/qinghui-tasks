import { TaskCategory } from './TaskModels';

export function sameCategory(a: TaskCategory, b: TaskCategory): boolean {
  return a.name === b.name && a.icon === b.icon && a.color.toLowerCase() === b.color.toLowerCase() &&
    (a.deletedAt > 0) === (b.deletedAt > 0);
}

// Opening a pre-upgrade database may reveal local-only categories that have no outbox entry yet.
export function categoryNeedsUpload(local: TaskCategory, remote: TaskCategory | undefined): boolean {
  if (remote === undefined) { return local.dirty || (!['life', 'work', 'study'].includes(local.id) && local.updatedAt > 0); }
  return !sameCategory(local, remote) && local.updatedAt > remote.updatedAt &&
    (local.dirty || !['life', 'work', 'study'].includes(local.id));
}

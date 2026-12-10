// Sync cursor, push eligibility and acknowledgement rules. MARK_TASK_SYNCED_SQL is one
// compare-and-set that clears dirty; acknowledgeSelfChange in TaskRepository.ets uses another.
// Keep the SQL aligned with Android's data/TaskDatabase.kt (acknowledgeHttpMutation) and
// data/OrganizerStore.kt so both clients acknowledge the same server receipt. Mutation ids are
// derived from the task identity/version so a retried push is idempotent server-side.
import { PullChangeJson, SyncTaskStatus } from './HttpSyncModels';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { Task } from './TaskModels';

export const MARK_TASK_SYNCED_SQL: string =
  `UPDATE tasks SET
   dirty = CASE WHEN version = ? THEN 0 ELSE dirty END,
   server_version = ?,
   server_revision = ?,
   updated_by = ?,
   conflict_json = CASE WHEN version = ? THEN '' ELSE conflict_json END,
   version = CASE WHEN version = ? THEN ? ELSE version END
   WHERE id = ?`;

export class PullAdvance {
  revision: number;
  continuePulling: boolean;

  constructor(revision: number = 0, continuePulling: boolean = false) {
    this.revision = revision;
    this.continuePulling = continuePulling;
  }
}

export function shouldApplyPullChange(lastRevision: number, changeRevision: number): boolean {
  return changeRevision > 0 && changeRevision > lastRevision;
}

export function pullChangeKey(change: PullChangeJson): string {
  const revision = typeof change.revision === 'number' ? change.revision : 0;
  const type = typeof change.entityType === 'string' ? change.entityType : '';
  const id = typeof change.entityId === 'string' ? change.entityId : '';
  return `${revision}|${type}|${id}`;
}

export function pullAdvance(
  previousRevision: number,
  responseRevision: number,
  hasMore: boolean,
  pagesUsed: number,
  maxPages: number
): PullAdvance {
  const nextRevision = responseRevision > previousRevision
    ? responseRevision
    : previousRevision;
  const canContinue = hasMore === true &&
    pagesUsed + 1 < maxPages &&
    responseRevision > previousRevision;
  return new PullAdvance(nextRevision, canContinue);
}

export function shouldPushTask(task: Task): boolean {
  return task.dirty && task.conflictJson.length === 0 &&
    (!task.deleted || task.serverVersion > 0 || task.restoreJson.length > 0);
}

export function pushMutationCanSettle(entityVersion: number | undefined): boolean {
  return typeof entityVersion === 'number' &&
    Number.isFinite(entityVersion) &&
    entityVersion >= 1;
}

export function syncSummaryText(
  status: string,
  message: string,
  pulled: number,
  pushed: number,
  conflicts: number
): string {
  if (status === SyncTaskStatus.success || status === SyncTaskStatus.conflict) {
    const template = conflicts > 0
      ? QhControlPolicy.syncSummaryTemplate
      : QhControlPolicy.syncSummaryTemplateNoConflicts;
    const core = template
      .replace('{pull}', `${pulled}`)
      .replace('{push}', `${pushed}`)
      .replace('{conflicts}', `${conflicts}`);
    return message.length > 0 && message.indexOf('同步') !== 0
      ? `${core}；${message.replace(/\.$/, '')}`
      : core;
  }
  if (message.indexOf('同步') === 0) {
    return message;
  }
  return `${QhControlPolicy.syncFailurePrefix}${message.length > 0 ? message : '请稍后重试'}`;
}

function stableHash(value: string): string {
  let hash = 2166136261;
  for (let index = 0; index < value.length; index += 1) {
    hash ^= value.charCodeAt(index);
    hash = Math.imul(hash, 16777619);
  }
  return (hash >>> 0).toString(16).padStart(8, '0');
}

export function stableMutationId(task: Task): string {
  const material = `${task.id}|${task.version}|${task.updatedAt}|${task.serverVersion}`;
  return `qh_${stableHash(material)}_${task.version}_${task.serverVersion}`;
}

export function markTaskSyncedBindings(
  taskId: string,
  expectedLocalVersion: number,
  serverVersion: number,
  serverRevision: number,
  updatedBy: string
): (string | number)[] {
  const remoteVersion = Math.max(1, serverVersion);
  return [
    expectedLocalVersion,
    Math.max(0, serverVersion),
    Math.max(0, serverRevision),
    updatedBy,
    expectedLocalVersion,
    expectedLocalVersion,
    remoteVersion,
    taskId
  ];
}

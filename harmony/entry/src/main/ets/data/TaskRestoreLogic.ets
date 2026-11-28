import { validOrganizerId } from './OrganizerModels';
import { taskToApiJson } from './TaskHttpMapper';
import { cloneTask } from './TaskLogic';
import { Task } from './TaskModels';

export interface TaskRestoreIntent {
  mutationId: string;
  projectId: string;
  baseVersion: number;
  deletedAt: number;
  localVersion?: number;
}

export function readRestoreIntent(raw: string): TaskRestoreIntent | undefined {
  if (raw.length === 0) {
    return undefined;
  }
  try {
    const intent = JSON.parse(raw) as TaskRestoreIntent;
    if (intent !== null && typeof intent.mutationId === 'string' && intent.mutationId.length >= 8 &&
      validOrganizerId(intent.projectId) && Number.isSafeInteger(intent.baseVersion) && intent.baseVersion >= 0 &&
      Number.isFinite(intent.deletedAt) && intent.deletedAt >= 0 &&
      (intent.localVersion === undefined || (Number.isSafeInteger(intent.localVersion) && intent.localVersion > 0))) {
      return intent;
    }
  } catch (error) {
    return undefined;
  }
  return undefined;
}

function restoreTaskFields(task: Task): string {
  const fields = taskToApiJson(task, [], '');
  fields.updatedAt = undefined;
  fields.version = undefined;
  fields.tagIds = task.tagIds.slice().sort();
  return JSON.stringify(fields);
}

export function settleRestoredTask(task: Task, intent: TaskRestoreIntent, acknowledged: Task): Task {
  const restoreOnly = intent.localVersion !== undefined
    ? intent.localVersion === task.version && !task.deleted
    : restoreTaskFields(task) === restoreTaskFields(acknowledged);
  if (restoreOnly) {
    return acknowledged;
  }
  const rebased = cloneTask(task);
  rebased.serverVersion = acknowledged.serverVersion;
  rebased.serverRevision = acknowledged.serverRevision;
  rebased.updatedBy = acknowledged.updatedBy;
  rebased.serverDeleted = false;
  rebased.restoreJson = '';
  rebased.dirty = true;
  rebased.conflictJson = '';
  return rebased;
}

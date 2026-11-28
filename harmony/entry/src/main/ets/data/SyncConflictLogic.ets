import {
  ConflictDisplay,
  ConflictSnapshot,
  StoredConflictJson,
  TaskApiJson
} from './HttpSyncModels';
import { ChecklistItem, decodeChecklistItems, decodeReminderTimes } from './TaskJson';
import { Task, TaskPriority, TaskTag } from './TaskModels';
import { taskFromApiJson } from './TaskHttpMapper';

export class RemoteApplyDecision {
  static readonly ignore: string = 'ignore';
  static readonly apply: string = 'apply';
  static readonly conflict: string = 'conflict';
  static readonly acknowledge: string = 'acknowledge';
}

export function parseStoredConflict(raw: string): ConflictSnapshot | undefined {
  if (raw.trim().length === 0) {
    return undefined;
  }
  try {
    const decoded = JSON.parse(raw) as StoredConflictJson;
    if (decoded.serverEntity === undefined || decoded.serverEntity === null) {
      return undefined;
    }
    return new ConflictSnapshot(
      typeof decoded.revision === 'number' ? decoded.revision : 0,
      decoded.serverEntity
    );
  } catch (error) {
    return undefined;
  }
}

export function serializeConflict(snapshot: ConflictSnapshot): string {
  const stored: StoredConflictJson = {
    revision: snapshot.revision,
    serverEntity: snapshot.serverEntity
  };
  return JSON.stringify(stored);
}

export function remoteApplyDecision(
  local: Task,
  dto: TaskApiJson,
  changeRevision: number,
  deviceId: string
): string {
  if (changeRevision > 0 && changeRevision <= local.serverRevision) {
    return RemoteApplyDecision.ignore;
  }
  const remoteVersion = typeof dto.version === 'number' ? dto.version : 0;
  const remoteUpdatedBy = typeof dto.updatedBy === 'string' ? dto.updatedBy : '';
  if (local.dirty && remoteUpdatedBy.length > 0 &&
    remoteUpdatedBy === deviceId &&
    remoteVersion <= local.version) {
    return RemoteApplyDecision.acknowledge;
  }
  if ((local.dirty || local.conflictJson.length > 0) &&
    remoteVersion > local.serverVersion) {
    return RemoteApplyDecision.conflict;
  }
  return RemoteApplyDecision.apply;
}

export function detectTaskConflicts(
  local: Task,
  dto: TaskApiJson,
  changeRevision: number,
  deviceId: string
): ConflictSnapshot | undefined {
  if (remoteApplyDecision(local, dto, changeRevision, deviceId) !== RemoteApplyDecision.conflict) {
    return undefined;
  }
  return new ConflictSnapshot(changeRevision, dto);
}

export function conflictResolvedTask(
  local: Task,
  snapshot: ConflictSnapshot
): Task {
  local.serverVersion = Math.max(local.serverVersion, snapshot.serverEntity.version === undefined
    ? local.serverVersion
    : snapshot.serverEntity.version);
  local.serverRevision = Math.max(local.serverRevision, snapshot.revision);
  local.conflictJson = '';
  local.dirty = true;
  local.updatedAt = Date.now();
  local.version = local.version + 1;
  return local;
}

export function remoteReplacementTask(
  local: Task,
  snapshot: ConflictSnapshot,
  tags: TaskTag[]
): Task | undefined {
  return taskFromApiJson(
    snapshot.serverEntity,
    tags,
    snapshot.revision,
    local,
    Date.now()
  );
}

function labelValue(value: string): string {
  return value.length > 0 ? value : '未设置';
}

function dueLabel(task: Task): string {
  if (task.scheduleDate.length === 0) {
    return '未设置';
  }
  if (task.scheduleTime.length === 0) {
    return task.scheduleDate;
  }
  return `${task.scheduleDate} ${task.scheduleTime}`;
}

function checklistLabel(raw: string): string {
  const items = decodeChecklistItems(raw);
  return items.length === 0
    ? '无'
    : `${items.filter((item: ChecklistItem) => item.completed).length}/${items.length} 已完成`;
}

function remindersLabel(raw: string): string {
  const items = decodeReminderTimes(raw);
  return items.length === 0 ? '无' : items.join('、');
}

export function conflictDifferences(
  local: Task,
  snapshot: ConflictSnapshot,
  tags: TaskTag[]
): ConflictDisplay[] {
  const remote = taskFromApiJson(snapshot.serverEntity, tags, snapshot.revision, local, Date.now());
  const fallback = new Task('', '');
  const remoteTask = remote === undefined ? fallback : remote;
  const rows: ConflictDisplay[] = [];
  rows.push(new ConflictDisplay('标题', labelValue(local.title), labelValue(remoteTask.title)));
  rows.push(new ConflictDisplay('备注', labelValue(local.note), labelValue(remoteTask.note)));
  rows.push(new ConflictDisplay('日期', dueLabel(local), dueLabel(remoteTask)));
  rows.push(new ConflictDisplay('截止日', labelValue(local.deadlineDate), labelValue(remoteTask.deadlineDate)));
  rows.push(new ConflictDisplay(
    '优先级',
    TaskPriority.label(local.priority),
    TaskPriority.label(remoteTask.priority)
  ));
  if (snapshot.serverEntity.sortOrder !== undefined) {
    rows.push(new ConflictDisplay('手动顺序', String(local.sortOrder), String(remoteTask.sortOrder)));
  }
  rows.push(new ConflictDisplay(
    '完成状态',
    local.completed ? '已完成' : '未完成',
    remoteTask.completed ? '已完成' : '未完成'
  ));
  rows.push(new ConflictDisplay(
    '检查项',
    checklistLabel(local.checklistJson),
    checklistLabel(remoteTask.checklistJson)
  ));
  rows.push(new ConflictDisplay(
    '提醒',
    remindersLabel(local.remindersJson),
    remindersLabel(remoteTask.remindersJson)
  ));
  rows.push(new ConflictDisplay(
    '标签',
    local.tagIds.length === 0 ? '无' : local.tagIds.join('、'),
    remoteTask.tagIds.length === 0 ? '无' : remoteTask.tagIds.join('、')
  ));
  return rows.filter((row: ConflictDisplay) => row.localValue !== row.remoteValue);
}

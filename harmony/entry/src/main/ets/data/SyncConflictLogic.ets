// Pull-vs-local decisions and conflict presentation shared with Android
// sync/SyncConflictPresentation.kt.
// The decision itself is a shared policy table in design/parity/control-policy.json
// (QhControlPolicy.syncPullDecision), so both clients classify the same (dirty, version,
// revision, author, deleted) tuple identically. Snapshots are stored verbatim on the task row;
// resolution either bumps the local version or adopts the remote entity via TaskHttpMapper.
import {
  ConflictDisplay,
  ConflictSnapshot,
  StoredConflictJson,
  TaskApiJson
} from './HttpSyncModels';
import { ChecklistItem, decodeChecklistItems, decodeReminderTimes } from './TaskJson';
import { Task, TaskPriority, TaskTag } from './TaskModels';
import { taskFromApiJson } from './TaskHttpMapper';
import { repeatRuleLabel } from './RepeatProjection';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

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
  const remoteVersion = typeof dto.version === 'number' ? dto.version : 0;
  const remoteUpdatedBy = typeof dto.updatedBy === 'string' ? dto.updatedBy : '';
  const storedConflict = parseStoredConflict(local.conflictJson);
  const conflictVersion = storedConflict === undefined ||
    storedConflict.serverEntity.version === undefined ? 0 : storedConflict.serverEntity.version;
  return QhControlPolicy.syncPullDecision(
    local.dirty,
    local.serverVersion,
    local.serverRevision,
    conflictVersion,
    remoteVersion,
    changeRevision,
    remoteUpdatedBy,
    deviceId,
    local.version,
    local.deleted,
    dto.deletedAt !== undefined && dto.deletedAt !== null
  );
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
  return value.length > 0 ? value : '无';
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
  const normalized = items.map((value: string): string => {
    const parts = value.trim().split(':');
    if (parts.length !== 2) { return value; }
    const hour = Number.parseInt(parts[0], 10);
    const minute = Number.parseInt(parts[1], 10);
    if (!Number.isFinite(hour) || !Number.isFinite(minute) || hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      return value;
    }
    const hourText = hour < 10 ? `0${hour}` : `${hour}`;
    const minuteText = minute < 10 ? `0${minute}` : `${minute}`;
    return `${hourText}:${minuteText}`;
  });
  return normalized.length === 0 ? '无' : normalized.join('、');
}

function endLabel(task: Task): string {
  if (task.endDate.length === 0) { return '未设置'; }
  return task.endTime.length === 0 ? task.endDate : `${task.endDate} ${task.endTime}`;
}

function projectLabel(id: string, names: Map<string, string>): string {
  if (id.length === 0 || id === 'inbox') { return '收集箱'; }
  return names.get(id) ?? id;
}

function categoryLabel(id: string, names: Map<string, string>): string {
  return names.get(id) ?? (id.length === 0 ? '无' : id);
}

export function conflictRemoteDeleted(snapshot: ConflictSnapshot): boolean {
  const deletedAt = snapshot.serverEntity.deletedAt;
  return deletedAt !== undefined && deletedAt !== null;
}

export function conflictDifferences(
  local: Task,
  snapshot: ConflictSnapshot,
  tags: TaskTag[],
  projectNames: Map<string, string> = new Map<string, string>(),
  categoryNames: Map<string, string> = new Map<string, string>(),
  boardColumnName: (projectId: string, status: string) => string =
    (projectId: string, status: string): string => status.length === 0 ? '默认（进行中）' : status
): ConflictDisplay[] {
  if (conflictRemoteDeleted(snapshot)) {
    return [new ConflictDisplay('任务状态', '手机保留', '服务器已删除')];
  }
  const remote = taskFromApiJson(snapshot.serverEntity, tags, snapshot.revision, local, Date.now());
  const fallback = new Task('', '');
  const remoteTask = remote === undefined ? fallback : remote;
  const tagLabel = (ids: string[]): string => {
    if (ids.length === 0) {
      return '无';
    }
    return ids.map((id: string): string => {
      const found = tags.find((tag: TaskTag) => tag.id === id);
      return found === undefined ? id : found.name;
    }).join('、');
  };
  const rows: ConflictDisplay[] = [];
  QhControlPolicy.syncConflictFields.forEach((field: string) => {
    let row: ConflictDisplay | undefined = undefined;
    if (field === 'title') {
      row = new ConflictDisplay('标题', labelValue(local.title), labelValue(remoteTask.title));
    } else if (field === 'note') {
      row = new ConflictDisplay('备注', labelValue(local.note), labelValue(remoteTask.note));
    } else if (field === 'dueDate') {
      row = new ConflictDisplay('日期', dueLabel(local), dueLabel(remoteTask));
    } else if (field === 'deadlineDate') {
      row = new ConflictDisplay(
        '截止日',
        local.deadlineDate.length > 0 ? local.deadlineDate : '未设置',
        remoteTask.deadlineDate.length > 0 ? remoteTask.deadlineDate : '未设置'
      );
    } else if (field === 'priority') {
      row = new ConflictDisplay('优先级', TaskPriority.label(local.priority), TaskPriority.label(remoteTask.priority));
    } else if (field === 'sortOrder' && snapshot.serverEntity.sortOrder !== undefined) {
      row = new ConflictDisplay('手动顺序', String(local.sortOrder), String(remoteTask.sortOrder));
    } else if (field === 'completed') {
      row = new ConflictDisplay(
        '完成状态',
        local.completed ? '已完成' : '未完成',
        remoteTask.completed ? '已完成' : '未完成'
      );
    } else if (field === 'checklist') {
      row = new ConflictDisplay('检查项', checklistLabel(local.checklistJson), checklistLabel(remoteTask.checklistJson));
    } else if (field === 'reminders') {
      row = new ConflictDisplay('提醒', remindersLabel(local.remindersJson), remindersLabel(remoteTask.remindersJson));
    } else if (field === 'tags') {
      row = new ConflictDisplay('标签', tagLabel(local.tagIds), tagLabel(remoteTask.tagIds));
    } else if (field === 'project') {
      row = new ConflictDisplay('清单', projectLabel(local.projectId, projectNames),
        projectLabel(remoteTask.projectId, projectNames));
    } else if (field === 'category') {
      row = new ConflictDisplay('分类', categoryLabel(local.categoryId, categoryNames),
        categoryLabel(remoteTask.categoryId, categoryNames));
    } else if (field === 'endDate' || field === 'endTime') {
      row = new ConflictDisplay('结束时间', endLabel(local), endLabel(remoteTask));
    } else if (field === 'url') {
      row = new ConflictDisplay('链接', labelValue(local.url), labelValue(remoteTask.url));
    } else if (field === 'pinned') {
      row = new ConflictDisplay('置顶', local.pinned ? '已置顶' : '未置顶',
        remoteTask.pinned ? '已置顶' : '未置顶');
    } else if (field === 'repeat') {
      row = new ConflictDisplay('重复', repeatRuleLabel(local.repeatJson), repeatRuleLabel(remoteTask.repeatJson));
    } else if (field === 'kanbanStatus') {
      row = new ConflictDisplay('看板状态', boardColumnName(local.projectId, local.kanbanStatus),
        boardColumnName(remoteTask.projectId, remoteTask.kanbanStatus));
    }
    if (row !== undefined && row.localValue !== row.remoteValue) {
      rows.push(row);
    }
  });
  return rows;
}

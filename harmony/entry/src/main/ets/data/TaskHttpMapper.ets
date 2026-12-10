// Task/filter DTO mapping between the local model and the Go server JSON (docs/API.md). This is a
// trust boundary: optional fields are type-checked and capped, and invalid rows return undefined.
// Wire timestamps are UTC ISO-8601 strings; schedule dates/times stay date-only local strings.
// sortOrderExplicit tells the server that a client chose the order. Counterpart:
// app/src/main/java/com/qinghui/tasks/sync/HttpTaskJson.kt.
import { cloneTask } from './TaskLogic';
import { canonicalBoardColumn } from './TaskBoardLogic';
import { isValidIsoDate } from './RepeatProjection';
import { ChecklistItem, decodeChecklistItems, decodeReminderTimes, encodeChecklistItems, encodeReminderTimes } from './TaskJson';
import { DEFAULT_PROJECT_COLOR, deviceTimeZone, normalizeTaskSortOrder, ProjectFolder, Task, TaskCategory, TaskProject, TaskTag } from './TaskModels';
import {
  ChecklistApiJson,
  MetadataCategoryJson,
  MetadataFolderJson,
  MetadataProjectJson,
  MetadataTagJson,
  SavedFilterJson,
  TaskApiJson
} from './HttpSyncModels';
import {
  decodeFilterCriteria,
  encodeFilterCriteria,
  SavedTaskFilter
} from './TaskFilterLogic';

const MAX_TITLE_LENGTH: number = 500;
const MAX_NOTE_LENGTH: number = 20000;
const MAX_JSON_LENGTH: number = 262144;

function cleanString(value: string | undefined | null, fallback: string = ''): string {
  return typeof value === 'string' ? value : fallback;
}

function cleanNumber(value: number | undefined, fallback: number = 0): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : fallback;
}

function safeJsonObject(raw: string): Object | null {
  if (raw.trim().length === 0 || raw.length > MAX_JSON_LENGTH) {
    return null;
  }
  try {
    const decoded = JSON.parse(raw) as Object;
    return decoded === null ? null : decoded;
  } catch (error) {
    return null;
  }
}

function isoFromMillis(value: number): string {
  const timestamp = value > 0 ? value : Date.now();
  return new Date(timestamp).toISOString();
}

function millisFromIso(value: string | undefined | null, fallback: number): number {
  const raw = cleanString(value, '');
  if (raw.length === 0) {
    return fallback;
  }
  const millis = Date.parse(raw);
  return Number.isFinite(millis) ? millis : fallback;
}

function normalizedPriority(value: string | undefined): string {
  const priority = cleanString(value, 'none');
  return priority === 'low' || priority === 'medium' || priority === 'high' ? priority : 'none';
}

function safeRepeatObject(raw: string): Object | null {
  const value = safeJsonObject(raw);
  if (value === null) {
    return null;
  }
  return value;
}

function tagNameForId(tags: TaskTag[], tagId: string): string {
  const tag = tags.find((item: TaskTag) => item.id === tagId);
  return tag === undefined ? '' : tag.name;
}

function tagIdForName(tags: TaskTag[], name: string): string {
  const tag = tags.find((item: TaskTag) => item.name === name);
  return tag === undefined ? '' : tag.id;
}

function normalizedTagIds(dto: TaskApiJson, tags: TaskTag[]): string[] {
  const result: string[] = [];
  const ids = Array.isArray(dto.tagIds) ? dto.tagIds : [];
  ids.forEach((id: string) => {
    if (typeof id === 'string' && id.length > 0 && result.indexOf(id) < 0) {
      result.push(id);
    }
  });
  const names = Array.isArray(dto.tagNames) ? dto.tagNames : [];
  names.forEach((name: string) => {
    if (typeof name !== 'string' || name.trim().length === 0) {
      return;
    }
    // Older clients send only tag names; synthesize a stable id when the tag is not known locally.
    const resolved = tagIdForName(tags, name);
    const id = resolved.length > 0 ? resolved : `tag-${name.trim()}`;
    if (result.indexOf(id) < 0) {
      result.push(id);
    }
  });
  return result;
}

function checklistFromJson(raw: string): ChecklistApiJson[] {
  return decodeChecklistItems(raw).map((item: ChecklistItem, index: number): ChecklistApiJson => {
    const value: ChecklistApiJson = {
      id: item.id,
      title: item.title,
      completed: item.completed,
      sortOrder: index
    };
    return value;
  });
}

export function taskToApiJson(task: Task, tags: TaskTag[], deviceId: string): TaskApiJson {
  const tagNames: string[] = [];
  task.tagIds.forEach((tagId: string) => {
    const name = tagNameForId(tags, tagId);
    if (name.length > 0) {
      tagNames.push(name);
    }
  });
  const result: TaskApiJson = {
    id: task.id,
    parentId: task.parentId.length > 0 ? task.parentId : null,
    projectId: task.projectId,
    categoryId: task.categoryId.length > 0 ? task.categoryId : null,
    kanbanColumnId: task.kanbanStatus.length > 0 ? task.kanbanStatus : null,
    title: task.title.substring(0, MAX_TITLE_LENGTH),
    note: task.note.substring(0, MAX_NOTE_LENGTH),
    url: task.url.length > 0 ? task.url : null,
    priority: normalizedPriority(task.priority),
    pinned: task.pinned,
    // status mirrors the server's tri-state: completed wins over abandoned/cancelled.
    status: task.completed ? 'completed' : (task.kanbanStatus === 'abandoned' ? 'cancelled' : 'open'),
    completed: task.completed,
    completedAt: task.completed && task.completedAt > 0 ? isoFromMillis(task.completedAt) : undefined,
    dueDate: task.scheduleDate.length > 0 ? task.scheduleDate : null,
    dueTime: task.scheduleTime.length > 0 ? task.scheduleTime : null,
    endDate: task.endDate.length > 0 ? task.endDate : null,
    endTime: task.endTime.length > 0 ? task.endTime : null,
    deadlineDate: task.deadlineDate.length > 0 ? task.deadlineDate : null,
    timezone: task.timezone.length > 0 ? task.timezone : deviceTimeZone(),
    allDay: task.allDay,
    sortOrder: normalizeTaskSortOrder(task.sortOrder),
    sortOrderExplicit: true,
    createdAt: task.createdAt > 0 ? new Date(task.createdAt).toISOString() : undefined,
    updatedAt: isoFromMillis(task.updatedAt),
    deletedAt: task.deleted ? isoFromMillis(task.deletedAt > 0 ? task.deletedAt : task.updatedAt) : null,
    purgedAt: task.purgedAt > 0 ? isoFromMillis(task.purgedAt) : null,
    version: task.version,
    updatedBy: deviceId,
    repeat: safeRepeatObject(task.repeatJson),
    checklistItems: checklistFromJson(task.checklistJson),
    reminderTimes: decodeReminderTimes(task.remindersJson),
    tagIds: task.tagIds.slice(),
    tagNames: tagNames
  };
  return result;
}

export function taskFromApiJson(
  dto: TaskApiJson,
  tags: TaskTag[],
  serverRevision: number,
  existing: Task | undefined = undefined,
  now: number = Date.now()
): Task | undefined {
  const id = cleanString(dto.id, existing === undefined ? '' : existing.id);
  const title = cleanString(dto.title, existing === undefined ? '' : existing.title).trim();
  if (id.length === 0 || title.length === 0) {
    return undefined;
  }
  const deleted = typeof dto.deletedAt === 'string' && dto.deletedAt.length > 0;
  // A deleted pull row may carry only identity and tombstone fields; merge it into the existing
  // local row so unrelated fields survive.
  if (deleted && dto.title === undefined && existing !== undefined) {
    const task = cloneTask(existing);
    task.version = Math.max(1, cleanNumber(dto.version, existing.serverVersion));
    task.serverVersion = task.version;
    task.serverRevision = Math.max(0, serverRevision);
    task.updatedAt = millisFromIso(dto.updatedAt, now);
    task.updatedBy = cleanString(dto.updatedBy, '');
    task.deleted = true;
    task.createdAt = millisFromIso(dto.createdAt, existing.createdAt);
    task.deletedAt = millisFromIso(dto.deletedAt, task.updatedAt);
    task.purgedAt = dto.purgedAt === undefined
      ? existing.purgedAt
      : typeof dto.purgedAt === 'string' && dto.purgedAt.length > 0
        ? millisFromIso(dto.purgedAt, task.updatedAt) : 0;
    task.serverDeleted = true;
    task.dirty = false;
    task.restoreJson = '';
    task.conflictJson = '';
    return task;
  }
  const task = new Task(
    id,
    title.substring(0, MAX_TITLE_LENGTH),
    cleanString(dto.note, existing === undefined ? '' : existing.note).substring(0, MAX_NOTE_LENGTH),
    cleanString(dto.projectId, existing === undefined ? 'inbox' : existing.projectId),
    cleanString(dto.categoryId, existing === undefined ? 'life' : existing.categoryId),
    cleanString(dto.dueDate, ''),
    cleanString(dto.dueTime, ''),
    normalizedPriority(dto.priority)
  );
  task.createdAt = millisFromIso(dto.createdAt, existing?.createdAt ?? 0);
  task.tagIds = normalizedTagIds(dto, tags);
  task.endDate = cleanString(dto.endDate, '');
  task.endTime = cleanString(dto.endTime, '');
  const incomingZone = cleanString(dto.timezone, '');
  task.timezone = incomingZone.length > 0 ? incomingZone : (existing?.timezone ?? '');
  task.allDay = typeof dto.allDay === 'boolean'
    ? dto.allDay
    : task.scheduleTime.length === 0 && task.endTime.length === 0;
  const deadline = dto.deadlineDate;
  task.deadlineDate = deadline === null ? '' :
    (typeof deadline === 'string' && isValidIsoDate(deadline) ? deadline : existing?.deadlineDate ?? '');
  task.url = cleanString(dto.url, '');
  task.completed = dto.completed === true || dto.status === 'completed';
  task.completedAt = task.completed
    ? millisFromIso(dto.completedAt, dto.completedAt === undefined && existing?.completed === true ? existing.completedAt : 0)
    : 0;
  task.pinned = dto.pinned === true;
  task.parentId = cleanString(dto.parentId, '');
  task.checklistJson = dto.checklistItems === undefined
    ? ''
    : encodeChecklistItems(dto.checklistItems.map((item: ChecklistApiJson, index: number): ChecklistItem =>
      new ChecklistItem(
        cleanString(item.id, `check-${index}`),
        cleanString(item.title, ''),
        item.completed === true
      )));
  task.remindersJson = dto.reminderTimes === undefined
    ? ''
    : encodeReminderTimes((dto.reminderTimes as string[])
      .filter((time: string) => typeof time === 'string' && /^\d{2}:\d{2}$/.test(time))
      .slice(0, 32));
  task.repeatJson = dto.repeat === undefined || dto.repeat === null ? '' : JSON.stringify(dto.repeat);
  const cancelled = dto.status === 'cancelled' && !task.completed;
  task.kanbanStatus = cancelled ? 'abandoned' : canonicalBoardColumn(cleanString(dto.kanbanColumnId, ''), task.projectId);
  // Server sort order is authoritative only within the same list; a task moved between lists
  // restarts at 0.
  const retainedOrder = existing?.projectId === task.projectId ? existing.sortOrder : 0;
  task.sortOrder = normalizeTaskSortOrder(dto.sortOrder ?? retainedOrder);
  task.version = Math.max(1, cleanNumber(dto.version, 1));
  task.serverVersion = task.version;
  task.serverRevision = Math.max(0, serverRevision);
  task.updatedBy = cleanString(dto.updatedBy, '');
  task.updatedAt = millisFromIso(dto.updatedAt, now);
  task.dirty = false;
  task.deleted = deleted;
  task.deletedAt = task.deleted ? millisFromIso(dto.deletedAt, task.updatedAt) : 0;
  task.purgedAt = task.deleted
    ? dto.purgedAt === undefined
      ? existing?.purgedAt ?? 0
      : typeof dto.purgedAt === 'string' && dto.purgedAt.length > 0
        ? millisFromIso(dto.purgedAt, task.updatedAt) : 0
    : 0;
  task.serverDeleted = task.deleted;
  task.conflictJson = '';
  return task;
}

export function taskApiHasPurgedAt(dto: TaskApiJson): boolean {
  return dto.purgedAt !== undefined;
}

export function remoteTagList(
  projects: MetadataProjectJson[],
  existing: TaskTag[]
): TaskTag[] {
  const result: TaskTag[] = existing.slice();
  projects.forEach((project: MetadataProjectJson) => {
    const projectId = cleanString(project.id, '');
    if (projectId.length === 0 || project.tags === undefined) {
      return;
    }
    project.tags.forEach((tag: MetadataTagJson) => {
      const id = cleanString(tag.id, '');
      const name = cleanString(tag.name, '').trim();
      if (id.length === 0 || name.length === 0) {
        return;
      }
      const index = result.findIndex((item: TaskTag) => item.id === id);
      const next = new TaskTag(id, projectId, name);
      if (index >= 0) {
        result[index] = next;
      } else {
        result.push(next);
      }
    });
  });
  return result;
}

export function remoteCategory(category: MetadataCategoryJson): TaskCategory | undefined {
  const id = cleanString(category.id, '');
  const name = cleanString(category.name, '').trim();
  if (id.length === 0 || name.length === 0) {
    return undefined;
  }
  const result = new TaskCategory(
    id,
    name,
    cleanString(category.color, '#4FAF91'),
    typeof category.icon === 'string' ? category.icon : '',
    cleanNumber(category.updatedAt, Date.now())
  );
  result.deletedAt = cleanNumber(category.deletedAt, 0);
  return result;
}

export function remoteProject(row: MetadataProjectJson): TaskProject | undefined {
  const id = cleanString(row.id, '').trim();
  const name = cleanString(row.name, '').trim();
  if (id.length === 0 || name.length === 0) {
    return undefined;
  }
  return new TaskProject(
    id,
    name,
    row.archived === true,
    cleanNumber(row.modifiedAt, 0),
    cleanString(row.color, DEFAULT_PROJECT_COLOR),
    cleanNumber(row.sort, 0),
    cleanString(row.folderId, '')
  );
}

export function remoteFolder(row: MetadataFolderJson): ProjectFolder | undefined {
  const id = cleanString(row.id, '').trim();
  const name = cleanString(row.name, '').trim();
  if (id.length === 0 || name.length === 0) {
    return undefined;
  }
  return new ProjectFolder(
    id,
    name,
    cleanString(row.icon, '📂'),
    cleanString(row.parentId, ''),
    cleanNumber(row.sort, 0),
    row.collapsed === true,
    0
  );
}

export function filterFromRemote(filter: SavedFilterJson): SavedTaskFilter | undefined {
  const id = cleanString(filter.id, '');
  const name = cleanString(filter.name, '').trim();
  if (id.length === 0 || name.length === 0) {
    return undefined;
  }
  let criteriaJson = '{}';
  try {
    criteriaJson = filter.criteria === undefined || filter.criteria === null
      ? '{}'
      : JSON.stringify(filter.criteria);
  } catch (error) {
    criteriaJson = '{}';
  }
  return new SavedTaskFilter(
    id,
    name,
    decodeFilterCriteria(criteriaJson),
    Math.max(1, cleanNumber(filter.version, 1)),
    Math.max(0, cleanNumber(filter.updatedAt, Date.now())),
    filter.deleted === true
  );
}

export function filterToRemote(filter: SavedTaskFilter): SavedFilterJson {
  let criteria: Object = JSON.parse('{}') as Object;
  try {
    criteria = JSON.parse(encodeFilterCriteria(filter.criteria)) as Object;
  } catch (error) {
    criteria = JSON.parse('{}') as Object;
  }
  const result: SavedFilterJson = {
    id: filter.id,
    name: filter.name,
    criteria: criteria,
    updatedAt: filter.updatedAt,
    version: filter.version,
    deleted: filter.deleted
  };
  return result;
}

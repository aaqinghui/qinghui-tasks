import { BackupSnapshot, decodeTaskBackup, encodeTaskBackup } from './TaskBackup';
import { Task } from './TaskModels';
import { OrganizerKind } from './OrganizerModels';

export type JsonRow = Record<string, Object>;

interface OrganizerRowJson {
  kind: string;
  id: string;
  data: Object;
  updatedAt?: number;
}

export function stableJson(value: Object | null | undefined): string {
  if (value === undefined) { return ''; }
  if (value === null || typeof value !== 'object') { return JSON.stringify(value); }
  if (Array.isArray(value)) { return '[' + (value as Object[]).map((v: Object) => stableJson(v)).join(',') + ']'; }
  const row = value as JsonRow;
  return '{' + Object.keys(row).sort().map((k: string) => `${JSON.stringify(k)}:${stableJson(row[k])}`).join(',') + '}';
}

export function taskContent(task: Task): string {
  return stableJson([task.title, task.note, task.projectId, task.categoryId, task.tagIds, task.scheduleDate, task.scheduleTime,
    task.endDate, task.endTime, task.deadlineDate, task.url, task.priority, task.completed, task.completedAt, task.pinned,
    task.parentId, normalizedJson(task.checklistJson), normalizedJson(task.remindersJson), normalizedJson(task.repeatJson),
    task.kanbanStatus, task.sortOrder, task.deleted, task.deletedAt, task.purgedAt]);
}

function normalizedJson(raw: string): string {
  if (!raw || raw === '[]' || raw === '{}') { return ''; }
  try { return stableJson(JSON.parse(raw) as Object); } catch (_) { return raw; }
}

function rows(data: JsonRow, field: string): JsonRow[] {
  const value = data[field];
  if (value === undefined) { return []; }
  if (!Array.isArray(value)) { throw new Error('远端备份的集合格式有误'); }
  return value as JsonRow[];
}

function copyFields(target: JsonRow, source: JsonRow, names: string[]): void {
  for (const key of names) { if (source[key] !== undefined) { target[key] = source[key]; } }
}

const TASK_FIELDS: string[] = ['title', 'note', 'projectId', 'categoryId', 'tagIdsJson', 'dueDate', 'dueTime', 'endDate',
  'endTime', 'deadlineDate', 'timezone', 'allDay', 'url', 'priority', 'completed', 'completedAt', 'pinned', 'parentId', 'checklistItemsJson',
  'reminderTimesJson', 'repeatJson', 'kanbanStatus', 'sortOrder', 'deleted', 'deletedAt', 'purgedAt', 'updatedAt'];

function identity(row: JsonRow, collection: string): string {
  if (collection === 'organizer') { return JSON.stringify([row['kind'], row['id']]); }
  return collection === 'kanbanStatuses' ? JSON.stringify([row['projectId'], row['id']]) : String(row['id']);
}

function mergeRows(local: JsonRow[], remote: JsonRow[], collection: string, pushTasks: Set<string>): JsonRow[] {
  const result = remote.slice();
  const index = new Map<string, JsonRow>();
  for (const r of result) { index.set(identity(r, collection), r); }
  for (const l of local) {
    const id = identity(l, collection);
    const r = index.get(id);
    if (!r) { result.push(l); index.set(id, l); continue; }
    if (collection === 'tasks') {
      if (pushTasks.has(id)) { copyFields(r, l, TASK_FIELDS); }
    } else if (collection === 'projects') {
      r['tags'] = mergeRows(rows(l, 'tags'), rows(r, 'tags'), 'tags', pushTasks);
      if (Number(l['modifiedAt']) > Number(r['modifiedAt'] ?? 0)) { copyFields(r, l, ['name', 'archived', 'modifiedAt', 'sort', 'folderId', 'color']); }
    } else if (collection === 'projectFolders') {
      if (Number(l['updatedAt']) > Number(r['updatedAt'] ?? 0)) {
        copyFields(r, l, ['name', 'icon', 'parentId', 'sort', 'collapsed', 'updatedAt']);
      }
    } else if (collection === 'organizer') {
      if (Number(l['updatedAt'] ?? 0) > Number(r['updatedAt'] ?? 0)) { copyFields(r, l, ['data', 'updatedAt']); }
    } else if (collection === 'categories' || collection === 'taskFilters') {
      if (Number(l['updatedAt']) > Number(r['updatedAt'] ?? 0) && !r['deletedAt']) {
        copyFields(r, l, collection === 'categories' ? ['name', 'color', 'icon', 'updatedAt'] : ['name', 'criteria', 'deleted', 'updatedAt', 'version']);
      }
    }
  }
  return result;
}

function filterTagTombstones(output: JsonRow): void {
  const deleted = new Set<string>();
  for (const row of rows(output, 'organizer')) {
    if (row['kind'] !== OrganizerKind.tag) { continue; }
    const data = row['data'] as JsonRow;
    if (data !== undefined && data['deleted'] === true) { deleted.add(String(row['id'])); }
  }
  if (deleted.size === 0) { return; }
  output['tags'] = rows(output, 'tags').filter((tag: JsonRow) => !deleted.has(String(tag['id']))) as Object;
}

function rebuildOrganizer(output: JsonRow): void {
  const byKey = new Map<string, OrganizerRowJson>();
  for (const row of rows(output, 'organizer')) {
    const kind = typeof row['kind'] === 'string' ? row['kind'] as string : '';
    if (kind.length > 0 && typeof row['id'] === 'string' && row['data'] !== undefined) {
      const id = row['id'] as string;
      const item: OrganizerRowJson = { kind: kind, id: id, data: row['data'], updatedAt: typeof row['updatedAt'] === 'number' ? row['updatedAt'] as number : 0 };
      byKey.set(kind + '\n' + id, item);
    }
  }
  const groups: Array<Array<string>> = [
    ['dayPlans', OrganizerKind.dayPlan],
    ['listTemplates', OrganizerKind.listTemplate],
    ['boardColumns', OrganizerKind.boardColumns]
  ];
  for (const group of groups) {
    for (const row of rows(output, group[0])) {
      if (typeof row['id'] === 'string' && row['data'] !== undefined) {
        const id = row['id'] as string;
        const key = group[1] + '\n' + id;
        const item: OrganizerRowJson = { kind: group[1], id: id, data: row['data'] };
        byKey.set(key, item);
      }
    }
  }
  output['organizer'] = Array.from(byKey.values()) as Object;
}

export class RemoteBackupPlan {
  text: string = '';
  updatedLocal: Task[] = [];
  writeRemote: boolean = false;
}

export function planRemoteBackup(local: BackupSnapshot, remoteText: string): RemoteBackupPlan {
  const plan = new RemoteBackupPlan();
  const localText = encodeTaskBackup(local);
  if (!remoteText) { plan.text = localText; plan.writeRemote = true; return plan; }
  const remote = decodeTaskBackup(remoteText);
  const localById = new Map<string, Task>();
  for (const item of local.tasks) { localById.set(item.id, item); }
  const toPush = new Set<string>();
  for (const item of remote.tasks) {
    const fromDevice = localById.get(item.id);
    if (!fromDevice) { continue; }
    if (fromDevice.updatedAt < item.updatedAt) { plan.updatedLocal.push(item); }
    else if (fromDevice.updatedAt > item.updatedAt) { toPush.add(item.id); }
    else if (taskContent(fromDevice) !== taskContent(item)) { throw new Error(`任务“${item.title}”两端更新时间相同，内容有冲突`); }
  }
  const localDoc = JSON.parse(localText) as JsonRow;
  const output = JSON.parse(remoteText) as JsonRow;
  const old = stableJson(output);
  for (const key of ['tasks', 'projects', 'categories', 'tags', 'taskFilters', 'projectFolders', 'dayPlans', 'listTemplates', 'boardColumns', 'kanbanStatuses', 'organizer']) {
    const ours = rows(localDoc, key);
    if (ours.length > 0) { output[key] = mergeRows(ours, rows(output, key), key, toPush); }
  }
  rebuildOrganizer(output);
  filterTagTombstones(output);
  plan.writeRemote = old !== stableJson(output);
  if (plan.writeRemote) { output['exportedAt'] = localDoc['exportedAt']; }
  plan.text = JSON.stringify(output);
  return plan;
}

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { BackupLimits, decodeTaskBackup } from './TaskBackup';
import { JsonRow, stableJson, taskContent } from './RemoteBackupMerge';
import { remoteBytes, remoteEndpoint, remoteRequest, remoteScope, sha256 } from './RemoteStoreTransport';
import { Task } from './TaskModels';
import { cloneTask } from './TaskLogic';
import { TaskRepository } from './TaskRepository';

const ROOT: string = '/data/storage/petal/siyuan-plugin-task-note-management/';
function object(value: Object): JsonRow {
  if (!value || typeof value !== 'object' || Array.isArray(value)) { throw new Error('思源文件格式异常'); }
  return value as JsonRow;
}
function text(row: JsonRow, key: string, fallback: string = ''): string { return typeof row[key] === 'string' ? String(row[key]) : fallback; }
function safeId(id: string): boolean { return !!id && id.length <= 256 && !id.startsWith('_') && id !== 'constructor' && id !== 'prototype'; }

async function readFile(base: string, token: string, name: string): Promise<string> {
  const response = await remoteRequest(`${base}/api/file/getFile`, http.RequestMethod.POST,
    { 'Content-Type': 'application/json', 'Authorization': `Token ${token}` }, JSON.stringify({ path: ROOT + name }));
  if (response.status === 202 || response.status === 404) {
    if (Number((JSON.parse(response.body) as JsonRow)['code']) === 404) { return ''; }
  }
  if (response.status !== 200 || !response.body.trim()) { throw new Error(`读取思源 ${name} 失败（HTTP ${response.status}）`); }
  const doc = JSON.parse(response.body) as JsonRow;
  if (doc && doc['code'] !== undefined && doc['msg'] !== undefined && doc['data'] !== undefined) { throw new Error('思源内核拒绝读取该文件'); }
  return response.body;
}
async function putFile(base: string, token: string, name: string, content: string): Promise<void> {
  if (remoteBytes(content).length > BackupLimits.maxBytes) { throw new Error('思源文件超出大小限制'); }
  const boundary = `Qinghui${util.generateRandomUUID(false)}`;
  const fields = ['path', 'isDir', 'modTime'];
  const values = [ROOT + name, 'false', `${Date.now()}`];
  let form = '';
  fields.forEach((key: string, i: number) => { form += `--${boundary}\r\nContent-Disposition: form-data; name="${key}"\r\n\r\n${values[i]}\r\n`; });
  form += `--${boundary}\r\nContent-Disposition: form-data; name="file"; filename="${name}"\r\nContent-Type: application/json\r\n\r\n${content}\r\n--${boundary}--\r\n`;
  const response = await remoteRequest(`${base}/api/file/putFile`, http.RequestMethod.POST,
    { 'Content-Type': `multipart/form-data; boundary=${boundary}`, 'Authorization': `Token ${token}` }, form);
  if (response.status !== 200 || Number((JSON.parse(response.body) as JsonRow)['code']) !== 0) { throw new Error(`写入思源 ${name} 失败`); }
}

export function fromSiyuanTask(id: string, row: JsonRow): Task {
  if (!safeId(id) || (text(row, 'id') && text(row, 'id') !== id)) { throw new Error('思源任务标识无效'); }
  const task = new Task(id, text(row, 'title').trim() || '未命名任务', text(row, 'note'), text(row, 'projectId') || 'inbox',
    text(row, 'categoryId') || 'life', text(row, 'date'), text(row, 'time'), text(row, 'priority') || 'none');
  task.endDate = text(row, 'endDate'); task.endTime = text(row, 'endTime'); task.deadlineDate = text(row, 'deadlineDate');
  task.url = text(row, 'url'); task.parentId = text(row, 'parentId'); task.kanbanStatus = text(row, 'kanbanStatus');
  task.pinned = row['pinned'] === true; task.completed = row['completed'] === true;
  const at = row['completedTime'];
  task.completedAt = task.completed ? (typeof at === 'number' ? at : Date.parse(text(row, 'completedTime')) || 0) : 0;
  task.sortOrder = Number(row['sort']) || 0;
  task.tagIds = Array.isArray(row['tagIds']) ? (row['tagIds'] as Object[]).filter((id: Object) => typeof id === 'string').map((id: Object) => String(id)) : [];
  task.checklistJson = Array.isArray(row['checklistItems']) ? JSON.stringify(row['checklistItems']) : '';
  task.remindersJson = Array.isArray(row['reminderTimes']) ? JSON.stringify(row['reminderTimes']) : '';
  task.repeatJson = row['repeat'] && typeof row['repeat'] === 'object' ? JSON.stringify(row['repeat']) : '';
  const created = Date.parse(text(row, 'createdAt'));
  task.createdAt = Number.isFinite(created) && created > 0 ? created : 0;
  task.updatedAt = Date.now();
  return task;
}

export function toSiyuanTask(task: Task, original: JsonRow): JsonRow {
  const row = JSON.parse(JSON.stringify(original)) as JsonRow;
  row['id'] = task.id; row['title'] = task.title; row['date'] = task.scheduleDate; row['completed'] = task.completed;
  row['priority'] = task.priority; row['categoryId'] = task.categoryId; row['projectId'] = task.projectId; row['sort'] = task.sortOrder;
  if (!row['createdAt'] && task.createdAt > 0) { row['createdAt'] = new Date(task.createdAt).toISOString(); }
  const optional: JsonRow = {};
  optional['note'] = task.note;
  optional['time'] = task.scheduleTime;
  optional['endDate'] = task.endDate;
  optional['endTime'] = task.endTime;
  optional['deadlineDate'] = task.deadlineDate;
  optional['url'] = task.url;
  optional['parentId'] = task.parentId;
  optional['kanbanStatus'] = task.kanbanStatus;
  optional['pinned'] = task.pinned;
  optional['completedTime'] = task.completed && task.completedAt ? new Date(task.completedAt).toISOString() : '';
  optional['tagIds'] = task.tagIds;
  optional['checklistItems'] = JSON.parse(task.checklistJson || '[]') as Object;
  optional['reminderTimes'] = JSON.parse(task.remindersJson || '[]') as Object;
  optional['repeat'] = JSON.parse(task.repeatJson || 'null') as Object;
  const output: JsonRow = {};
  for (const key of Object.keys(row)) { if (!Object.keys(optional).includes(key)) { output[key] = row[key]; } }
  for (const key of Object.keys(optional)) {
    const value = optional[key];
    if (value && (!Array.isArray(value) || value.length > 0)) { output[key] = value; }
  }
  return output;
}

export async function exchangeSiyuan(context: common.Context, address: string, token: string, checkOnly: boolean): Promise<string> {
  const base = remoteEndpoint(address).href.replace(/\/+$/, '');
  const repository = TaskRepository.shared();
  const generation = repository.accountGeneration;
  const files = await Promise.all([readFile(base, token, 'reminder.json'), readFile(base, token, 'project.json'), readFile(base, token, 'categories.json')]);
  const remote = object(JSON.parse(files[0] || '{}') as Object);
  const projects = object(JSON.parse(files[1] || '{}') as Object);
  const cats = JSON.parse(files[2] || '[]') as Object;
  if (!Array.isArray(cats)) { throw new Error('思源分类文件格式异常'); }
  const keys = Object.keys(remote).filter(safeId);
  const projectRows: JsonRow[] = [];
  for (const id of Object.keys(projects).filter(safeId)) {
    const row = object(projects[id]); if (row['isSubscription'] === true) { continue; }
    const project: JsonRow = {};
    project['id'] = id;
    project['name'] = text(row, 'title') || text(row, 'name') || id;
    project['color'] = text(row, 'color');
    project['tags'] = row['tags'] || [];
    project['archived'] = row['archived'] === true || row['status'] === 'archived';
    projectRows.push(project);
  }
  const categoryRows = (cats as JsonRow[]).filter((row: JsonRow) => safeId(text(row, 'id')));
  const payload = decodeTaskBackup(JSON.stringify({ format: 'qinghui.tasks.backup', version: 1, tasks: [], projects: projectRows, categories: categoryRows }));
  if (keys.length > BackupLimits.maxTasks) { throw new Error('思源任务数量超出支持范围'); }
  if (checkOnly) { return `连接成功，${keys.length} 条任务、${projectRows.length} 个清单`; }
  const scope = await remoteScope();
  const state = await preferences.getPreferences(context, `qh_siyuan_${await sha256(JSON.stringify([scope, base]))}`);
  const baseline = await state.getAll();
  if (!files[0] && Object.keys(baseline).length > 0) { throw new Error('已同步的 reminder.json 已移除，请先在思源端恢复或核对'); }
  const snapshot = await repository.backupSnapshot();
  const local = snapshot.tasks;
  const byId = new Map<string, Task>();
  for (const t of local) { byId.set(t.id, t); }
  const ids = Array.from(new Set<string>(keys.concat(local.map((t: Task) => t.id))));
  const toUpdate: Task[] = [];
  const removedIds = new Set<string>();
  const next = new Map<string, string>();
  let pushed = 0;
  let pulled = 0;
  for (const id of ids) {
    if (!safeId(id)) { continue; }
    const t = byId.get(id);
    const r = remote[id] ? fromSiyuanTask(id, object(remote[id])) : undefined;
    const localDigest = t && !t.deleted ? await sha256(taskContent(t)) : '';
    const remoteDigest = r ? await sha256(taskContent(r)) : '';
    const key = `v_${await sha256(id)}`;
    const prev = String((baseline as Record<string, Object>)[key] ?? '');
    if (localDigest === remoteDigest) { next.set(key, localDigest); continue; }
    if (localDigest === prev && (!t?.deleted || !!prev)) {
      if (r && !t) { payload.tasks.push(r); }
      else if (r && t) { toUpdate.push(r); }
      else if (t) { const removed = cloneTask(t); removed.deleted = true; removed.deletedAt = Date.now(); removed.updatedAt = removed.deletedAt; toUpdate.push(removed); }
      next.set(key, remoteDigest); pulled++;
    } else if (remoteDigest === prev && t) {
      if (t.deleted) { removedIds.add(id); } else { remote[id] = toSiyuanTask(t, remote[id] ? object(remote[id]) : {}); }
      next.set(key, localDigest); pushed++;
    } else { throw new Error(`任务“${t?.title || r?.title || id}”两端均有改动，请核对后同步`); }
  }
  if (repository.accountGeneration !== generation) { throw new Error('账号已切换，请重新打开'); }
  // Add metadata referenced by local tasks, retaining subscription and plugin-only fields verbatim.
  const originalProjects = stableJson(projects);
  for (const project of snapshot.projects) {
    if (!safeId(project.id)) { continue; }
    if (!projects[project.id]) {
      const newProject: JsonRow = {};
      newProject['color'] = project.color;
      newProject['title'] = project.name; newProject['archived'] = project.archived; newProject['tags'] = [];
      projects[project.id] = newProject;
    }
    const entry = object(projects[project.id]);
    if (entry['isSubscription'] === true) { continue; }
    const tags = entry['tags'];
    if (tags !== undefined && !Array.isArray(tags)) { throw new Error('思源清单标签格式异常'); }
    const updated = (tags || []) as JsonRow[];
    const known = new Set<string>(updated.map((tag: JsonRow) => text(tag, 'id')));
    for (const tag of snapshot.tags.filter((t) => t.projectId === project.id && !known.has(t.id))) {
      const added: JsonRow = {};
      added['id'] = tag.id; added['name'] = tag.name; added['color'] = tag.color;
      updated.push(added);
    }
    if (updated.length) { entry['tags'] = updated; }
  }
  const originalCats = stableJson(cats);
  const allCats = cats as JsonRow[];
  for (const category of snapshot.categories) {
    if (!allCats.some((c: JsonRow) => c['id'] === category.id)) {
      const added: JsonRow = {};
      added['id'] = category.id; added['name'] = category.name; added['color'] = category.color;
      added['icon'] = category.icon; added['updatedAt'] = category.updatedAt;
      allCats.push(added);
    }
  }
  if (originalProjects !== stableJson(projects)) {
    if (await readFile(base, token, 'project.json') !== files[1]) { throw new Error('思源清单已有新版本，请重试'); }
    await putFile(base, token, 'project.json', JSON.stringify(projects));
  }
  if (originalCats !== stableJson(cats)) {
    if (await readFile(base, token, 'categories.json') !== files[2]) { throw new Error('思源分类已有新版本，请重试'); }
    await putFile(base, token, 'categories.json', JSON.stringify(cats));
  }
  if (pushed > 0) {
    const latest = await readFile(base, token, 'reminder.json');
    if (latest !== files[0]) { throw new Error('思源刚有另一笔修改，请重新同步'); }
    const outgoing: JsonRow = {};
    for (const id of Object.keys(remote)) { if (!removedIds.has(id)) { outgoing[id] = remote[id]; } }
    await putFile(base, token, 'reminder.json', JSON.stringify(outgoing));
  }
  await repository.mergeBackup(payload, toUpdate, local, generation);
  for (const entry of next) {
    if (entry[1]) { await state.put(entry[0], entry[1]); } else { await state.delete(entry[0]); }
  }
  await state.flush();
  return `同步完成，读取更新 ${pulled} 条，写入更新 ${pushed} 条`;
}

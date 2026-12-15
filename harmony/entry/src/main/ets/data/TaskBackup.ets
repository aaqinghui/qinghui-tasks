// Backup format v1 shared with Android: one JSON document holding tasks, lists, folders, tags,
// filters and organizer data. decodeTaskBackup is the only trust boundary for imported files; it
// enforces size/count/ID limits and decodes defensively before TaskRepository writes anything.
// Restore merges by ID inside one transaction and requeues imported rows for sync. The format and
// field names must stay identical to app/src/main/java/com/qinghui/tasks/data/TaskBackup.kt.
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { canonicalBoardColumn } from './TaskBoardLogic';
import { BoardColumn, BoardColumnsData, OrganizerBackupEntry, OrganizerKind, validOrganizerData } from './OrganizerModels';
import { isValidIsoDate } from './RepeatProjection';
import { cloneTask } from './TaskLogic';
import {
  decodeFilterCriteria,
  isValidFilterName,
  normalizeFilterName,
  SavedTaskFilter,
  sanitizeFilterCriteria,
  TaskFilterCriteria
} from './TaskFilterLogic';
import {
  Task,
  TaskCategory,
  normalizeTaskSortOrder,
  ProjectFolder,
  TaskPriority,
  TaskProject,
  TaskTag
} from './TaskModels';

const BACKUP_FORMAT: string = 'qinghui.tasks.backup';
const BACKUP_VERSION: number = 1;
const DEFAULT_PROJECT_ID: string = 'inbox';
const DEFAULT_CATEGORY_ID: string = 'life';
const DEFAULT_CATEGORY_COLOR: string = '#27AE60';
const DEFAULT_TAG_COLOR: string = '#5479D4';
const MAX_TASKS: number = 100000;
const MAX_COLLECTION_ITEMS: number = 1000;
const MAX_TAGS: number = 10000;

export class BackupLimits {
  static readonly maxBytes: number = 25 * 1024 * 1024;
  static readonly maxTasks: number = MAX_TASKS;
  static readonly maxCollectionItems: number = MAX_COLLECTION_ITEMS;
  static readonly maxTags: number = MAX_TAGS;
}

export class BackupProject {
  color: string;
  id: string;
  name: string;
  archived: boolean;
  updatedAt: number;
  sort: number;
  folderId: string;

  constructor(
    id: string,
    name: string,
    archived: boolean = false,
    updatedAt: number = 0,
    color: string = '',
    sort: number = 0,
    folderId: string = ''
  ) {
    this.color = color;
    this.id = id;
    this.name = name;
    this.archived = archived;
    this.updatedAt = updatedAt;
    this.sort = sort;
    this.folderId = folderId;
  }
}

export class BackupSnapshot {
  tasks: Task[];
  categories: TaskCategory[];
  projects: TaskProject[];
  tags: TaskTag[];
  taskFilters: SavedTaskFilter[];
  dayPlans: OrganizerBackupEntry[];
  listTemplates: OrganizerBackupEntry[];
  boardColumns: OrganizerBackupEntry[];
  projectFolders: ProjectFolder[];
  tagTombstones: OrganizerBackupEntry[];

  constructor(
    tasks: Task[],
    categories: TaskCategory[],
    projects: TaskProject[],
    tags: TaskTag[],
    taskFilters: SavedTaskFilter[],
    dayPlans: OrganizerBackupEntry[] = [],
    listTemplates: OrganizerBackupEntry[] = [],
    boardColumns: OrganizerBackupEntry[] = [],
    projectFolders: ProjectFolder[] = [],
    tagTombstones: OrganizerBackupEntry[] = []
  ) {
    this.tasks = tasks;
    this.categories = categories;
    this.projects = projects;
    this.tags = tags;
    this.taskFilters = taskFilters;
    this.dayPlans = dayPlans;
    this.listTemplates = listTemplates;
    this.boardColumns = boardColumns;
    this.projectFolders = projectFolders;
    this.tagTombstones = tagTombstones;
  }
}

export class BackupPayload {
  exportedAt: string;
  tasks: Task[];
  categories: TaskCategory[];
  projects: BackupProject[];
  tags: TaskTag[];
  taskFilters: SavedTaskFilter[];
  dayPlans: OrganizerBackupEntry[];
  listTemplates: OrganizerBackupEntry[];
  boardColumns: OrganizerBackupEntry[];
  projectFolders: BackupFolderJson[];
  tagTombstones: OrganizerBackupEntry[];

  constructor(
    exportedAt: string,
    tasks: Task[],
    categories: TaskCategory[],
    projects: BackupProject[],
    tags: TaskTag[],
    taskFilters: SavedTaskFilter[],
    dayPlans: OrganizerBackupEntry[] = [],
    listTemplates: OrganizerBackupEntry[] = [],
    boardColumns: OrganizerBackupEntry[] = [],
    projectFolders: BackupFolderJson[] = [],
    tagTombstones: OrganizerBackupEntry[] = []
  ) {
    this.exportedAt = exportedAt;
    this.tasks = tasks;
    this.categories = categories;
    this.projects = projects;
    this.tags = tags;
    this.taskFilters = taskFilters;
    this.dayPlans = dayPlans;
    this.listTemplates = listTemplates;
    this.boardColumns = boardColumns;
    this.projectFolders = projectFolders;
    this.tagTombstones = tagTombstones;
  }

  counts(): string {
    return `任务 ${this.tasks.length} 条、分类 ${this.categories.length} 个、` +
      `清单 ${this.projects.length} 个、标签 ${this.tags.length} 个、` +
      `筛选器 ${this.taskFilters.length} 个`;
  }
}

export class BackupMergePlan {
  tasks: Task[];
  categories: TaskCategory[];
  projects: BackupProject[];
  tags: TaskTag[];
  taskFilters: SavedTaskFilter[];
  projectFolders: BackupFolderJson[];
  skippedTasks: number;
  skippedCategories: number;
  skippedProjects: number;
  skippedTags: number;
  skippedFilters: number;
  skippedFolders: number;

  constructor() {
    this.tasks = [];
    this.categories = [];
    this.projects = [];
    this.tags = [];
    this.taskFilters = [];
    this.projectFolders = [];
    this.skippedTasks = 0;
    this.skippedCategories = 0;
    this.skippedProjects = 0;
    this.skippedTags = 0;
    this.skippedFilters = 0;
    this.skippedFolders = 0;
  }

  description(): string {
    return `已补入 ${this.tasks.length} 条任务、${this.categories.length} 个分类、` +
      `${this.projects.length} 个清单、${this.tags.length} 个标签和 ` +
      `${this.taskFilters.length} 个筛选器；跳过已有 ID：任务 ${this.skippedTasks}、` +
      `分类 ${this.skippedCategories}、清单 ${this.skippedProjects}、` +
      `标签 ${this.skippedTags}、筛选器 ${this.skippedFilters}。`;
  }
}

class BackupTagJson {
  id: string;
  name: string;
  color: string;
  projectId: string;

  constructor(tag: TaskTag) {
    this.id = tag.id;
    this.name = tag.name;
    this.color = tag.color || DEFAULT_TAG_COLOR;
    this.projectId = tag.projectId;
  }
}

class BackupProjectJson {
  id: string;
  name: string;
  color: string;
  sort: number;
  folderId: string;
  tags: BackupTagJson[];
  modifiedAt: number;
  archived: boolean;

  constructor(project: TaskProject, tags: BackupTagJson[]) {
    this.id = project.id;
    this.name = project.name;
    this.color = project.color;
    this.sort = normalizeTaskSortOrder(project.sort);
    this.folderId = project.folderId;
    this.tags = tags;
    this.modifiedAt = project.updatedAt;
    this.archived = project.archived;
  }
}

export class BackupFolderJson {
  id: string;
  name: string;
  icon: string;
  parentId: string;
  sort: number;
  collapsed: boolean;
  updatedAt: number;

  constructor(folder: ProjectFolder) {
    this.id = folder.id;
    this.name = folder.name;
    this.icon = folder.icon;
    this.parentId = folder.parentId;
    this.sort = normalizeTaskSortOrder(folder.sort);
    this.collapsed = folder.collapsed;
    this.updatedAt = folder.updatedAt;
  }
}

class BackupCategoryJson {
  id: string;
  name: string;
  color: string;
  icon: string;
  updatedAt: number;
  deletedAt: number | null;

  constructor(category: TaskCategory) {
    this.id = category.id;
    this.name = category.name;
    this.color = category.color;
    this.icon = category.icon;
    this.updatedAt = category.updatedAt;
    this.deletedAt = null;
  }
}

class BackupTaskJson {
  id: string;
  title: string;
  note: string;
  checklistItemsJson: string;
  tagIdsJson: string;
  dueDate: string;
  dueTime: string;
  endDate: string;
  endTime: string;
  timezone: string;
  allDay: boolean;
  deadlineDate: string | null;
  url: string;
  reminderTimesJson: string;
  repeatJson: string;
  priority: string;
  kanbanStatus: string;
  sortOrder: number;
  categoryId: string;
  projectId: string;
  parentId: string;
  completed: boolean;
  completedAt: number | null;
  pinned: boolean;
  createdAt: string;
  updatedAt: number;
  dirty: boolean;
  deleted: boolean;
  deletedAt: number | null;
  purgedAt: number | null;
  conflictRemoteJson: string;
  conflictRemoteDeleted: boolean;
  remoteJson: string;
  baselineJson: string;
  serverVersion: number;
  serverRevision: number;
  httpRemoteJson: string;
  httpConflictRemoteJson: string;
  httpConflictRemoteDeleted: boolean;
  version: number;

  constructor(task: Task) {
    this.id = task.id;
    this.title = task.title;
    this.note = task.note;
    this.checklistItemsJson = task.checklistJson;
    this.tagIdsJson = JSON.stringify(task.tagIds);
    this.dueDate = task.scheduleDate;
    this.dueTime = task.scheduleTime;
    this.endDate = task.endDate;
    this.endTime = task.endTime;
    this.timezone = task.timezone;
    this.allDay = task.allDay;
    this.deadlineDate = task.deadlineDate.length > 0 ? task.deadlineDate : null;
    this.url = task.url;
    this.reminderTimesJson = task.remindersJson;
    this.repeatJson = task.repeatJson;
    this.priority = task.priority;
    this.kanbanStatus = task.kanbanStatus;
    this.sortOrder = normalizeTaskSortOrder(task.sortOrder);
    this.categoryId = task.categoryId;
    this.projectId = task.projectId;
    this.parentId = task.parentId;
    this.completed = task.completed;
    this.completedAt = task.completedAt > 0 ? task.completedAt : null;
    this.pinned = task.pinned;
    // Android backup v1 requires a nonblank ISO timestamp; epoch zero denotes unknown creation.
    this.createdAt = new Date(task.createdAt).toISOString();
    this.updatedAt = task.updatedAt;
    this.dirty = task.dirty;
    this.deleted = task.deleted;
    this.deletedAt = task.deletedAt > 0 ? task.deletedAt : null;
    this.purgedAt = task.purgedAt > 0 ? task.purgedAt : null;
    this.conflictRemoteJson = '';
    this.conflictRemoteDeleted = false;
    this.remoteJson = '';
    this.baselineJson = '';
    this.serverVersion = task.serverVersion;
    this.serverRevision = task.serverRevision;
    this.httpRemoteJson = '';
    this.httpConflictRemoteJson = '';
    this.httpConflictRemoteDeleted = false;
    this.version = task.version;
  }
}

class BackupFilterJson {
  id: string;
  name: string;
  criteria: TaskFilterCriteria;
  updatedAt: number;
  version: number;
  deleted: boolean;

  constructor(filter: SavedTaskFilter) {
    this.id = filter.id;
    this.name = filter.name;
    this.criteria = androidFilterCriteria(filter.criteria);
    this.updatedAt = filter.updatedAt;
    this.version = filter.version;
    this.deleted = filter.deleted;
  }
}

class BackupBoardColumn {
  projectId: string;
  id: string;
  name: string;
  color: string;
  icon: string;
  sort: number;
  isFixed: boolean;

  constructor(projectId: string, column: BoardColumn) {
    this.projectId = projectId;
    this.id = column.id;
    this.name = column.name;
    this.color = column.color;
    this.icon = column.icon;
    this.sort = column.sort;
    this.isFixed = column.isFixed;
  }
}

class BackupRootJson {
  format: string;
  version: number;
  exportedAt: string;
  tasks: BackupTaskJson[];
  categories: BackupCategoryJson[];
  projects: BackupProjectJson[];
  tags: BackupTagJson[];
  kanbanStatuses: Object[];
  projectFolders: BackupFolderJson[];
  taskFilters: BackupFilterJson[];
  dayPlans: OrganizerBackupEntry[];
  listTemplates: OrganizerBackupEntry[];
  boardColumns: OrganizerBackupEntry[];
  organizer: BackupOrganizerJson[];

  constructor(snapshot: BackupSnapshot, exportedAt: string) {
    const tagJson = snapshot.tags.map((tag: TaskTag) => new BackupTagJson(tag));
    this.format = BACKUP_FORMAT;
    this.version = BACKUP_VERSION;
    this.exportedAt = exportedAt;
    this.tasks = snapshot.tasks.map((task: Task) => new BackupTaskJson(task));
    this.categories = snapshot.categories.map(
      (category: TaskCategory) => new BackupCategoryJson(category)
    );
    this.projects = snapshot.projects.map((project: TaskProject) =>
      new BackupProjectJson(
        project,
        tagJson.filter((tag: BackupTagJson) => tag.projectId === project.id)
      ));
    this.tags = tagJson;
    this.kanbanStatuses = [];
    for (const entry of snapshot.boardColumns) {
      for (const column of (entry.data as BoardColumnsData).columns) {
        this.kanbanStatuses.push(new BackupBoardColumn(entry.id, column));
      }
    }
    this.boardColumns = snapshot.boardColumns;
    this.projectFolders = snapshot.projectFolders.map(
      (folder: ProjectFolder) => new BackupFolderJson(folder)
    );
    this.dayPlans = snapshot.dayPlans;
    this.listTemplates = snapshot.listTemplates;
    this.organizer = [];
    for (const entry of snapshot.dayPlans) {
      this.organizer.push(new BackupOrganizerJson(OrganizerKind.dayPlan, entry.id, entry.data, entry.updatedAt ?? 0));
    }
    for (const entry of snapshot.listTemplates) {
      this.organizer.push(new BackupOrganizerJson(OrganizerKind.listTemplate, entry.id, entry.data, entry.updatedAt ?? 0));
    }
    for (const entry of snapshot.boardColumns) {
      this.organizer.push(new BackupOrganizerJson(OrganizerKind.boardColumns, entry.id, entry.data, entry.updatedAt ?? 0));
    }
    for (const entry of snapshot.tagTombstones) {
      this.organizer.push(new BackupOrganizerJson(OrganizerKind.tag, entry.id, entry.data, entry.updatedAt ?? 0));
    }
    this.taskFilters = snapshot.taskFilters.map(
      (filter: SavedTaskFilter) => new BackupFilterJson(filter)
    );
  }
}

class BackupOrganizerJson {
  kind: string;
  id: string;
  data: Object;
  updatedAt: number;

  constructor(kind: string, id: string, data: Object, updatedAt: number = 0) {
    this.kind = kind;
    this.id = id;
    this.data = data;
    this.updatedAt = updatedAt;
  }
}

function androidFilterCriteria(criteria: TaskFilterCriteria): TaskFilterCriteria {
  return new TaskFilterCriteria(
    QhControlPolicy.normalizeFilterSelection(criteria.projectId),
    QhControlPolicy.normalizeFilterSelection(criteria.categoryId),
    QhControlPolicy.normalizeFilterSelection(criteria.tagId),
    QhControlPolicy.normalizeFilterSelection(criteria.priority),
    criteria.dateScope,
    criteria.includeCompleted
  );
}
function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

export function backupFileName(now: Date = new Date()): string {
  return `清辉清单备份-${now.getFullYear()}${pad2(now.getMonth() + 1)}` +
    `${pad2(now.getDate())}-${pad2(now.getHours())}${pad2(now.getMinutes())}.json`;
}

export function encodeTaskBackup(
  snapshot: BackupSnapshot,
  exportedAt: string = new Date().toISOString()
): string {
  if (snapshot.tasks.length > MAX_TASKS || snapshot.tags.length > MAX_TAGS) {
    throw new Error('任务或标签数量超出备份支持范围');
  }
  if (snapshot.categories.length > MAX_COLLECTION_ITEMS || snapshot.projects.length > MAX_COLLECTION_ITEMS ||
    snapshot.taskFilters.length > MAX_COLLECTION_ITEMS || snapshot.projectFolders.length > MAX_COLLECTION_ITEMS ||
    snapshot.dayPlans.length > MAX_COLLECTION_ITEMS || snapshot.listTemplates.length > MAX_COLLECTION_ITEMS ||
    snapshot.boardColumns.length > MAX_COLLECTION_ITEMS) {
    throw new Error('备份元数据数量超出支持范围');
  }
  const root = new BackupRootJson(snapshot, exportedAt);
  if (root.organizer.length > MAX_COLLECTION_ITEMS * 3) {
    throw new Error('备份组织数据数量超出支持范围');
  }
  // File and S3 writers check the actual UTF-8 byte count before writing.
  return JSON.stringify(root, null, 2);
}

function asObject(value: Object, message: string): Record<string, Object> {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) {
    throw new Error(message);
  }
  return value as Record<string, Object>;
}

function requiredArray(
  root: Record<string, Object>,
  key: string,
  message: string
): Object[] {
  const value = root[key];
  if (!Array.isArray(value)) {
    throw new Error(message);
  }
  return value as Object[];
}

function optionalArray(
  root: Record<string, Object>,
  key: string,
  message: string
): Object[] {
  const value = root[key];
  if (value === undefined || value === null) {
    return [];
  }
  if (!Array.isArray(value)) {
    throw new Error(message);
  }
  return value as Object[];
}

function stringValue(
  root: Record<string, Object>,
  key: string,
  fallback: string,
  label: string
): string {
  const value = root[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value !== 'string') {
    throw new Error(`${label}的 ${key} 字段类型错误`);
  }
  return value as string;
}

function requiredString(
  root: Record<string, Object>,
  key: string,
  label: string
): string {
  const value = stringValue(root, key, '', label).trim();
  if (value.length === 0) {
    throw new Error(`${label}缺少 ${key}`);
  }
  return value;
}

function booleanValue(
  root: Record<string, Object>,
  key: string,
  fallback: boolean,
  label: string
): boolean {
  const value = root[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value !== 'boolean') {
    throw new Error(`${label}的 ${key} 字段类型错误`);
  }
  return value as boolean;
}

function numberValue(
  root: Record<string, Object>,
  key: string,
  fallback: number,
  label: string
): number {
  const value = root[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value !== 'number' || !Number.isFinite(value as number)) {
    throw new Error(`${label}的 ${key} 字段类型错误`);
  }
  return value as number;
}

function parseStringArray(raw: string): string[] {
  if (raw.trim().length === 0) {
    return [];
  }
  try {
    const parsed = JSON.parse(raw) as Object;
    if (!Array.isArray(parsed)) {
      return [];
    }
    const result: string[] = [];
    (parsed as Object[]).forEach((value: Object) => {
      if (typeof value === 'string' && value.trim().length > 0 &&
        result.indexOf(value.trim()) < 0) {
        result.push(value.trim());
      }
    });
    return result;
  } catch (error) {
    return [];
  }
}

function backupTimestamp(raw: Object | undefined): number {
  const value = typeof raw === 'number' ? raw : (typeof raw === 'string' ? Date.parse(raw) : 0);
  return Number.isSafeInteger(value) && value >= 0 && value <= 8640000000000000 ? value : 0;
}

function decodeTask(raw: Object, index: number): Task {
  const label = `第 ${index + 1} 条任务`;
  const object = asObject(raw, `${label}数据格式错误`);
  const id = requiredString(object, 'id', label);
  const title = stringValue(object, 'title', '', label);
  if (title.trim().length === 0) {
    throw new Error(`任务 ${id} 缺少标题`);
  }
  const priorityValue = stringValue(object, 'priority', TaskPriority.none, label);
  const priority = priorityValue === TaskPriority.low ||
    priorityValue === TaskPriority.medium ||
    priorityValue === TaskPriority.high
    ? priorityValue
    : TaskPriority.none;
  const task = new Task(
    id,
    title,
    stringValue(object, 'note', '', label),
    stringValue(object, 'projectId', DEFAULT_PROJECT_ID, label),
    stringValue(object, 'categoryId', DEFAULT_CATEGORY_ID, label),
    stringValue(object, 'dueDate', '', label),
    stringValue(object, 'dueTime', '', label),
    priority
  );
  task.tagIds = parseStringArray(stringValue(object, 'tagIdsJson', '', label));
  task.endDate = stringValue(object, 'endDate', '', label);
  task.endTime = stringValue(object, 'endTime', '', label);
  task.timezone = stringValue(object, 'timezone', '', label);
  const rawAllDay = object['allDay'];
  task.allDay = typeof rawAllDay === 'boolean'
    ? rawAllDay
    : task.scheduleTime.length === 0 && task.endTime.length === 0;
  const deadline = object['deadlineDate'];
  if (deadline !== undefined && deadline !== null) {
    if (typeof deadline !== 'string' || !isValidIsoDate(deadline)) {
      throw new Error(`${label}截止日格式错误`);
    }
    task.deadlineDate = deadline;
  }
  task.url = stringValue(object, 'url', '', label);
  task.kanbanStatus = stringValue(object, 'kanbanStatus', '', label);
  const rawOrder = object['sortOrder'] ?? object['sort'];
  task.sortOrder = normalizeTaskSortOrder(typeof rawOrder === 'number' ? rawOrder : undefined);
  task.checklistJson = stringValue(object, 'checklistItemsJson', '', label);
  task.remindersJson = stringValue(object, 'reminderTimesJson', '', label);
  task.repeatJson = stringValue(object, 'repeatJson', '', label);
  task.parentId = stringValue(object, 'parentId', '', label);
  task.completed = booleanValue(object, 'completed', false, label);
  task.createdAt = backupTimestamp(object['createdAt']);
  task.completedAt = task.completed ? backupTimestamp(object['completedAt']) : 0;
  task.pinned = booleanValue(object, 'pinned', false, label);
  task.dirty = booleanValue(object, 'dirty', true, label);
  task.deleted = booleanValue(object, 'deleted', false, label);
  task.version = Math.max(1, Math.floor(numberValue(object, 'version', 1, label)));
  task.updatedAt = Math.max(0, Math.floor(numberValue(object, 'updatedAt', 0, label)));
  task.deletedAt = task.deleted ? (backupTimestamp(object['deletedAt']) || task.updatedAt) : 0;
  task.purgedAt = task.deleted ? backupTimestamp(object['purgedAt']) : 0;
  task.serverVersion = Math.max(
    0,
    Math.floor(numberValue(object, 'serverVersion', 0, label))
  );
  task.serverRevision = Math.max(
    0,
    Math.floor(numberValue(object, 'serverRevision', 0, label))
  );
  return task;
}

function decodeCategory(raw: Object, index: number): TaskCategory {
  const label = `第 ${index + 1} 个分类`;
  const object = asObject(raw, `${label}数据格式错误`);
  const id = requiredString(object, 'id', label);
  return new TaskCategory(
    id,
    stringValue(object, 'name', id, label).trim() || id,
    stringValue(object, 'color', DEFAULT_CATEGORY_COLOR, label).trim() ||
      DEFAULT_CATEGORY_COLOR,
    stringValue(object, 'icon', '', label),
    Math.max(0, Math.floor(numberValue(object, 'updatedAt', 0, label)))
  );
}

function decodeProject(raw: Object, index: number): BackupProject {
  const label = `第 ${index + 1} 个项目`;
  const object = asObject(raw, `${label}数据格式错误`);
  const id = requiredString(object, 'id', label);
  const modifiedAt = numberValue(object, 'modifiedAt', 0, label);
  return new BackupProject(
    id,
    stringValue(object, 'name', id, label).trim() || id,
    booleanValue(object, 'archived', false, label),
    Math.max(
      0,
      Math.floor(modifiedAt > 0
        ? modifiedAt
        : numberValue(object, 'updatedAt', 0, label))
    ),
    stringValue(object, 'color', '', label),
    normalizeTaskSortOrder(numberValue(object, 'sort', 0, label)),
    stringValue(object, 'folderId', '', label).trim()
  );
}

function decodeFolder(raw: Object, index: number): BackupFolderJson {
  const label = `第 ${index + 1} 个文件夹`;
  const object = asObject(raw, `${label}数据格式错误`);
  const id = requiredString(object, 'id', label);
  const name = stringValue(object, 'name', id, label).trim() || id;
  const folder = new BackupFolderJson(new ProjectFolder(
    id,
    name,
    stringValue(object, 'icon', '📂', label),
    stringValue(object, 'parentId', '', label),
    numberValue(object, 'sort', 0, label),
    booleanValue(object, 'collapsed', false, label),
    Math.max(0, Math.floor(numberValue(object, 'updatedAt', 0, label)))
  ));
  return folder;
}

function decodeProjectTag(
  raw: Object,
  projectId: string,
  index: number
): TaskTag | undefined {
  if (typeof raw === 'string') {
    const name = (raw as string).trim();
    return name.length > 0
      ? new TaskTag(`legacy_${projectId}_${index}`, projectId, name)
      : undefined;
  }
  const label = `第 ${index + 1} 个标签`;
  const object = asObject(raw, `${label}数据格式错误`);
  const name = stringValue(object, 'name', '', label).trim();
  if (name.length === 0) {
    return undefined;
  }
  const id = stringValue(object, 'id', '', label).trim() ||
    `legacy_${projectId}_${index}`;
  return new TaskTag(id, projectId, name, stringValue(object, 'color', '', label));
}

function embeddedProjectTags(rawProject: Object, projectId: string): TaskTag[] {
  const object = asObject(rawProject, '项目数据格式错误');
  const values = optionalArray(object, 'tags', '项目标签字段类型错误');
  const result: TaskTag[] = [];
  values.forEach((value: Object, index: number) => {
    const tag = decodeProjectTag(value, projectId, index);
    if (tag !== undefined) {
      result.push(tag);
    }
  });
  return result;
}

function decodeTopLevelTag(raw: Object, index: number): TaskTag | undefined {
  const label = `第 ${index + 1} 个标签`;
  const object = asObject(raw, `${label}数据格式错误`);
  const name = stringValue(object, 'name', '', label).trim();
  if (name.length === 0) {
    return undefined;
  }
  return new TaskTag(
    requiredString(object, 'id', label),
    stringValue(object, 'projectId', DEFAULT_PROJECT_ID, label).trim() ||
      DEFAULT_PROJECT_ID,
    name,
    stringValue(object, 'color', '', label)
  );
}

function decodeFilter(raw: Object, index: number): SavedTaskFilter {
  const label = `第 ${index + 1} 个筛选器`;
  const object = asObject(raw, `${label}数据格式错误`);
  const name = normalizeFilterName(stringValue(object, 'name', '', label));
  if (!isValidFilterName(name)) {
    throw new Error(`${label}缺少名称或名称过长`);
  }
  const criteriaRaw = object['criteria'];
  let criteria = new TaskFilterCriteria();
  if (criteriaRaw !== undefined && criteriaRaw !== null) {
    const criteriaObject = asObject(criteriaRaw, `${label}条件字段类型错误`);
    const fields: string[] = [
      'projectId',
      'categoryId',
      'tagId',
      'priority',
      'dateScope'
    ];
    fields.forEach((field: string) => {
      const value = criteriaObject[field];
      if (value !== undefined && value !== null && typeof value !== 'string') {
        throw new Error(`${label}的 ${field} 字段类型错误`);
      }
    });
    const completed = criteriaObject['includeCompleted'];
    if (completed !== undefined && completed !== null &&
      typeof completed !== 'boolean') {
      throw new Error(`${label}的 includeCompleted 字段类型错误`);
    }
    criteria = decodeFilterCriteria(JSON.stringify(criteriaObject));
  }
  return new SavedTaskFilter(
    stringValue(object, 'id', '', label).trim() || `filter_import_${index + 1}`,
    name,
    criteria,
    Math.max(1, Math.floor(numberValue(object, 'version', 1, label))),
    Math.max(0, Math.floor(numberValue(object, 'updatedAt', 0, label))),
    booleanValue(object, 'deleted', false, label)
  );
}

function uniqueIds(values: string[], message: string): void {
  const seen: Record<string, boolean> = {};
  values.forEach((id: string) => {
    if (seen[id] === true) {
      throw new Error(message);
    }
    seen[id] = true;
  });
}

function decodeOrganizerBackup(root: Record<string, Object>, key: string, kind: string): OrganizerBackupEntry[] {
  const values = optionalArray(root, key, '备份组织数据类型错误');
  if (values.length > MAX_COLLECTION_ITEMS) {
    throw new Error('备份组织数据数量超出支持范围');
  }
  const entries = values.map((value: Object): OrganizerBackupEntry => {
    const entry = value as OrganizerBackupEntry;
    if (entry === null || typeof entry.id !== 'string' || !validOrganizerData(kind, entry.id, entry.data)) {
      throw new Error('备份中的组织数据不完整');
    }
    return entry;
  });
  uniqueIds(entries.map((entry: OrganizerBackupEntry) => entry.id), '备份中存在重复的组织数据 ID');
  return entries;
}

function decodeUnifiedOrganizer(root: Record<string, Object>, kind: string): OrganizerBackupEntry[] {
  const values = optionalArray(root, 'organizer', '统一组织数据字段类型错误');
  if (values.length > MAX_COLLECTION_ITEMS * 3) {
    throw new Error('备份组织数据数量超出支持范围');
  }
  const entries: OrganizerBackupEntry[] = [];
  values.forEach((value: Object) => {
    const row = asObject(value, '统一组织数据格式错误');
    if (stringValue(row, 'kind', '', '统一组织数据') !== kind) {
      return;
    }
    const id = requiredString(row, 'id', '统一组织数据');
    const data = row['data'];
    if (data === undefined || data === null || !validOrganizerData(kind, id, data)) {
      throw new Error('备份中的统一组织数据不完整');
    }
    entries.push({ id: id, data: data, updatedAt: numberValue(row, 'updatedAt', 0, '统一组织数据') });
  });
  uniqueIds(entries.map((entry: OrganizerBackupEntry) => entry.id), '备份中存在重复的组织数据 ID');
  return entries;
}

function mergeOrganizerEntries(primary: OrganizerBackupEntry[], fallback: OrganizerBackupEntry[]): OrganizerBackupEntry[] {
  const result = primary.slice();
  const seen = new Set<string>(primary.map((entry: OrganizerBackupEntry) => entry.id));
  for (const entry of fallback) {
    if (!seen.has(entry.id)) {
      result.push(entry);
      seen.add(entry.id);
    }
  }
  return result;
}

function decodeBackupBoards(root: Record<string, Object>): OrganizerBackupEntry[] {
  const explicit = decodeOrganizerBackup(root, 'boardColumns', OrganizerKind.boardColumns);
  const existing = new Set<string>(explicit.map((entry: OrganizerBackupEntry) => entry.id));
  const grouped = new Map<string, BoardColumn[]>();
  const rows = optionalArray(root, 'kanbanStatuses', '看板状态字段类型错误');
  if (rows.length > MAX_TAGS) {
    throw new Error('看板状态数量超出支持范围');
  }
  for (const value of rows) {
    const row = asObject(value, '看板状态字段类型错误');
    const projectId = stringValue(row, 'projectId', '', '看板状态');
    if (projectId.length === 0 || existing.has(projectId)) {
      continue;
    }
    const group = grouped.get(projectId) ?? [];
    const column: BoardColumn = {
      id: canonicalBoardColumn(requiredString(row, 'id', '看板状态'), projectId),
      name: requiredString(row, 'name', '看板状态'),
      color: stringValue(row, 'color', '', '看板状态'),
      icon: stringValue(row, 'icon', '', '看板状态'),
      sort: numberValue(row, 'sort', 0, '看板状态'),
      isFixed: booleanValue(row, 'isFixed', false, '看板状态')
    };
    group.push(column);
    grouped.set(projectId, group);
  }
  for (const projectId of grouped.keys()) {
    const data: BoardColumnsData = { columns: grouped.get(projectId) ?? [] };
    if (!validOrganizerData(OrganizerKind.boardColumns, projectId, data)) {
      throw new Error('备份中的看板状态不完整');
    }
    explicit.push({ id: projectId, data: data });
  }
  return explicit;
}

export function decodeTaskBackup(text: string, byteLength: number = -1): BackupPayload {
  if (byteLength > BackupLimits.maxBytes || text.length > BackupLimits.maxBytes) {
    throw new Error('备份文件超过 25 MB');
  }
  if (text.trim().length === 0) {
    throw new Error('备份文件为空');
  }
  let parsed: Object;
  try {
    parsed = JSON.parse(text) as Object;
  } catch (error) {
    throw new Error('备份文件不是有效 JSON');
  }
  const root = asObject(parsed, '备份根数据格式错误');
  if (stringValue(root, 'format', '', '备份') !== BACKUP_FORMAT) {
    throw new Error('这不是清辉清单备份文件');
  }
  const version = numberValue(root, 'version', -1, '备份');
  if (version !== BACKUP_VERSION) {
    throw new Error('暂不支持此备份版本');
  }
  const taskValues = requiredArray(root, 'tasks', '备份缺少任务数据');
  // Older backups omit fields added later; each decoder substitutes a safe default. Only identity
  // fields are mandatory, so a future client can still import data written by an older one.
  const categoryValues = requiredArray(root, 'categories', '备份缺少分类数据');
  const projectValues = requiredArray(root, 'projects', '备份缺少项目数据');
  const filterValues = optionalArray(root, 'taskFilters', '筛选器字段类型错误');
  const tagValues = optionalArray(root, 'tags', '标签字段类型错误');
  if (taskValues.length > MAX_TASKS) {
    throw new Error('任务数量超出支持范围');
  }
  if (categoryValues.length > MAX_COLLECTION_ITEMS ||
    projectValues.length > MAX_COLLECTION_ITEMS ||
    filterValues.length > MAX_COLLECTION_ITEMS) {
    throw new Error('备份元数据数量超出支持范围');
  }
  const tasks = taskValues.map((value: Object, index: number) => decodeTask(value, index));
  uniqueIds(tasks.map((task: Task) => task.id), '备份中存在重复的任务 ID');
  const categories = categoryValues.map(
    (value: Object, index: number) => decodeCategory(value, index)
  );
  uniqueIds(
    categories.map((category: TaskCategory) => category.id),
    '备份中存在重复的分类 ID'
  );
  const projects = projectValues.map(
    (value: Object, index: number) => decodeProject(value, index)
  );
  uniqueIds(
    projects.map((project: BackupProject) => project.id),
    '备份中存在重复的项目 ID'
  );
  const filters = filterValues.map(
    (value: Object, index: number) => decodeFilter(value, index)
  );
  uniqueIds(
    filters.map((filter: SavedTaskFilter) => filter.id),
    '备份中存在重复的筛选器 ID'
  );
  const folderValues = optionalArray(root, 'projectFolders', '文件夹字段类型错误');
  if (folderValues.length > MAX_COLLECTION_ITEMS) {
    throw new Error('文件夹数量超出支持范围');
  }
  const projectFolders = folderValues.map(
    (value: Object, index: number) => decodeFolder(value, index)
  );
  uniqueIds(
    projectFolders.map((folder: BackupFolderJson) => folder.id),
    '备份中存在重复的文件夹 ID'
  );

  const tags: TaskTag[] = [];
  const seenTags: Record<string, boolean> = {};
  projectValues.forEach((value: Object, index: number) => {
    const project = projects[index];
    embeddedProjectTags(value, project.id).forEach((tag: TaskTag) => {
      if (seenTags[tag.id] !== true) {
        seenTags[tag.id] = true;
        tags.push(tag);
      }
    });
  });
  tagValues.forEach((value: Object, index: number) => {
    const tag = decodeTopLevelTag(value, index);
    if (tag !== undefined && seenTags[tag.id] !== true) {
      seenTags[tag.id] = true;
      tags.push(tag);
    }
  });
  if (tags.length > MAX_TAGS) {
    throw new Error('标签数量超出支持范围');
  }
  return new BackupPayload(
    stringValue(root, 'exportedAt', '', '备份'),
    tasks,
    categories,
    projects,
    tags,
    filters,
    mergeOrganizerEntries(
      decodeUnifiedOrganizer(root, OrganizerKind.dayPlan),
      decodeOrganizerBackup(root, 'dayPlans', OrganizerKind.dayPlan)
    ),
    mergeOrganizerEntries(
      decodeUnifiedOrganizer(root, OrganizerKind.listTemplate),
      decodeOrganizerBackup(root, 'listTemplates', OrganizerKind.listTemplate)
    ),
    mergeOrganizerEntries(
      decodeUnifiedOrganizer(root, OrganizerKind.boardColumns),
      decodeBackupBoards(root)
    ),
    projectFolders,
    decodeUnifiedOrganizer(root, OrganizerKind.tag)
  );
}

export function buildBackupMergePlan(
  payload: BackupPayload,
  existingTaskIds: string[],
  existingCategoryIds: string[],
  existingProjectIds: string[],
  existingTagIds: string[],
  existingFilterIds: string[],
  existingFolderIds: string[] = []
): BackupMergePlan {
  const plan = new BackupMergePlan();
  // Existing IDs always win and are skipped, so importing the same file twice is a no-op.
  const taskIds: Record<string, boolean> = {};
  const categoryIds: Record<string, boolean> = {};
  const projectIds: Record<string, boolean> = {};
  const tagIds: Record<string, boolean> = {};
  const filterIds: Record<string, boolean> = {};
  const folderIds: Record<string, boolean> = {};
  existingTaskIds.forEach((id: string) => {
    taskIds[id] = true;
  });
  existingCategoryIds.forEach((id: string) => {
    categoryIds[id] = true;
  });
  existingProjectIds.forEach((id: string) => {
    projectIds[id] = true;
  });
  existingTagIds.forEach((id: string) => {
    tagIds[id] = true;
  });
  existingFilterIds.forEach((id: string) => {
    filterIds[id] = true;
  });
  existingFolderIds.forEach((id: string) => {
    folderIds[id] = true;
  });

  payload.tasks.forEach((task: Task) => {
    if (taskIds[task.id] === true) {
      plan.skippedTasks += 1;
    } else {
      taskIds[task.id] = true;
      plan.tasks.push(task);
    }
  });
  payload.categories.forEach((category: TaskCategory) => {
    if (categoryIds[category.id] === true) {
      plan.skippedCategories += 1;
    } else {
      categoryIds[category.id] = true;
      plan.categories.push(category);
    }
  });
  payload.projects.forEach((project: BackupProject) => {
    if (projectIds[project.id] === true) {
      plan.skippedProjects += 1;
    } else {
      projectIds[project.id] = true;
      plan.projects.push(project);
    }
  });
  payload.tags.forEach((tag: TaskTag) => {
    if (tagIds[tag.id] === true) {
      plan.skippedTags += 1;
    } else {
      tagIds[tag.id] = true;
      plan.tags.push(tag);
    }
  });
  payload.taskFilters.forEach((filter: SavedTaskFilter) => {
    if (filterIds[filter.id] === true) {
      plan.skippedFilters += 1;
    } else {
      filterIds[filter.id] = true;
      plan.taskFilters.push(filter);
    }
  });
  payload.projectFolders.forEach((folder: BackupFolderJson) => {
    if (folderIds[folder.id] === true) {
      plan.skippedFolders += 1;
    } else {
      folderIds[folder.id] = true;
      plan.projectFolders.push(folder);
    }
  });
  return plan;
}

export function sanitizeImportedTask(
  task: Task,
  projectIds: string[],
  categoryIds: string[],
  tagIds: string[],
  taskIds: string[],
  now: number
): Task {
  const normalized = cloneTask(task);
  normalized.projectId = projectIds.indexOf(task.projectId) >= 0
    ? task.projectId
    : DEFAULT_PROJECT_ID;
  if (normalized.projectId !== task.projectId) {
    normalized.sortOrder = 0;
  }
  normalized.categoryId = categoryIds.indexOf(task.categoryId) >= 0
    ? task.categoryId
    : DEFAULT_CATEGORY_ID;
  normalized.tagIds = task.tagIds.filter((id: string) => tagIds.indexOf(id) >= 0);
  normalized.parentId = task.parentId.length === 0 || taskIds.indexOf(task.parentId) >= 0
    ? task.parentId
    : '';
  normalized.version = Math.max(1, normalized.version);
  normalized.updatedAt = normalized.updatedAt > 0 ? normalized.updatedAt : now;
  // Imported rows are local-first: drop server bookkeeping and mark active rows dirty so the next
  // sync uploads them into the current workspace.
  normalized.dirty = !normalized.deleted;
  normalized.serverDeleted = false;
  normalized.restoreJson = '';
  normalized.serverVersion = 0;
  normalized.serverRevision = 0;
  normalized.updatedBy = '';
  normalized.conflictJson = '';
  normalized.repeatSeriesId = '';
  normalized.repeatInstanceDate = '';
  return normalized;
}

export function sanitizeImportedFilter(
  filter: SavedTaskFilter,
  projects: TaskProject[],
  categories: TaskCategory[],
  tags: TaskTag[],
  now: number
): SavedTaskFilter {
  return new SavedTaskFilter(
    filter.id,
    normalizeFilterName(filter.name),
    sanitizeFilterCriteria(filter.criteria, projects, categories, tags),
    Math.max(1, filter.version),
    filter.updatedAt > 0 ? filter.updatedAt : now,
    filter.deleted
  );
}

// JSON boundary between the ArkWeb runtime and AgentToolExecutor. Converts loosely typed tool
// arguments into validated input models, executes once, and serializes a stable
// {ok,code,message,data,details} envelope. Android counterpart:
// app/src/main/java/com/qinghui/tasks/agent/AgentToolBridge.kt + AgentToolJson.kt; the runtime
// parser (tools/agent-runtime/src/tools.mjs) accepts both native envelopes.
import {
  AgentApproval,
  AgentBatchFailure,
  AgentBatchTarget,
  AgentCategory,
  AgentChecklistItem,
  AgentExternalEvent,
  AgentExternalMeta,
  AgentFilter,
  AgentMetadataSnapshot,
  AgentProject,
  AgentTag,
  AgentTask,
  AgentToolDetails,
  AgentToolFailure,
  AgentToolResult,
  CategoryCreateInput,
  CategoryDeleteInput,
  CategoryPatch,
  CategoryUpdateInput,
  FilterCreateInput,
  FilterDeleteInput,
  FilterPatch,
  FilterUpdateInput,
  MetadataListInput,
  ProjectCreateInput,
  ProjectPatch,
  ProjectUpdateInput,
  TagCreateInput,
  TagDeleteInput,
  TagPatch,
  TagUpdateInput,
  TaskBatchMoveInput,
  TaskBatchRescheduleInput,
  TaskCompleteInput,
  TaskCreateInput,
  TaskDeleteInput,
  TaskGetInput,
  TaskListInput,
  TaskMoveInput,
  TaskPatch,
  TaskPurgeInput,
  TaskRestoreInput,
  TaskUpdateInput
} from './AgentToolModels';
import { AgentToolExecutor } from './AgentToolExecutor';

interface ChecklistItemJson {
  id?: string;
  title?: string;
  completed?: boolean;
}

interface TaskListJson {
  from?: string;
  to?: string;
  projectId?: string;
  categoryId?: string;
  status?: string;
  query?: string;
  limit?: number;
}

interface TaskGetJson {
  taskId?: string;
  includeDeleted?: boolean;
}

interface TaskCreateJson {
  title?: string;
  note?: string;
  url?: string | null;
  projectId?: string;
  categoryId?: string | null;
  priority?: string;
  pinned?: boolean;
  dueDate?: string | null;
  dueTime?: string | null;
  endDate?: string | null;
  endTime?: string | null;
  deadlineDate?: string | null;
  timezone?: string;
  allDay?: boolean;
  parentId?: string | null;
  checklistItems?: ChecklistItemJson[];
  kanbanStatus?: string;
  sortOrder?: number;
  tagNames?: string[];
  reminderTimes?: string[];
  repeat?: Object | null;
}

interface TaskPatchJson {
  title?: string;
  note?: string;
  url?: string | null;
  priority?: string;
  pinned?: boolean;
  dueDate?: string | null;
  dueTime?: string | null;
  endDate?: string | null;
  endTime?: string | null;
  deadlineDate?: string | null;
  timezone?: string;
  allDay?: boolean;
  projectId?: string;
  categoryId?: string | null;
  parentId?: string | null;
  checklistItems?: ChecklistItemJson[];
  kanbanStatus?: string;
  sortOrder?: number;
  tagNames?: string[];
  reminderTimes?: string[];
  repeat?: Object | null;
}

interface TaskUpdateJson {
  taskId?: string;
  expectedVersion?: number;
  patch?: TaskPatchJson;
}

interface TaskCompleteJson {
  taskId?: string;
  completed?: boolean;
  expectedVersion?: number;
}

interface TaskMoveJson {
  taskId?: string;
  projectId?: string;
  expectedVersion?: number;
}

interface TaskDeleteJson {
  taskId?: string;
  expectedVersion?: number;
}

interface TaskRestoreJson {
  taskId?: string;
  expectedVersion?: number;
}

interface TaskPurgeJson {
  taskId?: string;
  expectedVersion?: number;
}

interface BatchTargetJson {
  taskId?: string;
  expectedVersion?: number;
}

interface TaskBatchRescheduleJson {
  tasks?: BatchTargetJson[];
  dueDate?: string;
  dueTime?: string | null;
  endDate?: string | null;
  endTime?: string | null;
  timezone?: string | null;
}

interface TaskBatchMoveJson {
  tasks?: BatchTargetJson[];
  projectId?: string;
}

interface ProjectCreateJson {
  name?: string;
  color?: string | null;
  icon?: string | null;
}

interface ProjectPatchJson {
  name?: string;
  color?: string;
  icon?: string | null;
  archived?: boolean;
}

interface ProjectUpdateJson {
  projectId?: string;
  expectedVersion?: number;
  patch?: ProjectPatchJson;
}

interface CategoryCreateJson {
  name?: string;
  color?: string | null;
  icon?: string | null;
}

interface CategoryPatchJson {
  name?: string;
  color?: string;
  icon?: string;
}

interface CategoryUpdateJson {
  categoryId?: string;
  expectedVersion?: number;
  patch?: CategoryPatchJson;
}

interface CategoryDeleteJson {
  categoryId?: string;
  expectedVersion?: number;
}

interface TagCreateJson {
  projectId?: string;
  name?: string;
  color?: string | null;
}

interface TagPatchJson {
  name?: string;
  color?: string;
}

interface TagUpdateJson {
  tagId?: string;
  expectedVersion?: number;
  patch?: TagPatchJson;
}

interface TagDeleteJson {
  tagId?: string;
  expectedVersion?: number;
}

interface FilterCreateJson {
  name?: string;
  criteria?: Object | null;
}

interface FilterPatchJson {
  name?: string;
  criteria?: Object | null;
}

interface FilterUpdateJson {
  filterId?: string;
  expectedVersion?: number;
  patch?: FilterPatchJson;
}

interface FilterDeleteJson {
  filterId?: string;
  expectedVersion?: number;
}

// Wire shape of a task result: epoch-millisecond storage values become ISO-8601 UTC strings
// because the runtime and business cards treat timestamps as ISO. `kanbanColumnId` duplicates
// the status value for consumers of the older task JSON contract.
class AgentTaskJson {
  id: string;
  title: string;
  note: string;
  url: string | null;
  projectId: string;
  categoryId: string | null;
  priority: string;
  pinned: boolean;
  completed: boolean;
  status: string;
  dueDate: string | null;
  dueTime: string | null;
  endDate: string | null;
  endTime: string | null;
  deadlineDate: string | null;
  timezone: string;
  allDay: boolean;
  parentId: string | null;
  checklistItems: AgentChecklistItem[];
  kanbanColumnId: string | null;
  kanbanStatus: string;
  sortOrder: number;
  tagNames: string[];
  reminderTimes: string[];
  repeat: Object | null;
  version: number;
  createdAt: string;
  updatedAt: string;
  completedAt: string | null;
  deleted: boolean;
  deletedAt: string | null;

  constructor(task: AgentTask) {
    this.id = task.id;
    this.title = task.title;
    this.note = task.note;
    this.url = task.url;
    this.projectId = task.projectId;
    this.categoryId = task.categoryId;
    this.priority = task.priority;
    this.pinned = task.pinned;
    this.completed = task.completed;
    this.status = task.status;
    this.dueDate = task.dueDate;
    this.dueTime = task.dueTime;
    this.endDate = task.endDate;
    this.endTime = task.endTime;
    this.deadlineDate = task.deadlineDate;
    this.timezone = task.timezone;
    this.allDay = task.allDay;
    this.parentId = task.parentId;
    this.checklistItems = task.checklistItems;
    this.kanbanColumnId = task.kanbanStatus.length > 0 ? task.kanbanStatus : null;
    this.kanbanStatus = task.kanbanStatus;
    this.sortOrder = task.sortOrder;
    this.tagNames = task.tagNames;
    this.reminderTimes = task.reminderTimes;
    this.repeat = task.repeat;
    this.version = task.version;
    this.createdAt = new Date(task.createdAt).toISOString();
    this.updatedAt = new Date(task.updatedAt).toISOString();
    this.completedAt = task.completedAt === null ? null : new Date(task.completedAt).toISOString();
    this.deleted = task.deleted;
    this.deletedAt = task.deletedAt === null ? null : new Date(task.deletedAt).toISOString();
  }
}

class AgentToolData {
  task: AgentTaskJson | null = null;
  tasks: AgentTaskJson[] | null = null;
  externalEvents: AgentExternalEvent[] | null = null;
  externalEvent: AgentExternalEvent | null = null;
  external: AgentExternalMeta | null = null;
  metadata: AgentMetadataSnapshot | null = null;
  project: AgentProject | null = null;
  category: AgentCategory | null = null;
  tag: AgentTag | null = null;
  filter: AgentFilter | null = null;
  updated: AgentTaskJson[] = [];
  failed: AgentBatchFailure[] = [];
  deleted: boolean = false;
  purged: boolean = false;
  alreadyDeleted: boolean = false;
  alreadyPurged: boolean = false;
  affectedTasks: number = 0;
  revision: number = 0;
  truncated: boolean = false;
  replayed: boolean = false;
  reconciled: boolean = false;
  warnings: string[] = [];
}

class AgentToolBridgeResult {
  ok: boolean;
  code: string;
  message: string;
  data: AgentToolData | null;
  details: AgentToolDetails | null;

  constructor(ok: boolean, code: string = '', message: string = '') {
    this.ok = ok;
    this.code = code;
    this.message = message;
    this.data = null;
    this.details = null;
  }
}

function taskListFromJson(raw: TaskListJson): TaskListInput {
  const input = new TaskListInput();
  input.from = raw.from ?? null;
  input.to = raw.to ?? null;
  input.projectId = raw.projectId ?? null;
  input.categoryId = raw.categoryId ?? null;
  input.status = raw.status ?? 'all';
  input.query = raw.query ?? null;
  input.limit = raw.limit ?? 100;
  return input;
}

function taskCreateFromJson(raw: TaskCreateJson): TaskCreateInput {
  const input = new TaskCreateInput();
  input.title = raw.title ?? '';
  input.note = raw.note ?? '';
  input.url = raw.url === undefined ? null : raw.url;
  input.projectId = raw.projectId ?? 'inbox';
  input.categoryId = raw.categoryId === undefined ? null : raw.categoryId;
  input.priority = raw.priority ?? 'none';
  input.pinned = raw.pinned ?? false;
  input.dueDate = raw.dueDate === undefined ? null : raw.dueDate;
  input.dueTime = raw.dueTime === undefined ? null : raw.dueTime;
  input.endDate = raw.endDate === undefined ? null : raw.endDate;
  input.endTime = raw.endTime === undefined ? null : raw.endTime;
  input.deadlineDate = raw.deadlineDate === undefined ? null : raw.deadlineDate;
  input.timezone = raw.timezone ?? '';
  input.allDay = raw.allDay === undefined ? null : raw.allDay;
  input.parentId = raw.parentId === undefined ? null : raw.parentId;
  input.checklistItems = (raw.checklistItems ?? []).map((item: ChecklistItemJson): AgentChecklistItem =>
    new AgentChecklistItem(item.id ?? '', item.title ?? '', item.completed === true));
  input.kanbanStatus = raw.kanbanStatus ?? '';
  input.sortOrder = raw.sortOrder ?? 0;
  input.tagNames = raw.tagNames ?? [];
  input.reminderTimes = raw.reminderTimes === undefined ? null : raw.reminderTimes;
  input.repeat = raw.repeat === undefined ? null : raw.repeat;
  return input;
}

function taskPatchFromJson(raw: TaskPatchJson): TaskPatch {
  const patch = new TaskPatch();
  if (raw.title !== undefined) {
    patch.title = raw.title;
    patch.mark('title');
  }
  if (raw.note !== undefined) {
    patch.note = raw.note;
    patch.mark('note');
  }
  if (raw.url !== undefined) {
    patch.url = raw.url;
    patch.mark('url');
  }
  if (raw.priority !== undefined) {
    patch.priority = raw.priority;
    patch.mark('priority');
  }
  if (raw.pinned !== undefined) {
    patch.pinned = raw.pinned;
    patch.mark('pinned');
  }
  if (raw.dueDate !== undefined) {
    patch.dueDate = raw.dueDate;
    patch.mark('dueDate');
  }
  if (raw.dueTime !== undefined) {
    patch.dueTime = raw.dueTime;
    patch.mark('dueTime');
  }
  if (raw.endDate !== undefined) {
    patch.endDate = raw.endDate;
    patch.mark('endDate');
  }
  if (raw.endTime !== undefined) {
    patch.endTime = raw.endTime;
    patch.mark('endTime');
  }
  if (raw.deadlineDate !== undefined) {
    patch.deadlineDate = raw.deadlineDate;
    patch.mark('deadlineDate');
  }
  if (raw.timezone !== undefined) {
    patch.timezone = raw.timezone;
    patch.mark('timezone');
  }
  if (raw.allDay !== undefined) {
    patch.allDay = raw.allDay;
    patch.mark('allDay');
  }
  if (raw.projectId !== undefined) {
    patch.projectId = raw.projectId;
    patch.mark('projectId');
  }
  if (raw.categoryId !== undefined) {
    patch.categoryId = raw.categoryId;
    patch.mark('categoryId');
  }
  if (raw.parentId !== undefined) {
    patch.parentId = raw.parentId;
    patch.mark('parentId');
  }
  if (raw.checklistItems !== undefined) {
    patch.checklistItems = raw.checklistItems.map((item: ChecklistItemJson): AgentChecklistItem =>
      new AgentChecklistItem(item.id ?? '', item.title ?? '', item.completed === true));
    patch.mark('checklistItems');
  }
  if (raw.kanbanStatus !== undefined) {
    patch.kanbanStatus = raw.kanbanStatus;
    patch.mark('kanbanStatus');
  }
  if (raw.sortOrder !== undefined) {
    patch.sortOrder = raw.sortOrder;
    patch.mark('sortOrder');
  }
  if (raw.tagNames !== undefined) {
    patch.tagNames = raw.tagNames;
    patch.mark('tagNames');
  }
  if (raw.reminderTimes !== undefined) {
    patch.reminderTimes = raw.reminderTimes;
    patch.mark('reminderTimes');
  }
  if (raw.repeat !== undefined) {
    patch.repeat = raw.repeat;
    patch.mark('repeat');
  }
  return patch;
}

function taskUpdateFromJson(raw: TaskUpdateJson): TaskUpdateInput {
  const input = new TaskUpdateInput();
  input.taskId = raw.taskId ?? '';
  input.expectedVersion = raw.expectedVersion ?? 0;
  input.patch = raw.patch === undefined ? new TaskPatch() : taskPatchFromJson(raw.patch);
  return input;
}

function taskCompleteFromJson(raw: TaskCompleteJson): TaskCompleteInput {
  const input = new TaskCompleteInput();
  input.taskId = raw.taskId ?? '';
  input.completed = raw.completed ?? false;
  input.expectedVersion = raw.expectedVersion ?? 0;
  return input;
}

function taskMoveFromJson(raw: TaskMoveJson): TaskMoveInput {
  const input = new TaskMoveInput();
  input.taskId = raw.taskId ?? '';
  input.projectId = raw.projectId ?? '';
  input.expectedVersion = raw.expectedVersion ?? 0;
  return input;
}

function taskDeleteFromJson(raw: TaskDeleteJson): TaskDeleteInput {
  const input = new TaskDeleteInput();
  input.taskId = raw.taskId ?? '';
  input.expectedVersion = raw.expectedVersion ?? 0;
  return input;
}

function batchTargetsFromJson(raw: BatchTargetJson[] | undefined): AgentBatchTarget[] {
  return (raw ?? []).map((item: BatchTargetJson): AgentBatchTarget => {
    const target = new AgentBatchTarget();
    target.taskId = item.taskId ?? '';
    target.expectedVersion = item.expectedVersion ?? 0;
    return target;
  });
}

function taskRestoreFromJson(raw: TaskRestoreJson): TaskRestoreInput {
  const input = new TaskRestoreInput();
  input.taskId = raw.taskId ?? '';
  input.expectedVersion = raw.expectedVersion ?? 0;
  return input;
}

function taskPurgeFromJson(raw: TaskPurgeJson): TaskPurgeInput {
  const input = new TaskPurgeInput();
  input.taskId = raw.taskId ?? '';
  input.expectedVersion = raw.expectedVersion ?? 0;
  return input;
}

function taskBatchRescheduleFromJson(raw: TaskBatchRescheduleJson): TaskBatchRescheduleInput {
  const input = new TaskBatchRescheduleInput();
  input.tasks = batchTargetsFromJson(raw.tasks);
  input.dueDate = raw.dueDate ?? '';
  input.hasDueTime = raw.dueTime !== undefined;
  input.dueTime = raw.dueTime ?? null;
  input.hasEndDate = raw.endDate !== undefined;
  input.endDate = raw.endDate ?? null;
  input.hasEndTime = raw.endTime !== undefined;
  input.endTime = raw.endTime ?? null;
  input.hasTimezone = raw.timezone !== undefined;
  input.timezone = raw.timezone ?? null;
  return input;
}

function taskBatchMoveFromJson(raw: TaskBatchMoveJson): TaskBatchMoveInput {
  const input = new TaskBatchMoveInput();
  input.tasks = batchTargetsFromJson(raw.tasks);
  input.projectId = raw.projectId ?? '';
  return input;
}

function projectCreateFromJson(raw: ProjectCreateJson): ProjectCreateInput {
  const input = new ProjectCreateInput();
  input.name = raw.name ?? '';
  input.color = raw.color === undefined ? null : raw.color;
  input.icon = raw.icon === undefined ? null : raw.icon;
  return input;
}

function projectPatchFromJson(raw: ProjectPatchJson | undefined): ProjectPatch {
  const patch = new ProjectPatch();
  if (raw === undefined) {
    return patch;
  }
  if (raw.name !== undefined) {
    patch.name = raw.name;
    patch.present.push('name');
  }
  if (raw.color !== undefined) {
    patch.color = raw.color;
    patch.present.push('color');
  }
  if (raw.icon !== undefined) {
    patch.icon = raw.icon;
    patch.present.push('icon');
  }
  if (raw.archived !== undefined) {
    patch.archived = raw.archived;
    patch.present.push('archived');
  }
  return patch;
}

function projectUpdateFromJson(raw: ProjectUpdateJson): ProjectUpdateInput {
  const input = new ProjectUpdateInput();
  input.projectId = raw.projectId ?? '';
  input.expectedVersion = raw.expectedVersion ?? 0;
  input.patch = projectPatchFromJson(raw.patch);
  return input;
}

function categoryCreateFromJson(raw: CategoryCreateJson): CategoryCreateInput {
  const input = new CategoryCreateInput();
  input.name = raw.name ?? '';
  input.color = raw.color === undefined ? null : raw.color;
  input.icon = raw.icon === undefined ? null : raw.icon;
  return input;
}

function categoryPatchFromJson(raw: CategoryPatchJson | undefined): CategoryPatch {
  const patch = new CategoryPatch();
  if (raw === undefined) {
    return patch;
  }
  if (raw.name !== undefined) {
    patch.name = raw.name;
    patch.present.push('name');
  }
  if (raw.color !== undefined) {
    patch.color = raw.color;
    patch.present.push('color');
  }
  if (raw.icon !== undefined) {
    patch.icon = raw.icon;
    patch.present.push('icon');
  }
  return patch;
}

function categoryUpdateFromJson(raw: CategoryUpdateJson): CategoryUpdateInput {
  const input = new CategoryUpdateInput();
  input.categoryId = raw.categoryId ?? '';
  input.expectedVersion = raw.expectedVersion ?? 0;
  input.patch = categoryPatchFromJson(raw.patch);
  return input;
}

function categoryDeleteFromJson(raw: CategoryDeleteJson): CategoryDeleteInput {
  const input = new CategoryDeleteInput();
  input.categoryId = raw.categoryId ?? '';
  input.expectedVersion = raw.expectedVersion ?? 0;
  return input;
}

function tagCreateFromJson(raw: TagCreateJson): TagCreateInput {
  const input = new TagCreateInput();
  input.projectId = raw.projectId ?? '';
  input.name = raw.name ?? '';
  input.color = raw.color === undefined ? null : raw.color;
  return input;
}

function tagPatchFromJson(raw: TagPatchJson | undefined): TagPatch {
  const patch = new TagPatch();
  if (raw === undefined) {
    return patch;
  }
  if (raw.name !== undefined) {
    patch.name = raw.name;
    patch.present.push('name');
  }
  if (raw.color !== undefined) {
    patch.color = raw.color;
    patch.present.push('color');
  }
  return patch;
}

function tagUpdateFromJson(raw: TagUpdateJson): TagUpdateInput {
  const input = new TagUpdateInput();
  input.tagId = raw.tagId ?? '';
  input.expectedVersion = raw.expectedVersion ?? 0;
  input.patch = tagPatchFromJson(raw.patch);
  return input;
}

function tagDeleteFromJson(raw: TagDeleteJson): TagDeleteInput {
  const input = new TagDeleteInput();
  input.tagId = raw.tagId ?? '';
  input.expectedVersion = raw.expectedVersion ?? 0;
  return input;
}

function filterCreateFromJson(raw: FilterCreateJson): FilterCreateInput {
  const input = new FilterCreateInput();
  input.name = raw.name ?? '';
  input.criteria = raw.criteria === undefined ? null : raw.criteria;
  return input;
}

function filterPatchFromJson(raw: FilterPatchJson | undefined): FilterPatch {
  const patch = new FilterPatch();
  if (raw === undefined) {
    return patch;
  }
  if (raw.name !== undefined) {
    patch.name = raw.name;
    patch.present.push('name');
  }
  if (raw.criteria !== undefined) {
    patch.criteria = raw.criteria;
    patch.present.push('criteria');
  }
  return patch;
}

function filterUpdateFromJson(raw: FilterUpdateJson): FilterUpdateInput {
  const input = new FilterUpdateInput();
  input.filterId = raw.filterId ?? '';
  input.expectedVersion = raw.expectedVersion ?? 0;
  input.patch = filterPatchFromJson(raw.patch);
  return input;
}

function filterDeleteFromJson(raw: FilterDeleteJson): FilterDeleteInput {
  const input = new FilterDeleteInput();
  input.filterId = raw.filterId ?? '';
  input.expectedVersion = raw.expectedVersion ?? 0;
  return input;
}

function dataFromResult(result: AgentToolResult): AgentToolData {
  const data = new AgentToolData();
  data.task = result.task === null ? null : new AgentTaskJson(result.task);
  if (result.tasks === null) {
    data.tasks = null;
  } else {
    const tasks: AgentTaskJson[] = [];
    result.tasks.forEach((task: AgentTask) => tasks.push(new AgentTaskJson(task)));
    data.tasks = tasks;
  }
  data.metadata = result.metadata;
  data.externalEvents = result.externalEvents;
  data.externalEvent = result.externalEvent;
  data.external = result.external;
  data.project = result.project;
  data.category = result.category;
  data.tag = result.tag;
  data.filter = result.filter;
  result.updated.forEach((task: AgentTask) => data.updated.push(new AgentTaskJson(task)));
  data.failed = result.failed;
  data.deleted = result.deleted;
  data.purged = result.purged;
  data.alreadyDeleted = result.alreadyDeleted;
  data.alreadyPurged = result.alreadyPurged;
  data.affectedTasks = result.affectedTasks;
  data.revision = result.revision;
  data.truncated = result.truncated;
  data.replayed = result.replayed;
  data.reconciled = result.reconciled;
  data.warnings = result.warnings;
  return data;
}

/**
 * Executes one JSON tool call and always returns a JSON envelope; the ArkWeb bridge must not
 * throw. The approval level is supplied by AgentRuntimeHost (one-shot grant already consumed);
 * argument parse errors and unknown tools become INVALID_ARGUMENT, unexpected exceptions
 * INTERNAL. `metadata_list` intentionally ignores its payload.
 */
export function executeToolJson(
  executor: AgentToolExecutor,
  name: string,
  argsJson: string,
  operationId: string,
  approval: AgentApproval
): string {
  try {
    let payload: Object;
    switch (name) {
      case 'metadata_list':
        payload = new MetadataListInput();
        break;
      case 'task_list':
        payload = taskListFromJson(JSON.parse(argsJson) as TaskListJson);
        break;
      case 'task_get':
        payload = taskGetFromJson(JSON.parse(argsJson) as TaskGetJson);
        break;
      case 'task_create':
        payload = taskCreateFromJson(JSON.parse(argsJson) as TaskCreateJson);
        break;
      case 'task_update':
        payload = taskUpdateFromJson(JSON.parse(argsJson) as TaskUpdateJson);
        break;
      case 'task_complete':
        payload = taskCompleteFromJson(JSON.parse(argsJson) as TaskCompleteJson);
        break;
      case 'task_move':
        payload = taskMoveFromJson(JSON.parse(argsJson) as TaskMoveJson);
        break;
      case 'task_delete':
        payload = taskDeleteFromJson(JSON.parse(argsJson) as TaskDeleteJson);
        break;
      case 'task_restore':
        payload = taskRestoreFromJson(JSON.parse(argsJson) as TaskRestoreJson);
        break;
      case 'task_purge':
        payload = taskPurgeFromJson(JSON.parse(argsJson) as TaskPurgeJson);
        break;
      case 'task_batch_reschedule':
        payload = taskBatchRescheduleFromJson(JSON.parse(argsJson) as TaskBatchRescheduleJson);
        break;
      case 'task_batch_move':
        payload = taskBatchMoveFromJson(JSON.parse(argsJson) as TaskBatchMoveJson);
        break;
      case 'project_create':
        payload = projectCreateFromJson(JSON.parse(argsJson) as ProjectCreateJson);
        break;
      case 'project_update':
        payload = projectUpdateFromJson(JSON.parse(argsJson) as ProjectUpdateJson);
        break;
      case 'category_create':
        payload = categoryCreateFromJson(JSON.parse(argsJson) as CategoryCreateJson);
        break;
      case 'category_update':
        payload = categoryUpdateFromJson(JSON.parse(argsJson) as CategoryUpdateJson);
        break;
      case 'category_delete':
        payload = categoryDeleteFromJson(JSON.parse(argsJson) as CategoryDeleteJson);
        break;
      case 'tag_create':
        payload = tagCreateFromJson(JSON.parse(argsJson) as TagCreateJson);
        break;
      case 'tag_update':
        payload = tagUpdateFromJson(JSON.parse(argsJson) as TagUpdateJson);
        break;
      case 'tag_delete':
        payload = tagDeleteFromJson(JSON.parse(argsJson) as TagDeleteJson);
        break;
      case 'filter_create':
        payload = filterCreateFromJson(JSON.parse(argsJson) as FilterCreateJson);
        break;
      case 'filter_update':
        payload = filterUpdateFromJson(JSON.parse(argsJson) as FilterUpdateJson);
        break;
      case 'filter_delete':
        payload = filterDeleteFromJson(JSON.parse(argsJson) as FilterDeleteJson);
        break;
      default:
        throw new AgentToolFailure('INVALID_ARGUMENT', `未知工具：${name}`);
    }
    const result = executor.execute(name, payload, operationId, approval);
    const bridge = new AgentToolBridgeResult(result.ok, result.code, result.message);
    bridge.data = dataFromResult(result);
    bridge.details = result.details;
    return JSON.stringify(bridge);
  } catch (error) {
    if (error instanceof AgentToolFailure) {
      const bridge = new AgentToolBridgeResult(false, error.code, error.message);
      bridge.details = error.details;
      return JSON.stringify(bridge);
    }
    return JSON.stringify(new AgentToolBridgeResult(false, 'INTERNAL', String(error)));
  }
}

function taskGetFromJson(raw: TaskGetJson): TaskGetInput {
  const input = new TaskGetInput();
  input.taskId = raw.taskId ?? '';
  input.includeDeleted = raw.includeDeleted === true;
  return input;
}

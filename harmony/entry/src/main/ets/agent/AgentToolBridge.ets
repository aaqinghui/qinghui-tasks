import {
  AgentApproval,
  AgentChecklistItem,
  AgentMetadataSnapshot,
  AgentTask,
  AgentToolDetails,
  AgentToolFailure,
  AgentToolResult,
  MetadataListInput,
  TaskCompleteInput,
  TaskCreateInput,
  TaskDeleteInput,
  TaskGetInput,
  TaskListInput,
  TaskMoveInput,
  TaskPatch,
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
  metadata: AgentMetadataSnapshot | null = null;
  revision: number = 0;
  truncated: boolean = false;
  replayed: boolean = false;
  reconciled: boolean = false;
  alreadyDeleted: boolean = false;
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
  data.revision = result.revision;
  data.truncated = result.truncated;
  data.replayed = result.replayed;
  data.reconciled = result.reconciled;
  data.alreadyDeleted = result.alreadyDeleted;
  data.warnings = result.warnings;
  return data;
}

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
  return input;
}

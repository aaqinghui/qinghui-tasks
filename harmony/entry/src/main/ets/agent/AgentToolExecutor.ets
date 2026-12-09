import {
  AgentApproval,
  AgentCandidate,
  AgentChecklistItem,
  AgentMetadataSnapshot,
  AgentOperation,
  AgentOperationStatus,
  AgentProject,
  AgentTask,
  AgentTaskPage,
  AgentTaskQuery,
  AgentToolDetails,
  AgentToolFailure,
  AgentToolResult,
  TaskCompleteInput,
  TaskCreateInput,
  TaskDeleteInput,
  TaskGetInput,
  TaskListInput,
  TaskMoveInput,
  TaskPatch,
  TaskUpdateInput
} from './AgentToolModels';
import { AgentToolStore } from './AgentToolStore';
import { LunarCalendar } from '../data/LunarCalendar';
import { deviceTimeZone } from '../data/TaskModels';

const CLOCK = /^([01]\d|2[0-3]):[0-5]\d$/;
const DATE = /^\d{4}-\d{2}-\d{2}$/;
const MAX_CHECKLIST_ITEMS = 100;
const MAX_CHECKLIST_TITLE = 500;
const MAX_KANBAN_STATUS = 64;
const MAX_PARENT_DEPTH = 32;

interface RepeatConfigView {
  enabled?: boolean;
  type?: string;
  lunarMonth?: number;
  lunarDay?: number;
  lunarLeap?: boolean;
}

function invalid(message: string): AgentToolFailure {
  return new AgentToolFailure('INVALID_ARGUMENT', message);
}

function notFound(message: string): AgentToolFailure {
  return new AgentToolFailure('NOT_FOUND', message);
}

function conflict(message: string): AgentToolFailure {
  return new AgentToolFailure('VERSION_CONFLICT', message);
}

function stableChecklistId(index: number, title: string, completed: boolean): string {
  let hash = 2166136261;
  const input = `${index}|${title}|${completed}`;
  for (let cursor = 0; cursor < input.length; cursor += 1) {
    hash = Math.imul(hash ^ input.charCodeAt(cursor), 16777619) >>> 0;
  }
  return `checklist_${hash.toString(16).padStart(8, '0')}`;
}

/** Empty clears the zone; otherwise the value must resolve to a known IANA zone. */
function normalizeTimeZone(value: string | null): string {
  const zone = value === null ? '' : value.trim();
  if (zone.length === 0) {
    return '';
  }
  try {
    new Intl.DateTimeFormat('en-CA', { timeZone: zone }).format(new Date(0));
    return zone;
  } catch (_) {
    throw invalid('timezone 必须是有效的 IANA 时区');
  }
}

/** Normalize checklist items: at most 100, 500-character titles, no duplicate ids. */
function normalizeChecklist(items: AgentChecklistItem[]): AgentChecklistItem[] {
  if (items.length > MAX_CHECKLIST_ITEMS) {
    throw invalid(`清单项最多 ${MAX_CHECKLIST_ITEMS} 项`);
  }
  const result: AgentChecklistItem[] = [];
  const ids = new Set<string>();
  for (let index = 0; index < items.length; index += 1) {
    const item = items[index];
    const title = typeof item.title === 'string' ? item.title.trim() : '';
    if (title.length === 0) {
      throw invalid('清单项标题不能为空');
    }
    if (title.length > MAX_CHECKLIST_TITLE) {
      throw invalid(`清单项标题不能超过 ${MAX_CHECKLIST_TITLE} 个字符`);
    }
    const providedId = typeof item.id === 'string' ? item.id.trim() : '';
    const id = providedId.length > 0 ? providedId : stableChecklistId(index, title, item.completed === true);
    if (ids.has(id)) {
      throw invalid('清单项 id 不能重复');
    }
    ids.add(id);
    result.push(new AgentChecklistItem(id, title, item.completed === true));
  }
  return result;
}

function normalizeKanbanStatus(value: string | null): string {
  const status = value === null ? '' : value.trim();
  if (status.length > MAX_KANBAN_STATUS) {
    throw invalid(`看板状态不能超过 ${MAX_KANBAN_STATUS} 个字符`);
  }
  return status;
}

function normalizeSortOrder(value: number | null): number {
  if (value === null) {
    return 0;
  }
  if (!Number.isSafeInteger(value) || value < 0) {
    throw invalid('sortOrder 必须是非负整数');
  }
  return value;
}

/** Validate an agent-supplied lunar repeat against the task date; same rules as Android. */
function validateLunarRepeat(repeat: Object | null, dueDate: string | null): string | null {
  if (repeat === null) {
    return null;
  }
  const config = repeat as RepeatConfigView;
  if (config.enabled !== true || config.type !== 'yearly_lunar') {
    return null;
  }
  if (typeof config.lunarMonth !== 'number') {
    return '农历重复缺少月份';
  }
  if (typeof config.lunarDay !== 'number') {
    return '农历重复缺少日期';
  }
  const month = Math.floor(config.lunarMonth);
  const day = Math.floor(config.lunarDay);
  if (month < 1 || month > 12 || day < 1 || day > 30) {
    return '农历月份需在 1–12，日期需在 1–30';
  }
  const leap = config.lunarLeap === true;
  if (dueDate === null || dueDate.length === 0 || !DATE.test(dueDate)) {
    return '农历重复需要任务日期';
  }
  const lunar = LunarCalendar.fromSolar(dueDate);
  if (lunar === null) {
    return '任务日期超出农历支持范围';
  }
  if (lunar.month !== month || lunar.day !== day || lunar.isLeapMonth !== leap) {
    return '任务日期与农历重复不一致';
  }
  return null;
}

function validatePriority(priority: string): void {
  if (priority !== 'none' && priority !== 'low' && priority !== 'medium' && priority !== 'high') {
    throw invalid('priority 只能是 none、low、medium 或 high');
  }
}

function validateDate(value: string | null, name: string): void {
  if (value !== null && !DATE.test(value)) {
    throw invalid(`${name} 必须是 YYYY-MM-DD`);
  }
}

function validateClock(value: string | null, name: string): void {
  if (value !== null && !CLOCK.test(value)) {
    throw invalid(`${name} 必须是 HH:mm`);
  }
}

function validateTags(tags: string[]): void {
  for (let index = 0; index < tags.length; index += 1) {
    if (tags[index].trim().length === 0 || tags[index].length > 40) {
      throw invalid('标签名称不合法');
    }
  }
}

function validateReminders(times: string[]): void {
  for (let index = 0; index < times.length; index += 1) {
    validateClock(times[index], 'reminderTimes');
  }
}

function validateVersion(version: number): void {
  if (version < 1 || Math.floor(version) !== version) {
    throw invalid('expectedVersion 必须是正整数');
  }
}

function cloneTask(task: AgentTask): AgentTask {
  const copy = new AgentTask(task.id, task.title);
  copy.note = task.note;
  copy.url = task.url;
  copy.projectId = task.projectId;
  copy.categoryId = task.categoryId;
  copy.priority = task.priority;
  copy.pinned = task.pinned;
  copy.completed = task.completed;
  copy.status = task.status;
  copy.dueDate = task.dueDate;
  copy.dueTime = task.dueTime;
  copy.endDate = task.endDate;
  copy.endTime = task.endTime;
  copy.deadlineDate = task.deadlineDate;
  copy.timezone = task.timezone;
  copy.allDay = task.allDay;
  copy.parentId = task.parentId;
  copy.checklistItems = task.checklistItems.slice();
  copy.kanbanStatus = task.kanbanStatus;
  copy.sortOrder = task.sortOrder;
  copy.tagNames = task.tagNames.slice();
  copy.reminderTimes = task.reminderTimes.slice();
  copy.repeat = task.repeat;
  copy.version = task.version;
  copy.createdAt = task.createdAt;
  copy.updatedAt = task.updatedAt;
  copy.completedAt = task.completedAt;
  copy.deleted = task.deleted;
  copy.deletedAt = task.deletedAt;
  return copy;
}

function deterministicTaskId(operationId: string): string {
  let h1 = 2166136261;
  let h2 = 2166136261;
  let h3 = 2166136261;
  for (let index = 0; index < operationId.length; index += 1) {
    const code = operationId.charCodeAt(index);
    h1 = Math.imul(h1 ^ code, 16777619);
    h2 = Math.imul(h2 ^ (code + index), 16777619);
    h3 = Math.imul(h3 ^ (code * 31 + index), 16777619);
  }
  return `task_${(h1 >>> 0).toString(16).padStart(8, '0')}` +
    `${(h2 >>> 0).toString(16).padStart(8, '0')}` +
    `${(h3 >>> 0).toString(16).padStart(8, '0')}`;
}

export class AgentToolExecutor {
  private store: AgentToolStore;
  private now: () => number;

  constructor(store: AgentToolStore, now: () => number = () => Date.now()) {
    this.store = store;
    this.now = now;
  }

  execute(
    name: string,
    payload: Object,
    operationId: string = '',
    approval: AgentApproval = AgentApproval.none
  ): AgentToolResult {
    try {
      switch (name) {
        case 'metadata_list':
          return this.metadataList();
        case 'task_list':
          return this.taskList(payload as TaskListInput);
        case 'task_get':
          return this.taskGet((payload as TaskGetInput).taskId);
        case 'task_create':
          return this.taskCreate(payload as TaskCreateInput, operationId, approval);
        case 'task_update':
          return this.taskUpdate(payload as TaskUpdateInput, operationId, approval);
        case 'task_complete':
          return this.taskComplete(payload as TaskCompleteInput, operationId, approval);
        case 'task_move':
          return this.taskMove(payload as TaskMoveInput, operationId, approval);
        case 'task_delete':
          return this.taskDelete(payload as TaskDeleteInput, operationId, approval);
        default:
          throw invalid(`未知工具：${name}`);
      }
    } catch (error) {
      if (error instanceof AgentToolFailure) {
        const result = new AgentToolResult(false, error.code, error.message);
        result.details = error.details;
        return result;
      }
      return new AgentToolResult(false, 'INTERNAL', String(error));
    }
  }

  metadataList(): AgentToolResult {
    const result = new AgentToolResult(true);
    result.metadata = this.store.metadata();
    return result;
  }

  taskList(input: TaskListInput): AgentToolResult {
    if (input.status !== 'open' && input.status !== 'completed' && input.status !== 'all') {
      throw invalid('status 只能是 open、completed 或 all');
    }
    if (input.limit < 1 || input.limit > 1000) {
      throw invalid('limit 必须在 1 到 1000 之间');
    }
    validateDate(input.from, 'from');
    validateDate(input.to, 'to');
    const query = new AgentTaskQuery();
    query.from = input.from;
    query.to = input.to;
    query.projectId = input.projectId;
    query.categoryId = input.categoryId;
    query.status = input.status;
    query.query = input.query;
    query.limit = input.limit;
    const page: AgentTaskPage = this.store.listTasks(query);
    const result = new AgentToolResult(true);
    result.tasks = page.tasks;
    result.revision = page.revision;
    result.truncated = page.truncated;
    return result;
  }

  taskGet(taskId: string): AgentToolResult {
    if (taskId.trim().length === 0) {
      throw invalid('taskId 不能为空');
    }
    const task = this.store.getTask(taskId, false);
    if (task === undefined) {
      throw notFound('任务不存在');
    }
    const result = new AgentToolResult(true);
    result.task = task;
    return result;
  }

  taskCreate(input: TaskCreateInput, operationId: string, approval: AgentApproval): AgentToolResult {
    this.requireApproval(approval, AgentApproval.previewConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_create');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    const taskId = deterministicTaskId(opId);
    const existing = this.store.getTask(taskId, true);
    if (existing !== undefined && !existing.deleted) {
      const result = this.createResult(existing, true);
      this.saveDone(previous, opId, 'task_create', taskId, result);
      return result;
    }
    if (existing !== undefined) {
      throw new AgentToolFailure('CONFLICT', '该操作创建的任务已删除，请使用新的 operationId');
    }
    const metadata = this.store.metadata();
    this.validateProject(metadata, input.projectId);
    if (input.categoryId !== null) {
      this.validateCategory(metadata, input.categoryId);
    }
    if (input.title.trim().length === 0) {
      throw invalid('title 不能为空');
    }
    validatePriority(input.priority);
    validateDate(input.dueDate, 'dueDate');
    validateClock(input.dueTime, 'dueTime');
    validateDate(input.endDate, 'endDate');
    validateClock(input.endTime, 'endTime');
    validateDate(input.deadlineDate, 'deadlineDate');
    validateTags(input.tagNames);
    const reminders = input.reminderTimes !== null
      ? input.reminderTimes.slice()
      : (input.dueTime === null ? [] : [input.dueTime]);
    validateReminders(reminders);
    const lunarError = validateLunarRepeat(input.repeat, input.dueDate);
    if (lunarError !== null) {
      throw invalid(lunarError);
    }
    const parentId = input.parentId === null ? null : input.parentId.trim();
    this.validateParent(parentId === null || parentId.length === 0 ? null : parentId, taskId);
    const checklistItems = normalizeChecklist(input.checklistItems);
    const kanbanStatus = normalizeKanbanStatus(input.kanbanStatus);
    const sortOrder = normalizeSortOrder(input.sortOrder);
    const inputZone = normalizeTimeZone(input.timezone);
    const timezone = inputZone.length > 0 ? inputZone : deviceTimeZone();
    const allDay = input.allDay === null
      ? (input.dueTime === null && input.endTime === null)
      : input.allDay;
    const now = this.now();
    const task = new AgentTask(taskId, input.title);
    task.note = input.note;
    task.url = input.url;
    task.projectId = input.projectId;
    task.categoryId = input.categoryId;
    task.priority = input.priority;
    task.pinned = input.pinned;
    task.dueDate = input.dueDate;
    task.dueTime = input.dueTime;
    task.endDate = input.endDate;
    task.endTime = input.endTime;
    task.deadlineDate = input.deadlineDate;
    task.timezone = timezone;
    task.allDay = allDay;
    task.parentId = parentId === null || parentId.length === 0 ? null : parentId;
    task.checklistItems = checklistItems;
    task.kanbanStatus = kanbanStatus;
    task.sortOrder = sortOrder;
    task.tagNames = input.tagNames.slice();
    task.reminderTimes = reminders;
    task.repeat = input.repeat;
    task.createdAt = now;
    task.updatedAt = now;
    this.savePending(previous, opId, 'task_create', taskId, 0);
    const mutation = this.store.createTask(task);
    const result = this.createResult(mutation.task, mutation.replayed);
    this.saveDone(previous, opId, 'task_create', taskId, result);
    return result;
  }

  taskUpdate(input: TaskUpdateInput, operationId: string, approval: AgentApproval): AgentToolResult {
    this.requireApproval(approval, AgentApproval.previewConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_update');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    if (input.taskId.trim().length === 0) {
      throw invalid('taskId 不能为空');
    }
    validateVersion(input.expectedVersion);
    if (input.patch.present.length === 0) {
      throw invalid('patch 不能为空');
    }
    this.validatePatch(input.patch);
    const current = this.store.getTask(input.taskId, false);
    if (current === undefined) {
      throw notFound('任务不存在');
    }
    if (input.patch.has('parentId')) {
      const parentId = input.patch.parentId === null ? null : input.patch.parentId.trim();
      this.validateParent(parentId === null || parentId.length === 0 ? null : parentId, input.taskId);
    }
    if (input.patch.has('repeat')) {
      const dueDate = input.patch.has('dueDate') ? input.patch.dueDate : current.dueDate;
      const lunarError = validateLunarRepeat(input.patch.repeat, dueDate);
      if (lunarError !== null) {
        throw invalid(lunarError);
      }
    }
    if (input.patch.has('dueDate') && input.patch.dueDate === null && current.repeat !== null &&
      (current.repeat as RepeatConfigView).type === 'yearly_lunar') {
      throw invalid('农历重复需要任务日期');
    }
    const metadata = this.store.metadata();
    if (input.patch.has('projectId') && input.patch.projectId !== null) {
      this.validateProject(metadata, input.patch.projectId);
    }
    if (input.patch.has('categoryId') && input.patch.categoryId !== null) {
      this.validateCategory(metadata, input.patch.categoryId);
    }
    this.savePending(previous, opId, 'task_update', input.taskId, input.expectedVersion);
    if (this.patchApplied(current, input.patch)) {
      const result = this.mutationResult(current, metadata.revision, true);
      this.saveDone(previous, opId, 'task_update', input.taskId, result);
      return result;
    }
    if (current.version !== input.expectedVersion) {
      throw conflict('任务版本已变化，请重新读取后再试');
    }
    const updated = this.applyPatch(current, input.patch);
    const mutation = this.store.updateTask(updated, input.expectedVersion);
    const result = this.mutationResult(mutation.task, mutation.revision, false);
    this.saveDone(previous, opId, 'task_update', input.taskId, result);
    return result;
  }

  taskComplete(input: TaskCompleteInput, operationId: string, approval: AgentApproval): AgentToolResult {
    this.requireApproval(approval, AgentApproval.explicitConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_complete');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    if (input.taskId.trim().length === 0) {
      throw invalid('taskId 不能为空');
    }
    validateVersion(input.expectedVersion);
    const current = this.store.getTask(input.taskId, false);
    if (current === undefined) {
      throw notFound('任务不存在');
    }
    this.savePending(previous, opId, 'task_complete', input.taskId, input.expectedVersion);
    if (current.completed === input.completed) {
      const result = this.mutationResult(current, this.store.metadata().revision, true);
      this.saveDone(previous, opId, 'task_complete', input.taskId, result);
      return result;
    }
    if (current.version !== input.expectedVersion) {
      throw conflict('任务版本已变化，请重新读取后再试');
    }
    const updated = cloneTask(current);
    updated.completed = input.completed;
    updated.status = input.completed ? 'completed' : 'open';
    updated.completedAt = input.completed ? this.now() : null;
    updated.updatedAt = this.now();
    const mutation = this.store.updateTask(updated, input.expectedVersion);
    const result = this.mutationResult(mutation.task, mutation.revision, false);
    this.saveDone(previous, opId, 'task_complete', input.taskId, result);
    return result;
  }

  taskMove(input: TaskMoveInput, operationId: string, approval: AgentApproval): AgentToolResult {
    this.requireApproval(approval, AgentApproval.explicitConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_move');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    if (input.taskId.trim().length === 0 || input.projectId.trim().length === 0) {
      throw invalid('taskId 和 projectId 不能为空');
    }
    validateVersion(input.expectedVersion);
    const metadata = this.store.metadata();
    this.validateProject(metadata, input.projectId);
    const current = this.store.getTask(input.taskId, false);
    if (current === undefined) {
      throw notFound('任务不存在');
    }
    this.savePending(previous, opId, 'task_move', input.taskId, input.expectedVersion);
    if (current.projectId === input.projectId) {
      const result = this.mutationResult(current, metadata.revision, true);
      this.saveDone(previous, opId, 'task_move', input.taskId, result);
      return result;
    }
    if (current.version !== input.expectedVersion) {
      throw conflict('任务版本已变化，请重新读取后再试');
    }
    const updated = cloneTask(current);
    updated.projectId = input.projectId;
    updated.updatedAt = this.now();
    const mutation = this.store.updateTask(updated, input.expectedVersion);
    const result = this.mutationResult(mutation.task, mutation.revision, false);
    this.saveDone(previous, opId, 'task_move', input.taskId, result);
    return result;
  }

  taskDelete(input: TaskDeleteInput, operationId: string, approval: AgentApproval): AgentToolResult {
    this.requireApproval(approval, AgentApproval.explicitConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_delete');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    if (input.taskId.trim().length === 0) {
      throw invalid('taskId 不能为空');
    }
    validateVersion(input.expectedVersion);
    const current = this.store.getTask(input.taskId, true);
    if (current === undefined) {
      throw notFound('任务不存在');
    }
    this.savePending(previous, opId, 'task_delete', input.taskId, input.expectedVersion);
    if (current.deleted) {
      const result = new AgentToolResult(true);
      result.alreadyDeleted = true;
      result.revision = this.store.metadata().revision;
      this.saveDone(previous, opId, 'task_delete', input.taskId, result);
      return result;
    }
    if (current.version !== input.expectedVersion) {
      throw conflict('任务版本已变化，请重新读取后再试');
    }
    const mutation = this.store.deleteTask(input.taskId, input.expectedVersion);
    if (mutation === undefined) {
      throw notFound('任务不存在');
    }
    const result = new AgentToolResult(true);
    result.alreadyDeleted = false;
    result.revision = mutation.revision;
    this.saveDone(previous, opId, 'task_delete', input.taskId, result);
    return result;
  }

  private createResult(task: AgentTask, replayed: boolean): AgentToolResult {
    const result = new AgentToolResult(true);
    result.task = task;
    result.replayed = replayed;
    return result;
  }

  private mutationResult(task: AgentTask, revision: number, reconciled: boolean): AgentToolResult {
    const result = new AgentToolResult(true);
    result.task = task;
    result.revision = revision;
    result.reconciled = reconciled;
    return result;
  }

  private replayed(operation: AgentOperation): AgentToolResult {
    const stored = operation.result as AgentToolResult;
    if (stored === null || stored === undefined) {
      throw new AgentToolFailure('INTERNAL', '操作已完成但缺少结果');
    }
    const result = new AgentToolResult(true);
    result.task = stored.task;
    result.tasks = stored.tasks;
    result.metadata = stored.metadata;
    result.revision = stored.revision;
    result.truncated = stored.truncated;
    result.warnings = stored.warnings;
    if (operation.tool === 'task_create') {
      result.replayed = true;
    } else if (operation.tool === 'task_delete') {
      result.alreadyDeleted = true;
    } else {
      result.reconciled = true;
    }
    return result;
  }

  private loadOperation(operationId: string, tool: string): AgentOperation | undefined {
    const operation = this.store.getOperation(operationId);
    if (operation !== undefined && operation.tool !== tool) {
      throw invalid('operationId 已用于其他工具');
    }
    return operation;
  }

  private savePending(
    previous: AgentOperation | undefined,
    operationId: string,
    tool: string,
    taskId: string,
    expectedVersion: number
  ): void {
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return;
    }
    this.store.putOperation(new AgentOperation(
      operationId,
      tool,
      AgentOperationStatus.pending,
      taskId,
      expectedVersion,
      null,
      '',
      this.now()
    ));
  }

  private saveDone(
    previous: AgentOperation | undefined,
    operationId: string,
    tool: string,
    taskId: string,
    result: AgentToolResult
  ): void {
    this.store.putOperation(new AgentOperation(
      operationId,
      tool,
      AgentOperationStatus.done,
      taskId,
      previous === undefined ? 0 : previous.expectedVersion,
      result,
      '',
      this.now()
    ));
  }

  private patchApplied(task: AgentTask, patch: TaskPatch): boolean {
    if (patch.has('title') && patch.title !== null && task.title !== patch.title) {
      return false;
    }
    if (patch.has('note') && patch.note !== null && task.note !== patch.note) {
      return false;
    }
    if (patch.has('url') && task.url !== patch.url) {
      return false;
    }
    if (patch.has('priority') && patch.priority !== null && task.priority !== patch.priority) {
      return false;
    }
    if (patch.has('pinned') && patch.pinned !== null && task.pinned !== patch.pinned) {
      return false;
    }
    if (patch.has('dueDate') && task.dueDate !== patch.dueDate) {
      return false;
    }
    if (patch.has('dueTime') && task.dueTime !== patch.dueTime) {
      return false;
    }
    if (patch.has('endDate') && task.endDate !== patch.endDate) {
      return false;
    }
    if (patch.has('endTime') && task.endTime !== patch.endTime) {
      return false;
    }
    if (patch.has('deadlineDate') && task.deadlineDate !== patch.deadlineDate) {
      return false;
    }
    if (patch.has('timezone') && task.timezone !== normalizeTimeZone(patch.timezone)) {
      return false;
    }
    if (patch.has('allDay') && patch.allDay !== null && task.allDay !== patch.allDay) {
      return false;
    }
    if (patch.has('projectId') && patch.projectId !== null && task.projectId !== patch.projectId) {
      return false;
    }
    if (patch.has('categoryId') && task.categoryId !== patch.categoryId) {
      return false;
    }
    if (patch.has('parentId')) {
      const parentId = patch.parentId === null ? null : patch.parentId.trim();
      if (task.parentId !== (parentId === null || parentId.length === 0 ? null : parentId)) {
        return false;
      }
    }
    if (patch.has('checklistItems') && patch.checklistItems !== null &&
      !sameChecklist(task.checklistItems, normalizeChecklist(patch.checklistItems))) {
      return false;
    }
    if (patch.has('kanbanStatus') && task.kanbanStatus !== normalizeKanbanStatus(patch.kanbanStatus)) {
      return false;
    }
    if (patch.has('sortOrder') && task.sortOrder !== normalizeSortOrder(patch.sortOrder)) {
      return false;
    }
    if (patch.has('tagNames') && patch.tagNames !== null && !sameStringList(task.tagNames, patch.tagNames)) {
      return false;
    }
    if (patch.has('reminderTimes') && patch.reminderTimes !== null &&
      !sameStringList(task.reminderTimes, patch.reminderTimes)) {
      return false;
    }
    return true;
  }

  private applyPatch(task: AgentTask, patch: TaskPatch): AgentTask {
    const updated = cloneTask(task);
    updated.updatedAt = this.now();
    if (patch.has('title') && patch.title !== null) {
      updated.title = patch.title;
    }
    if (patch.has('note') && patch.note !== null) {
      updated.note = patch.note;
    }
    if (patch.has('url')) {
      updated.url = patch.url;
    }
    if (patch.has('priority') && patch.priority !== null) {
      updated.priority = patch.priority;
    }
    if (patch.has('pinned') && patch.pinned !== null) {
      updated.pinned = patch.pinned;
    }
    if (patch.has('dueDate')) {
      updated.dueDate = patch.dueDate;
    }
    if (patch.has('dueTime')) {
      updated.dueTime = patch.dueTime;
    }
    if (patch.has('endDate')) {
      updated.endDate = patch.endDate;
    }
    if (patch.has('endTime')) {
      updated.endTime = patch.endTime;
    }
    if (patch.has('deadlineDate')) {
      updated.deadlineDate = patch.deadlineDate;
    }
    if (patch.has('timezone')) {
      updated.timezone = normalizeTimeZone(patch.timezone);
    }
    if (patch.has('allDay') && patch.allDay !== null) {
      updated.allDay = patch.allDay;
    }
    if (patch.has('projectId') && patch.projectId !== null) {
      updated.projectId = patch.projectId;
    }
    if (patch.has('categoryId')) {
      updated.categoryId = patch.categoryId;
    }
    if (patch.has('parentId')) {
      const parentId = patch.parentId === null ? null : patch.parentId.trim();
      updated.parentId = parentId === null || parentId.length === 0 ? null : parentId;
    }
    if (patch.has('checklistItems') && patch.checklistItems !== null) {
      updated.checklistItems = normalizeChecklist(patch.checklistItems);
    }
    if (patch.has('kanbanStatus')) {
      updated.kanbanStatus = normalizeKanbanStatus(patch.kanbanStatus);
    }
    if (patch.has('sortOrder')) {
      updated.sortOrder = normalizeSortOrder(patch.sortOrder);
    }
    if (patch.has('tagNames') && patch.tagNames !== null) {
      updated.tagNames = patch.tagNames.slice();
    }
    if (patch.has('reminderTimes') && patch.reminderTimes !== null) {
      updated.reminderTimes = patch.reminderTimes.slice();
    }
    if (patch.has('repeat')) {
      updated.repeat = patch.repeat;
    }
    if ((patch.has('dueTime') || patch.has('endTime')) && !patch.has('allDay')) {
      updated.allDay = (updated.dueTime === null || updated.dueTime.length === 0) &&
        (updated.endTime === null || updated.endTime.length === 0);
    }
    return updated;
  }

  private validatePatch(patch: TaskPatch): void {
    const allowed = [
      'title', 'note', 'url', 'priority', 'pinned', 'dueDate', 'dueTime',
      'endDate', 'endTime', 'deadlineDate', 'timezone', 'allDay',
      'projectId', 'categoryId',
      'parentId', 'checklistItems', 'kanbanStatus', 'sortOrder',
      'tagNames', 'reminderTimes', 'repeat'
    ];
    for (let index = 0; index < patch.present.length; index += 1) {
      if (allowed.indexOf(patch.present[index]) < 0) {
        throw invalid(`不支持的字段：${patch.present[index]}`);
      }
    }
    if (patch.has('timezone')) {
      normalizeTimeZone(patch.timezone);
    }
    if (patch.has('allDay') && patch.allDay !== null && typeof patch.allDay !== 'boolean') {
      throw invalid('allDay 必须是布尔值');
    }
    if (patch.has('title') && (patch.title === null || patch.title.trim().length === 0)) {
      throw invalid('title 不能为空');
    }
    if (patch.has('priority') && patch.priority !== null) {
      validatePriority(patch.priority);
    }
    if (patch.has('dueDate')) {
      validateDate(patch.dueDate, 'dueDate');
    }
    if (patch.has('dueTime')) {
      validateClock(patch.dueTime, 'dueTime');
    }
    if (patch.has('endDate')) {
      validateDate(patch.endDate, 'endDate');
    }
    if (patch.has('endTime')) {
      validateClock(patch.endTime, 'endTime');
    }
    if (patch.has('deadlineDate')) {
      validateDate(patch.deadlineDate, 'deadlineDate');
    }
    if (patch.has('projectId') && (patch.projectId === null || patch.projectId.trim().length === 0)) {
      throw invalid('projectId 不能为空');
    }
    if (patch.has('checklistItems')) {
      if (patch.checklistItems === null) {
        throw invalid('checklistItems 必须是数组');
      }
      normalizeChecklist(patch.checklistItems);
    }
    if (patch.has('kanbanStatus')) {
      normalizeKanbanStatus(patch.kanbanStatus);
    }
    if (patch.has('sortOrder')) {
      normalizeSortOrder(patch.sortOrder);
    }
    if (patch.has('tagNames') && patch.tagNames !== null) {
      validateTags(patch.tagNames);
    }
    if (patch.has('reminderTimes') && patch.reminderTimes !== null) {
      validateReminders(patch.reminderTimes);
    }
  }

  private validateProject(snapshot: AgentMetadataSnapshot, projectId: string): void {
    let project: AgentProject | undefined = undefined;
    for (let index = 0; index < snapshot.projects.length; index += 1) {
      if (snapshot.projects[index].id === projectId) {
        project = snapshot.projects[index];
        break;
      }
    }
    if (project === undefined) {
      const details = new AgentToolDetails();
      for (let index = 0; index < snapshot.projects.length; index += 1) {
        details.projects.push(new AgentCandidate(snapshot.projects[index].id, snapshot.projects[index].name));
      }
      throw new AgentToolFailure('PROJECT_NOT_FOUND', `清单不存在：${projectId}`, details);
    }
    if (project.archived) {
      throw invalid(`清单已归档：${projectId}`);
    }
  }

  private validateCategory(snapshot: AgentMetadataSnapshot, categoryId: string): void {
    for (let index = 0; index < snapshot.categories.length; index += 1) {
      if (snapshot.categories[index].id === categoryId) {
        return;
      }
    }
    const details = new AgentToolDetails();
    for (let index = 0; index < snapshot.categories.length; index += 1) {
      details.categories.push(new AgentCandidate(snapshot.categories[index].id, snapshot.categories[index].name));
    }
    throw new AgentToolFailure('CATEGORY_NOT_FOUND', `分类不存在：${categoryId}`, details);
  }

  /** A parent must exist, must not be the task itself, and its chain must not loop or exceed 32 hops. */
  private validateParent(parentId: string | null, taskId: string): void {
    if (parentId === null) {
      return;
    }
    if (parentId === taskId) {
      throw invalid('父任务不能是任务自身');
    }
    const direct = this.store.getTask(parentId, false);
    if (direct === undefined || direct.deleted) {
      throw new AgentToolFailure('PARENT_NOT_FOUND', `父任务不存在：${parentId}`);
    }
    let cursor: string | null = parentId;
    const visited = new Set<string>();
    let depth = 0;
    while (cursor !== null) {
      if (cursor === taskId) {
        throw invalid('父任务不能形成循环');
      }
      if (visited.has(cursor)) {
        throw invalid('父任务链存在循环');
      }
      visited.add(cursor);
      depth += 1;
      if (depth > MAX_PARENT_DEPTH) {
        throw invalid('父任务层级不能超过 32 层');
      }
      const ancestor = this.store.getTask(cursor, false);
      if (ancestor === undefined || ancestor.deleted) {
        break;
      }
      cursor = ancestor.parentId;
    }
  }

  private requireApproval(actual: AgentApproval, required: AgentApproval): void {
    if (actual < required) {
      throw new AgentToolFailure('APPROVAL_REQUIRED', '需要用户确认后才能执行');
    }
  }

  private requireOperationId(operationId: string): string {
    const value = operationId.trim();
    if (value.length === 0) {
      throw invalid('operationId 不能为空');
    }
    return value;
  }
}

function sameStringList(left: string[], right: string[]): boolean {
  if (left.length !== right.length) {
    return false;
  }
  for (let index = 0; index < left.length; index += 1) {
    if (left[index] !== right[index]) {
      return false;
    }
  }
  return true;
}

function sameChecklist(left: AgentChecklistItem[], right: AgentChecklistItem[]): boolean {
  if (left.length !== right.length) {
    return false;
  }
  for (let index = 0; index < left.length; index += 1) {
    if (left[index].id !== right[index].id || left[index].title !== right[index].title ||
      left[index].completed !== right[index].completed) {
      return false;
    }
  }
  return true;
}

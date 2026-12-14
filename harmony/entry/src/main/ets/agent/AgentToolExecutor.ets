// HarmonyOS Agent tool executor: validates model-supplied arguments and applies them to the
// local task store. Mirrors app/src/main/java/com/qinghui/tasks/agent/AgentToolExecutor.kt.
// Numeric limits come from QhControlPolicy; error codes are local constants, and the conflict
// code is hardcoded here while Android uses QhControlPolicy.agentConflictCode. Writes require
// approval, are idempotent per operationId, and external calendar ids (prefix `external::`) are
// read-only projections that must never reach writes.
import {
  AgentApproval,
  AgentBatchFailure,
  AgentBatchTarget,
  AgentCandidate,
  AgentCategory,
  AgentChecklistItem,
  AgentExternalMeta,
  AgentFilter,
  AgentMetadataSnapshot,
  AgentOperation,
  AgentOperationStatus,
  AgentProject,
  AgentTag,
  AgentTask,
  AgentTaskPage,
  AgentTaskQuery,
  AgentToolDetails,
  AgentToolFailure,
  AgentToolResult,
  CategoryCreateInput,
  CategoryDeleteInput,
  CategoryUpdateInput,
  FilterCreateInput,
  FilterDeleteInput,
  FilterUpdateInput,
  ProjectCreateInput,
  ProjectUpdateInput,
  TagCreateInput,
  TagDeleteInput,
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
import { AgentToolStore } from './AgentToolStore';
import { LunarCalendar } from '../data/LunarCalendar';
import { syncRepeatDateAnchor, sanitizeInheritedRepeatProjectOverrides } from '../data/RepeatProjection';
import { deviceTimeZone } from '../data/TaskModels';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

// `CLOCK`/`DATE` require canonical zero-padded forms; loose parsing would accept `9:00` or
// out-of-range components and store values other clients cannot read.
const CLOCK = /^([01]\d|2[0-3]):[0-5]\d$/;
const DATE = /^\d{4}-\d{2}-\d{2}$/;
const MAX_CHECKLIST_ITEMS = QhControlPolicy.agentMaxChecklistItems;
const MAX_CHECKLIST_TITLE = QhControlPolicy.agentMaxChecklistTitle;
const MAX_KANBAN_STATUS = QhControlPolicy.agentMaxKanbanStatus;
const MAX_PARENT_DEPTH = QhControlPolicy.agentMaxParentDepth;
const MAX_BATCH_TASKS = QhControlPolicy.agentMaxBatch;
const COLOR_PATTERN = /^#([a-fA-F0-9]{6}|[a-fA-F0-9]{8})$/;
const FILTER_DATE_SCOPES = ['All', 'Today', 'Overdue', 'Next7Days', 'NoDate'];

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

// Deterministic so a retried call with the same title/position keeps the same checklist id;
// random ids would make every replay look like a different checklist.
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

function metadataName(value: string, max: number): string {
  const name = value.trim();
  if (name.length === 0 || name.length > max) {
    throw invalid(`名称需为 1 到 ${max} 个字符`);
  }
  return name;
}

function metadataColor(value: string | null, fallback: string): string {
  const color = value === null || value.trim().length === 0 ? fallback : value.trim();
  if (!COLOR_PATTERN.test(color)) {
    throw invalid('颜色必须是 #RRGGBB 或 #AARRGGBB');
  }
  return color;
}

/** Project icons are not part of the local model or the HTTP project contract. */
function rejectProjectIcon(icon: string | null): void {
  if (icon !== null && icon.trim().length > 0) {
    throw new AgentToolFailure('UNSUPPORTED_FIELD', '清单暂不支持图标');
  }
}

interface FilterCriteriaData {
  projectId: string;
  categoryId: string;
  tagId: string;
  priority: string;
  dateScope: string;
  includeCompleted: boolean;
}

function validateFilterCriteria(raw: Object | null): Object {
  if (raw === null) {
    throw invalid('criteria 不能为空');
  }
  const values = raw as FilterCriteriaData;
  const allowed = ['projectId', 'categoryId', 'tagId', 'priority', 'dateScope', 'includeCompleted'];
  Object.keys(raw).forEach((key: string) => {
    if (allowed.indexOf(key) < 0) {
      throw invalid(`不支持的筛选条件：${key}`);
    }
  });
  const dateScope = values.dateScope === undefined ? 'All' : values.dateScope;
  if (FILTER_DATE_SCOPES.indexOf(dateScope) < 0) {
    throw invalid('dateScope 不合法');
  }
  const priority = values.priority === undefined ? '全部' : values.priority;
  if (['全部', 'none', 'low', 'medium', 'high'].indexOf(priority) < 0) {
    throw invalid('priority 不合法');
  }
  if (values.includeCompleted !== undefined && typeof values.includeCompleted !== 'boolean') {
    throw invalid('includeCompleted 必须是布尔值');
  }
  const criteria: FilterCriteriaData = {
    projectId: values.projectId === undefined ? '全部' : values.projectId,
    categoryId: values.categoryId === undefined ? '全部' : values.categoryId,
    tagId: values.tagId === undefined ? '全部' : values.tagId,
    priority: priority,
    dateScope: dateScope,
    includeCompleted: values.includeCompleted === true
  };
  return criteria;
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

// Maps an operationId to a stable task id so a host retry after a timeout finds the task it
// already created instead of inserting a duplicate (idempotent create).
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
    // The bridge is synchronous and must always return a result object: expected failures
    // become stable codes, unexpected exceptions become INTERNAL instead of escaping ArkWeb.
    try {
      switch (name) {
        case 'metadata_list':
          return this.metadataList();
        case 'task_list':
          return this.taskList(payload as TaskListInput);
        case 'task_get':
          return this.taskGet(payload as TaskGetInput);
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
        case 'task_restore':
          return this.taskRestore(payload as TaskRestoreInput, operationId, approval);
        case 'task_purge':
          return this.taskPurge(payload as TaskPurgeInput, operationId, approval);
        case 'task_batch_reschedule':
          return this.taskBatchReschedule(payload as TaskBatchRescheduleInput, operationId, approval);
        case 'task_batch_move':
          return this.taskBatchMove(payload as TaskBatchMoveInput, operationId, approval);
        case 'project_create':
          return this.projectCreate(payload as ProjectCreateInput, operationId, approval);
        case 'project_update':
          return this.projectUpdate(payload as ProjectUpdateInput, operationId, approval);
        case 'category_create':
          return this.categoryCreate(payload as CategoryCreateInput, operationId, approval);
        case 'category_update':
          return this.categoryUpdate(payload as CategoryUpdateInput, operationId, approval);
        case 'category_delete':
          return this.categoryDelete(payload as CategoryDeleteInput, operationId, approval);
        case 'tag_create':
          return this.tagCreate(payload as TagCreateInput, operationId, approval);
        case 'tag_update':
          return this.tagUpdate(payload as TagUpdateInput, operationId, approval);
        case 'tag_delete':
          return this.tagDelete(payload as TagDeleteInput, operationId, approval);
        case 'filter_create':
          return this.filterCreate(payload as FilterCreateInput, operationId, approval);
        case 'filter_update':
          return this.filterUpdate(payload as FilterUpdateInput, operationId, approval);
        case 'filter_delete':
          return this.filterDelete(payload as FilterDeleteInput, operationId, approval);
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
    // status/limits are validated here because the bridge accepts arbitrary JSON; the store
    // additionally decides whether external events are eligible for this query.
    if (input.status !== 'open' && input.status !== 'completed' && input.status !== 'all' &&
      input.status !== 'deleted') {
      throw invalid('status 只能是 open、completed、all 或 deleted');
    }
    if (input.limit < 1 || input.limit > QhControlPolicy.agentMaxListTotal) {
      throw invalid('limit 必须在 1 到 ' + QhControlPolicy.agentMaxListTotal + ' 之间');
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
    result.externalEvents = page.externalEvents;
    const external = new AgentExternalMeta();
    external.status = page.externalStatus;
    external.from = page.externalFrom;
    external.to = page.externalTo;
    external.truncated = page.externalTruncated;
    external.readOnly = true;
    external.available = page.externalStatus === 'ok' || page.externalStatus === 'syncing';
    external.reason = page.externalReason;
    external.fetchedAt = page.externalFetchedAt;
    external.coverageFrom = page.externalCoverageFrom;
    external.coverageTo = page.externalCoverageTo;
    result.external = external;
    result.warnings = page.warnings;
    return result;
  }

  taskGet(input: TaskGetInput): AgentToolResult {
    // `external::` ids are resolved from the preloaded read-only snapshot, never from the
    // task table; the result carries `externalEvent` so the UI renders a read-only card.
    if (input.taskId.trim().length === 0) {
      throw invalid('taskId 不能为空');
    }
    if (input.taskId.startsWith('external::')) {
      const external = this.store.getExternalEvent(input.taskId);
      if (external === undefined) {
        throw notFound('外部日程不存在');
      }
      const result = new AgentToolResult(true);
      result.externalEvent = external;
      return result;
    }
    const task = this.store.getTask(input.taskId, input.includeDeleted === true);
    if (task === undefined) {
      throw notFound('任务不存在');
    }
    const result = new AgentToolResult(true);
    result.task = task;
    return result;
  }

  taskCreate(input: TaskCreateInput, operationId: string, approval: AgentApproval): AgentToolResult {
    // Read-only ids are rejected before the approval gate: showing an approval sheet for an
    // operation that can never succeed would mislead the user.
    this.rejectReadOnlyTaskId(input.parentId === null ? '' : input.parentId);
    this.requireApproval(approval, AgentApproval.previewConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_create');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    const taskId = deterministicTaskId(opId);
    const existing = this.store.getTask(taskId, true);
    // Same operationId already produced a live task: this is a retry, return it as replayed.
    // A deleted task with that id cannot be reused because restoring it would resurrect the
    // user's deleted data, so force a fresh operationId instead.
    if (existing !== undefined && !existing.deleted) {
      const result = this.createResult(existing, true);
      this.saveDone(previous, opId, 'task_create', taskId, result);
      return result;
    }
    if (existing !== undefined) {
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '该操作创建的任务已删除，请使用新的 operationId');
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
    if (typeof input.pinned !== 'boolean') {
      throw invalid('pinned 必须是布尔值');
    }
    if (input.allDay !== null && typeof input.allDay !== 'boolean') {
      throw invalid('allDay 必须是布尔值');
    }
    if (typeof input.timezone !== 'string') {
      throw invalid('timezone 必须是字符串');
    }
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
    this.validateKanbanStatus(metadata, input.projectId, kanbanStatus);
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
    // taskId and parentId may both point at an external event; reject either before approval.
    this.rejectReadOnlyTaskId(input.taskId);
    this.rejectReadOnlyTaskId(input.patch.parentId === null ? '' : input.patch.parentId);
    this.requireApproval(approval, AgentApproval.previewConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_update');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    if (input.taskId.trim().length === 0) {
      throw invalid('taskId 不能为空');
    }
    this.rejectReadOnlyTaskId(input.taskId);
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
    if (input.patch.has('kanbanStatus')) {
      const targetProject = input.patch.projectId !== null && input.patch.projectId !== undefined
        ? input.patch.projectId : current.projectId;
      this.validateKanbanStatus(metadata, targetProject, normalizeKanbanStatus(input.patch.kanbanStatus));
    }
    this.savePending(previous, opId, 'task_update', input.taskId, input.expectedVersion);
    // Retry reconciliation: if every requested field already equals the stored value, the
    // mutation happened even though `expectedVersion` no longer matches (the retry read a
    // newer version). Report success without writing, so a lost response is not an error.
    if (this.patchApplied(current, input.patch)) {
      const result = this.mutationResult(current, metadata.revision, true);
      this.saveDone(previous, opId, 'task_update', input.taskId, result);
      return result;
    }
    if (current.version !== input.expectedVersion) {
      throw conflict('任务版本已变化，请重新读取后再试');
    }
    const updated = this.applyPatch(current, input.patch);
    const moved = input.patch.has('projectId') && input.patch.projectId !== null &&
      updated.projectId !== current.projectId
      ? this.moveTaskToProject(metadata, updated, updated.projectId, true)
      : updated;
    const mutation = this.store.updateTask(moved, input.expectedVersion);
    const result = this.mutationResult(mutation.task, mutation.revision, false);
    this.saveDone(previous, opId, 'task_update', input.taskId, result);
    return result;
  }

  taskComplete(input: TaskCompleteInput, operationId: string, approval: AgentApproval): AgentToolResult {
    this.rejectReadOnlyTaskId(input.taskId);
    this.requireApproval(approval, AgentApproval.explicitConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_complete');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    if (input.taskId.trim().length === 0) {
      throw invalid('taskId 不能为空');
    }
    this.rejectReadOnlyTaskId(input.taskId);
    validateVersion(input.expectedVersion);
    const current = this.store.getTask(input.taskId, false);
    if (current === undefined) {
      throw notFound('任务不存在');
    }
    this.savePending(previous, opId, 'task_complete', input.taskId, input.expectedVersion);
    // Already in the requested state: success even if the version moved on, same reasoning
    // as task_update's reconciliation.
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
    this.rejectReadOnlyTaskId(input.taskId);
    this.requireApproval(approval, AgentApproval.explicitConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_move');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    if (input.taskId.trim().length === 0 || input.projectId.trim().length === 0) {
      throw invalid('taskId 和 projectId 不能为空');
    }
    this.rejectReadOnlyTaskId(input.taskId);
    validateVersion(input.expectedVersion);
    const metadata = this.store.metadata();
    this.validateProject(metadata, input.projectId);
    const current = this.store.getTask(input.taskId, false);
    if (current === undefined) {
      throw notFound('任务不存在');
    }
    this.savePending(previous, opId, 'task_move', input.taskId, input.expectedVersion);
    // Moving to the current project is an idempotent no-op, not a version conflict.
    if (current.projectId === input.projectId) {
      const result = this.mutationResult(current, metadata.revision, true);
      this.saveDone(previous, opId, 'task_move', input.taskId, result);
      return result;
    }
    if (current.version !== input.expectedVersion) {
      throw conflict('任务版本已变化，请重新读取后再试');
    }
    const updated = this.moveTaskToProject(metadata, current, input.projectId);
    updated.updatedAt = this.now();
    const mutation = this.store.updateTask(updated, input.expectedVersion);
    const result = this.mutationResult(mutation.task, mutation.revision, false);
    this.saveDone(previous, opId, 'task_move', input.taskId, result);
    return result;
  }

  taskDelete(input: TaskDeleteInput, operationId: string, approval: AgentApproval): AgentToolResult {
    this.rejectReadOnlyTaskId(input.taskId);
    this.requireApproval(approval, AgentApproval.explicitConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_delete');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    if (input.taskId.trim().length === 0) {
      throw invalid('taskId 不能为空');
    }
    this.rejectReadOnlyTaskId(input.taskId);
    validateVersion(input.expectedVersion);
    const current = this.store.getTask(input.taskId, true);
    if (current === undefined) {
      throw notFound('任务不存在');
    }
    this.savePending(previous, opId, 'task_delete', input.taskId, input.expectedVersion);
    // Soft delete is idempotent: a retry after the tombstone exists reports alreadyDeleted
    // instead of failing version validation on the deleted row.
    if (current.deleted) {
      const result = new AgentToolResult(true);
      result.deleted = true;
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
    result.deleted = true;
    result.alreadyDeleted = false;
    result.revision = mutation.revision;
    this.saveDone(previous, opId, 'task_delete', input.taskId, result);
    return result;
  }

  taskRestore(input: TaskRestoreInput, operationId: string, approval: AgentApproval): AgentToolResult {
    this.rejectReadOnlyTaskId(input.taskId);
    this.requireApproval(approval, AgentApproval.explicitConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_restore');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    if (input.taskId.trim().length === 0) {
      throw invalid('taskId 不能为空');
    }
    this.rejectReadOnlyTaskId(input.taskId);
    validateVersion(input.expectedVersion);
    const current = this.store.getTask(input.taskId, true);
    if (current === undefined) {
      throw notFound('任务不存在');
    }
    this.savePending(previous, opId, 'task_restore', input.taskId, input.expectedVersion);
    // Restoring a live task is a reconciled success; only a deleted row needs a versioned write.
    if (!current.deleted) {
      const result = this.mutationResult(current, this.store.metadata().revision, true);
      this.saveDone(previous, opId, 'task_restore', input.taskId, result);
      return result;
    }
    if (current.version !== input.expectedVersion) {
      throw conflict('任务版本已变化，请重新读取后再试');
    }
    const mutation = this.store.restoreTask(input.taskId, input.expectedVersion);
    const result = this.mutationResult(mutation.task, mutation.revision, false);
    this.saveDone(previous, opId, 'task_restore', input.taskId, result);
    return result;
  }

  taskPurge(input: TaskPurgeInput, operationId: string, approval: AgentApproval): AgentToolResult {
    this.rejectReadOnlyTaskId(input.taskId);
    this.requireApproval(approval, AgentApproval.explicitConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_purge');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    if (input.taskId.trim().length === 0) {
      throw invalid('taskId 不能为空');
    }
    this.rejectReadOnlyTaskId(input.taskId);
    validateVersion(input.expectedVersion);
    const current = this.store.getTask(input.taskId, true);
    if (current === undefined) {
      throw notFound('任务不存在');
    }
    if (!current.deleted) {
      // Purge is only allowed from the trash; refusing here protects live data from a stale
      // or malicious model call even though the tool description says "recently deleted".
      throw invalid('任务不在最近删除中');
    }
    this.savePending(previous, opId, 'task_purge', input.taskId, input.expectedVersion);
    if (current.version !== input.expectedVersion) {
      throw conflict('任务版本已变化，请重新读取后再试');
    }
    const mutation = this.store.purgeTask(input.taskId, input.expectedVersion);
    const result = new AgentToolResult(true);
    result.purged = true;
    result.alreadyPurged = mutation.replayed;
    result.revision = mutation.revision;
    this.saveDone(previous, opId, 'task_purge', input.taskId, result);
    return result;
  }

  taskBatchReschedule(input: TaskBatchRescheduleInput, operationId: string,
    approval: AgentApproval): AgentToolResult {
    this.rejectReadOnlyBatchTargets(input.tasks);
    this.requireApproval(approval, AgentApproval.explicitConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_batch_reschedule');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    this.validateBatchTargets(input.tasks);
    validateDate(input.dueDate, 'dueDate');
    if (input.dueDate.length === 0) {
      throw invalid('dueDate 不能为空');
    }
    const patch = new TaskPatch();
    patch.dueDate = input.dueDate;
    patch.mark('dueDate');
    if (input.hasDueTime) {
      validateClock(input.dueTime, 'dueTime');
      patch.dueTime = input.dueTime;
      patch.mark('dueTime');
    }
    if (input.hasEndDate) {
      validateDate(input.endDate, 'endDate');
      patch.endDate = input.endDate;
      patch.mark('endDate');
    }
    if (input.hasEndTime) {
      validateClock(input.endTime, 'endTime');
      patch.endTime = input.endTime;
      patch.mark('endTime');
    }
    if (input.hasTimezone) {
      normalizeTimeZone(input.timezone);
      patch.timezone = input.timezone;
      patch.mark('timezone');
    }
    this.savePending(previous, opId, 'task_batch_reschedule', '', 0);
    const result = this.applyBatch(input.tasks, patch);
    this.saveDone(previous, opId, 'task_batch_reschedule', '', result);
    return result;
  }

  taskBatchMove(input: TaskBatchMoveInput, operationId: string,
    approval: AgentApproval): AgentToolResult {
    this.rejectReadOnlyBatchTargets(input.tasks);
    this.requireApproval(approval, AgentApproval.explicitConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, 'task_batch_move');
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    this.validateBatchTargets(input.tasks);
    if (input.projectId.trim().length === 0) {
      throw invalid('projectId 不能为空');
    }
    this.validateProject(this.store.metadata(), input.projectId);
    const patch = new TaskPatch();
    patch.setProject(input.projectId);
    this.savePending(previous, opId, 'task_batch_move', '', 0);
    const result = this.applyBatch(input.tasks, patch);
    this.saveDone(previous, opId, 'task_batch_move', '', result);
    return result;
  }

  private validateBatchTargets(targets: AgentBatchTarget[]): void {
    if (targets.length < 1 || targets.length > MAX_BATCH_TASKS) {
      throw invalid(`tasks 必须包含 1 到 ${MAX_BATCH_TASKS} 项`);
    }
    targets.forEach((target: AgentBatchTarget) => {
      if (target.taskId.trim().length === 0) {
        throw invalid('taskId 不能为空');
      }
      this.rejectReadOnlyTaskId(target.taskId);
      validateVersion(target.expectedVersion);
    });
  }

  private applyBatch(targets: AgentBatchTarget[], patch: TaskPatch): AgentToolResult {
    // Partial success is the contract: one stale/missing task must not block the rest.
    // `updated` and `failed` are both returned so the model can report exactly what changed.
    const updated: AgentTask[] = [];
    const failed: AgentBatchFailure[] = [];
    targets.forEach((target: AgentBatchTarget) => {
      try {
        const current = this.store.getTask(target.taskId, false);
        if (current === undefined) {
          throw notFound('任务不存在');
        }
        let next: AgentTask;
        if (this.patchApplied(current, patch)) {
          next = current;
        } else if (current.version !== target.expectedVersion) {
          throw conflict('任务版本已变化，请重新读取后再试');
        } else {
          next = this.store.updateTask(this.applyPatch(current, patch), target.expectedVersion).task;
        }
        updated.push(next);
      } catch (error) {
        if (error instanceof AgentToolFailure) {
          failed.push(new AgentBatchFailure(target.taskId, error.code, error.message));
        } else {
          failed.push(new AgentBatchFailure(target.taskId, 'INTERNAL', String(error)));
        }
      }
    });
    const result = new AgentToolResult(true);
    result.updated = updated;
    result.failed = failed;
    result.revision = this.store.metadata().revision;
    return result;
  }

  projectCreate(input: ProjectCreateInput, operationId: string, approval: AgentApproval): AgentToolResult {
    return this.metadataTool('project_create', operationId, approval, (): AgentToolResult => {
      const name = metadataName(input.name, 60);
      rejectProjectIcon(input.icon);
      const color = metadataColor(input.color, '#5479D4');
      const id = this.newMetadataId('project', operationId);
      const metadata = this.store.metadata();
      const existing = metadata.projects.find((item: AgentProject) => item.id === id);
      const project = new AgentProject(id, name);
      project.color = color;
      const result = new AgentToolResult(true);
      result.project = existing !== undefined ? existing : this.store.createProject(project);
      result.revision = metadata.revision;
      return result;
    });
  }

  projectUpdate(input: ProjectUpdateInput, operationId: string, approval: AgentApproval): AgentToolResult {
    return this.metadataTool('project_update', operationId, approval, (): AgentToolResult => {
      if (input.projectId === 'inbox') {
        throw invalid('默认清单不能修改');
      }
      validateVersion(input.expectedVersion);
      if (input.patch.present.length === 0) {
        throw invalid('patch 不能为空');
      }
      const allowed = ['name', 'color', 'icon', 'archived'];
      input.patch.present.forEach((key: string) => {
        if (allowed.indexOf(key) < 0) {
          throw invalid(`不支持的字段：${key}`);
        }
      });
      rejectProjectIcon(input.patch.icon);
      const current = this.store.metadata().projects.find((item: AgentProject) => item.id === input.projectId);
      if (current === undefined) {
        throw new AgentToolFailure('PROJECT_NOT_FOUND', `清单不存在：${input.projectId}`);
      }
      const updated = new AgentProject(current.id, current.name, current.archived);
      updated.color = current.color;
      updated.icon = current.icon;
      updated.version = current.version;
      if (input.patch.has('name')) {
        updated.name = metadataName(input.patch.name ?? '', 60);
      }
      if (input.patch.has('color')) {
        updated.color = metadataColor(input.patch.color, current.color);
      }
      if (input.patch.has('archived')) {
        if (input.patch.archived === null) {
          throw invalid('archived 必须是布尔值');
        }
        updated.archived = input.patch.archived;
      }
      const saved = this.sameProject(current, updated) ? current :
        this.store.updateProject(updated, input.expectedVersion);
      const result = new AgentToolResult(true);
      result.project = saved;
      result.revision = this.store.metadata().revision;
      return result;
    });
  }

  categoryCreate(input: CategoryCreateInput, operationId: string, approval: AgentApproval): AgentToolResult {
    return this.metadataTool('category_create', operationId, approval, (): AgentToolResult => {
      const name = metadataName(input.name, 40);
      const color = metadataColor(input.color, '#27AE60');
      const icon = input.icon === null ? '' : input.icon.trim();
      const id = this.newMetadataId('category', operationId);
      const metadata = this.store.metadata();
      const existing = metadata.categories.find((item: AgentCategory) => item.id === id);
      const category = new AgentCategory(id, name);
      category.color = color;
      category.icon = icon;
      const result = new AgentToolResult(true);
      result.category = existing !== undefined ? existing : this.store.createCategory(category);
      result.revision = metadata.revision;
      return result;
    });
  }

  categoryUpdate(input: CategoryUpdateInput, operationId: string, approval: AgentApproval): AgentToolResult {
    return this.metadataTool('category_update', operationId, approval, (): AgentToolResult => {
      validateVersion(input.expectedVersion);
      if (input.patch.present.length === 0) {
        throw invalid('patch 不能为空');
      }
      const allowed = ['name', 'color', 'icon'];
      input.patch.present.forEach((key: string) => {
        if (allowed.indexOf(key) < 0) {
          throw invalid(`不支持的字段：${key}`);
        }
      });
      const current = this.store.metadata().categories.find((item: AgentCategory) => item.id === input.categoryId);
      if (current === undefined) {
        throw new AgentToolFailure('CATEGORY_NOT_FOUND', `分类不存在：${input.categoryId}`);
      }
      const updated = new AgentCategory(current.id, current.name);
      updated.color = current.color;
      updated.icon = current.icon;
      updated.version = current.version;
      if (input.patch.has('name')) {
        updated.name = metadataName(input.patch.name ?? '', 40);
      }
      if (input.patch.has('color')) {
        updated.color = metadataColor(input.patch.color, current.color);
      }
      if (input.patch.has('icon')) {
        updated.icon = input.patch.icon ?? '';
      }
      const saved = this.sameCategory(current, updated) ? current :
        this.store.updateCategory(updated, input.expectedVersion);
      const result = new AgentToolResult(true);
      result.category = saved;
      result.revision = this.store.metadata().revision;
      return result;
    });
  }

  categoryDelete(input: CategoryDeleteInput, operationId: string, approval: AgentApproval): AgentToolResult {
    return this.metadataTool('category_delete', operationId, approval, (): AgentToolResult => {
      validateVersion(input.expectedVersion);
      const current = this.store.metadata().categories.find((item: AgentCategory) => item.id === input.categoryId);
      if (current === undefined) {
        throw new AgentToolFailure('CATEGORY_NOT_FOUND', `分类不存在：${input.categoryId}`);
      }
      if (current.version !== input.expectedVersion) {
        throw conflict('分类已变化，请重新读取后再试');
      }
      const result = new AgentToolResult(true);
      result.deleted = true;
      result.revision = this.store.deleteCategory(input.categoryId, input.expectedVersion);
      return result;
    });
  }

  tagCreate(input: TagCreateInput, operationId: string, approval: AgentApproval): AgentToolResult {
    return this.metadataTool('tag_create', operationId, approval, (): AgentToolResult => {
      if (input.projectId.trim().length === 0) {
        throw invalid('projectId 不能为空');
      }
      this.validateProject(this.store.metadata(), input.projectId);
      const name = metadataName(input.name, 40);
      const color = metadataColor(input.color, '#5479D4');
      const id = this.newMetadataId('tag', operationId);
      const metadata = this.store.metadata();
      const existing = metadata.tags.find((item: AgentTag) => item.id === id);
      const tag = new AgentTag(id, input.projectId, name);
      tag.color = color;
      const result = new AgentToolResult(true);
      result.tag = existing !== undefined ? existing : this.store.createTag(tag);
      result.revision = metadata.revision;
      return result;
    });
  }

  tagUpdate(input: TagUpdateInput, operationId: string, approval: AgentApproval): AgentToolResult {
    return this.metadataTool('tag_update', operationId, approval, (): AgentToolResult => {
      validateVersion(input.expectedVersion);
      if (input.patch.present.length === 0) {
        throw invalid('patch 不能为空');
      }
      const allowed = ['name', 'color'];
      input.patch.present.forEach((key: string) => {
        if (allowed.indexOf(key) < 0) {
          throw invalid(`不支持的字段：${key}`);
        }
      });
      const current = this.store.metadata().tags.find((item: AgentTag) => item.id === input.tagId);
      if (current === undefined) {
        throw new AgentToolFailure('TAG_NOT_FOUND', `标签不存在：${input.tagId}`);
      }
      const updated = new AgentTag(current.id, current.projectId, current.name);
      updated.color = current.color;
      updated.version = current.version;
      if (input.patch.has('name')) {
        updated.name = metadataName(input.patch.name ?? '', 40);
      }
      if (input.patch.has('color')) {
        updated.color = metadataColor(input.patch.color, current.color);
      }
      const saved = this.sameTag(current, updated) ? current :
        this.store.updateTag(updated, input.expectedVersion);
      const result = new AgentToolResult(true);
      result.tag = saved;
      result.revision = this.store.metadata().revision;
      return result;
    });
  }

  tagDelete(input: TagDeleteInput, operationId: string, approval: AgentApproval): AgentToolResult {
    return this.metadataTool('tag_delete', operationId, approval, (): AgentToolResult => {
      validateVersion(input.expectedVersion);
      const current = this.store.metadata().tags.find((item: AgentTag) => item.id === input.tagId);
      if (current === undefined) {
        throw new AgentToolFailure('TAG_NOT_FOUND', `标签不存在：${input.tagId}`);
      }
      if (current.version !== input.expectedVersion) {
        throw conflict('标签已变化，请重新读取后再试');
      }
      const result = new AgentToolResult(true);
      result.deleted = true;
      result.revision = this.store.deleteTag(input.tagId, input.expectedVersion);
      return result;
    });
  }

  filterCreate(input: FilterCreateInput, operationId: string, approval: AgentApproval): AgentToolResult {
    return this.metadataTool('filter_create', operationId, approval, (): AgentToolResult => {
      const name = metadataName(input.name, 40);
      const criteria = validateFilterCriteria(input.criteria);
      const id = this.newMetadataId('filter', operationId);
      const metadata = this.store.metadata();
      const existing = metadata.filters.find((item: AgentFilter) => item.id === id);
      const filter = new AgentFilter(id, name, criteria);
      const result = new AgentToolResult(true);
      result.filter = existing !== undefined ? existing : this.store.createFilter(filter);
      result.revision = metadata.revision;
      return result;
    });
  }

  filterUpdate(input: FilterUpdateInput, operationId: string, approval: AgentApproval): AgentToolResult {
    return this.metadataTool('filter_update', operationId, approval, (): AgentToolResult => {
      validateVersion(input.expectedVersion);
      if (input.patch.present.length === 0) {
        throw invalid('patch 不能为空');
      }
      const allowed = ['name', 'criteria'];
      input.patch.present.forEach((key: string) => {
        if (allowed.indexOf(key) < 0) {
          throw invalid(`不支持的字段：${key}`);
        }
      });
      const current = this.store.metadata().filters.find((item: AgentFilter) => item.id === input.filterId);
      if (current === undefined) {
        throw new AgentToolFailure('FILTER_NOT_FOUND', `筛选器不存在：${input.filterId}`);
      }
      const updated = new AgentFilter(
        current.id,
        input.patch.has('name') ? metadataName(input.patch.name ?? '', 40) : current.name,
        input.patch.has('criteria') ? validateFilterCriteria(input.patch.criteria) : current.criteria
      );
      updated.version = current.version;
      const saved = this.sameFilter(current, updated) ? current :
        this.store.updateFilter(updated, input.expectedVersion);
      const result = new AgentToolResult(true);
      result.filter = saved;
      result.revision = this.store.metadata().revision;
      return result;
    });
  }

  filterDelete(input: FilterDeleteInput, operationId: string, approval: AgentApproval): AgentToolResult {
    return this.metadataTool('filter_delete', operationId, approval, (): AgentToolResult => {
      validateVersion(input.expectedVersion);
      const current = this.store.metadata().filters.find((item: AgentFilter) => item.id === input.filterId);
      if (current === undefined) {
        throw new AgentToolFailure('FILTER_NOT_FOUND', `筛选器不存在：${input.filterId}`);
      }
      if (current.version !== input.expectedVersion) {
        throw conflict('筛选器已变化，请重新读取后再试');
      }
      const result = new AgentToolResult(true);
      result.deleted = true;
      result.revision = this.store.deleteFilter(input.filterId, input.expectedVersion);
      return result;
    });
  }

  private metadataTool(tool: string, operationId: string, approval: AgentApproval,
    body: () => AgentToolResult): AgentToolResult {
    // Android AgentToolExecutor uses the same minimum approval policy. A PENDING record is written
    // before the mutation and a DONE record after it; only DONE is replayed. A crash before DONE
    // leaves PENDING, so the retry relies on deterministic ids and business checks, not the ledger.
    this.requireApproval(approval, QhControlPolicy.explicitMetadataTools.indexOf(tool) >= 0
      ? AgentApproval.explicitConfirmed : AgentApproval.previewConfirmed);
    const opId = this.requireOperationId(operationId);
    const previous = this.loadOperation(opId, tool);
    if (previous !== undefined && previous.status === AgentOperationStatus.done) {
      return this.replayed(previous);
    }
    this.savePending(previous, opId, tool, '', 0);
    const result = body();
    this.saveDone(previous, opId, tool, '', result);
    return result;
  }

  // Metadata ids are derived from the operationId so a retried create returns the same row;
  // a random id would create duplicates on every retry.
  private newMetadataId(prefix: string, operationId: string): string {
    const raw = `qinghui-agent-meta:${prefix}:${operationId}`;
    let hash = 2166136261;
    for (let index = 0; index < raw.length; index += 1) {
      hash ^= raw.charCodeAt(index);
      hash = Math.imul(hash, 16777619) >>> 0;
    }
    return `${prefix}_agent_${hash.toString(16).padStart(8, '0')}`;
  }

  private sameProject(left: AgentProject, right: AgentProject): boolean {
    return left.name === right.name && left.color === right.color &&
      left.icon === right.icon && left.archived === right.archived;
  }

  private sameCategory(left: AgentCategory, right: AgentCategory): boolean {
    return left.name === right.name && left.color === right.color && left.icon === right.icon;
  }

  private sameTag(left: AgentTag, right: AgentTag): boolean {
    return left.name === right.name && left.color === right.color;
  }

  private sameFilter(left: AgentFilter, right: AgentFilter): boolean {
    return left.name === right.name &&
      JSON.stringify(left.criteria ?? {}) === JSON.stringify(right.criteria ?? {});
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

  // Rebuilds the stored result and marks why it is a replay; the flow flags differ per tool
  // and the UI/runtime uses them to explain that nothing ran twice.
  private replayed(operation: AgentOperation): AgentToolResult {
    const stored = operation.result as AgentToolResult;
    if (stored === null || stored === undefined) {
      throw new AgentToolFailure('INTERNAL', '操作已完成但缺少结果');
    }
    const result = new AgentToolResult(true);
    result.task = stored.task;
    result.tasks = stored.tasks;
    result.metadata = stored.metadata;
    result.project = stored.project;
    result.category = stored.category;
    result.tag = stored.tag;
    result.filter = stored.filter;
    result.updated = stored.updated;
    result.failed = stored.failed;
    result.deleted = stored.deleted;
    result.purged = stored.purged;
    result.affectedTasks = stored.affectedTasks;
    result.revision = stored.revision;
    result.truncated = stored.truncated;
    result.warnings = stored.warnings;
    if (operation.tool === 'task_create') {
      result.replayed = true;
    } else if (operation.tool === 'task_delete') {
      result.alreadyDeleted = true;
    } else if (operation.tool === 'task_purge') {
      result.alreadyPurged = true;
    } else if (operation.tool === 'task_restore' || operation.tool === 'task_update' ||
      operation.tool === 'task_complete' || operation.tool === 'task_move') {
      result.reconciled = true;
    }
    return result;
  }

  // One operationId belongs to exactly one tool; reusing it for another tool would replay an
  // unrelated result, so reject the mismatch instead of returning the old payload.
  private loadOperation(operationId: string, tool: string): AgentOperation | undefined {
    const operation = this.store.getOperation(operationId);
    if (operation !== undefined && operation.tool !== tool) {
      throw invalid('operationId 已用于其他工具');
    }
    return operation;
  }

  // Write-ahead: PENDING is persisted before touching task data so a kill between the write
  // and saveDone leaves a recoverable marker rather than an unknown side effect.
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

  // DONE with the full result is the replay source for the rest of the operation's lifetime.
  // The expectedVersion of the original PENDING record is preserved across the update.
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

  /** Reuse the product move rules: keep only tags that exist in the target list and
   * drop board state/order that belongs to the previous list. */
  private moveTaskToProject(metadata: AgentMetadataSnapshot, task: AgentTask, projectId: string,
    force: boolean = false): AgentTask {
    if (!force && task.projectId === projectId) {
      return task;
    }
    const targetTags = metadata.tags.filter((tag: AgentTag) => tag.projectId === projectId);
    const allowedTags = new Set<string>(targetTags.map((tag: AgentTag) => tag.name));
    const moved = cloneTask(task);
    moved.projectId = projectId;
    moved.tagNames = task.tagNames.filter((name: string) => allowedTags.has(name));
    moved.kanbanStatus = '';
    moved.sortOrder = 0;
    if (moved.repeat !== null) {
      // Project-scoped repeat overrides point at tag ids from the old project; drop them when
      // moving so a recurring task does not reference tags that do not exist in the target.
      const raw = JSON.stringify(moved.repeat);
      const sanitized = sanitizeInheritedRepeatProjectOverrides(
        raw, new Set<string>(targetTags.map((tag: AgentTag) => tag.id)));
      if (sanitized !== raw) {
        try {
          moved.repeat = JSON.parse(sanitized) as Object;
        } catch (_) {
        }
      }
    }
    return moved;
  }

  // `present` distinguishes "field absent" from "clear the field" (explicit null); only the
  // former leaves the stored value alone. Nullable values are skipped so a clear request is
  // not treated as an already-applied no-op.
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
    if (patch.has('repeat') && JSON.stringify(task.repeat) !== JSON.stringify(patch.repeat)) {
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
      if (!patch.has('repeat') && updated.dueDate !== null && updated.dueDate.length > 0) {
        // Keep the yearly lunar anchor in sync with the new date; only the date anchor changes,
        // the rest of the repeat JSON is preserved byte-for-byte.
        updated.repeat = anchorRepeat(updated.repeat, updated.dueDate);
      }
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
      // Same derivation as task_create: a task is all-day only when neither start nor end has
      // a time, unless the caller set allDay explicitly.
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

  private kanbanStatusIds(metadata: AgentMetadataSnapshot, projectId: string): string[] {
    const ids = new Set<string>(['doing', 'short_term', 'long_term', 'completed', 'abandoned']);
    for (const status of metadata.kanbanStatuses) {
      if (status.projectId.length === 0 || status.projectId === projectId) {
        ids.add(status.id);
      }
    }
    return Array.from(ids);
  }

  private validateKanbanStatus(metadata: AgentMetadataSnapshot, projectId: string, status: string): void {
    if (status.length === 0) {
      return;
    }
    const allowed = this.kanbanStatusIds(metadata, projectId);
    if (allowed.indexOf(status) < 0) {
      throw invalid(`清单中不存在看板列：${status}`);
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
    this.rejectReadOnlyTaskId(parentId);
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

  // Approval is an ordered enum: a call that only showed a preview must not be accepted where
  // the business rule requires an explicit confirm (complete/delete/purge/batch).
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

  /** External calendar entries are read-only projections; never route them into task writes.
   * The `external::` prefix is shared with Android's EXTERNAL_CALENDAR_ID_PREFIX and the
   * runtime's tool-result parsing; changing it breaks both read-only detection and lookups. */
  private rejectReadOnlyTaskId(taskId: string): void {
    if (taskId.startsWith('external::')) {
      throw new AgentToolFailure(
        'READ_ONLY_EXTERNAL_EVENT',
        '外部日程只读，不能修改、完成、删除或移动；可以新建一个任务来记录。'
      );
    }
  }

  private rejectReadOnlyBatchTargets(targets: AgentBatchTarget[]): void {
    targets.forEach((target: AgentBatchTarget) => {
      this.rejectReadOnlyTaskId(target.taskId);
    });
  }
}

// The repeat JSON is a shared cross-platform contract (repeat projection on both natives);
// only the date anchor is rewritten, so unknown/future repeat fields survive a date change.
function anchorRepeat(repeat: Object | null, date: string): Object | null {
  if (repeat === null) {
    return null;
  }
  const raw = JSON.stringify(repeat);
  const anchored = syncRepeatDateAnchor(raw, date);
  if (anchored === raw) {
    return repeat;
  }
  try {
    return JSON.parse(anchored) as Object;
  } catch (_) {
    return repeat;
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

import {
  AgentApproval,
  AgentCandidate,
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

const CLOCK = /^([01]\d|2[0-3]):[0-5]\d$/;
const DATE = /^\d{4}-\d{2}-\d{2}$/;

function invalid(message: string): AgentToolFailure {
  return new AgentToolFailure('INVALID_ARGUMENT', message);
}

function notFound(message: string): AgentToolFailure {
  return new AgentToolFailure('NOT_FOUND', message);
}

function conflict(message: string): AgentToolFailure {
  return new AgentToolFailure('VERSION_CONFLICT', message);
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
    if (patch.has('projectId') && patch.projectId !== null && task.projectId !== patch.projectId) {
      return false;
    }
    if (patch.has('categoryId') && task.categoryId !== patch.categoryId) {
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
    if (patch.has('projectId') && patch.projectId !== null) {
      updated.projectId = patch.projectId;
    }
    if (patch.has('categoryId')) {
      updated.categoryId = patch.categoryId;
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
    return updated;
  }

  private validatePatch(patch: TaskPatch): void {
    const allowed = [
      'title', 'note', 'url', 'priority', 'pinned', 'dueDate', 'dueTime',
      'endDate', 'endTime', 'deadlineDate', 'projectId', 'categoryId',
      'tagNames', 'reminderTimes', 'repeat'
    ];
    for (let index = 0; index < patch.present.length; index += 1) {
      if (allowed.indexOf(patch.present[index]) < 0) {
        throw invalid(`不支持的字段：${patch.present[index]}`);
      }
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

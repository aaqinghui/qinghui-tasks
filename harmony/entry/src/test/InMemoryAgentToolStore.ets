import {
  AgentCategory,
  AgentFilter,
  AgentMetadataSnapshot,
  AgentMutation,
  AgentOperation,
  AgentProject,
  AgentTag,
  AgentTask,
  AgentTaskPage,
  AgentTaskQuery,
  AgentToolFailure,
  matchesTaskSearch
} from '../main/ets/agent/AgentToolModels';
import { AgentToolStore } from '../main/ets/agent/AgentToolStore';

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

export class InMemoryAgentToolStore implements AgentToolStore {
  private projects: AgentProject[];
  private categories: AgentCategory[];
  private tags: AgentTag[];
  private filters: AgentFilter[];
  private revision: number;
  private now: () => number;

  readonly tasks: Map<string, AgentTask>;
  readonly operations: Map<string, AgentOperation>;

  constructor(
    projects: AgentProject[] = [new AgentProject('inbox', '收集箱'), new AgentProject('work', '工作')],
    categories: AgentCategory[] = [new AgentCategory('work', '工作'), new AgentCategory('life', '生活')],
    tags: AgentTag[] = [],
    filters: AgentFilter[] = [],
    tasks: Map<string, AgentTask> = new Map<string, AgentTask>(),
    operations: Map<string, AgentOperation> = new Map<string, AgentOperation>(),
    initialRevision: number = 1,
    now: () => number = () => Date.now()
  ) {
    this.projects = projects.slice();
    this.categories = categories.slice();
    this.tags = tags.slice();
    this.filters = filters.slice();
    this.tasks = new Map<string, AgentTask>(tasks);
    this.operations = new Map<string, AgentOperation>(operations);
    this.revision = initialRevision;
    this.now = now;
  }

  get currentRevision(): number {
    return this.revision;
  }

  metadata(): AgentMetadataSnapshot {
    return new AgentMetadataSnapshot(
      this.revision,
      this.projects.slice(),
      this.categories.slice(),
      this.tags.slice(),
      this.filters.slice()
    );
  }

  listTasks(query: AgentTaskQuery): AgentTaskPage {
    const filtered: AgentTask[] = [];
    const all = Array.from(this.tasks.values());
    for (let index = 0; index < all.length; index += 1) {
      const task = all[index];
      if (task.deleted) {
        continue;
      }
      if (query.projectId !== null && task.projectId !== query.projectId) {
        continue;
      }
      if (query.categoryId !== null && task.categoryId !== query.categoryId) {
        continue;
      }
      if (query.status === 'open' && task.completed) {
        continue;
      }
      if (query.status === 'completed' && !task.completed) {
        continue;
      }
      if (!matchesTaskSearch(task, query.query === null ? '' : query.query, this.projects, this.categories)) {
        continue;
      }
      if (query.from !== null || query.to !== null) {
        const date = task.dueDate ?? task.endDate;
        if (date === null) {
          continue;
        }
        if (query.from !== null && date < query.from) {
          continue;
        }
        if (query.to !== null && date > query.to) {
          continue;
        }
      }
      filtered.push(task);
    }
    filtered.sort((left: AgentTask, right: AgentTask): number => {
      const leftDate = left.dueDate ?? '9999-12-31';
      const rightDate = right.dueDate ?? '9999-12-31';
      if (leftDate !== rightDate) {
        return leftDate < rightDate ? -1 : 1;
      }
      const leftTime = left.dueTime ?? '99:99';
      const rightTime = right.dueTime ?? '99:99';
      if (leftTime !== rightTime) {
        return leftTime < rightTime ? -1 : 1;
      }
      return left.id < right.id ? -1 : 1;
    });
    const truncated = filtered.length > query.limit;
    return new AgentTaskPage(filtered.slice(0, query.limit), this.revision, truncated);
  }

  getTask(id: string, includeDeleted: boolean): AgentTask | undefined {
    const task = this.tasks.get(id);
    if (task === undefined || (!includeDeleted && task.deleted)) {
      return undefined;
    }
    return task;
  }

  createTask(task: AgentTask): AgentMutation {
    if (this.tasks.has(task.id)) {
      throw new AgentToolFailure('VERSION_CONFLICT', `任务已存在：${task.id}`);
    }
    this.tasks.set(task.id, task);
    this.revision += 1;
    return new AgentMutation(task, this.revision);
  }

  updateTask(task: AgentTask, expectedVersion: number): AgentMutation {
    const current = this.tasks.get(task.id);
    if (current === undefined) {
      throw new AgentToolFailure('NOT_FOUND', `任务不存在：${task.id}`);
    }
    if (current.deleted) {
      throw new AgentToolFailure('NOT_FOUND', `任务已删除：${task.id}`);
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure('VERSION_CONFLICT', '任务版本已变化，请重新读取后再试');
    }
    const updated = cloneTask(task);
    updated.version = current.version + 1;
    this.tasks.set(task.id, updated);
    this.revision += 1;
    return new AgentMutation(updated, this.revision);
  }

  deleteTask(taskId: string, expectedVersion: number): AgentMutation | undefined {
    const current = this.tasks.get(taskId);
    if (current === undefined) {
      return undefined;
    }
    if (current.deleted) {
      return new AgentMutation(current, this.revision);
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure('VERSION_CONFLICT', '任务版本已变化，请重新读取后再试');
    }
    const updated = cloneTask(current);
    updated.deleted = true;
    updated.deletedAt = this.now();
    updated.updatedAt = this.now();
    updated.version = current.version + 1;
    this.tasks.set(taskId, updated);
    this.revision += 1;
    return new AgentMutation(updated, this.revision);
  }

  getOperation(operationId: string): AgentOperation | undefined {
    return this.operations.get(operationId);
  }

  putOperation(operation: AgentOperation): void {
    this.operations.set(operation.id, operation);
  }
}

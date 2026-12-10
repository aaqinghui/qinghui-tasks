import {
  AgentCategory,
  AgentExternalEvent,
  AgentExternalEventSnapshot,
  AgentFilter,
  AgentKanbanStatus,
  AgentMetadataSnapshot,
  AgentMutation,
  AgentOperation,
  AgentProject,
  AgentTag,
  AgentTask,
  AgentTaskPage,
  AgentTaskQuery,
  AgentToolFailure,
  matchesExternalEventSearch,
  matchesTaskSearch
} from '../main/ets/agent/AgentToolModels';
import { AgentToolStore } from '../main/ets/agent/AgentToolStore';

/** Deep-copies a task so test mutations cannot leak into the fixture through shared references. */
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

/**
 * Deterministic in-memory AgentToolStore for ArkTS tests.
 *
 * Mirror of the Android test double; keep behavior aligned with the production store's
 * observable contract rather than adding test-only shortcuts.
 */
export class InMemoryAgentToolStore implements AgentToolStore {
  private projects: AgentProject[];
  private categories: AgentCategory[];
  private tags: AgentTag[];
  private filters: AgentFilter[];
  private revision: number;
  private now: () => number;

  readonly tasks: Map<string, AgentTask>;
  readonly operations: Map<string, AgentOperation>;
  readonly externalEvents: AgentExternalEvent[];
  private readonly purged: Set<string> = new Set<string>();

  constructor(
    projects: AgentProject[] = [new AgentProject('inbox', '收集箱'), new AgentProject('work', '工作')],
    categories: AgentCategory[] = [new AgentCategory('work', '工作'), new AgentCategory('life', '生活')],
    tags: AgentTag[] = [],
    filters: AgentFilter[] = [],
    tasks: Map<string, AgentTask> = new Map<string, AgentTask>(),
    operations: Map<string, AgentOperation> = new Map<string, AgentOperation>(),
    initialRevision: number = 1,
    now: () => number = () => Date.now(),
    externalEvents: AgentExternalEvent[] = []
  ) {
    this.projects = projects.slice();
    this.categories = categories.slice();
    this.tags = tags.slice();
    this.filters = filters.slice();
    this.tasks = new Map<string, AgentTask>(tasks);
    this.operations = new Map<string, AgentOperation>(operations);
    this.revision = initialRevision;
    this.now = now;
    this.externalEvents = externalEvents.slice();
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
      this.filters.slice(),
      ['doing', 'short_term', 'long_term', 'completed', 'abandoned', 'done', 'review']
        .map((id: string) => new AgentKanbanStatus(id, id))
    );
  }

  listTasks(query: AgentTaskQuery): AgentTaskPage {
    const filtered: AgentTask[] = [];
    const all = Array.from(this.tasks.values());
    for (let index = 0; index < all.length; index += 1) {
      const task = all[index];
      if (query.status === 'deleted') {
        if (!task.deleted || this.purged.has(task.id)) {
          continue;
        }
      } else if (task.deleted) {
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
    const includeExternal = query.status === 'all' &&
      query.categoryId === null && query.projectId === null;
    const external = includeExternal
      ? this.externalEvents
        .filter((event: AgentExternalEvent) =>
          event.startDate <= (query.to === null ? '9999-12-31' : query.to) &&
          event.endDate >= (query.from === null ? '0000-01-01' : query.from))
        .filter((event: AgentExternalEvent) => matchesExternalEventSearch(
          event, query.query === null ? '' : query.query))
      : [];
    return new AgentTaskPage(
      filtered.slice(0, query.limit),
      this.revision,
      filtered.length > query.limit,
      external.slice(0, query.limit),
      external.length > query.limit,
      includeExternal ? 'ok' : 'not_included',
      query.from === null ? '' : query.from,
      query.to === null ? '' : query.to
    );
  }

  externalSnapshot(): AgentExternalEventSnapshot {
    return new AgentExternalEventSnapshot(this.externalEvents.slice(), 'ok');
  }

  getExternalEvent(id: string): AgentExternalEvent | undefined {
    if (!id.startsWith('external::')) {
      return undefined;
    }
    return this.externalEvents.find((event: AgentExternalEvent) => event.id === id);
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

  restoreTask(taskId: string, expectedVersion: number): AgentMutation {
    const current = this.tasks.get(taskId);
    if (current === undefined) {
      throw new AgentToolFailure('NOT_FOUND', `任务不存在：${taskId}`);
    }
    if (!current.deleted) {
      return new AgentMutation(current, this.revision, true);
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure('VERSION_CONFLICT', '任务版本已变化，请重新读取后再试');
    }
    const updated = cloneTask(current);
    updated.deleted = false;
    updated.deletedAt = null;
    updated.updatedAt = this.now();
    updated.version = current.version + 1;
    this.tasks.set(taskId, updated);
    this.revision += 1;
    return new AgentMutation(updated, this.revision);
  }

  purgeTask(taskId: string, expectedVersion: number): AgentMutation {
    const current = this.tasks.get(taskId);
    if (current === undefined) {
      throw new AgentToolFailure('NOT_FOUND', `任务不存在：${taskId}`);
    }
    if (!current.deleted) {
      throw new AgentToolFailure('INVALID_ARGUMENT', '任务不在最近删除中');
    }
    if (this.purged.has(taskId)) {
      return new AgentMutation(current, this.revision, true);
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure('VERSION_CONFLICT', '任务版本已变化，请重新读取后再试');
    }
    const updated = cloneTask(current);
    updated.updatedAt = this.now();
    updated.version = current.version + 1;
    this.tasks.set(taskId, updated);
    this.purged.add(taskId);
    this.revision += 1;
    return new AgentMutation(updated, this.revision);
  }

  createProject(project: AgentProject): AgentProject {
    this.projects.push(project);
    this.revision += 1;
    return project;
  }

  updateProject(project: AgentProject, expectedVersion: number): AgentProject {
    const index = this.projects.findIndex((item: AgentProject) => item.id === project.id);
    if (index < 0) {
      throw new AgentToolFailure('PROJECT_NOT_FOUND', `清单不存在：${project.id}`);
    }
    if (this.projects[index].version !== expectedVersion) {
      throw new AgentToolFailure('VERSION_CONFLICT', '清单已变化，请重新读取后再试');
    }
    project.version = this.projects[index].version + 1;
    this.projects[index] = project;
    this.revision += 1;
    return project;
  }

  createCategory(category: AgentCategory): AgentCategory {
    this.categories.push(category);
    this.revision += 1;
    return category;
  }

  updateCategory(category: AgentCategory, expectedVersion: number): AgentCategory {
    const index = this.categories.findIndex((item: AgentCategory) => item.id === category.id);
    if (index < 0) {
      throw new AgentToolFailure('CATEGORY_NOT_FOUND', `分类不存在：${category.id}`);
    }
    if (this.categories[index].version !== expectedVersion) {
      throw new AgentToolFailure('VERSION_CONFLICT', '分类已变化，请重新读取后再试');
    }
    category.version = this.categories[index].version + 1;
    this.categories[index] = category;
    this.revision += 1;
    return category;
  }

  deleteCategory(categoryId: string, expectedVersion: number): number {
    const index = this.categories.findIndex((item: AgentCategory) => item.id === categoryId);
    if (index < 0) {
      throw new AgentToolFailure('CATEGORY_NOT_FOUND', `分类不存在：${categoryId}`);
    }
    if (this.categories[index].version !== expectedVersion) {
      throw new AgentToolFailure('VERSION_CONFLICT', '分类已变化，请重新读取后再试');
    }
    let usage = 0;
    this.tasks.forEach((task: AgentTask) => {
      if (!task.deleted && task.categoryId === categoryId) {
        usage += 1;
      }
    });
    if (usage > 0) {
      throw new AgentToolFailure('CATEGORY_IN_USE', `分类仍有 ${usage} 个任务，请先改用其他分类`);
    }
    this.categories.splice(index, 1);
    this.revision += 1;
    return this.revision;
  }

  createTag(tag: AgentTag): AgentTag {
    if (!this.projects.some((item: AgentProject) => item.id === tag.projectId)) {
      throw new AgentToolFailure('PROJECT_NOT_FOUND', `清单不存在：${tag.projectId}`);
    }
    this.tags.push(tag);
    this.revision += 1;
    return tag;
  }

  updateTag(tag: AgentTag, expectedVersion: number): AgentTag {
    const index = this.tags.findIndex((item: AgentTag) => item.id === tag.id);
    if (index < 0) {
      throw new AgentToolFailure('TAG_NOT_FOUND', `标签不存在：${tag.id}`);
    }
    if (this.tags[index].projectId !== tag.projectId) {
      throw new AgentToolFailure('INVALID_ARGUMENT', '标签不能移到其他清单');
    }
    if (this.tags[index].version !== expectedVersion) {
      throw new AgentToolFailure('VERSION_CONFLICT', '标签已变化，请重新读取后再试');
    }
    const oldName = this.tags[index].name;
    tag.version = this.tags[index].version + 1;
    this.tags[index] = tag;
    this.tasks.forEach((task: AgentTask, taskId: string) => {
      if (task.tagNames.indexOf(oldName) >= 0) {
        const next = cloneTask(task);
        next.tagNames = task.tagNames.map((name: string) => name === oldName ? tag.name : name);
        next.updatedAt = this.now();
        next.version = task.version + 1;
        this.tasks.set(taskId, next);
      }
    });
    this.revision += 1;
    return tag;
  }

  deleteTag(tagId: string, expectedVersion: number): number {
    const index = this.tags.findIndex((item: AgentTag) => item.id === tagId);
    if (index < 0) {
      throw new AgentToolFailure('TAG_NOT_FOUND', `标签不存在：${tagId}`);
    }
    if (this.tags[index].version !== expectedVersion) {
      throw new AgentToolFailure('VERSION_CONFLICT', '标签已变化，请重新读取后再试');
    }
    const name = this.tags[index].name;
    this.tags.splice(index, 1);
    this.tasks.forEach((task: AgentTask, taskId: string) => {
      if (task.tagNames.indexOf(name) >= 0) {
        const next = cloneTask(task);
        next.tagNames = task.tagNames.filter((item: string) => item !== name);
        next.updatedAt = this.now();
        next.version = task.version + 1;
        this.tasks.set(taskId, next);
      }
    });
    this.revision += 1;
    return this.revision;
  }

  createFilter(filter: AgentFilter): AgentFilter {
    this.filters.push(filter);
    this.revision += 1;
    return filter;
  }

  updateFilter(filter: AgentFilter, expectedVersion: number): AgentFilter {
    const index = this.filters.findIndex((item: AgentFilter) => item.id === filter.id);
    if (index < 0) {
      throw new AgentToolFailure('FILTER_NOT_FOUND', `筛选器不存在：${filter.id}`);
    }
    if (this.filters[index].version !== expectedVersion) {
      throw new AgentToolFailure('VERSION_CONFLICT', '筛选器已变化，请重新读取后再试');
    }
    filter.version = this.filters[index].version + 1;
    this.filters[index] = filter;
    this.revision += 1;
    return filter;
  }

  deleteFilter(filterId: string, expectedVersion: number): number {
    const index = this.filters.findIndex((item: AgentFilter) => item.id === filterId);
    if (index < 0) {
      throw new AgentToolFailure('FILTER_NOT_FOUND', `筛选器不存在：${filterId}`);
    }
    if (this.filters[index].version !== expectedVersion) {
      throw new AgentToolFailure('VERSION_CONFLICT', '筛选器已变化，请重新读取后再试');
    }
    this.filters.splice(index, 1);
    this.revision += 1;
    return this.revision;
  }
}

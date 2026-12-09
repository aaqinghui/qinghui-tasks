import { TaskRepository } from '../data/TaskRepository';
import { AgentOperationRecord } from '../data/AgentOperationRecord';
import { Task, TaskCategory, TaskProject, TaskTag } from '../data/TaskModels';
import { cloneTask } from '../data/TaskLogic';
import { ChecklistItem, decodeChecklistItems, encodeChecklistItems } from '../data/TaskJson';
import {
  AgentCategory,
  AgentChecklistItem,
  AgentFilter,
  AgentMetadataSnapshot,
  AgentMutation,
  AgentOperation,
  AgentOperationStatus,
  AgentProject,
  AgentTag,
  AgentTask,
  AgentTaskPage,
  AgentTaskQuery,
  AgentToolFailure,
  matchesTaskSearch
} from './AgentToolModels';
import { AgentToolStore } from './AgentToolStore';

/**
 * Production Agent store backed by the existing task RelationalStore.
 *
 * The executor is synchronous because the native tool bridge is synchronous; Harmony's RDB
 * synchronous query/write APIs keep the tool transaction on the JavaBridge thread. Local task
 * versions are opaque to the model and reject stale writes instead of overwriting newer edits.
 */
export class TaskRepositoryAgentToolStore implements AgentToolStore {
  private repository: TaskRepository;

  constructor(repository: TaskRepository) {
    this.repository = repository;
  }

  metadata(): AgentMetadataSnapshot {
    const projects = this.repository.getAgentProjectsSync();
    const categories = this.repository.getAgentCategoriesSync();
    const tags = this.repository.getAgentTagsSync();
    const agentProjects = projects.map((project: TaskProject): AgentProject => {
      const item = new AgentProject(project.id, project.name, project.archived);
      item.color = project.color;
      item.version = Math.max(1, project.updatedAt);
      return item;
    });
    const agentCategories = categories.map((category: TaskCategory): AgentCategory => {
      const item = new AgentCategory(category.id, category.name);
      item.color = category.color;
      item.icon = category.icon;
      item.version = Math.max(1, category.updatedAt);
      return item;
    });
    const agentTags = tags.map((tag: TaskTag): AgentTag => {
      const item = new AgentTag(tag.id, tag.projectId, tag.name);
      item.color = tag.color;
      return item;
    });
    const revision = Math.max(
      1,
      projects.reduce((max: number, project: TaskProject) => Math.max(max, project.updatedAt), 0),
      categories.reduce((max: number, category: TaskCategory) => Math.max(max, category.updatedAt), 0)
    );
    return new AgentMetadataSnapshot(revision, agentProjects, agentCategories, agentTags, []);
  }

  listTasks(query: AgentTaskQuery): AgentTaskPage {
    const metadata = this.metadata();
    const filtered = this.repository.getAgentTasksSync(false)
      .filter((task: Task) => query.status === 'all' ||
        (query.status === 'completed' && task.completed) ||
        (query.status === 'open' && !task.completed))
      .filter((task: Task) => query.projectId === null || task.projectId === query.projectId)
      .filter((task: Task) => query.categoryId === null || task.categoryId === query.categoryId)
      .filter((task: Task) => query.from === null ||
        (task.scheduleDate.length > 0 && task.scheduleDate >= query.from))
      .filter((task: Task) => query.to === null ||
        (task.scheduleDate.length > 0 && task.scheduleDate <= query.to))
      .map((task: Task) => this.toAgentTask(task, metadata))
      .filter((task: AgentTask) => matchesTaskSearch(
        task, query.query === null ? '' : query.query, metadata.projects, metadata.categories))
      .sort((left: AgentTask, right: AgentTask) => right.updatedAt - left.updatedAt);
    const limited = filtered.slice(0, query.limit);
    return new AgentTaskPage(
      limited,
      Math.max(metadata.revision, filtered.length > 0 ? filtered[0].updatedAt : 0),
      filtered.length > limited.length
    );
  }

  getTask(id: string, includeDeleted: boolean): AgentTask | undefined {
    const task = this.repository.getAgentTaskSync(id);
    if (task === undefined || (task.deleted && !includeDeleted)) {
      return undefined;
    }
    return this.toAgentTask(task, this.metadata());
  }

  createTask(task: AgentTask): AgentMutation {
    const metadata = this.metadata();
    const existing = this.repository.getAgentTaskSync(task.id);
    if (existing !== undefined && !existing.deleted) {
      return new AgentMutation(this.toAgentTask(existing, metadata), metadata.revision, true);
    }
    const saved = this.repository.insertAgentTaskSync(this.toTask(task, metadata, undefined));
    return new AgentMutation(this.toAgentTask(saved, metadata), metadata.revision);
  }

  updateTask(task: AgentTask, expectedVersion: number): AgentMutation {
    const metadata = this.metadata();
    const saved = this.repository.updateAgentTaskSync(
      this.toTask(task, metadata, this.repository.getAgentTaskSync(task.id)),
      expectedVersion
    );
    if (saved === undefined) {
      throw new AgentToolFailure('VERSION_CONFLICT', '任务已变化，请重新读取后再试');
    }
    return new AgentMutation(this.toAgentTask(saved, metadata), metadata.revision);
  }

  deleteTask(taskId: string, expectedVersion: number): AgentMutation | undefined {
    const metadata = this.metadata();
    const deleted = this.repository.deleteAgentTaskSync(taskId, expectedVersion);
    if (deleted === undefined) {
      return undefined;
    }
    return new AgentMutation(this.toAgentTask(deleted, metadata), metadata.revision);
  }

  getOperation(operationId: string): AgentOperation | undefined {
    const record = this.repository.getAgentOperationSync(operationId);
    if (record === undefined) {
      return undefined;
    }
    const operation = new AgentOperation(
      record.id,
      record.tool,
      record.status === 'DONE' ? AgentOperationStatus.done : AgentOperationStatus.pending,
      record.taskId,
      record.expectedVersion,
      record.resultJson.length > 0 ? JSON.parse(record.resultJson) as Object : null,
      record.error,
      record.updatedAt
    );
    return operation;
  }

  putOperation(operation: AgentOperation): void {
    const existing = this.repository.getAgentOperationSync(operation.id);
    const record = new AgentOperationRecord(
      operation.id,
      operation.tool,
      operation.status === AgentOperationStatus.done ? 'DONE' : 'PENDING',
      existing === undefined ? operation.updatedAt : existing.createdAt,
      operation.updatedAt
    );
    record.taskId = operation.taskId;
    record.expectedVersion = operation.expectedVersion;
    record.resultJson = operation.result === null ? '' : JSON.stringify(operation.result);
    record.error = operation.error;
    this.repository.putAgentOperationSync(record);
  }

  private toAgentTask(task: Task, metadata: AgentMetadataSnapshot): AgentTask {
    const item = new AgentTask(task.id, task.title);
    item.note = task.note;
    item.url = task.url.length > 0 ? task.url : null;
    item.projectId = task.projectId;
    item.categoryId = task.categoryId.length > 0 ? task.categoryId : null;
    item.priority = task.priority;
    item.pinned = task.pinned;
    item.completed = task.completed;
    item.status = task.completed ? 'completed' : (task.kanbanStatus === 'abandoned' ? 'abandoned' : 'open');
    item.dueDate = task.scheduleDate.length > 0 ? task.scheduleDate : null;
    item.dueTime = task.scheduleTime.length > 0 ? task.scheduleTime : null;
    item.endDate = task.endDate.length > 0 ? task.endDate : null;
    item.endTime = task.endTime.length > 0 ? task.endTime : null;
    item.deadlineDate = task.deadlineDate.length > 0 ? task.deadlineDate : null;
    item.timezone = task.timezone;
    item.allDay = task.allDay;
    item.parentId = task.parentId.length > 0 ? task.parentId : null;
    item.checklistItems = decodeChecklistItems(task.checklistJson).map((check: ChecklistItem): AgentChecklistItem =>
      new AgentChecklistItem(check.id, check.title, check.completed));
    item.kanbanStatus = task.kanbanStatus;
    item.sortOrder = task.sortOrder;
    const tagNames: string[] = [];
    task.tagIds.forEach((id: string) => {
      const tag = metadata.tags.find((candidate: AgentTag) => candidate.id === id);
      if (tag !== undefined) {
        tagNames.push(tag.name);
      }
    });
    item.tagNames = tagNames;
    item.reminderTimes = this.decodeStringList(task.remindersJson);
    item.repeat = task.repeatJson.length > 0 ? JSON.parse(task.repeatJson) as Object : null;
    item.version = task.version;
    item.createdAt = task.createdAt;
    item.updatedAt = task.updatedAt;
    item.completedAt = task.completedAt > 0 ? task.completedAt : null;
    item.deleted = task.deleted;
    item.deletedAt = task.deletedAt > 0 ? task.deletedAt : null;
    return item;
  }

  private toTask(task: AgentTask, metadata: AgentMetadataSnapshot, existing: Task | undefined): Task {
    const projectTags = metadata.tags.filter((tag: AgentTag) => tag.projectId === task.projectId);
    const unknown = task.tagNames.filter((name: string) => !projectTags.some((tag: AgentTag) => tag.name === name));
    if (unknown.length > 0) {
      throw new AgentToolFailure('TAG_NOT_FOUND', `项目中不存在标签：${unknown.join('、')}`);
    }
    const base = existing === undefined ? new Task(task.id, task.title) : cloneTask(existing);
    if (existing === undefined) {
      base.createdAt = task.createdAt;
    }
    base.title = task.title;
    base.note = task.note;
    base.url = task.url === null ? '' : task.url;
    base.projectId = task.projectId;
    base.categoryId = task.categoryId === null ? 'life' : task.categoryId;
    const tagIds: string[] = [];
    task.tagNames.forEach((name: string) => {
      const tag = projectTags.find((candidate: AgentTag) => candidate.name === name);
      if (tag !== undefined) {
        tagIds.push(tag.id);
      }
    });
    base.tagIds = tagIds;
    base.scheduleDate = task.dueDate === null ? '' : task.dueDate;
    base.scheduleTime = task.dueTime === null ? '' : task.dueTime;
    base.endDate = task.endDate === null ? '' : task.endDate;
    base.endTime = task.endTime === null ? '' : task.endTime;
    base.deadlineDate = task.deadlineDate === null ? '' : task.deadlineDate;
    base.timezone = task.timezone.length > 0 ? task.timezone : base.timezone;
    base.allDay = task.allDay;
    base.parentId = task.parentId === null ? '' : task.parentId;
    base.checklistJson = encodeChecklistItems(task.checklistItems.map((item: AgentChecklistItem): ChecklistItem =>
      new ChecklistItem(item.id, item.title, item.completed)));
    base.kanbanStatus = task.kanbanStatus;
    base.sortOrder = task.sortOrder;
    base.priority = task.priority;
    base.pinned = task.pinned;
    base.completed = task.completed;
    base.completedAt = task.completedAt === null ? 0 : task.completedAt;
    base.remindersJson = task.reminderTimes.length === 0 ? '' : JSON.stringify(task.reminderTimes);
    base.repeatJson = task.repeat === null ? '' : JSON.stringify(task.repeat);
    base.updatedAt = Math.max(task.updatedAt, Date.now());
    base.dirty = true;
    base.deleted = existing === undefined ? false : existing.deleted;
    return base;
  }

  private decodeStringList(raw: string): string[] {
    if (raw.length === 0) {
      return [];
    }
    try {
      const values = JSON.parse(raw) as string[];
      return values.filter((value: string) => value.length > 0);
    } catch (error) {
      return [];
    }
  }
}

import { TaskRepository } from '../data/TaskRepository';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { AgentOperationRecord } from '../data/AgentOperationRecord';
import { Task, TaskCategory, TaskProject, TaskTag } from '../data/TaskModels';
import { cloneTask, todayIso } from '../data/TaskLogic';
import { addDaysIso } from '../data/RepeatProjection';
import { ChecklistItem, decodeChecklistItems, encodeChecklistItems } from '../data/TaskJson';
import { SavedTaskFilter, decodeFilterCriteria } from '../data/TaskFilterLogic';
import {
  AgentCategory,
  AgentChecklistItem,
  AgentExternalEvent,
  AgentExternalEventSnapshot,
  AgentFilter,
  AgentKanbanStatus,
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
  matchesExternalEventSearch,
  matchesTaskSearch
} from './AgentToolModels';
import { AgentToolStore } from './AgentToolStore';

/**
 * Production Agent store backed by the existing task RelationalStore.
 *
 * The executor is synchronous because the native tool bridge is synchronous; Harmony's RDB
 * synchronous query/write APIs keep the tool transaction on the JavaBridge thread. Local task
 * versions are opaque to the model and reject stale writes instead of overwriting newer edits.
 * Android counterpart: app/src/main/java/com/qinghui/tasks/agent/TaskDatabaseAgentToolStore.kt.
 */
export class TaskRepositoryAgentToolStore implements AgentToolStore {
  private repository: TaskRepository;
  private externalSnapshotProvider: () => AgentExternalEventSnapshot;

  constructor(
    repository: TaskRepository,
    externalSnapshotProvider: () => AgentExternalEventSnapshot =
      (): AgentExternalEventSnapshot => new AgentExternalEventSnapshot()
  ) {
    this.repository = repository;
    this.externalSnapshotProvider = externalSnapshotProvider;
  }

  externalSnapshot(): AgentExternalEventSnapshot {
    return this.externalSnapshotProvider();
  }

  metadata(): AgentMetadataSnapshot {
    // The local schema has no per-row version for projects/categories, so updatedAt is the
    // opaque version the model must echo. Tags keep a separate version map; filters have an
    // explicit version. `revision` is the max update time of the metadata sets.
    const projects = this.repository.getAgentProjectsSync();
    const categories = this.repository.getAgentCategoriesSync();
    const tags = this.repository.getAgentTagsSync();
    const tagVersions = this.repository.getAgentTagVersionsSync();
    const filters = this.repository.getAgentFiltersSync();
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
      item.version = tagVersions.get(tag.id) ?? 1;
      return item;
    });
    const agentFilters = filters.map((filter: SavedTaskFilter): AgentFilter => {
      const item = new AgentFilter(filter.id, filter.name, filter.criteria as Object);
      item.version = Math.max(1, filter.version);
      return item;
    });
    const revision = Math.max(
      1,
      projects.reduce((max: number, project: TaskProject) => Math.max(max, project.updatedAt), 0),
      categories.reduce((max: number, category: TaskCategory) => Math.max(max, category.updatedAt), 0),
      filters.reduce((max: number, filter: SavedTaskFilter) => Math.max(max, filter.updatedAt), 0)
    );
    const statuses: AgentKanbanStatus[] = [
      // Built-in board columns exist for every project even when the board was never edited;
      // project-specific columns are appended below.
      new AgentKanbanStatus('doing', '进行中'),
      new AgentKanbanStatus('short_term', '短期'),
      new AgentKanbanStatus('long_term', '长期'),
      new AgentKanbanStatus('completed', '已完成'),
      new AgentKanbanStatus('abandoned', '放弃'),
    ];
    const seen = new Set<string>(statuses.map((status: AgentKanbanStatus) => `\n${status.id}`));
    for (const entry of this.repository.getBoardColumnsSync()) {
      const projectId = entry[0];
      for (const column of entry[1]) {
        const key = `${projectId}\n${column.id}`;
        if (seen.has(key)) {
          continue;
        }
        seen.add(key);
        statuses.push(new AgentKanbanStatus(column.id, column.name, projectId, column.color, column.sort));
      }
    }
    return new AgentMetadataSnapshot(revision, agentProjects, agentCategories, agentTags, agentFilters, statuses);
  }

  listTasks(query: AgentTaskQuery): AgentTaskPage {
    const metadata = this.metadata();
    const includeDeleted = query.status === 'deleted';
    const filtered = this.repository.getAgentTasksSync(includeDeleted)
      .filter((task: Task) => {
        if (query.status === 'deleted') {
          return task.deleted && task.purgedAt === 0;
        }
        if (task.deleted) {
          return false;
        }
        return query.status === 'all' ||
          (query.status === 'completed' && task.completed) ||
          (query.status === 'open' && !task.completed);
      })
      .filter((task: Task) => query.projectId === null || task.projectId === query.projectId)
      .filter((task: Task) => query.categoryId === null || task.categoryId === query.categoryId)
      .filter((task: Task) => {
        const date = task.scheduleDate.length > 0 ? task.scheduleDate : task.endDate;
        return query.from === null || (date.length > 0 && date >= query.from);
      })
      .filter((task: Task) => {
        const date = task.scheduleDate.length > 0 ? task.scheduleDate : task.endDate;
        return query.to === null || (date.length > 0 && date <= query.to);
      })
      .map((task: Task) => this.toAgentTask(task, metadata))
      .filter((task: AgentTask) => matchesTaskSearch(
        task, query.query === null ? '' : query.query, metadata.projects, metadata.categories));
    const limited = filtered.slice(0, query.limit);
    let revision = metadata.revision;
    for (const task of filtered) {
      revision = Math.max(revision, task.updatedAt);
    }
    const snapshot = this.externalSnapshot();
    // External events are only merged into an unfiltered "all" query. A project/category
    // filter or an open/completed/deleted status describes tasks, and including read-only
    // calendar rows there would corrupt counts and task semantics.
    const includeExternal = query.status === 'all' &&
      query.projectId === null && query.categoryId === null;
    const today = todayIso();
    // Default reporting range is ±30/90 days; the preloaded cache covers ±366 days, so a user
    // range outside the cache is reported as cache_miss rather than silently incomplete.
    const requestedFrom = query.from === null ? addDaysIso(today, -30) : query.from;
    const requestedTo = query.to === null ? addDaysIso(today, 90) : query.to;
    let status = includeExternal ? snapshot.status : 'not_included';
    let reason = includeExternal ? snapshot.reason : '当前清单、分类或状态筛选不包含外部日程。';
    let externalEvents: AgentExternalEvent[] = [];
    let externalTruncated = false;
    if (includeExternal) {
      if ((snapshot.coverageFrom.length > 0 && requestedFrom < snapshot.coverageFrom) ||
        (snapshot.coverageTo.length > 0 && requestedTo > snapshot.coverageTo)) {
        status = 'cache_miss';
        reason = '外部日历缓存未覆盖查询范围，结果可能不完整。';
      }
      const matched = snapshot.events
        // Overlap, not containment: a multi-day event that starts before the window but
        // covers it still belongs in the result.
        .filter((event: AgentExternalEvent) => event.startDate <= requestedTo && event.endDate >= requestedFrom)
        .filter((event: AgentExternalEvent) => matchesExternalEventSearch(
          event, query.query === null ? '' : query.query))
        .sort((left: AgentExternalEvent, right: AgentExternalEvent): number => {
          // All-day events sort at 00:00; timed events without a start time sort last
          // (99:99) so they do not jump ahead of events with a real clock.
          if (left.startDate !== right.startDate) {
            return left.startDate < right.startDate ? -1 : 1;
          }
          const leftTime = left.allDay ? '00:00' : (left.startTime.length > 0 ? left.startTime : '99:99');
          const rightTime = right.allDay ? '00:00' : (right.startTime.length > 0 ? right.startTime : '99:99');
          if (leftTime !== rightTime) {
            return leftTime < rightTime ? -1 : 1;
          }
          return left.title.localeCompare(right.title);
        });
      externalEvents = matched.slice(0, query.limit);
      externalTruncated = matched.length > query.limit;
    }
    const warnings: string[] = [];
    if (status === 'error' || status === 'cache_miss') {
      warnings.push(reason);
    }
    return new AgentTaskPage(
      limited,
      revision,
      filtered.length > limited.length,
      externalEvents,
      externalTruncated,
      status,
      requestedFrom,
      requestedTo,
      reason,
      snapshot.fetchedAt,
      snapshot.coverageFrom,
      snapshot.coverageTo,
      warnings
    );
  }

  getExternalEvent(id: string): AgentExternalEvent | undefined {
    // Only prefixed ids are calendar lookups; a plain id must never accidentally resolve to
    // an external event (task_get distinguishes the two result fields by this).
    if (!id.startsWith('external::')) {
      return undefined;
    }
    return this.externalSnapshot().events.find((event: AgentExternalEvent) => event.id === id);
  }

  getTask(id: string, includeDeleted: boolean): AgentTask | undefined {
    if (id.startsWith('external::')) {
      return undefined;
    }
    const task = this.repository.getAgentTaskSync(id);
    if (task === undefined || (task.deleted && !includeDeleted)) {
      return undefined;
    }
    return this.toAgentTask(task, this.metadata());
  }

  createTask(task: AgentTask): AgentMutation {
    // The executor derives task.id from the operationId, so an existing live row means this
    // call is a replay; return it without inserting or touching updatedAt.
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
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '任务已变化，请重新读取后再试');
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

  restoreTask(taskId: string, expectedVersion: number): AgentMutation {
    const metadata = this.metadata();
    const current = this.repository.getAgentTaskSync(taskId);
    if (current === undefined) {
      throw new AgentToolFailure('NOT_FOUND', `任务不存在：${taskId}`);
    }
    // Purged rows still exist for sync/audit but are not restorable; an empty title means the
    // delete path scrubbed the row, so restoring would create an unnamed task.
    if (!current.deleted) {
      return new AgentMutation(this.toAgentTask(current, metadata), metadata.revision, true);
    }
    if (current.purgedAt > 0) {
      throw new AgentToolFailure('INVALID_ARGUMENT', '任务已彻底删除，无法恢复');
    }
    if (current.title.trim().length === 0) {
      throw new AgentToolFailure('INVALID_ARGUMENT', '任务没有可恢复的标题');
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '任务版本已变化，请重新读取后再试');
    }
    const restored = this.repository.restoreAgentTaskSync(taskId, expectedVersion);
    if (restored === undefined) {
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '任务版本已变化，请重新读取后再试');
    }
    const nextMetadata = this.metadata();
    return new AgentMutation(this.toAgentTask(restored, nextMetadata), nextMetadata.revision);
  }

  purgeTask(taskId: string, expectedVersion: number): AgentMutation {
    const metadata = this.metadata();
    const current = this.repository.getAgentTaskSync(taskId);
    if (current === undefined) {
      throw new AgentToolFailure('NOT_FOUND', `任务不存在：${taskId}`);
    }
    if (!current.deleted) {
      throw new AgentToolFailure('INVALID_ARGUMENT', '任务不在最近删除中');
    }
    if (current.purgedAt > 0) {
      // Purge is naturally idempotent: the first call removes the row, later calls report the
      // already-purged state instead of NOT_FOUND.
      return new AgentMutation(this.toAgentTask(current, metadata), metadata.revision, true);
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '任务版本已变化，请重新读取后再试');
    }
    const purged = this.repository.purgeAgentTaskSync(taskId, expectedVersion);
    if (purged === undefined) {
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '任务版本已变化，请重新读取后再试');
    }
    const nextMetadata = this.metadata();
    return new AgentMutation(this.toAgentTask(purged, nextMetadata), nextMetadata.revision);
  }

  createProject(project: AgentProject): AgentProject {
    const created = new TaskProject(project.id, project.name, false, Date.now(), project.color);
    this.repository.upsertAgentProjectSync(created);
    const saved = this.metadata().projects.find((item: AgentProject) => item.id === created.id);
    if (saved === undefined) {
      throw new AgentToolFailure('INTERNAL', '清单保存后读取失败');
    }
    return saved;
  }

  updateProject(project: AgentProject, expectedVersion: number): AgentProject {
    const current = this.metadata().projects.find((item: AgentProject) => item.id === project.id);
    if (current === undefined) {
      throw new AgentToolFailure('PROJECT_NOT_FOUND', `清单不存在：${project.id}`);
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '清单已变化，请重新读取后再试');
    }
    const updated = new TaskProject(
      project.id, project.name.trim(), project.archived, Date.now(), project.color);
    this.repository.upsertAgentProjectSync(updated);
    const saved = this.metadata().projects.find((item: AgentProject) => item.id === project.id);
    if (saved === undefined) {
      throw new AgentToolFailure('INTERNAL', '清单保存后读取失败');
    }
    return saved;
  }

  createCategory(category: AgentCategory): AgentCategory {
    const created = new TaskCategory(
      category.id, category.name, category.color, category.icon, Date.now());
    this.repository.upsertAgentCategorySync(created);
    const saved = this.metadata().categories.find((item: AgentCategory) => item.id === created.id);
    if (saved === undefined) {
      throw new AgentToolFailure('INTERNAL', '分类保存后读取失败');
    }
    return saved;
  }

  updateCategory(category: AgentCategory, expectedVersion: number): AgentCategory {
    const current = this.metadata().categories.find((item: AgentCategory) => item.id === category.id);
    if (current === undefined) {
      throw new AgentToolFailure('CATEGORY_NOT_FOUND', `分类不存在：${category.id}`);
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '分类已变化，请重新读取后再试');
    }
    const updated = new TaskCategory(
      category.id, category.name.trim(), category.color, category.icon, Date.now());
    this.repository.upsertAgentCategorySync(updated);
    const saved = this.metadata().categories.find((item: AgentCategory) => item.id === category.id);
    if (saved === undefined) {
      throw new AgentToolFailure('INTERNAL', '分类保存后读取失败');
    }
    return saved;
  }

  deleteCategory(categoryId: string, expectedVersion: number): number {
    const current = this.metadata().categories.find((item: AgentCategory) => item.id === categoryId);
    if (current === undefined) {
      throw new AgentToolFailure('CATEGORY_NOT_FOUND', `分类不存在：${categoryId}`);
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '分类已变化，请重新读取后再试');
    }
    const usage = this.repository.deleteAgentCategorySync(categoryId);
    if (usage > 0) {
      throw new AgentToolFailure('CATEGORY_IN_USE', `分类「${current.name}」仍有 ${usage} 个任务，请先改用其他分类`);
    }
    return this.metadata().revision;
  }

  createTag(tag: AgentTag): AgentTag {
    const created = new TaskTag(tag.id, tag.projectId, tag.name, tag.color);
    this.repository.upsertAgentTagSync(created);
    const saved = this.metadata().tags.find((item: AgentTag) => item.id === created.id);
    if (saved === undefined) {
      throw new AgentToolFailure('INTERNAL', '标签保存后读取失败');
    }
    return saved;
  }

  updateTag(tag: AgentTag, expectedVersion: number): AgentTag {
    const current = this.metadata().tags.find((item: AgentTag) => item.id === tag.id);
    if (current === undefined) {
      throw new AgentToolFailure('TAG_NOT_FOUND', `标签不存在：${tag.id}`);
    }
    if (current.projectId !== tag.projectId) {
      throw new AgentToolFailure('INVALID_ARGUMENT', '标签不能移到其他清单');
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '标签已变化，请重新读取后再试');
    }
    this.repository.upsertAgentTagSync(new TaskTag(tag.id, tag.projectId, tag.name.trim(), tag.color));
    const saved = this.metadata().tags.find((item: AgentTag) => item.id === tag.id);
    if (saved === undefined) {
      throw new AgentToolFailure('INTERNAL', '标签保存后读取失败');
    }
    return saved;
  }

  deleteTag(tagId: string, expectedVersion: number): number {
    const current = this.metadata().tags.find((item: AgentTag) => item.id === tagId);
    if (current === undefined) {
      throw new AgentToolFailure('TAG_NOT_FOUND', `标签不存在：${tagId}`);
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '标签已变化，请重新读取后再试');
    }
    this.repository.deleteAgentTagSync(tagId);
    return this.metadata().revision;
  }

  createFilter(filter: AgentFilter): AgentFilter {
    const criteria = decodeFilterCriteria(JSON.stringify(filter.criteria ?? {}));
    const created = new SavedTaskFilter(filter.id, filter.name, criteria, 1, Date.now(), false);
    this.repository.upsertAgentFilterSync(created);
    const saved = this.metadata().filters.find((item: AgentFilter) => item.id === created.id);
    if (saved === undefined) {
      throw new AgentToolFailure('INTERNAL', '筛选器保存后读取失败');
    }
    return saved;
  }

  updateFilter(filter: AgentFilter, expectedVersion: number): AgentFilter {
    const current = this.metadata().filters.find((item: AgentFilter) => item.id === filter.id);
    if (current === undefined) {
      throw new AgentToolFailure('FILTER_NOT_FOUND', `筛选器不存在：${filter.id}`);
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '筛选器已变化，请重新读取后再试');
    }
    const criteria = decodeFilterCriteria(JSON.stringify(filter.criteria ?? {}));
    const updated = new SavedTaskFilter(
      filter.id, filter.name, criteria, current.version + 1, Date.now(), false);
    this.repository.upsertAgentFilterSync(updated);
    const saved = this.metadata().filters.find((item: AgentFilter) => item.id === filter.id);
    if (saved === undefined) {
      throw new AgentToolFailure('INTERNAL', '筛选器保存后读取失败');
    }
    return saved;
  }

  deleteFilter(filterId: string, expectedVersion: number): number {
    const current = this.metadata().filters.find((item: AgentFilter) => item.id === filterId);
    if (current === undefined) {
      throw new AgentToolFailure('FILTER_NOT_FOUND', `筛选器不存在：${filterId}`);
    }
    if (current.version !== expectedVersion) {
      throw new AgentToolFailure(QhControlPolicy.agentConflictCode, '筛选器已变化，请重新读取后再试');
    }
    if (!this.repository.deleteAgentFilterSync(filterId)) {
      throw new AgentToolFailure('FILTER_NOT_FOUND', `筛选器不存在：${filterId}`);
    }
    return this.metadata().revision;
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
    // Preserve createdAt across the PENDING -> DONE update; the record is upserted, so a
    // second insert must not reset the operation's audit age.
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
    // Storage uses empty strings for "unset", while the tool contract uses null so the model
    // can distinguish clearing a field from an empty value. Tag ids are resolved to names
    // because that is what write tools accept.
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
    // Unknown tag names are rejected rather than silently dropped: a write that loses a tag
    // is worse than a retryable TAG_NOT_FOUND.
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
    // `dirty` is the sync outbox marker; every Agent write must sync like a UI edit.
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

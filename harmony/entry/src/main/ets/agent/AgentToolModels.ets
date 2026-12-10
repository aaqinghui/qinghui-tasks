// Shared Agent tool types for HarmonyOS. Field names, status strings, external-event shapes
// and the `{ok,code,message,data,details}` envelope match the runtime
// (tools/agent-runtime/src/tools.mjs, snapshot.mjs) and Android AgentToolModels.kt so both
// platforms render the same business cards and approval previews.
// Contract: docs/AGENT_TOOL_AUDIT.md section 9 and QINGHUI_TOOLS in
// tools/agent-runtime/src/main.mjs; docs/agent-tools.schema.json is historical.
import { QhControlPolicy } from '../interaction/QhControlPolicy';

/** Ordered approval gate: none < previewConfirmed < explicitConfirmed. */
export enum AgentApproval {
  none = 0,
  previewConfirmed = 1,
  explicitConfirmed = 2
}

export enum AgentOperationStatus {
  pending = 'PENDING',
  done = 'DONE'
}

export class AgentProject {
  id: string;
  name: string;
  color: string = '#4772FA';
  icon: string = '';
  archived: boolean = false;
  version: number = 1;

  constructor(id: string, name: string, archived: boolean = false) {
    this.id = id;
    this.name = name;
    this.archived = archived;
  }
}

export class AgentCategory {
  id: string;
  name: string;
  color: string = '#4FAF91';
  icon: string = '☘️';
  version: number = 1;

  constructor(id: string, name: string) {
    this.id = id;
    this.name = name;
  }
}

export class AgentTag {
  id: string;
  projectId: string;
  name: string;
  color: string = '#4772FA';
  version: number = 1;

  constructor(id: string, projectId: string, name: string) {
    this.id = id;
    this.projectId = projectId;
    this.name = name;
  }
}

export class AgentFilter {
  id: string;
  name: string;
  criteria: Object | null = null;
  version: number = 1;

  constructor(id: string, name: string, criteria: Object | null = null) {
    this.id = id;
    this.name = name;
    this.criteria = criteria;
  }
}

export class AgentKanbanStatus {
  id: string;
  name: string;
  projectId: string;
  color: string;
  sort: number;

  constructor(id: string, name: string, projectId: string = '', color: string = '', sort: number = 0) {
    this.id = id;
    this.name = name;
    this.projectId = projectId;
    this.color = color;
    this.sort = sort;
  }
}

export class AgentMetadataSnapshot {
  revision: number;
  projects: AgentProject[];
  categories: AgentCategory[];
  tags: AgentTag[];
  filters: AgentFilter[];
  kanbanStatuses: AgentKanbanStatus[];

  constructor(
    revision: number,
    projects: AgentProject[],
    categories: AgentCategory[],
    tags: AgentTag[] = [],
    filters: AgentFilter[] = [],
    kanbanStatuses: AgentKanbanStatus[] = []
  ) {
    this.revision = revision;
    this.projects = projects;
    this.categories = categories;
    this.tags = tags;
    this.filters = filters;
    this.kanbanStatuses = kanbanStatuses;
  }
}

export class AgentChecklistItem {
  id: string;
  title: string;
  completed: boolean;

  constructor(id: string, title: string, completed: boolean = false) {
    this.id = id;
    this.title = title;
    this.completed = completed;
  }
}

export class AgentTask {
  id: string;
  title: string;
  note: string = '';
  url: string | null = null;
  projectId: string = 'inbox';
  categoryId: string | null = null;
  priority: string = 'none';
  pinned: boolean = false;
  completed: boolean = false;
  status: string = 'open';
  dueDate: string | null = null;
  dueTime: string | null = null;
  endDate: string | null = null;
  endTime: string | null = null;
  deadlineDate: string | null = null;
  timezone: string = '';
  allDay: boolean = false;
  parentId: string | null = null;
  checklistItems: AgentChecklistItem[] = [];
  kanbanStatus: string = '';
  sortOrder: number = 0;
  tagNames: string[] = [];
  reminderTimes: string[] = [];
  repeat: Object | null = null;
  version: number = 1;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
  completedAt: number | null = null;
  deleted: boolean = false;
  deletedAt: number | null = null;

  constructor(id: string, title: string) {
    this.id = id;
    this.title = title;
  }
}

/** Shared keyword matching for task_list: title, note, URL, checklist titles, tags, project,
 * category and the raw kanban status value. Missing kanban column names are not invented. */
export function matchesTaskSearch(
  task: AgentTask,
  query: string,
  projects: AgentProject[] = [],
  categories: AgentCategory[] = []
): boolean {
  const needle = query.trim().toLowerCase();
  if (needle.length === 0) {
    return true;
  }
  const hit = (value: string | null): boolean =>
    value !== null && value.toLowerCase().includes(needle);
  if (hit(task.title) || hit(task.note) || hit(task.url)) {
    return true;
  }
  if (task.checklistItems.some((item: AgentChecklistItem) => hit(item.title))) {
    return true;
  }
  if (task.tagNames.some((name: string) => hit(name))) {
    return true;
  }
  const project = projects.find((candidate: AgentProject) => candidate.id === task.projectId);
  if (project !== undefined && hit(project.name)) {
    return true;
  }
  const category = categories.find((candidate: AgentCategory) => candidate.id === task.categoryId);
  if (category !== undefined && hit(category.name)) {
    return true;
  }
  return hit(task.kanbanStatus);
}

export class AgentTaskQuery {
  from: string | null = null;
  to: string | null = null;
  projectId: string | null = null;
  categoryId: string | null = null;
  status: string = 'all';
  query: string | null = null;
  limit: number = QhControlPolicy.agentMaxList;
}

export class AgentTaskPage {
  tasks: AgentTask[];
  revision: number;
  truncated: boolean;
  externalEvents: AgentExternalEvent[];
  externalTruncated: boolean;
  externalStatus: string;
  externalFrom: string;
  externalTo: string;
  externalReason: string;
  externalFetchedAt: string;
  externalCoverageFrom: string;
  externalCoverageTo: string;
  warnings: string[];

  constructor(
    tasks: AgentTask[],
    revision: number,
    truncated: boolean,
    externalEvents: AgentExternalEvent[] = [],
    externalTruncated: boolean = false,
    externalStatus: string = 'not_configured',
    externalFrom: string = '',
    externalTo: string = '',
    externalReason: string = '',
    externalFetchedAt: string = '',
    externalCoverageFrom: string = '',
    externalCoverageTo: string = '',
    warnings: string[] = []
  ) {
    this.tasks = tasks;
    this.revision = revision;
    this.truncated = truncated;
    this.externalEvents = externalEvents;
    this.externalTruncated = externalTruncated;
    this.externalStatus = externalStatus;
    this.externalFrom = externalFrom;
    this.externalTo = externalTo;
    this.externalReason = externalReason;
    this.externalFetchedAt = externalFetchedAt;
    this.externalCoverageFrom = externalCoverageFrom;
    this.externalCoverageTo = externalCoverageTo;
    this.warnings = warnings;
  }
}

/**
 * Read-only external calendar event. `id` is `external::<calendar event id>`; the prefix is
 * what keeps it out of task writes on both platforms. It is returned beside tasks and must
 * never be counted as a task or written to the task table.
 */
export class AgentExternalEvent {
  id: string;
  title: string;
  description: string;
  location: string;
  startDate: string;
  endDate: string;
  startTime: string;
  endTime: string;
  allDay: boolean;
  timezone: string;
  status: string;
  sourceName: string;
  calendarName: string;
  calendarColor: string;
  recurring: boolean;
  url: string;
  readOnly: boolean = true;
  source: string = 'external_calendar';

  constructor(id: string, title: string, startDate: string, endDate: string) {
    this.id = id;
    this.title = title;
    this.startDate = startDate;
    this.endDate = endDate;
    this.description = '';
    this.location = '';
    this.startTime = '';
    this.endTime = '';
    this.allDay = false;
    this.timezone = '';
    this.status = 'confirmed';
    this.sourceName = '';
    this.calendarName = '';
    this.calendarColor = '#5479D4';
    this.recurring = false;
    this.url = '';
  }
}

/** Preloaded external events plus coverage metadata for one Agent session.
 * `status` is one of not_configured/syncing/ok/error; `coverageFrom/To` is the window the
 * cache can answer, while `from/To` is the default query range reported to the tool. */
export class AgentExternalEventSnapshot {
  events: AgentExternalEvent[] = [];
  status: string = 'not_configured';
  from: string = '';
  to: string = '';
  reason: string = '';
  fetchedAt: string = '';
  coverageFrom: string = '';
  coverageTo: string = '';

  constructor(events: AgentExternalEvent[] = [], status: string = 'not_configured') {
    this.events = events;
    this.status = status;
  }
}

/** Coverage and availability metadata for the external-calendar portion of a task list. */
export class AgentExternalMeta {
  status: string = 'not_configured';
  from: string = '';
  to: string = '';
  truncated: boolean = false;
  readOnly: boolean = true;
  available: boolean = false;
  reason: string = '';
  fetchedAt: string = '';
  coverageFrom: string = '';
  coverageTo: string = '';
}

/** Keyword matching for external events: title, description, location, source and calendar. */
export function matchesExternalEventSearch(event: AgentExternalEvent, query: string): boolean {
  const needle = query.trim().toLowerCase();
  if (needle.length === 0) {
    return true;
  }
  const hit = (value: string): boolean => value.toLowerCase().includes(needle);
  return hit(event.title) || hit(event.description) || hit(event.location) ||
    hit(event.sourceName) || hit(event.calendarName);
}

export class AgentMutation {
  task: AgentTask;
  revision: number;
  replayed: boolean;

  constructor(task: AgentTask, revision: number, replayed: boolean = false) {
    this.task = task;
    this.revision = revision;
    this.replayed = replayed;
  }
}

/**
 * Write-ahead record for one operationId. `result` is the serialized tool result and is the
 * replay source once `status` is done; records are scoped to one tool and survive restarts
 * in the local database.
 */
export class AgentOperation {
  id: string;
  tool: string;
  status: AgentOperationStatus;
  taskId: string;
  expectedVersion: number;
  result: Object | null;
  error: string;
  updatedAt: number;

  constructor(
    id: string,
    tool: string,
    status: AgentOperationStatus,
    taskId: string = '',
    expectedVersion: number = 0,
    result: Object | null = null,
    error: string = '',
    updatedAt: number = Date.now()
  ) {
    this.id = id;
    this.tool = tool;
    this.status = status;
    this.taskId = taskId;
    this.expectedVersion = expectedVersion;
    this.result = result;
    this.error = error;
    this.updatedAt = updatedAt;
  }
}

/**
 * Partial task update. `present` records which JSON keys were supplied, because the same
 * `null` value means "clear this field" when present and "leave unchanged" when absent.
 * `patch.has(key)` is the only correct presence test.
 */
export class TaskPatch {
  present: string[] = [];
  title: string | null = null;
  note: string | null = null;
  url: string | null = null;
  priority: string | null = null;
  pinned: boolean | null = null;
  dueDate: string | null = null;
  dueTime: string | null = null;
  endDate: string | null = null;
  endTime: string | null = null;
  deadlineDate: string | null = null;
  timezone: string | null = null;
  allDay: boolean | null = null;
  projectId: string | null = null;
  categoryId: string | null = null;
  parentId: string | null = null;
  checklistItems: AgentChecklistItem[] | null = null;
  kanbanStatus: string | null = null;
  sortOrder: number | null = null;
  tagNames: string[] | null = null;
  reminderTimes: string[] | null = null;
  repeat: Object | null = null;

  has(key: string): boolean {
    return this.present.indexOf(key) >= 0;
  }

  mark(key: string): void {
    if (!this.has(key)) {
      this.present.push(key);
    }
  }

  setTitle(value: string): void {
    this.title = value;
    this.mark('title');
  }

  setNote(value: string): void {
    this.note = value;
    this.mark('note');
  }

  setPriority(value: string): void {
    this.priority = value;
    this.mark('priority');
  }

  setProject(value: string): void {
    this.projectId = value;
    this.mark('projectId');
  }

  setCategory(value: string | null): void {
    this.categoryId = value;
    this.mark('categoryId');
  }

  setDueDate(value: string | null): void {
    this.dueDate = value;
    this.mark('dueDate');
  }
}

export class MetadataListInput {
  kind: string = 'all';
}

export class TaskGetInput {
  taskId: string = '';
  includeDeleted: boolean = false;
}

export class TaskListInput {
  from: string | null = null;
  to: string | null = null;
  projectId: string | null = null;
  categoryId: string | null = null;
  status: string = 'all';
  query: string | null = null;
  limit: number = QhControlPolicy.agentMaxList;
}

export class TaskCreateInput {
  title: string = '';
  note: string = '';
  url: string | null = null;
  projectId: string = 'inbox';
  categoryId: string | null = null;
  priority: string = 'none';
  pinned: boolean = false;
  dueDate: string | null = null;
  dueTime: string | null = null;
  endDate: string | null = null;
  endTime: string | null = null;
  deadlineDate: string | null = null;
  timezone: string = '';
  allDay: boolean | null = null;
  parentId: string | null = null;
  checklistItems: AgentChecklistItem[] = [];
  kanbanStatus: string = '';
  sortOrder: number = 0;
  tagNames: string[] = [];
  reminderTimes: string[] | null = null;
  repeat: Object | null = null;
}

export class TaskUpdateInput {
  taskId: string = '';
  expectedVersion: number = 0;
  patch: TaskPatch = new TaskPatch();
}

export class TaskCompleteInput {
  taskId: string = '';
  completed: boolean = false;
  expectedVersion: number = 0;
}

export class TaskMoveInput {
  taskId: string = '';
  projectId: string = '';
  expectedVersion: number = 0;
}

export class TaskDeleteInput {
  taskId: string = '';
  expectedVersion: number = 0;
}

export class TaskRestoreInput {
  taskId: string = '';
  expectedVersion: number = 0;
}

export class TaskPurgeInput {
  taskId: string = '';
  expectedVersion: number = 0;
}

export class AgentBatchTarget {
  taskId: string = '';
  expectedVersion: number = 0;
}

export class TaskBatchRescheduleInput {
  tasks: AgentBatchTarget[] = [];
  dueDate: string = '';
  dueTime: string | null = null;
  hasDueTime: boolean = false;
  endDate: string | null = null;
  hasEndDate: boolean = false;
  endTime: string | null = null;
  hasEndTime: boolean = false;
  timezone: string | null = null;
  hasTimezone: boolean = false;
}

export class TaskBatchMoveInput {
  tasks: AgentBatchTarget[] = [];
  projectId: string = '';
}

export class ProjectCreateInput {
  name: string = '';
  color: string | null = null;
  icon: string | null = null;
}

export class ProjectPatch {
  present: string[] = [];
  name: string | null = null;
  color: string | null = null;
  icon: string | null = null;
  archived: boolean | null = null;

  has(key: string): boolean {
    return this.present.indexOf(key) >= 0;
  }
}

export class ProjectUpdateInput {
  projectId: string = '';
  expectedVersion: number = 0;
  patch: ProjectPatch = new ProjectPatch();
}

export class CategoryCreateInput {
  name: string = '';
  color: string | null = null;
  icon: string | null = null;
}

export class CategoryPatch {
  present: string[] = [];
  name: string | null = null;
  color: string | null = null;
  icon: string | null = null;

  has(key: string): boolean {
    return this.present.indexOf(key) >= 0;
  }
}

export class CategoryUpdateInput {
  categoryId: string = '';
  expectedVersion: number = 0;
  patch: CategoryPatch = new CategoryPatch();
}

export class CategoryDeleteInput {
  categoryId: string = '';
  expectedVersion: number = 0;
}

export class TagCreateInput {
  projectId: string = '';
  name: string = '';
  color: string | null = null;
}

export class TagPatch {
  present: string[] = [];
  name: string | null = null;
  color: string | null = null;

  has(key: string): boolean {
    return this.present.indexOf(key) >= 0;
  }
}

export class TagUpdateInput {
  tagId: string = '';
  expectedVersion: number = 0;
  patch: TagPatch = new TagPatch();
}

export class TagDeleteInput {
  tagId: string = '';
  expectedVersion: number = 0;
}

export class FilterCreateInput {
  name: string = '';
  criteria: Object | null = null;
}

export class FilterPatch {
  present: string[] = [];
  name: string | null = null;
  criteria: Object | null = null;

  has(key: string): boolean {
    return this.present.indexOf(key) >= 0;
  }
}

export class FilterUpdateInput {
  filterId: string = '';
  expectedVersion: number = 0;
  patch: FilterPatch = new FilterPatch();
}

export class FilterDeleteInput {
  filterId: string = '';
  expectedVersion: number = 0;
}

export class AgentBatchFailure {
  taskId: string;
  code: string;
  message: string;

  constructor(taskId: string, code: string, message: string) {
    this.taskId = taskId;
    this.code = code;
    this.message = message;
  }
}

export class AgentCandidate {
  id: string;
  name: string;

  constructor(id: string, name: string) {
    this.id = id;
    this.name = name;
  }
}

export class AgentToolDetails {
  projects: AgentCandidate[] = [];
  categories: AgentCandidate[] = [];
}

/**
 * Stable tool-result envelope. `ok=false` carries a code the runtime maps to an error row;
 * only the fields relevant to the tool are populated. `replayed`, `reconciled`,
 * `alreadyDeleted` and `alreadyPurged` explain idempotent retries to the model.
 */
export class AgentToolResult {
  ok: boolean;
  code: string = '';
  message: string = '';
  task: AgentTask | null = null;
  tasks: AgentTask[] | null = null;
  externalEvents: AgentExternalEvent[] | null = null;
  externalEvent: AgentExternalEvent | null = null;
  external: AgentExternalMeta | null = null;
  metadata: AgentMetadataSnapshot | null = null;
  project: AgentProject | null = null;
  category: AgentCategory | null = null;
  tag: AgentTag | null = null;
  filter: AgentFilter | null = null;
  updated: AgentTask[] = [];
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
  details: AgentToolDetails | null = null;

  constructor(ok: boolean, code: string = '', message: string = '') {
    this.ok = ok;
    this.code = code;
    this.message = message;
  }
}

/** Thrown inside the executor for expected failures; execute() converts it to AgentToolResult
 * so the stable code crosses the bridge instead of an exception string. */
export class AgentToolFailure extends Error {
  code: string;
  details: AgentToolDetails | null;

  constructor(code: string, message: string, details: AgentToolDetails | null = null) {
    super(message);
    this.code = code;
    this.details = details;
  }
}

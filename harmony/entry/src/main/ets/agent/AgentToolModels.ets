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

export class AgentMetadataSnapshot {
  revision: number;
  projects: AgentProject[];
  categories: AgentCategory[];
  tags: AgentTag[];
  filters: AgentFilter[];

  constructor(
    revision: number,
    projects: AgentProject[],
    categories: AgentCategory[],
    tags: AgentTag[] = [],
    filters: AgentFilter[] = []
  ) {
    this.revision = revision;
    this.projects = projects;
    this.categories = categories;
    this.tags = tags;
    this.filters = filters;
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

export class AgentTaskQuery {
  from: string | null = null;
  to: string | null = null;
  projectId: string | null = null;
  categoryId: string | null = null;
  status: string = 'all';
  query: string | null = null;
  limit: number = 100;
}

export class AgentTaskPage {
  tasks: AgentTask[];
  revision: number;
  truncated: boolean;

  constructor(tasks: AgentTask[], revision: number, truncated: boolean) {
    this.tasks = tasks;
    this.revision = revision;
    this.truncated = truncated;
  }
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
  projectId: string | null = null;
  categoryId: string | null = null;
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
}

export class TaskListInput {
  from: string | null = null;
  to: string | null = null;
  projectId: string | null = null;
  categoryId: string | null = null;
  status: string = 'all';
  query: string | null = null;
  limit: number = 100;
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

export class AgentToolResult {
  ok: boolean;
  code: string = '';
  message: string = '';
  task: AgentTask | null = null;
  tasks: AgentTask[] | null = null;
  metadata: AgentMetadataSnapshot | null = null;
  revision: number = 0;
  truncated: boolean = false;
  replayed: boolean = false;
  reconciled: boolean = false;
  alreadyDeleted: boolean = false;
  warnings: string[] = [];
  details: AgentToolDetails | null = null;

  constructor(ok: boolean, code: string = '', message: string = '') {
    this.ok = ok;
    this.code = code;
    this.message = message;
  }
}

export class AgentToolFailure extends Error {
  code: string;
  details: AgentToolDetails | null;

  constructor(code: string, message: string, details: AgentToolDetails | null = null) {
    super(message);
    this.code = code;
    this.details = details;
  }
}

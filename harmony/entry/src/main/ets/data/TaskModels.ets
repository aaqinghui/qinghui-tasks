// Core task/list/category/tag/view models shared with Android data/Task.kt, TaskCategory.kt,
// TaskProject.kt and TaskTag.kt. Dates are date-only
// ISO strings, times HH:mm and timestamps epoch milliseconds. dirty/serverVersion/serverRevision/
// conflictJson/restoreJson/purgedAt are sync bookkeeping owned by TaskRepository, not the UI. New
// fields need defaults so old backups and server payloads still decode.
export class TaskPriority {
  static readonly none: string = 'none';
  static readonly low: string = 'low';
  static readonly medium: string = 'medium';
  static readonly high: string = 'high';

  static label(value: string): string {
    if (value === TaskPriority.high) {
      return '高';
    }
    if (value === TaskPriority.medium) {
      return '中';
    }
    if (value === TaskPriority.low) {
      return '低';
    }
    return '无';
  }

  static rank(value: string): number {
    if (value === TaskPriority.high) {
      return 3;
    }
    if (value === TaskPriority.medium) {
      return 2;
    }
    if (value === TaskPriority.low) {
      return 1;
    }
    return 0;
  }
}

export function normalizeTaskSortOrder(value: number | undefined): number {
  return value !== undefined && Number.isSafeInteger(value) ? value : 0;
}

export function deviceTimeZone(): string {
  try {
    const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
    return zone !== undefined && zone.length > 0 ? zone : 'Asia/Shanghai';
  } catch (_) {
    return 'Asia/Shanghai';
  }
}

export class Task {
  id: string;
  title: string;
  note: string = '';
  projectId: string = 'inbox';
  categoryId: string = 'life';
  tagIds: string[] = [];
  scheduleDate: string = '';
  scheduleTime: string = '';
  endDate: string = '';
  endTime: string = '';
  deadlineDate: string = '';
  timezone: string = deviceTimeZone();
  allDay: boolean = true;
  url: string = '';
  priority: string = TaskPriority.none;
  completed: boolean = false;
  completedAt: number = 0;
  pinned: boolean = false;
  parentId: string = '';
  checklistJson: string = '';
  remindersJson: string = '';
  repeatJson: string = '';
  kanbanStatus: string = '';
  sortOrder: number = 0;
  version: number = 1;
  createdAt: number = 0;
  updatedAt: number = 0;
  dirty: boolean = true;
  serverVersion: number = 0;
  serverRevision: number = 0;
  updatedBy: string = '';
  conflictJson: string = '';
  deleted: boolean = false;
  deletedAt: number = 0;
  purgedAt: number = 0;
  serverDeleted: boolean = false;
  restoreJson: string = '';
  repeatSeriesId: string = '';
  repeatInstanceDate: string = '';

  constructor(
    id: string,
    title: string,
    note: string = '',
    projectId: string = 'inbox',
    categoryId: string = 'life',
    scheduleDate: string = '',
    scheduleTime: string = '',
    priority: string = TaskPriority.none
  ) {
    this.id = id;
    this.title = title;
    this.note = note;
    this.projectId = projectId;
    this.categoryId = categoryId;
    this.scheduleDate = scheduleDate;
    this.scheduleTime = scheduleTime;
    this.priority = priority;
    this.allDay = scheduleTime.length === 0;
  }
}

export const DEFAULT_PROJECT_COLOR: string = '#5479D4';

export function validProjectColor(value: string): boolean {
  return /^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(value);
}

export class TaskProject {
  color: string;
  id: string;
  name: string;
  archived: boolean = false;
  updatedAt: number = 0;
  sort: number = 0;
  folderId: string = '';

  constructor(id: string, name: string, archived: boolean = false, updatedAt: number = 0,
    color: string = DEFAULT_PROJECT_COLOR, sort: number = 0, folderId: string = '') {
    this.color = validProjectColor(color) ? color : DEFAULT_PROJECT_COLOR;
    this.id = id;
    this.name = name;
    this.archived = archived;
    this.updatedAt = updatedAt;
    this.sort = normalizeTaskSortOrder(sort);
    this.folderId = folderId;
  }
}

export class ProjectFolder {
  id: string;
  name: string;
  icon: string = '📂';
  parentId: string = '';
  sort: number = 0;
  collapsed: boolean = false;
  updatedAt: number = 0;

  constructor(id: string, name: string, icon: string = '📂', parentId: string = '', sort: number = 0,
    collapsed: boolean = false, updatedAt: number = 0) {
    this.id = id;
    this.name = name;
    this.icon = icon.length > 0 ? icon : '📂';
    this.parentId = parentId;
    this.sort = normalizeTaskSortOrder(sort);
    this.collapsed = collapsed;
    this.updatedAt = updatedAt;
  }
}

export class TaskCategory {
  id: string;
  name: string;
  color: string;
  icon: string;
  updatedAt: number = 0;

  deletedAt: number = 0;
  dirty: boolean = false;

  constructor(id: string, name: string, color: string, icon: string, updatedAt: number = 0) {
    this.id = id;
    this.name = name;
    this.color = color;
    this.icon = icon;
    this.updatedAt = updatedAt;
  }
}

export class TaskTag {
  id: string;
  projectId: string;
  name: string;

  color: string;

  constructor(id: string, projectId: string, name: string, color: string = '') {
    this.id = id;
    this.projectId = projectId;
    this.name = name;
    this.color = color;
  }
}

export class CompletedTasksMode {
  static readonly show: string = 'show';
  static readonly collapse: string = 'collapse';
  static readonly hide: string = 'hide';

  static values(): string[] {
    return [CompletedTasksMode.show, CompletedTasksMode.collapse, CompletedTasksMode.hide];
  }

  static isValid(value: string): boolean {
    return CompletedTasksMode.values().indexOf(value) >= 0;
  }

  static label(value: string): string {
    if (value === CompletedTasksMode.show) {
      return '展开';
    }
    if (value === CompletedTasksMode.hide) {
      return '隐藏';
    }
    return '折叠';
  }

  static description(value: string): string {
    if (value === CompletedTasksMode.show) {
      return '已完成任务持续显示在任务列表中';
    }
    if (value === CompletedTasksMode.hide) {
      return '只从任务视图收起，归档、通知和同步数据仍会保留';
    }
    return '任务列表只显示已完成数量，点开后查看';
  }
}

export class TaskView {
  static readonly all: string = 'all';
  static readonly inbox: string = 'inbox';
  static readonly today: string = 'today';
  static readonly upcoming: string = 'upcoming';
  static readonly project: string = 'project';

  type: string;
  projectId: string;
  title: string;

  constructor(type: string, projectId: string = '', title: string = '') {
    this.type = type;
    this.projectId = projectId;
    this.title = title;
  }

  static inboxView(): TaskView {
    return new TaskView(TaskView.inbox, 'inbox', '收集箱');
  }

  static allView(): TaskView {
    return new TaskView(TaskView.all, '', '所有任务');
  }

  static todayView(): TaskView {
    return new TaskView(TaskView.today, '', '今天');
  }

  static upcomingView(): TaskView {
    return new TaskView(TaskView.upcoming, '', '未来 7 天');
  }

  static projectView(projectId: string, title: string): TaskView {
    return new TaskView(TaskView.project, projectId, title);
  }
}

export class FutureTaskGroup {
  date: string;
  title: string;
  active: Task[] = [];
  completed: Task[] = [];

  constructor(date: string, title: string) {
    this.date = date;
    this.title = title;
  }

  isEmpty(): boolean {
    return this.active.length === 0 && this.completed.length === 0;
  }
}

export class TaskViewData {
  overdue: Task[] = [];
  current: Task[] = [];
  completed: Task[] = [];
  futureGroups: FutureTaskGroup[] = [];
  taskDepths: Map<string, number> = new Map<string, number>();
  reorderableIds: Set<string> = new Set<string>();

  activeCount(): number {
    let count = this.overdue.length + this.current.length;
    const seen: Record<string, boolean> = {};
    this.futureGroups.forEach((group: FutureTaskGroup) => {
      group.active.forEach((task: Task) => {
        if (seen[task.id] !== true) {
          seen[task.id] = true;
          count += 1;
        }
      });
    });
    return count;
  }

  isEmpty(): boolean {
    return this.overdue.length === 0 &&
      this.current.length === 0 &&
      this.completed.length === 0 &&
      this.futureGroups.length === 0;
  }
}

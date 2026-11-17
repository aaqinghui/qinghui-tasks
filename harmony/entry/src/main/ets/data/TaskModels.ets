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
  url: string = '';
  priority: string = TaskPriority.none;
  completed: boolean = false;
  pinned: boolean = false;
  parentId: string = '';
  checklistJson: string = '';
  remindersJson: string = '';
  repeatJson: string = '';
  kanbanStatus: string = '';
  version: number = 1;
  updatedAt: number = 0;
  dirty: boolean = true;
  deleted: boolean = false;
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
  }
}

export class TaskProject {
  id: string;
  name: string;
  archived: boolean = false;
  updatedAt: number = 0;

  constructor(id: string, name: string, archived: boolean = false, updatedAt: number = 0) {
    this.id = id;
    this.name = name;
    this.archived = archived;
    this.updatedAt = updatedAt;
  }
}

export class TaskCategory {
  id: string;
  name: string;
  color: string;
  icon: string;
  updatedAt: number = 0;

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

  constructor(id: string, projectId: string, name: string) {
    this.id = id;
    this.projectId = projectId;
    this.name = name;
  }
}

export class TaskView {
  static readonly inbox: string = 'inbox';
  static readonly today: string = 'today';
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

  static todayView(): TaskView {
    return new TaskView(TaskView.today, '', '今天');
  }

  static projectView(projectId: string, title: string): TaskView {
    return new TaskView(TaskView.project, projectId, title);
  }
}

export class TaskViewData {
  overdue: Task[] = [];
  current: Task[] = [];
  completed: Task[] = [];

  activeCount(): number {
    return this.overdue.length + this.current.length;
  }

  isEmpty(): boolean {
    return this.overdue.length === 0 && this.current.length === 0 && this.completed.length === 0;
  }
}

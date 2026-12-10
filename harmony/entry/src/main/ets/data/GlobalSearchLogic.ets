import { Task, TaskProject, TaskTag, TaskView } from './TaskModels';
import { TaskFilterCriteria } from './TaskFilterLogic';
import { BoardColumn, BoardColumnsData, DayPlanItem, OrganizerEntity, OrganizerKind } from './OrganizerModels';
import { buildMonthGridDates, calendarTasksForRange } from './CalendarMatrixLogic';
import { calendarRangeDates, CalendarViewMode } from './CalendarViewLogic';
import { ExternalCalendarEvent, ExternalEventWindow } from './ExternalCalendarModels';
import { filterExternalEventsToWindow } from './ExternalCalendarLogic';
import { canonicalBoardColumn, visibleBoardColumns } from './TaskBoardLogic';
import { ChecklistItem, decodeChecklistItems } from './TaskJson';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

type ProjectCurrentTasks = (
  tasks: Task[],
  projects: TaskProject[],
  dayPlan: DayPlanItem[]
) => Task[];

export class CurrentTaskSearchScope {
  readonly project: ProjectCurrentTasks;
  readonly calendarWindow: ExternalEventWindow | undefined;

  constructor(project: ProjectCurrentTasks, calendarWindow?: ExternalEventWindow) {
    this.project = project;
    this.calendarWindow = calendarWindow;
  }

  match(tasks: Task[], query: string, tags: TaskTag[] = [], boardLayouts: OrganizerEntity[] = []): Task[] {
    return matchTaskText(tasks, query, tags, boardLayouts);
  }
}

class TaskSearchMetadata {
  private readonly tagNames = new Map<string, Map<string, string>>();
  private readonly columnNames = new Map<string, Map<string, string>>();
  private readonly defaultColumns = new Map<string, string>();

  constructor(tags: TaskTag[], boardLayouts: OrganizerEntity[]) {
    tags.forEach((tag: TaskTag) => {
      const names = this.tagNames.get(tag.projectId) ?? new Map<string, string>();
      names.set(tag.id, tag.name);
      this.tagNames.set(tag.projectId, names);
    });
    visibleBoardColumns([]).forEach((column: BoardColumn) => {
      if (column.id) { this.defaultColumns.set(column.id, column.name); }
    });
    boardLayouts.forEach((layout: OrganizerEntity) => {
      if (layout.kind !== OrganizerKind.boardColumns) { return; }
      const columns = (layout.data as BoardColumnsData).columns;
      if (columns.length === 0) { return; }
      const names = new Map<string, string>();
      columns.forEach((column: BoardColumn) => {
        if (column.id) { names.set(canonicalBoardColumn(column.id, layout.id), column.name); }
      });
      this.columnNames.set(layout.id, names);
    });
  }

  matchesTask(task: Task, keyword: string, scoped: boolean): boolean {
    const field = (name: string): boolean => QhControlPolicy.searchGlobalFields.indexOf(name) >= 0;
    if ((field('title') && task.title.toLocaleLowerCase().includes(keyword)) ||
      (field('note') && task.note.toLocaleLowerCase().includes(keyword)) ||
      (field('url') && task.url.toLocaleLowerCase().includes(keyword)) ||
      (field('checklist') && decodeChecklistItems(task.checklistJson).some((item: ChecklistItem) =>
        item.title.toLocaleLowerCase().includes(keyword)))) {
      return true;
    }
    const tags = this.tagNames.get(task.projectId);
    const tagKeyword = QhControlPolicy.searchTagHashPrefix && keyword.startsWith('#')
      ? keyword.substring(1)
      : keyword;
    if (field('tag') && tags !== undefined && tagKeyword.length > 0 && task.tagIds.some((id: string) =>
      (tags.get(id) ?? '').toLocaleLowerCase().includes(tagKeyword))) {
      return true;
    }
    const columns = this.columnNames.get(task.projectId);
    const id = canonicalBoardColumn(task.kanbanStatus, task.projectId);
    let status = columns?.get(id) ?? this.defaultColumns.get(id) ?? '';
    if (scoped && status.length === 0) {
      status = id.length === 0 ? `默认（${columns?.get('doing') ?? this.defaultColumns.get('doing')}）` :
        task.kanbanStatus;
    }
    return field('status') && status.toLocaleLowerCase().includes(keyword);
  }
}

export function matchTaskText(tasks: Task[], query: string, tags: TaskTag[],
  boardLayouts: OrganizerEntity[]): Task[] {
  const keyword = query.trim().toLocaleLowerCase();
  if (keyword.length === 0) { return tasks; }
  const metadata = new TaskSearchMetadata(tags, boardLayouts);
  return tasks.filter((task: Task) => metadata.matchesTask(task, keyword, true));
}

export function filterTaskListsAndTags(tasks: Task[], projectId: string, tagId: string): Task[] {
  if (projectId === 'all' && tagId === 'all') {
    return tasks;
  }
  return tasks.filter((task: Task) =>
    (projectId === 'all' || task.projectId === projectId) &&
    (tagId === 'all' || task.tagIds.indexOf(tagId) >= 0));
}

export function calendarSearchDates(mode: string, selectedDate: string, month: string, focusedDay: string): string[] {
  if (focusedDay.length > 0) {
    return [focusedDay];
  }
  if (mode === CalendarViewMode.month) {
    return buildMonthGridDates(month);
  }
  if (mode === CalendarViewMode.year) {
    const year = selectedDate.substring(0, 4);
    return [`${year}-01-01`, `${year}-12-31`];
  }
  return calendarRangeDates(selectedDate, mode);
}

export function projectCalendarSearchTasks(
  tasks: Task[],
  dates: string[],
  categoryId: string,
  hideCompleted: boolean
): Task[] {
  if (dates.length === 0) {
    return [];
  }
  const scoped = categoryId === 'all' ? tasks : tasks.filter((task: Task) => task.categoryId === categoryId);
  return calendarTasksForRange(scoped, dates[0], dates[dates.length - 1], hideCompleted);
}

export function searchExternalCalendarEvents(
  events: ExternalCalendarEvent[],
  window: ExternalEventWindow,
  query: string
): ExternalCalendarEvent[] {
  const keyword = query.trim().toLocaleLowerCase();
  const scoped = filterExternalEventsToWindow(events, window);
  return keyword.length === 0 ? scoped : scoped.filter((event: ExternalCalendarEvent) =>
    event.title.toLocaleLowerCase().includes(keyword) ||
    event.calendarName.toLocaleLowerCase().includes(keyword) ||
    event.sourceName.toLocaleLowerCase().includes(keyword));
}

export class GlobalSearchResults {
  tasks: Task[] = [];
  projects: TaskProject[] = [];
  tags: TaskTag[] = [];

  count(): number {
    return this.tasks.length + this.projects.length + this.tags.length;
  }
}

export class SearchJumpState {
  readonly view: TaskView;
  readonly criteria: TaskFilterCriteria;
  readonly filterId: string;
  readonly scrollOffset: number;
  readonly completedExpanded: boolean;
  readonly section: string;
  readonly categoryId: string;
  readonly sortMode: string;

  constructor(view: TaskView, criteria: TaskFilterCriteria, filterId: string, scrollOffset: number,
    completedExpanded: boolean, section: string, categoryId: string, sortMode: string) {
    this.view = view;
    this.criteria = criteria;
    this.filterId = filterId;
    this.scrollOffset = scrollOffset;
    this.completedExpanded = completedExpanded;
    this.section = section;
    this.categoryId = categoryId;
    this.sortMode = sortMode;
  }
}

export function searchAllLists(
  tasks: Task[],
  projects: TaskProject[],
  tags: TaskTag[],
  query: string,
  boardLayouts: OrganizerEntity[] = []
): GlobalSearchResults {
  const result = new GlobalSearchResults();
  const keyword = query.trim().toLocaleLowerCase();
  if (keyword.length === 0) {
    return result;
  }
  const metadata = new TaskSearchMetadata(tags, boardLayouts);
  result.tasks = tasks.filter((task: Task) => !task.deleted && metadata.matchesTask(task, keyword, false))
    .sort((left: Task, right: Task): number =>
      left.completed === right.completed ? right.updatedAt - left.updatedAt : (left.completed ? 1 : -1));
  result.projects = projects.filter((project: TaskProject) => project.name.toLocaleLowerCase().includes(keyword));
  const projectIds = new Set<string>(projects.map((project: TaskProject) => project.id));
  result.tags = tags.filter((tag: TaskTag) => projectIds.has(tag.projectId) &&
    tag.name.toLocaleLowerCase().includes(keyword.startsWith('#') ? keyword.substring(1) : keyword));
  if (keyword === '#') {
    result.tags = [];
  }
  return result;
}

import { sortTasks } from './TaskLogic';
import { Task, TaskProject, TaskTag, TaskView } from './TaskModels';
import { TaskFilterCriteria } from './TaskFilterLogic';
import { DayPlanItem } from './OrganizerModels';
import { buildMonthGridDates, calendarTasksForRange, searchMatrixTasks } from './CalendarMatrixLogic';
import { calendarRangeDates, CalendarViewMode } from './CalendarViewLogic';
import { ExternalCalendarEvent, ExternalEventWindow } from './ExternalCalendarModels';
import { filterExternalEventsToWindow } from './ExternalCalendarLogic';

type ProjectCurrentTasks = (
  tasks: Task[],
  projects: TaskProject[],
  dayPlan: DayPlanItem[]
) => Task[];

type MatchSearchTasks = (tasks: Task[], query: string) => Task[];

export class CurrentTaskSearchScope {
  readonly project: ProjectCurrentTasks;
  readonly match: MatchSearchTasks;
  readonly calendarWindow: ExternalEventWindow | undefined;

  constructor(
    project: ProjectCurrentTasks,
    match: MatchSearchTasks = matchTaskText,
    calendarWindow?: ExternalEventWindow
  ) {
    this.project = project;
    this.match = match;
    this.calendarWindow = calendarWindow;
  }
}

function includesTaskText(task: Task, keyword: string): boolean {
  return task.title.toLocaleLowerCase().includes(keyword) || task.note.toLocaleLowerCase().includes(keyword);
}

function matchTaskText(tasks: Task[], query: string): Task[] {
  const keyword = query.trim().toLocaleLowerCase();
  return keyword.length === 0 ? tasks : tasks.filter((task: Task) => includesTaskText(task, keyword));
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

export function matchMatrixSearchText(tasks: Task[], query: string): Task[] {
  return searchMatrixTasks(tasks, [], query);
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
  query: string
): GlobalSearchResults {
  const result = new GlobalSearchResults();
  const keyword = query.trim().toLocaleLowerCase();
  if (keyword.length === 0) {
    return result;
  }
  result.tasks = sortTasks(tasks.filter((task: Task) => !task.deleted && includesTaskText(task, keyword)), false);
  result.projects = projects.filter((project: TaskProject) => project.name.toLocaleLowerCase().includes(keyword));
  const projectIds = new Set<string>(projects.map((project: TaskProject) => project.id));
  result.tags = tags.filter((tag: TaskTag) => projectIds.has(tag.projectId) &&
    tag.name.toLocaleLowerCase().includes(keyword.startsWith('#') ? keyword.substring(1) : keyword));
  if (keyword === '#') {
    result.tags = [];
  }
  return result;
}

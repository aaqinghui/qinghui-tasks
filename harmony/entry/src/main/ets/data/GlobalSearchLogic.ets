import { sortTasks } from './TaskLogic';
import { Task, TaskProject, TaskTag, TaskView } from './TaskModels';
import { TaskFilterCriteria } from './TaskFilterLogic';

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

  constructor(view: TaskView, criteria: TaskFilterCriteria, filterId: string, scrollOffset: number,
    completedExpanded: boolean, section: string) {
    this.view = view;
    this.criteria = criteria;
    this.filterId = filterId;
    this.scrollOffset = scrollOffset;
    this.completedExpanded = completedExpanded;
    this.section = section;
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
  result.tasks = sortTasks(tasks.filter((task: Task) => !task.deleted &&
    (task.title.toLocaleLowerCase().includes(keyword) || task.note.toLocaleLowerCase().includes(keyword))), false);
  result.projects = projects.filter((project: TaskProject) => project.name.toLocaleLowerCase().includes(keyword));
  const projectIds = new Set<string>(projects.map((project: TaskProject) => project.id));
  result.tags = tags.filter((tag: TaskTag) => projectIds.has(tag.projectId) &&
    tag.name.toLocaleLowerCase().includes(keyword.startsWith('#') ? keyword.substring(1) : keyword));
  if (keyword === '#') {
    result.tags = [];
  }
  return result;
}

import { SavedTaskFilter, TaskFilterCriteria, TASK_FILTER_ALL } from './TaskFilterLogic';
import { TaskCategory, TaskProject, TaskView } from './TaskModels';

export class TaskHome {
  view: TaskView = TaskView.todayView();
  filterId: string = '';
  categoryId: string = '';
  criteria: TaskFilterCriteria = new TaskFilterCriteria();
}

export function resolveTaskHome(key: string, projects: TaskProject[], categories: TaskCategory[], filters: SavedTaskFilter[]): TaskHome {
  const home = new TaskHome();
  if (key === TaskView.inbox) { home.view = TaskView.inboxView(); }
  else if (key === TaskView.all) { home.view = TaskView.allView(); }
  else if (key === TaskView.upcoming) { home.view = TaskView.upcomingView(); }
  else if (key.startsWith('project:')) {
    const project = projects.find((item: TaskProject) => item.id === key.slice(8) && !item.archived);
    if (project) { home.view = TaskView.projectView(project.id, project.name); }
  } else if (key.startsWith('category:')) {
    const category = categories.find((item: TaskCategory) => item.id === key.slice(9));
    if (category) {
      home.categoryId = category.id; home.view = TaskView.allView();
      home.criteria = new TaskFilterCriteria(TASK_FILTER_ALL, category.id);
    }
  } else if (key.startsWith('filter:')) {
    const filter = filters.find((item: SavedTaskFilter) => item.id === key.slice(7) && !item.deleted);
    if (filter) { home.view = TaskView.allView(); home.filterId = filter.id; home.criteria = filter.criteria.clone(); }
  }
  return home;
}

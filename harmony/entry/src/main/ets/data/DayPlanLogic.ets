import { DayPlanItem } from './OrganizerModels';
import { repeatOccurrence, supportsRepeatExpansion } from './RepeatProjection';
import { Task, TaskProject, TaskViewData } from './TaskModels';

export function dayPlanReference(task: Task): DayPlanItem {
  if (task.repeatSeriesId.length > 0) {
    return { taskId: task.repeatSeriesId, occurrenceDate: task.repeatInstanceDate };
  }
  return { taskId: task.id };
}

export function eligiblePlanProjects(projects: TaskProject[]): Set<string> {
  return new Set<string>(projects.filter((project: TaskProject) => !project.archived)
    .map((project: TaskProject) => project.id));
}

export function resolvePlannedTask(
  item: DayPlanItem,
  tasks: Map<string, Task>,
  projects: Set<string>
): Task | undefined {
  const task = tasks.get(item.taskId);
  if (task === undefined || task.deleted) {
    return undefined;
  }
  const occurrence = item.occurrenceDate === undefined ?
    (supportsRepeatExpansion(task) ? undefined : task) : repeatOccurrence(task, item.occurrenceDate);
  return occurrence !== undefined && projects.has(occurrence.projectId) ? occurrence : undefined;
}

export function addHandPickedTasks(
  data: TaskViewData,
  tasks: Task[],
  projects: TaskProject[],
  items: DayPlanItem[]
): void {
  if (items.length === 0) {
    return;
  }
  const byId = new Map<string, Task>();
  tasks.forEach((task: Task) => { byId.set(task.id, task); });
  const eligible = eligiblePlanProjects(projects);
  const seen = new Set<string>();
  const active: Task[] = [];
  const completed: Task[] = [];
  for (const item of items) {
    const task = resolvePlannedTask(item, byId, eligible);
    if (task !== undefined && !seen.has(task.id)) {
      seen.add(task.id);
      if (task.completed) {
        completed.push(task);
      } else {
        active.push(task);
      }
    }
  }
  data.overdue = data.overdue.filter((task: Task) => !seen.has(task.id));
  data.current = active.concat(data.current.filter((task: Task) => !seen.has(task.id)));
  data.completed = completed.concat(data.completed.filter((task: Task) => !seen.has(task.id)));
}

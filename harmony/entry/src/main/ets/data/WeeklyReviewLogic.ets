import { calendarTasksForRange } from './CalendarMatrixLogic';
import { weekStart } from './CalendarViewLogic';
import { resolvePlannedTask } from './DayPlanLogic';
import { DayPlanData, OrganizerEntity } from './OrganizerModels';
import { addDaysIso, completedRepeatOccurrences, repeatDeadlineOccurrences, supportsRepeatExpansion } from './RepeatProjection';
import { updatedDateIso } from './TaskLogic';
import { Task, TaskProject } from './TaskModels';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

export class ReviewWeek {
  readonly start: string;
  readonly end: string;
  readonly nextStart: string;
  readonly nextEnd: string;

  constructor(anchor: string) {
    this.start = weekStart(anchor);
    this.end = addDaysIso(this.start, 6);
    this.nextStart = addDaysIso(this.start, QhControlPolicy.weeklyReviewNextWindowDays);
    this.nextEnd = addDaysIso(this.start, QhControlPolicy.weeklyReviewNextWindowDays * 2 - 1);
  }
}

export class ReviewList {
  readonly id: string;
  readonly name: string;
  completed: Task[] = [];
  missed: Task[] = [];
  nextDue: Task[] = [];

  constructor(id: string, name: string) {
    this.id = id;
    this.name = name;
  }
}

function within(value: string, from: string, to: string): boolean {
  return value >= from && value <= to;
}

function incompleteAt(task: Task, date: string): boolean {
  if (QhControlPolicy.weeklyReviewExcludeAbandoned && task.kanbanStatus === 'abandoned') {
    return false;
  }
  return !task.completed || (task.completedAt > 0 && updatedDateIso(task.completedAt) > date);
}

export function weeklyReviewGroups(
  tasks: Task[],
  projects: TaskProject[],
  plans: OrganizerEntity[],
  week: ReviewWeek
): ReviewList[] {
  const lists = new Map<string, ReviewList>();
  const ids = new Set<string>();
  for (const project of projects) {
    lists.set(project.id, new ReviewList(project.id, project.name));
    ids.add(project.id);
  }
  const lookup = new Map<string, Task>();
  const completed = new Map<string, Task>();
  const missed = new Map<string, Task>();
  const upcoming = new Map<string, Task>();
  tasks.forEach((task: Task) => {
    if (task.deleted) {
      return;
    }
    lookup.set(task.id, task);
    if (task.completed && task.completedAt > 0 &&
      within(updatedDateIso(task.completedAt), week.start, week.end)) {
      completed.set(task.id, task);
    }
    if (supportsRepeatExpansion(task)) {
      for (const occurrence of completedRepeatOccurrences(task, week.start, week.end)) {
        completed.set(occurrence.id, occurrence);
      }
      for (const occurrence of repeatDeadlineOccurrences(task, week.start, week.nextEnd)) {
        if (within(occurrence.deadlineDate, week.start, week.end) && incompleteAt(occurrence, week.end)) {
          missed.set(occurrence.id, occurrence);
        } else if (within(occurrence.deadlineDate, week.nextStart, week.nextEnd) &&
          incompleteAt(occurrence, week.end)) {
          upcoming.set(occurrence.id, occurrence);
        }
      }
    } else if (within(task.deadlineDate, week.start, week.end) && incompleteAt(task, week.end)) {
      missed.set(task.id, task);
    } else if (within(task.deadlineDate, week.nextStart, week.nextEnd) &&
      incompleteAt(task, week.end)) {
      upcoming.set(task.id, task);
    }
  });
  for (const task of calendarTasksForRange(tasks, week.start, week.end)) {
    if (incompleteAt(task, week.end)) {
      missed.set(task.id, task);
    }
  }
  for (const plan of plans) {
    if (!within(plan.id, week.start, week.end)) {
      continue;
    }
    for (const item of (plan.data as DayPlanData).items) {
      const task = resolvePlannedTask(item, lookup, ids);
      if (task !== undefined && incompleteAt(task, week.end)) {
        missed.set(task.id, task);
      }
    }
  }
  const group = (task: Task): ReviewList => {
    let list = lists.get(task.projectId);
    if (list === undefined) {
      list = new ReviewList(task.projectId, '原清单不可用');
      lists.set(task.projectId, list);
    }
    return list;
  };
  completed.forEach((task: Task) => { group(task).completed.push(task); });
  missed.forEach((task: Task) => { group(task).missed.push(task); });
  upcoming.forEach((task: Task) => { group(task).nextDue.push(task); });
  return Array.from(lists.values()).filter((list: ReviewList) =>
    list.completed.length + list.missed.length + list.nextDue.length > 0).map((list: ReviewList) => {
      list.completed.sort((left: Task, right: Task): number => right.completedAt - left.completedAt);
      list.missed.sort((left: Task, right: Task): number => {
        const leftKey = left.deadlineDate || left.scheduleDate;
        const rightKey = right.deadlineDate || right.scheduleDate;
        if (leftKey !== rightKey) {
          return leftKey < rightKey ? -1 : 1;
        }
        if (!QhControlPolicy.weeklyReviewSortUnfinishedByTitle || left.title === right.title) {
          return 0;
        }
        return left.title < right.title ? -1 : 1;
      });
      list.nextDue.sort((left: Task, right: Task): number => {
        if (left.deadlineDate !== right.deadlineDate) {
          return left.deadlineDate < right.deadlineDate ? -1 : 1;
        }
        if (!QhControlPolicy.weeklyReviewSortUnfinishedByTitle || left.title === right.title) {
          return 0;
        }
        return left.title < right.title ? -1 : 1;
      });
      return list;
    });
}

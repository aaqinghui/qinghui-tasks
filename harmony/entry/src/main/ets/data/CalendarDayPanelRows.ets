import { externalEventIdentity } from './ExternalCalendarLogic';
import { ExternalCalendarEvent } from './ExternalCalendarModels';
import { Task } from './TaskModels';

export class CalendarDayPanelRow {
  readonly key: string;
  readonly task?: Task;
  readonly externalEvent?: ExternalCalendarEvent;
  readonly showDivider: boolean;

  constructor(key: string, task?: Task, externalEvent?: ExternalCalendarEvent, showDivider: boolean = false) {
    this.key = key;
    this.task = task;
    this.externalEvent = externalEvent;
    this.showDivider = showDivider;
  }
}

export function buildCalendarDayPanelRows(
  date: string,
  active: Task[],
  external: ExternalCalendarEvent[],
  completed: Task[],
  expandCompleted: boolean
): CalendarDayPanelRow[] {
  const rows: CalendarDayPanelRow[] = [];
  active.forEach((task: Task) => {
    rows.push(new CalendarDayPanelRow(`task-${date}-${task.id}-${task.repeatInstanceDate}`, task));
  });
  external.forEach((event: ExternalCalendarEvent, index: number) => {
    rows.push(new CalendarDayPanelRow(`external-${date}-${externalEventIdentity(event)}`, undefined, event,
      index < external.length - 1));
  });
  if (completed.length > 0) {
    rows.push(new CalendarDayPanelRow(`completed-header-${date}`));
    if (expandCompleted) {
      completed.forEach((task: Task) => {
        rows.push(new CalendarDayPanelRow(`task-${date}-${task.id}-${task.repeatInstanceDate}`, task));
      });
    }
  }
  return rows;
}

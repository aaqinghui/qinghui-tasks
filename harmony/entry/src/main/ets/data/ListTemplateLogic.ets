import { ListTemplateData, ListTemplateItem, ORGANIZER_ITEM_LIMIT, validListTemplate } from './OrganizerModels';
import { addDaysIso, daysBetweenIso, isValidIsoDate } from './RepeatProjection';
import { ChecklistItem, decodeChecklistItems, decodeReminderTimes, encodeChecklistItems, encodeReminderTimes } from './TaskJson';
import { Task, TaskPriority } from './TaskModels';

export function tasksWithParentsFirst(tasks: Task[]): Task[] {
  const byId = new Map<string, Task>();
  const dependents = new Map<string, Task[]>();
  const result: Task[] = [];
  tasks.forEach((task: Task) => { byId.set(task.id, task); });
  for (const task of tasks) {
    if (!byId.has(task.parentId)) {
      result.push(task);
    } else {
      const next = dependents.get(task.parentId) ?? [];
      next.push(task);
      dependents.set(task.parentId, next);
    }
  }
  for (let index = 0; index < result.length; index += 1) {
    const children = dependents.get(result[index].id);
    if (children !== undefined) {
      children.forEach((child: Task) => { result.push(child); });
    }
  }
  return result;
}

export function defaultTemplateDate(tasks: Task[], projectId: string, fallback: string): string {
  let earliest = '';
  tasks.forEach((task: Task) => {
    if (!task.deleted && task.projectId === projectId && isValidIsoDate(task.scheduleDate) &&
      (earliest.length === 0 || task.scheduleDate < earliest)) {
      earliest = task.scheduleDate;
    }
  });
  return earliest || fallback;
}

function offsetDays(base: string, date: string): number | undefined {
  return isValidIsoDate(date) ? daysBetweenIso(base, date) : undefined;
}

function offsetDate(base: string, offset: number | undefined): string {
  if (offset === undefined) {
    return '';
  }
  const date = addDaysIso(base, offset);
  if (!isValidIsoDate(date)) {
    throw new Error('套用后的日期超出范围，请调整基准日');
  }
  return date;
}

export function buildListTemplate(name: string, base: string, tasks: Task[], projectId: string): ListTemplateData {
  const source = tasks.filter((task: Task) => !task.deleted && task.projectId === projectId);
  if (!isValidIsoDate(base) || source.length > ORGANIZER_ITEM_LIMIT) {
    throw new Error('请选择有效基准日，单个模板最多包含 500 项');
  }
  const ordered = tasksWithParentsFirst(source);
  if (ordered.length !== source.length) {
    throw new Error('清单中存在循环的父子任务关系');
  }
  const keys = new Map<string, string>();
  const items = ordered.map((task: Task, index: number): ListTemplateItem => {
    const key = `t${index + 1}`;
    keys.set(task.id, key);
    const item: ListTemplateItem = {
      key: key, title: task.title, parentKey: keys.get(task.parentId),
      note: task.note || undefined, priority: task.priority,
      startOffsetDays: offsetDays(base, task.scheduleDate),
      endOffsetDays: offsetDays(base, task.endDate),
      deadlineOffsetDays: offsetDays(base, task.deadlineDate),
      time: task.scheduleTime || undefined, endTime: task.endTime || undefined,
      reminderTimes: decodeReminderTimes(task.remindersJson),
      checklist: decodeChecklistItems(task.checklistJson).map((check: ChecklistItem) => check.title.trim())
        .filter((title: string) => title.length > 0)
    };
    return item;
  });
  const data: ListTemplateData = { name: name.trim(), items: items };
  if (!validListTemplate(data)) {
    throw new Error('模板名称、任务日期或检查项不符合要求');
  }
  return data;
}

export function instantiateListTemplate(
  data: ListTemplateData,
  projectId: string,
  base: string,
  allocateId: () => string,
  now: number
): Task[] {
  if (!isValidIsoDate(base) || !validListTemplate(data)) {
    throw new Error('模板数据或基准日无效');
  }
  const ids = new Map<string, string>();
  return data.items.map((item: ListTemplateItem, index: number): Task => {
    const task = new Task(allocateId(), item.title, item.note ?? '', projectId, 'life',
      offsetDate(base, item.startOffsetDays), item.time ?? '', item.priority ?? TaskPriority.none);
    task.parentId = item.parentKey === undefined ? '' : ids.get(item.parentKey) ?? '';
    task.endDate = offsetDate(base, item.endOffsetDays);
    task.endTime = item.endTime ?? '';
    task.allDay = task.scheduleTime.length === 0 && task.endTime.length === 0;
    task.deadlineDate = offsetDate(base, item.deadlineOffsetDays);
    task.remindersJson = encodeReminderTimes(item.reminderTimes ?? []);
    task.checklistJson = encodeChecklistItems((item.checklist ?? []).map((title: string) =>
      new ChecklistItem(allocateId(), title)));
    task.createdAt = now;
    task.updatedAt = now + index;
    ids.set(item.key, task.id);
    return task;
  });
}

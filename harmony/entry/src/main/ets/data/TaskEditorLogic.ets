import {
  addDaysIso,
  daysBetweenIso,
  isValidIsoDate,
  sanitizeInheritedRepeatProjectOverrides
} from './RepeatProjection';
import { cloneTask } from './TaskLogic';
import { Task, TaskTag } from './TaskModels';

export function buildEditorSignature(values: string[]): string {
  return values.join('\u0001');
}

export function editorDateLabel(isoDate: string, today: string): string {
  if (isoDate.length === 0) {
    return '设日期';
  }
  if (!isValidIsoDate(isoDate)) {
    return isoDate;
  }
  const parts = isoDate.split('-');
  const date = new Date(Date.UTC(
    Number(parts[0]),
    Number(parts[1]) - 1,
    Number(parts[2])
  ));
  const weekdays = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
  return `${Number(parts[1])}月${Number(parts[2])}日 ${weekdays[date.getUTCDay()]}`;
}

export function normalizeIdList(ids: string[]): string[] {
  const result: string[] = [];
  ids.forEach((id: string) => {
    if (id.length > 0 && result.indexOf(id) < 0) {
      result.push(id);
    }
  });
  return result;
}

export function endDateAfterReschedule(start: string, end: string, date: string): string {
  if (!isValidIsoDate(date) || !isValidIsoDate(start) || !isValidIsoDate(end) || end < start) {
    return end;
  }
  const shifted = addDaysIso(date, daysBetweenIso(start, end));
  if (!isValidIsoDate(shifted)) {
    throw new Error('改期后的结束日期超出范围');
  }
  return shifted;
}

export function projectTagIds(tags: TaskTag[], projectId: string): Set<string> {
  return new Set<string>(tags.filter((tag: TaskTag) => tag.projectId === projectId)
    .map((tag: TaskTag) => tag.id));
}

export function withTaskProject(
  task: Task,
  projectId: string,
  availableTagIds: Set<string>
): Task {
  if (task.projectId === projectId) {
    return task;
  }
  const moved = cloneTask(task);
  moved.projectId = projectId;
  moved.tagIds = task.tagIds.filter((id: string) => availableTagIds.has(id));
  moved.kanbanStatus = '';
  moved.sortOrder = 0;
  if (task.repeatSeriesId.length === 0 && task.repeatJson.length > 0) {
    moved.repeatJson = sanitizeInheritedRepeatProjectOverrides(task.repeatJson, availableTagIds);
  }
  return moved;
}

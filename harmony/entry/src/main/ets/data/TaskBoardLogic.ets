import { BoardColumn } from './OrganizerModels';
import { Task } from './TaskModels';

export const BOARD_COMPLETED: string = 'completed';

const FALLBACK_COLUMNS: BoardColumn[] = [
  { id: 'doing', name: '进行中', color: '', icon: '', sort: 0, isFixed: true },
  { id: 'short_term', name: '短期', color: '', icon: '', sort: 10, isFixed: false },
  { id: 'long_term', name: '长期', color: '', icon: '', sort: 20, isFixed: false },
  { id: BOARD_COMPLETED, name: '已完成', color: '', icon: '', sort: 100, isFixed: true },
  { id: 'abandoned', name: '放弃', color: '', icon: '', sort: 110, isFixed: true }
];

export class BoardGroup {
  readonly column: BoardColumn;
  readonly tasks: Task[] = [];
  readonly sourceOnly: boolean;

  constructor(column: BoardColumn, sourceOnly: boolean = false) {
    this.column = column;
    this.sourceOnly = sourceOnly;
  }
}

export class BoardEdit {
  readonly before: Task;
  readonly after: Task;
  readonly originalDate: string;
  readonly generation: number;

  constructor(before: Task, after: Task, originalDate: string, generation: number) {
    this.before = before;
    this.after = after;
    this.originalDate = originalDate;
    this.generation = generation;
  }
}

export function canonicalBoardColumn(id: string, projectId: string): string {
  const prefix = projectId + '__';
  return id.startsWith(prefix) ? id.substring(prefix.length) : id;
}

export function boardColumnId(task: Task): string {
  if (task.completed) {
    return BOARD_COMPLETED;
  }
  const id = task.kanbanStatus;
  return id === BOARD_COMPLETED ? '' : id;
}

export function visibleBoardColumns(columns: BoardColumn[]): BoardColumn[] {
  const actual = (columns.length === 0 ? FALLBACK_COLUMNS : columns).slice().sort(
    (left: BoardColumn, right: BoardColumn): number => left.sort - right.sort);
  if (!actual.some((column: BoardColumn) => column.id === BOARD_COMPLETED)) {
    actual.push(FALLBACK_COLUMNS[3]);
  }
  const unassigned: BoardColumn = { id: '', name: '待办', color: '', icon: '', sort: 0, isFixed: true };
  return [unassigned].concat(actual);
}

export function buildBoardGroups(tasks: Task[], columns: BoardColumn[]): BoardGroup[] {
  const groups = visibleBoardColumns(columns).map((column: BoardColumn) => new BoardGroup(column));
  const byId = new Map<string, BoardGroup>();
  groups.forEach((group: BoardGroup) => { byId.set(group.column.id, group); });
  for (const task of tasks) {
    if (task.deleted) {
      continue;
    }
    const id = boardColumnId(task);
    let group = byId.get(id);
    if (group === undefined) {
      const legacy = canonicalBoardColumn(id, task.projectId);
      group = byId.get(legacy);
    }
    if (group === undefined) {
      const source: BoardColumn = { id: id, name: `来源列 · ${id}`, color: '', icon: '', sort: 0, isFixed: false };
      group = new BoardGroup(source, true);
      byId.set(id, group);
      groups.push(group);
    }
    group.tasks.push(task);
  }
  return groups;
}

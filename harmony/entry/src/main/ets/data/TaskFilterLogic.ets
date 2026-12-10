// Saved-filter model and evaluation shared with Android's data/TaskFilter.kt. Criteria are stored
// as JSON: "all" selections are encoded with the legacy sentinel 全部 for older clients, while
// decoding accepts both forms. Date scopes expand recurring tasks through RepeatProjection before
// matching, so a series appears on every matching day rather than only on its base date.
import { DayPlanItem } from './OrganizerModels';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { addHandPickedTasks } from './DayPlanLogic';
import { ChecklistItem, decodeChecklistItems } from './TaskJson';
import { BoardColumn, BoardColumnsData, OrganizerEntity, OrganizerKind } from './OrganizerModels';
import { canonicalBoardColumn, visibleBoardColumns } from './TaskBoardLogic';
import {
  CompletedTasksMode,
  FutureTaskGroup,
  Task,
  TaskCategory,
  TaskPriority,
  TaskProject,
  TaskTag,
  TaskView,
  TaskViewData
} from './TaskModels';
import { buildFutureTaskGroups, buildTaskPageViewData, sortUpcomingTasks } from './TaskViewLogic';
import { sortTasks } from './TaskLogic';
import {
  addDaysIso,
  isValidIsoDate,
  movedRepeatOccurrences,
  repeatOccurrences,
  supportsRepeatExpansion
} from './RepeatProjection';

export const TASK_FILTER_ALL: string = 'all';
const FILTER_ALL_LEGACY: string = '全部';
const FILTER_NAME_MAX_LENGTH: number = 40;
const FILTER_OCCURRENCE_MAX: number = QhControlPolicy.filterOverdueMaxInstances;
const OVERDUE_RECENT_DAYS: number = QhControlPolicy.filterOverdueRecentDays;
const OVERDUE_FALLBACK_DAYS: number = QhControlPolicy.filterOverdueLookbackDays;

export class TaskFilterDateScope {
  static readonly all: string = 'All';
  static readonly today: string = 'Today';
  static readonly overdue: string = 'Overdue';
  static readonly next7Days: string = 'Next7Days';
  static readonly noDate: string = 'NoDate';

  static values(): string[] {
    return [
      TaskFilterDateScope.all,
      TaskFilterDateScope.today,
      TaskFilterDateScope.overdue,
      TaskFilterDateScope.next7Days,
      TaskFilterDateScope.noDate
    ];
  }

  static isValid(value: string): boolean {
    return TaskFilterDateScope.values().indexOf(value) >= 0;
  }

  static label(value: string): string {
    if (value === TaskFilterDateScope.today) {
      return '今天';
    }
    if (value === TaskFilterDateScope.overdue) {
      return QhControlPolicy.filterOverdueLabel;
    }
    if (value === TaskFilterDateScope.next7Days) {
      return '未来 7 天';
    }
    if (value === TaskFilterDateScope.noDate) {
      return '无日期';
    }
    return '全部日期';
  }
}
export class TaskFilterCriteria {
  projectId: string;
  categoryId: string;
  tagId: string;
  priority: string;
  dateScope: string;
  includeCompleted: boolean;

  constructor(
    projectId: string = TASK_FILTER_ALL,
    categoryId: string = TASK_FILTER_ALL,
    tagId: string = TASK_FILTER_ALL,
    priority: string = TASK_FILTER_ALL,
    dateScope: string = TaskFilterDateScope.all,
    includeCompleted: boolean = false
  ) {
    this.projectId = projectId;
    this.categoryId = categoryId;
    this.tagId = tagId;
    this.priority = priority;
    this.dateScope = dateScope;
    this.includeCompleted = includeCompleted;
  }

  clone(): TaskFilterCriteria {
    return new TaskFilterCriteria(
      this.projectId,
      this.categoryId,
      this.tagId,
      this.priority,
      this.dateScope,
      this.includeCompleted
    );
  }

  isDefault(): boolean {
    return this.projectId === TASK_FILTER_ALL &&
      this.categoryId === TASK_FILTER_ALL &&
      this.tagId === TASK_FILTER_ALL &&
      this.priority === TASK_FILTER_ALL &&
      this.dateScope === TaskFilterDateScope.all &&
      !this.includeCompleted;
  }
}

export class SavedTaskFilter {
  id: string;
  name: string;
  criteria: TaskFilterCriteria;
  version: number;
  updatedAt: number;
  deleted: boolean;

  constructor(
    id: string,
    name: string,
    criteria: TaskFilterCriteria = new TaskFilterCriteria(),
    version: number = 1,
    updatedAt: number = 0,
    deleted: boolean = false
  ) {
    this.id = id;
    this.name = name;
    this.criteria = criteria;
    this.version = version;
    this.updatedAt = updatedAt;
    this.deleted = deleted;
  }

  clone(): SavedTaskFilter {
    return new SavedTaskFilter(
      this.id,
      this.name,
      this.criteria.clone(),
      this.version,
      this.updatedAt,
      this.deleted
    );
  }
}

export class TaskFilterState {
  activeFilterId: string;
  criteria: TaskFilterCriteria;

  constructor(
    activeFilterId: string = '',
    criteria: TaskFilterCriteria = new TaskFilterCriteria()
  ) {
    this.activeFilterId = activeFilterId;
    this.criteria = criteria;
  }
}

interface FilterCriteriaJson {
  projectId?: string;
  categoryId?: string;
  tagId?: string;
  priority?: string;
  dateScope?: string;
  includeCompleted?: boolean;
}

interface TaskFilterStateJson {
  activeFilterId?: string;
  criteria?: FilterCriteriaJson;
}

// Legacy Android builds persist the literal 全部 for "any"; keep writing it for compatibility.
class FilterCriteriaEncoded {
  projectId: string;
  categoryId: string;
  tagId: string;
  priority: string;
  dateScope: string;
  includeCompleted: boolean;

  constructor(criteria: TaskFilterCriteria) {
    this.projectId = criteria.projectId === TASK_FILTER_ALL
      ? FILTER_ALL_LEGACY
      : criteria.projectId;
    this.categoryId = criteria.categoryId === TASK_FILTER_ALL
      ? FILTER_ALL_LEGACY
      : criteria.categoryId;
    this.tagId = criteria.tagId === TASK_FILTER_ALL
      ? FILTER_ALL_LEGACY
      : criteria.tagId;
    this.priority = criteria.priority === TASK_FILTER_ALL
      ? FILTER_ALL_LEGACY
      : criteria.priority;
    this.dateScope = criteria.dateScope;
    this.includeCompleted = criteria.includeCompleted;
  }
}

class TaskFilterStateEncoded {
  activeFilterId: string;
  criteria: FilterCriteriaEncoded;

  constructor(state: TaskFilterState) {
    this.activeFilterId = state.activeFilterId;
    this.criteria = new FilterCriteriaEncoded(state.criteria);
  }
}

class TaskFilterDateRange {
  start: string;
  end: string;

  constructor(start: string, end: string) {
    this.start = start;
    this.end = end;
  }
}

function normalizedSelection(value: string | undefined, fallback: string = TASK_FILTER_ALL): string {
  if (value === undefined) {
    return fallback;
  }
  const trimmed = value.trim();
  if (trimmed.length === 0 || trimmed === FILTER_ALL_LEGACY || trimmed.toLowerCase() === 'all') {
    return TASK_FILTER_ALL;
  }
  return trimmed;
}

function normalizeDateScope(value: string | undefined): string {
  if (value === undefined) {
    return TaskFilterDateScope.all;
  }
  if (TaskFilterDateScope.isValid(value)) {
    return value;
  }
  const lowered = value.toLowerCase();
  if (lowered === 'today') {
    return TaskFilterDateScope.today;
  }
  if (lowered === 'overdue') {
    return TaskFilterDateScope.overdue;
  }
  if (lowered === 'next7days' || lowered === 'next7') {
    return TaskFilterDateScope.next7Days;
  }
  if (lowered === 'nodate') {
    return TaskFilterDateScope.noDate;
  }
  return TaskFilterDateScope.all;
}

function validPriority(value: string): boolean {
  return value === TaskPriority.none ||
    value === TaskPriority.low ||
    value === TaskPriority.medium ||
    value === TaskPriority.high;
}

export function decodeFilterCriteria(raw: string): TaskFilterCriteria {
  if (raw.trim().length === 0) {
    return new TaskFilterCriteria();
  }
  try {
    const decoded = JSON.parse(raw) as FilterCriteriaJson;
    if (decoded === null || typeof decoded !== 'object') {
      return new TaskFilterCriteria();
    }
    const priority = normalizedSelection(decoded.priority);
    return new TaskFilterCriteria(
      normalizedSelection(decoded.projectId),
      normalizedSelection(decoded.categoryId),
      normalizedSelection(decoded.tagId),
      priority === TASK_FILTER_ALL || !validPriority(priority)
        ? TASK_FILTER_ALL
        : priority,
      normalizeDateScope(decoded.dateScope),
      decoded.includeCompleted === true
    );
  } catch (error) {
    return new TaskFilterCriteria();
  }
}

export function encodeFilterCriteria(criteria: TaskFilterCriteria): string {
  return JSON.stringify(new FilterCriteriaEncoded(criteria));
}

export function encodeTaskFilterState(activeFilterId: string, criteria: TaskFilterCriteria): string {
  return JSON.stringify(new TaskFilterStateEncoded(
    new TaskFilterState(activeFilterId.length > 0 ? activeFilterId : '', criteria)
  ));
}

export function decodeTaskFilterState(raw: string): TaskFilterState {
  if (raw.trim().length === 0) {
    return new TaskFilterState();
  }
  try {
    const decoded = JSON.parse(raw) as TaskFilterStateJson;
    if (decoded === null || typeof decoded !== 'object') {
      return new TaskFilterState();
    }
    const activeFilterId = typeof decoded.activeFilterId === 'string'
      ? decoded.activeFilterId.trim()
      : '';
    return new TaskFilterState(
      activeFilterId,
      decodeFilterCriteria(JSON.stringify(decoded.criteria === undefined ? {} : decoded.criteria))
    );
  } catch (error) {
    return new TaskFilterState();
  }
}

export function filterCriteriaEquals(
  left: TaskFilterCriteria,
  right: TaskFilterCriteria
): boolean {
  return left.projectId === right.projectId &&
    left.categoryId === right.categoryId &&
    left.tagId === right.tagId &&
    left.priority === right.priority &&
    left.dateScope === right.dateScope &&
    left.includeCompleted === right.includeCompleted;
}

export function normalizeFilterName(value: string): string {
  return value.trim().replace(/\s+/g, ' ');
}

export function isValidFilterName(value: string): boolean {
  const normalized = normalizeFilterName(value);
  return normalized.length >= 1 && normalized.length <= FILTER_NAME_MAX_LENGTH;
}

export function sanitizeFilterCriteria(
  criteria: TaskFilterCriteria,
  projects: TaskProject[],
  categories: TaskCategory[],
  tags: TaskTag[]
): TaskFilterCriteria {
  const projectId = criteria.projectId === TASK_FILTER_ALL ||
    projects.some((project: TaskProject) => project.id === criteria.projectId)
    ? criteria.projectId
    : TASK_FILTER_ALL;
  const categoryId = criteria.categoryId === TASK_FILTER_ALL ||
    categories.some((category: TaskCategory) => category.id === criteria.categoryId)
    ? criteria.categoryId
    : TASK_FILTER_ALL;
  const tagId = criteria.tagId === TASK_FILTER_ALL ||
    tags.some((tag: TaskTag) => tag.id === criteria.tagId)
    ? criteria.tagId
    : TASK_FILTER_ALL;
  return new TaskFilterCriteria(
    projectId,
    categoryId,
    tagId,
    criteria.priority === TASK_FILTER_ALL || validPriority(criteria.priority)
      ? criteria.priority
      : TASK_FILTER_ALL,
    TaskFilterDateScope.isValid(criteria.dateScope)
      ? criteria.dateScope
      : TaskFilterDateScope.all,
    criteria.includeCompleted
  );
}

export function sanitizeSavedFilters(
  filters: SavedTaskFilter[],
  projects: TaskProject[],
  categories: TaskCategory[],
  tags: TaskTag[]
): SavedTaskFilter[] {
  return filters.map((filter: SavedTaskFilter): SavedTaskFilter =>
    new SavedTaskFilter(
      filter.id,
      normalizeFilterName(filter.name),
      sanitizeFilterCriteria(filter.criteria, projects, categories, tags),
      filter.version,
      filter.updatedAt,
      filter.deleted
    ));
}

function taskEndDate(task: Task): string {
  if (!isValidIsoDate(task.scheduleDate)) {
    return '';
  }
  return isValidIsoDate(task.endDate) && task.endDate >= task.scheduleDate
    ? task.endDate
    : task.scheduleDate;
}

export function filterTaskCoversDate(task: Task, date: string): boolean {
  const end = taskEndDate(task);
  return end.length > 0 && task.scheduleDate <= date && end >= date;
}

export function filterTaskOverlaps(
  task: Task,
  startDate: string,
  endDate: string
): boolean {
  const end = taskEndDate(task);
  return end.length > 0 && task.scheduleDate <= endDate && end >= startDate;
}

function matchesDateScope(
  task: Task,
  scope: string,
  today: string
): boolean {
  if (scope === TaskFilterDateScope.today) {
    return filterTaskCoversDate(task, today);
  }
  if (scope === TaskFilterDateScope.overdue) {
    const end = taskEndDate(task);
    return end.length > 0 && end < today;
  }
  if (scope === TaskFilterDateScope.next7Days) {
    return filterTaskOverlaps(task, today, addDaysIso(today, 6));
  }
  if (scope === TaskFilterDateScope.noDate) {
    return !isValidIsoDate(task.scheduleDate);
  }
  return true;
}

export function matchesTaskFilter(
  task: Task,
  criteria: TaskFilterCriteria,
  today: string
): boolean {
  if (task.deleted) {
    return false;
  }
  if (QhControlPolicy.filterExcludeAbandoned && task.kanbanStatus === 'abandoned') {
    return false;
  }
  if (!criteria.includeCompleted && task.completed) {
    return false;
  }
  if (criteria.projectId !== TASK_FILTER_ALL && task.projectId !== criteria.projectId) {
    return false;
  }
  if (criteria.categoryId !== TASK_FILTER_ALL && task.categoryId !== criteria.categoryId) {
    return false;
  }
  if (criteria.tagId !== TASK_FILTER_ALL && task.tagIds.indexOf(criteria.tagId) < 0) {
    return false;
  }
  if (criteria.priority !== TASK_FILTER_ALL && task.priority !== criteria.priority) {
    return false;
  }
  return matchesDateScope(task, criteria.dateScope, today);
}

function latestOverdueOccurrence(task: Task, today: string): Task | undefined {
  // Try a narrow recent window first, then the policy lookback, so long-running series stay cheap
  // while a single stale overdue occurrence is still visible.
  const endDate = addDaysIso(today, -1);
  const recent = repeatOccurrences(
    task,
    addDaysIso(today, -OVERDUE_RECENT_DAYS),
    endDate,
    QhControlPolicy.filterOverdueRecentMaxInstances
  );
  let occurrences = recent;
  if (occurrences.length === 0) {
    occurrences = repeatOccurrences(
      task,
      addDaysIso(today, -OVERDUE_FALLBACK_DAYS),
      endDate,
      FILTER_OCCURRENCE_MAX
    );
  }
  return occurrences.length === 0 ? undefined : occurrences[occurrences.length - 1];
}

function todayViewOccurrences(task: Task, today: string): Task[] {
  if (!supportsRepeatExpansion(task)) {
    return [task];
  }
  const result: Task[] = [];
  const current = repeatOccurrences(task, today, today, 1);
  current.forEach((occurrence: Task) => {
    result.push(occurrence);
  });
  const overdue = latestOverdueOccurrence(task, today);
  if (overdue !== undefined && !overdue.completed) {
    result.push(overdue);
  }
  return result;
}

function expandForFilter(task: Task, criteria: TaskFilterCriteria, today: string): Task[] {
  if (!supportsRepeatExpansion(task)) {
    return [task];
  }
  if (criteria.dateScope === TaskFilterDateScope.today) {
    return repeatOccurrences(task, today, today, 1);
  }
  if (criteria.dateScope === TaskFilterDateScope.next7Days) {
    return repeatOccurrences(task, today, addDaysIso(today, 6), FILTER_OCCURRENCE_MAX);
  }
  if (criteria.dateScope === TaskFilterDateScope.overdue) {
    // Policy chooses between listing every overdue occurrence and only the latest one.
    if (QhControlPolicy.filterOverdueSelection === 'all') {
      return repeatOccurrences(
        task,
        addDaysIso(today, -QhControlPolicy.filterOverdueLookbackDays),
        addDaysIso(today, -1),
        QhControlPolicy.filterOverdueMaxInstances
      );
    }
    const latest = latestOverdueOccurrence(task, today);
    return latest === undefined ? [] : [latest];
  }
  if (criteria.dateScope === TaskFilterDateScope.noDate) {
    return [];
  }
  return [task];
}

function expandTasksForFilter(
  tasks: Task[],
  view: TaskView,
  criteria: TaskFilterCriteria,
  today: string
): Task[] {
  const result: Task[] = [];
  tasks.forEach((task: Task) => {
    const expanded = criteria.dateScope === TaskFilterDateScope.all &&
      view.type === TaskView.today
      ? todayViewOccurrences(task, today)
      : expandForFilter(task, criteria, today);
    if (criteria.dateScope === TaskFilterDateScope.all &&
      (view.type === TaskView.inbox || view.type === TaskView.project) && task.repeatJson.length > 0) {
      movedRepeatOccurrences(task).forEach((occurrence: Task) => {
        if (occurrence.projectId === view.projectId) {
          result.push(occurrence);
        }
      });
    }
    expanded.forEach((occurrence: Task) => {
      result.push(occurrence);
    });
  });
  return result;
}

function filterFutureGroups(
  groups: FutureTaskGroup[],
  criteria: TaskFilterCriteria,
  today: string
): FutureTaskGroup[] {
  const result: FutureTaskGroup[] = [];
  groups.forEach((group: FutureTaskGroup) => {
    const filtered = new FutureTaskGroup(group.date, group.title);
    filtered.active = group.active.filter((task: Task) =>
      matchesTaskFilter(task, criteria, today));
    filtered.completed = group.completed.filter((task: Task) =>
      matchesTaskFilter(task, criteria, today));
    if (!filtered.isEmpty()) {
      result.push(filtered);
    }
  });
  return result;
}

export function buildFilteredTaskPageViewData(
  tasks: Task[],
  view: TaskView,
  criteria: TaskFilterCriteria,
  today: string
): TaskViewData {
  if (view.type === TaskView.upcoming) {
    const data = new TaskViewData();
    const active: Task[] = [];
    const completed: Task[] = [];
    const activeSeen: Record<string, boolean> = {};
    const completedSeen: Record<string, boolean> = {};
    filterFutureGroups(buildFutureTaskGroups(tasks, today), criteria, today)
      .forEach((group: FutureTaskGroup) => {
        group.active.forEach((task: Task) => {
          if (activeSeen[task.id] !== true) {
            activeSeen[task.id] = true;
            active.push(task);
          }
        });
        group.completed.forEach((task: Task) => {
          if (completedSeen[task.id] !== true) {
            completedSeen[task.id] = true;
            completed.push(task);
          }
        });
      });
    data.current = sortUpcomingTasks(active, tasks);
    data.completed = sortUpcomingTasks(completed, tasks);
    return data;
  }
  const expanded = expandTasksForFilter(tasks, view, criteria, today)
    .filter((task: Task) => matchesTaskFilter(task, criteria, today));
  return buildTaskPageViewData(expanded, view, today);
}

export function filterCriteriaSummary(
  criteria: TaskFilterCriteria,
  projects: TaskProject[],
  categories: TaskCategory[],
  tags: TaskTag[]
): string {
  if (criteria.isDefault()) {
    return '全部任务';
  }
  const parts: string[] = [];
  if (criteria.projectId !== TASK_FILTER_ALL) {
    const project = projects.find((item: TaskProject) => item.id === criteria.projectId);
    if (project !== undefined) {
      parts.push(project.name);
    }
  }
  if (criteria.categoryId !== TASK_FILTER_ALL) {
    const category = categories.find((item: TaskCategory) => item.id === criteria.categoryId);
    if (category !== undefined) {
      parts.push(category.name);
    }
  }
  if (criteria.tagId !== TASK_FILTER_ALL) {
    const tag = tags.find((item: TaskTag) => item.id === criteria.tagId);
    if (tag !== undefined) {
      parts.push(`#${tag.name}`);
    }
  }
  if (criteria.priority !== TASK_FILTER_ALL) {
    parts.push(`${TaskPriority.label(criteria.priority)}优先级`);
  }
  if (criteria.dateScope !== TaskFilterDateScope.all) {
    parts.push(TaskFilterDateScope.label(criteria.dateScope));
  }
  if (criteria.includeCompleted) {
    parts.push('含已完成');
  }
  return parts.length === 0 ? '全部任务' : parts.join(' · ');
}

export function criteriaForTaskView(criteria: TaskFilterCriteria, view: TaskView): TaskFilterCriteria {
  const scoped = criteria.clone();
  if (view.type === TaskView.inbox) {
    scoped.projectId = 'inbox';
  }
  return scoped;
}

export function mergeSavedFilters(
  local: SavedTaskFilter[],
  remote: SavedTaskFilter[]
): SavedTaskFilter[] {
  const merged: SavedTaskFilter[] = local.map((filter: SavedTaskFilter) => filter.clone());
  // Conflict rule for saved filters: newer updatedAt wins, and equal timestamps fall back to the
  // higher version, matching the Android filter merge.
  remote.forEach((candidate: SavedTaskFilter) => {
    const index = merged.findIndex((filter: SavedTaskFilter) => filter.id === candidate.id);
    if (index < 0) {
      merged.push(candidate.clone());
      return;
    }
    const current = merged[index];
    const candidateWins = candidate.updatedAt > current.updatedAt ||
      (candidate.updatedAt === current.updatedAt && candidate.version >= current.version);
    if (candidateWins) {
      merged[index] = candidate.clone();
    }
  });
  merged.sort((left: SavedTaskFilter, right: SavedTaskFilter): number => {
    const nameDelta = left.name.toLocaleLowerCase().localeCompare(right.name.toLocaleLowerCase());
    return nameDelta !== 0 ? nameDelta : left.id.localeCompare(right.id);
  });
  return merged;
}

function flattenViewData(data: TaskViewData): Task[] {
  const result: Task[] = [];
  const seen: Record<string, boolean> = {};
  const add = (task: Task): void => {
    if (seen[task.id] !== true) {
      seen[task.id] = true;
      result.push(task);
    }
  };
  data.overdue.forEach(add);
  data.current.forEach(add);
  data.completed.forEach(add);
  data.futureGroups.forEach((group: FutureTaskGroup) => {
    group.active.forEach(add);
    group.completed.forEach(add);
  });
  return result;
}

function viewStatusLabel(task: Task, boardLayouts: OrganizerEntity[]): string {
  const defaults = new Map<string, string>();
  visibleBoardColumns([]).forEach((column: BoardColumn) => {
    if (column.id.length > 0) {
      defaults.set(column.id, column.name);
    }
  });
  const columns = new Map<string, string>(defaults);
  boardLayouts.forEach((layout: OrganizerEntity) => {
    if (layout.kind !== OrganizerKind.boardColumns || layout.id !== task.projectId) {
      return;
    }
    const data = layout.data as BoardColumnsData;
    data.columns.forEach((column: BoardColumn) => {
      if (column.id.length > 0) {
        columns.set(canonicalBoardColumn(column.id, layout.id), column.name);
      }
    });
  });
  if (task.kanbanStatus.length === 0) {
    return `默认（${columns.get('doing') ?? '进行中'}）`;
  }
  const resolved = columns.get(canonicalBoardColumn(task.kanbanStatus, task.projectId));
  if (resolved !== undefined) {
    return resolved;
  }
  if (task.kanbanStatus === 'doing') {
    return '进行中';
  }
  if (task.kanbanStatus === 'short_term') {
    return '短期';
  }
  if (task.kanbanStatus === 'long_term') {
    return '长期';
  }
  if (task.kanbanStatus === 'completed') {
    return '看板已完成';
  }
  if (task.kanbanStatus === 'abandoned') {
    return '放弃';
  }
  return task.kanbanStatus;
}

export function searchTasksForView(
  tasks: Task[],
  view: TaskView,
  criteria: TaskFilterCriteria,
  completedMode: string,
  query: string,
  today: string,
  projects: TaskProject[] = [],
  dayPlan: DayPlanItem[] = [],
  tags: TaskTag[] = [],
  boardLayouts: OrganizerEntity[] = []
): Task[] {
  const data = buildFilteredTaskPageViewData(tasks, view, criteria, today);
  if (view.type === TaskView.today && criteria.isDefault()) {
    addHandPickedTasks(data, tasks, projects, dayPlan);
  }
  let scoped = flattenViewData(data);
  if (completedMode !== CompletedTasksMode.show) {
    scoped = scoped.filter((task: Task) => !task.completed);
  }
  const keyword = query.trim().toLocaleLowerCase();
  if (keyword.length > 0) {
    const searchField = (name: string): boolean => QhControlPolicy.searchViewFields.indexOf(name) >= 0;
    const tagKeyword = QhControlPolicy.searchTagHashPrefix && keyword.startsWith('#')
      ? keyword.substring(1)
      : keyword;
    const tagNames = new Map<string, string>();
    tags.forEach((tag: TaskTag) => tagNames.set(tag.id, tag.name));
    scoped = scoped.filter((task: Task) =>
      (searchField('title') && task.title.toLocaleLowerCase().includes(keyword)) ||
      (searchField('note') && task.note.toLocaleLowerCase().includes(keyword)) ||
      (searchField('url') && task.url.toLocaleLowerCase().includes(keyword)) ||
      (searchField('checklist') && decodeChecklistItems(task.checklistJson).some((item: ChecklistItem) =>
        item.title.toLocaleLowerCase().includes(keyword))) ||
      (searchField('tag') && tagKeyword.length > 0 && task.tagIds.some((id: string) =>
        (tagNames.get(id) ?? '').toLocaleLowerCase().includes(tagKeyword))) ||
      (searchField('status') && viewStatusLabel(task, boardLayouts).toLocaleLowerCase().includes(keyword)));
  }
  return sortTasks(scoped, false);
}

export function visibleTaskFilterSummaries(
  filters: SavedTaskFilter[]
): SavedTaskFilter[] {
  return filters
    .filter((filter: SavedTaskFilter) => !filter.deleted)
    .sort((left: SavedTaskFilter, right: SavedTaskFilter): number => {
      const nameDelta = left.name.toLocaleLowerCase().localeCompare(right.name.toLocaleLowerCase());
      return nameDelta !== 0 ? nameDelta : left.id.localeCompare(right.id);
    });
}

// Organizer domain types and validation shared with Android data/OrganizerStore.kt,
// data/ListTemplate.kt, data/DayPlan.kt and data/BoardColumns.kt, plus the server's
// organizer API. IDs must be protocol-safe, list-template parent keys must appear before their
// children, and all size limits below are part of the cross-client contract: relaxing them here
// would let a client write data the other side refuses to read.
import { isValidIsoDate } from './RepeatProjection';

export class OrganizerKind {
  static readonly project: string = 'project';
  static readonly tag: string = 'tag';
  static readonly dayPlan: string = 'dayPlan';
  static readonly listTemplate: string = 'listTemplate';
  static readonly boardColumns: string = 'boardColumns';
}

export const ORGANIZER_ITEM_LIMIT: number = 500;

export interface DayPlanItem {
  taskId: string;
  occurrenceDate?: string;
}

export interface DayPlanData {
  items: DayPlanItem[];
}

export interface ProjectOrganizerData {
  name: string;
  color?: string;
  archived?: boolean;
}

export interface CategoryOrganizerData {
  name: string;
  color: string;
  icon: string;
  deleted: boolean;
}

export interface TagOrganizerData {
  projectId: string;
  name: string;
  color?: string;
  deleted?: boolean;
}

export interface ListTemplateItem {
  key: string;
  title: string;
  parentKey?: string;
  note?: string;
  priority?: string;
  startOffsetDays?: number;
  endOffsetDays?: number;
  deadlineOffsetDays?: number;
  time?: string;
  endTime?: string;
  reminderTimes?: string[];
  checklist?: string[];
}

export interface ListTemplateData {
  name: string;
  items: ListTemplateItem[];
}

export interface BoardColumn {
  id: string;
  name: string;
  color: string;
  icon: string;
  sort: number;
  isFixed: boolean;
}

export interface BoardColumnsData {
  columns: BoardColumn[];
}

export interface OrganizerEntity {
  kind: string;
  id: string;
  version: number;
  modifiedAt: number;
  data: Object;
}

export interface OrganizerBackupEntry {
  id: string;
  data: Object;
  updatedAt?: number;
}

export interface OrganizerChange {
  revision: number;
  entity: OrganizerEntity;
}

export interface OrganizerPage {
  changes: OrganizerChange[];
  nextCursor: number;
  hasMore: boolean;
}

export interface OrganizerProjectReceipt {
  id: string;
  name: string;
  color?: string;
  archived?: boolean;
  version: number;
  modifiedAt: number;
}

export interface OrganizerReceipt {
  revision: number;
  entity?: OrganizerEntity;
  project?: OrganizerProjectReceipt;
}

export interface OrganizerCommand {
  kind: string;
  id: string;
  mutationId: string;
  baseVersion: number;
  updatedAt: number;
  data: Object;
}

export class OrganizerPending {
  readonly kind: string;
  readonly id: string;
  readonly data: Object;
  readonly version: number;
  readonly remote: OrganizerChange | undefined;
  readonly error: string;

  constructor(kind: string, id: string, data: Object, version: number, remote: OrganizerChange | undefined,
    error: string) {
    this.kind = kind;
    this.id = id;
    this.data = data;
    this.version = version;
    this.remote = remote;
    this.error = error;
  }
}

export function dayPlanKey(item: DayPlanItem): string {
  return JSON.stringify([item.taskId, item.occurrenceDate ?? '']);
}

export function validOrganizerId(id: string): boolean {
  return typeof id === 'string' && id.length > 0 && id.length <= 64 &&
    id !== '.' && id !== '..' && !/[\/\x00-\x1f\x7f]/.test(id);
}

export function validOrganizerName(name: string): boolean {
  return typeof name === 'string' && name.trim().length > 0 && Array.from(name.trim()).length <= 120;
}

export function validOrganizerTime(value: string): boolean {
  return typeof value === 'string' && /^(?:[01]\d|2[0-3]):[0-5]\d$/.test(value);
}

export function validDayPlan(items: DayPlanItem[]): boolean {
  if (!Array.isArray(items) || items.length > ORGANIZER_ITEM_LIMIT) {
    return false;
  }
  const seen = new Set<string>();
  return items.every((item: DayPlanItem): boolean => {
    if (item === null || !validOrganizerId(item.taskId) ||
      (item.occurrenceDate !== undefined &&
        (typeof item.occurrenceDate !== 'string' || !isValidIsoDate(item.occurrenceDate)))) {
      return false;
    }
    const key = dayPlanKey(item);
    if (seen.has(key)) {
      return false;
    }
    seen.add(key);
    return true;
  });
}

function validOffset(offset: number | undefined): boolean {
  return offset === undefined || (Number.isSafeInteger(offset) && Math.abs(offset) <= 3652058);
}

export function validListTemplate(data: ListTemplateData): boolean {
  if (!validOrganizerName(data.name) || !Array.isArray(data.items) || data.items.length > ORGANIZER_ITEM_LIMIT) {
    return false;
  }
  const keys = new Set<string>();
  return data.items.every((item: ListTemplateItem): boolean => {
    if (item === null || !validOrganizerId(item.key) || keys.has(item.key) ||
      (item.parentKey !== undefined && !keys.has(item.parentKey)) ||
      typeof item.title !== 'string' || item.title.trim().length === 0 || item.title.length > 500 ||
      (item.note !== undefined && typeof item.note !== 'string') ||
      (item.priority !== undefined && !['none', 'low', 'medium', 'high'].includes(item.priority)) ||
      !validOffset(item.startOffsetDays) || !validOffset(item.endOffsetDays) ||
      !validOffset(item.deadlineOffsetDays) ||
      (item.startOffsetDays !== undefined && item.endOffsetDays !== undefined &&
        item.startOffsetDays > item.endOffsetDays) ||
      (item.time !== undefined && !validOrganizerTime(item.time)) ||
      (item.endTime !== undefined && !validOrganizerTime(item.endTime)) ||
      (item.reminderTimes !== undefined && (!Array.isArray(item.reminderTimes) ||
        !item.reminderTimes.every((time: string) => validOrganizerTime(time)))) ||
      (item.checklist !== undefined && (!Array.isArray(item.checklist) ||
        !item.checklist.every((title: string) => typeof title === 'string' && title.trim().length > 0)))) {
      return false;
    }
    keys.add(item.key);
    return true;
  });
}

function validBoardColumns(data: BoardColumnsData): boolean {
  if (!Array.isArray(data.columns) || data.columns.length > ORGANIZER_ITEM_LIMIT) {
    return false;
  }
  const ids = new Set<string>();
  return data.columns.every((column: BoardColumn): boolean => {
    if (column === null || !validOrganizerId(column.id) || ids.has(column.id) || !validOrganizerName(column.name) ||
      typeof column.color !== 'string' || (column.color !== '' && !/^#[a-fA-F0-9]{6}([a-fA-F0-9]{2})?$/.test(column.color)) ||
      typeof column.icon !== 'string' || Array.from(column.icon).length > 16 ||
      !Number.isSafeInteger(column.sort) || typeof column.isFixed !== 'boolean') {
      return false;
    }
    ids.add(column.id);
    return true;
  });
}

export function validOrganizerData(kind: string, id: string, data: Object): boolean {
  if (data === null || typeof data !== 'object' || Array.isArray(data)) {
    return false;
  }
  if (kind === OrganizerKind.dayPlan) {
    return isValidIsoDate(id) && validDayPlan((data as DayPlanData).items);
  }
  if (!validOrganizerId(id)) {
    return false;
  }
  if (kind === 'category') {
    const category = data as CategoryOrganizerData;
    return validOrganizerName(category.name) && typeof category.icon === 'string' && typeof category.deleted === 'boolean' &&
      typeof category.color === 'string' && /^#(?:[a-fA-F0-9]{6}|[a-fA-F0-9]{8})$/.test(category.color);
  }
  if (kind === OrganizerKind.project) {
    const project = data as ProjectOrganizerData;
    return validOrganizerName(project.name) &&
      (project.color === undefined || (typeof project.color === 'string' &&
        /^#(?:[a-fA-F0-9]{6}|[a-fA-F0-9]{8})$/.test(project.color))) &&
      (project.archived === undefined || typeof project.archived === 'boolean');
  }
  if (kind === OrganizerKind.tag) {
    const tag = data as TagOrganizerData;
    return validOrganizerId(tag.projectId) && validOrganizerName(tag.name) &&
      (tag.color === undefined || typeof tag.color === 'string') &&
      (tag.deleted === undefined || typeof tag.deleted === 'boolean');
  }
  if (kind === OrganizerKind.boardColumns) {
    return validBoardColumns(data as BoardColumnsData);
  }
  return kind === OrganizerKind.listTemplate && validListTemplate(data as ListTemplateData);
}

export function validOrganizerChange(change: OrganizerChange): boolean {
  const entity = change?.entity;
  return entity !== undefined && entity !== null &&
    typeof entity.id === 'string' && Number.isSafeInteger(change.revision) && change.revision >= 0 &&
    Number.isSafeInteger(entity.version) && entity.version > 0 &&
    typeof entity.modifiedAt === 'number' && Number.isFinite(entity.modifiedAt) &&
    validOrganizerData(entity.kind, entity.id, entity.data);
}

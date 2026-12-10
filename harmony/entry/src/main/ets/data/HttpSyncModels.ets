// Wire DTOs for /auth, /metadata, /sync/pull, /sync/push and /filters/sync (docs/API.md). Optional
// fields reflect server versions and are untrusted: callers must validate before use. Timestamps
// are UTC ISO-8601 strings, except account/change revisions, which are monotonic integers used as
// the sync cursor. Mirrors the DTOs in Android sync/HttpAuthClient.kt and sync/HttpTaskJson.kt.
export class SyncAccount {
  userId: string;
  email: string;
  displayName: string;
  workspaceId: string;
  workspaceName: string;
  revision: number;

  constructor(
    userId: string = '',
    email: string = '',
    displayName: string = '',
    workspaceId: string = '',
    workspaceName: string = '',
    revision: number = 0
  ) {
    this.userId = userId;
    this.email = email;
    this.displayName = displayName;
    this.workspaceId = workspaceId;
    this.workspaceName = workspaceName;
    this.revision = revision;
  }

  clone(): SyncAccount {
    return new SyncAccount(
      this.userId,
      this.email,
      this.displayName,
      this.workspaceId,
      this.workspaceName,
      this.revision
    );
  }

  isValid(): boolean {
    return this.userId.length > 0 && this.email.length > 0 && this.workspaceId.length > 0;
  }
}

export class SyncSession {
  token: string;
  expiresAt: string;
  account: SyncAccount;

  constructor(token: string = '', expiresAt: string = '', account: SyncAccount = new SyncAccount()) {
    this.token = token;
    this.expiresAt = expiresAt;
    this.account = account;
  }
}

export interface AuthUserJson {
  id?: string;
  email?: string;
  displayName?: string;
}

export interface AuthWorkspaceJson {
  id?: string;
  name?: string;
  revision?: number;
}

export interface AuthResponseJson {
  token?: string;
  expiresAt?: string;
  user?: AuthUserJson;
  workspace?: AuthWorkspaceJson;
}

export interface MeResponseJson {
  userId?: string;
  email?: string;
  displayName?: string;
  workspaceId?: string;
  workspaceName?: string;
  revision?: number;
  session?: MeSessionJson;
}

export interface MeSessionJson {
  id?: string;
  expiresAt?: string;
}

export interface ApiErrorJson {
  code?: string;
  message?: string;
  requestId?: string;
}

export interface ApiErrorEnvelopeJson {
  error?: ApiErrorJson;
}

export interface ChecklistApiJson {
  id?: string;
  title?: string;
  completed?: boolean;
  sortOrder?: number;
}

export interface TaskApiJson {
  id?: string;
  workspaceId?: string;
  parentId?: string | null;
  projectId?: string;
  categoryId?: string | null;
  kanbanColumnId?: string | null;
  title?: string;
  note?: string;
  url?: string | null;
  priority?: string;
  pinned?: boolean;
  status?: string;
  completed?: boolean;
  dueDate?: string | null;
  dueTime?: string | null;
  deadlineDate?: string | null;
  endDate?: string | null;
  endTime?: string | null;
  timezone?: string;
  allDay?: boolean;
  sortOrder?: number;
  sortOrderExplicit?: boolean;
  completedAt?: string | null;
  createdAt?: string;
  updatedAt?: string;
  deletedAt?: string | null;
  purgedAt?: string | null;
  version?: number;
  updatedBy?: string;
  repeat?: Object | null;
  checklistItems?: ChecklistApiJson[];
  reminderTimes?: string[];
  tagIds?: string[];
  tagNames?: string[];
}

export interface MetadataTagJson {
  version?: number;
  modifiedAt?: number;
  id?: string;
  name?: string;
  color?: string;
}

export interface MetadataProjectJson {
  id?: string;
  name?: string;
  color?: string;
  icon?: string;
  sort?: number;
  folderId?: string | null;
  archived?: boolean;
  modifiedAt?: number;
  version?: number;
  tags?: MetadataTagJson[];
}

export interface MetadataCategoryJson {
  deletedAt?: number;
  id?: string;
  name?: string;
  color?: string;
  icon?: string;
  updatedAt?: number;
  version?: number;
}

export interface MetadataFolderJson {
  id?: string;
  name?: string;
  icon?: string;
  parentId?: string | null;
  sort?: number;
  collapsed?: boolean;
  version?: number;
}

export interface MetadataKanbanStatusJson {
  id?: string;
  projectId?: string;
  name?: string;
  color?: string;
  icon?: string;
  isFixed?: boolean;
  sort?: number;
}

export interface SavedFilterJson {
  id?: string;
  name?: string;
  criteria?: Object;
  updatedAt?: number;
  version?: number;
  deleted?: boolean;
}

export interface MetadataResponseJson {
  revision?: number;
  projects?: MetadataProjectJson[];
  categories?: MetadataCategoryJson[];
  categoryTombstones?: MetadataCategoryJson[];
  categoryWrites?: boolean;
  folders?: MetadataFolderJson[];
  kanbanStatuses?: MetadataKanbanStatusJson[];
  filters?: SavedFilterJson[];
}

export interface PullRequestJson {
  sinceRevision: number;
  deviceId: string;
  limit: number;
}

export interface PullChangeJson {
  revision?: number;
  entityType?: string;
  entityId?: string;
  operation?: string;
  entity?: TaskApiJson;
  entityVersion?: number;
}

export interface PullResponseJson {
  revision?: number;
  changes?: PullChangeJson[];
  hasMore?: boolean;
  nextCursor?: string;
}

export interface PushMutationJson {
  mutationId: string;
  entityType: string;
  entityId: string;
  op: string;
  baseVersion: number;
  entity: TaskApiJson;
}

export interface PushRequestJson {
  baseRevision: number;
  deviceId: string;
  mutations: PushMutationJson[];
}

export interface PushConflictJson {
  mutationId?: string;
  entityType?: string;
  entityId?: string;
  serverEntity?: TaskApiJson;
}

export interface PushResponseJson {
  revision?: number;
  accepted?: string[];
  duplicates?: string[];
  conflicts?: PushConflictJson[];
  entities?: TaskApiJson[];
}

export interface PushConflictEnvelopeJson {
  error?: ApiErrorJson;
  revision?: number;
  conflicts?: PushConflictJson[];
}

export interface FiltersRequestJson {
  filters: SavedFilterJson[];
}

export interface FiltersResponseJson {
  revision?: number;
  filters?: SavedFilterJson[];
}

export interface StoredConflictJson {
  revision: number;
  serverEntity: TaskApiJson;
}

export class ConflictSnapshot {
  revision: number;
  serverEntity: TaskApiJson;

  constructor(revision: number = 0, serverEntity: TaskApiJson = {}) {
    this.revision = revision;
    this.serverEntity = serverEntity;
  }
}

export class ConflictDisplay {
  label: string;
  localValue: string;
  remoteValue: string;

  constructor(label: string = '', localValue: string = '', remoteValue: string = '') {
    this.label = label;
    this.localValue = localValue;
    this.remoteValue = remoteValue;
  }
}

export class SyncTaskStatus {
  static readonly idle: string = 'idle';
  static readonly running: string = 'running';
  static readonly success: string = 'success';
  static readonly offline: string = 'offline';
  static readonly authRequired: string = 'authRequired';
  static readonly conflict: string = 'conflict';
  static readonly failed: string = 'failed';
}

export class SyncOutcome {
  status: string = SyncTaskStatus.idle;
  message: string = '';
  pulled: number = 0;
  pushed: number = 0;
  conflicts: number = 0;
  revision: number = 0;
  authExpired: boolean = false;
  recoverable: boolean = true;

  constructor(
    status: string = SyncTaskStatus.idle,
    message: string = '',
    pulled: number = 0,
    pushed: number = 0,
    conflicts: number = 0,
    revision: number = 0
  ) {
    this.status = status;
    this.message = message;
    this.pulled = pulled;
    this.pushed = pushed;
    this.conflicts = conflicts;
    this.revision = revision;
  }
}

export class SyncAccountState {
  account: SyncAccount | undefined = undefined;
  authenticated: boolean = false;
  tokenRecoveryError: string = '';

  constructor(
    account: SyncAccount | undefined = undefined,
    authenticated: boolean = false,
    tokenRecoveryError: string = ''
  ) {
    this.account = account;
    this.authenticated = authenticated;
    this.tokenRecoveryError = tokenRecoveryError;
  }
}

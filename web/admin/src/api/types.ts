export type AdminUser = {
  id: string;
  email: string;
  displayName: string;
  status: string;
  instanceRole: "user" | "admin" | string;
  workspaceId: string;
  workspaceName: string;
  createdAt: string;
  lastLoginAt: string | null;
  lastActiveAt: string | null;
  taskCount: number;
  sessionCount: number;
  cliCallCount: number;
};

export type AdminSession = {
  user: Pick<AdminUser, "id" | "email" | "displayName" | "instanceRole">;
  csrfToken: string;
  expiresAt: string;
};

export type AuditItem = {
  id: string;
  occurredAt: string;
  requestId: string;
  userId: string;
  userEmail: string;
  workspaceId: string;
  deviceId: string;
  clientKind: string;
  clientVersion: string;
  command: string;
  method: string;
  route: string;
  statusCode: number;
  errorCode: string;
  durationMs: number;
};

export type OverviewResponse = {
  range: { from: string; to: string; timezone: string };
  users: { total: number; new: number; active: number; disabled: number };
  cli: {
    calls: number;
    successRate: number;
    p50DurationMs: number;
    p95DurationMs: number;
    activeDevices: number;
  };
  series: {
    registrations: Array<{ date: string; count: number }>;
    cliCalls: Array<{ date: string; count: number; errors: number }>;
  };
  recentErrors: AuditItem[];
};

export type Paged<T> = {
  items: T[];
  page: number;
  pageSize: number;
  total: number;
};

export type UserDetailResponse = {
  user: AdminUser;
  sessions: Array<{
    id: string;
    deviceId: string;
    deviceName: string;
    createdAt: string;
    lastUsedAt: string | null;
    expiresAt: string;
    revokedAt: string | null;
  }>;
  recentAudit: AuditItem[];
};

export type CLIFilters = {
  from: string;
  to: string;
  userId?: string;
  deviceId?: string;
  command?: string;
  status?: "success" | "error";
  statusCode?: string;
  errorCode?: string;
  page: number;
  pageSize: number;
};

export type UserFilters = {
  query?: string;
  status?: string;
  role?: string;
  from?: string;
  to?: string;
  page: number;
  pageSize: number;
};

export type MetaFilters = {
  commands: string[];
  devices: string[];
  versions: string[];
  errorCodes: string[];
};

export type DeviceApprovalResponse = {
  approved: boolean;
  user: { id: string; email: string; displayName: string };
  expiresAt: string;
};

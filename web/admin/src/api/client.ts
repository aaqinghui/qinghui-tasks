// Admin API client. Requests rely on the HttpOnly admin session cookie (`credentials: include`)
// plus the CSRF token returned by the login/session response and kept in memory; mutating calls
// must send it. Non-2xx responses use the stable {error:{code,message,requestId}} envelope and
// are surfaced as ApiError so pages can branch on the code instead of parsing messages.
import { z } from "zod";
import type {
  AdminSession,
  CLIFilters,
  DeviceApprovalResponse,
  MetaFilters,
  OverviewResponse,
  Paged,
  AuditItem,
  UserDetailResponse,
  UserFilters,
  AdminUser
} from "./types";

const errorEnvelope = z.object({
  error: z.object({
    code: z.string(),
    message: z.string(),
    requestId: z.string().optional()
  })
});

let csrfToken = "";

export class ApiError extends Error {
  readonly status: number;
  readonly code: string;
  readonly requestId?: string;

  constructor(status: number, code: string, message: string, requestId?: string) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.code = code;
    this.requestId = requestId;
  }
}

export function setCSRFToken(value: string): void {
  csrfToken = value;
}

async function request<T>(path: string, init: RequestInit = {}): Promise<T> {
  const headers = new Headers(init.headers);
  if (init.body) {
    headers.set("Content-Type", "application/json");
  }
  if (csrfToken && init.method && !["GET", "HEAD", "OPTIONS"].includes(init.method.toUpperCase())) {
    headers.set("X-CSRF-Token", csrfToken);
  }
  const response = await fetch(path, {
    ...init,
    credentials: "include",
    headers
  });
  const raw = await response.text();
  let parsed: unknown = null;
  if (raw) {
    try {
      parsed = JSON.parse(raw);
    } catch {
      throw new ApiError(response.status, "INVALID_RESPONSE", "服务器返回了无法解析的响应");
    }
  }
  if (!response.ok) {
    const error = errorEnvelope.safeParse(parsed);
    if (error.success) {
      throw new ApiError(
        response.status,
        error.data.error.code,
        friendlyMessage(error.data.error.code, error.data.error.message),
        error.data.error.requestId
      );
    }
    throw new ApiError(response.status, "HTTP_ERROR", `请求失败（HTTP ${response.status}）`);
  }
  return parsed as T;
}

function friendlyMessage(code: string, fallback: string): string {
  switch (code) {
    case "UNAUTHORIZED":
      return "会话无效或登录信息不正确，请重新登录。";
    case "FORBIDDEN":
      return "当前账号没有权限执行此操作。";
    case "NOT_FOUND":
      return "请求的资源不存在或已被删除。";
    case "CONFLICT":
      return "数据版本冲突，请刷新后重试。";
    case "RATE_LIMITED":
      return "请求过于频繁，请稍后再试。";
    case "VALIDATION":
    case "INVARIANT":
      return `参数校验失败：${fallback}`;
    default:
      return fallback || "请求失败，请稍后重试。";
  }
}

function queryString(values: Record<string, string | number | undefined>): string {
  const params = new URLSearchParams();
  for (const [key, value] of Object.entries(values)) {
    if (value !== undefined && value !== "") {
      params.set(key, String(value));
    }
  }
  const result = params.toString();
  return result ? `?${result}` : "";
}

export async function login(email: string, password: string): Promise<AdminSession> {
  const session = await request<AdminSession>("/admin/api/v1/auth/login", {
    method: "POST",
    body: JSON.stringify({ email, password })
  });
  setCSRFToken(session.csrfToken);
  return session;
}

export async function currentSession(): Promise<AdminSession> {
  const session = await request<AdminSession>("/admin/api/v1/auth/session");
  setCSRFToken(session.csrfToken);
  return session;
}

export async function logout(): Promise<void> {
  await request<null>("/admin/api/v1/auth/logout", { method: "POST" });
  csrfToken = "";
}

export function overview(from: string, to: string): Promise<OverviewResponse> {
  return request(`/admin/api/v1/overview${queryString({ from, to })}`);
}

export function users(filters: UserFilters): Promise<Paged<AdminUser>> {
  return request(`/admin/api/v1/users${queryString(filters)}`);
}

export function userDetail(id: string): Promise<UserDetailResponse> {
  return request(`/admin/api/v1/users/${encodeURIComponent(id)}`);
}

export function cliInvocations(filters: CLIFilters): Promise<Paged<AuditItem>> {
  return request(`/admin/api/v1/cli-invocations${queryString(filters)}`);
}

export function metaFilters(): Promise<MetaFilters> {
  return request("/admin/api/v1/meta/filters");
}

export function approveDevice(
  userCode: string,
  email: string,
  password: string
): Promise<DeviceApprovalResponse> {
  return request("/v1/auth/device/approve", {
    method: "POST",
    body: JSON.stringify({ userCode, email, password })
  });
}

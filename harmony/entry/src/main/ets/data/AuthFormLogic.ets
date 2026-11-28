export class AuthFormMode {
  static readonly login: string = 'login';
  static readonly register: string = 'register';
}

export class AuthFormErrors {
  serverUrl: string = '';
  email: string = '';
  password: string = '';
  displayName: string = '';

  hasError(): boolean {
    return this.serverUrl.length > 0 ||
      this.email.length > 0 ||
      this.password.length > 0 ||
      this.displayName.length > 0;
  }
}

export class AuthFormInput {
  serverUrl: string = '';
  email: string = '';
  password: string = '';
  displayName: string = '';

  constructor(
    serverUrl: string = '',
    email: string = '',
    password: string = '',
    displayName: string = ''
  ) {
    this.serverUrl = serverUrl;
    this.email = email;
    this.password = password;
    this.displayName = displayName;
  }
}

const EMAIL_PATTERN: RegExp =
  /^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$/;

export function utf8ByteLength(value: string): number {
  let bytes = 0;
  for (let index = 0; index < value.length; index += 1) {
    const code = value.charCodeAt(index);
    if (code <= 0x7f) {
      bytes += 1;
    } else if (code <= 0x7ff) {
      bytes += 2;
    } else if (code >= 0xd800 && code <= 0xdbff && index + 1 < value.length) {
      const next = value.charCodeAt(index + 1);
      if (next >= 0xdc00 && next <= 0xdfff) {
        bytes += 4;
        index += 1;
      } else {
        bytes += 3;
      }
    } else {
      bytes += 3;
    }
  }
  return bytes;
}

export function normalizeServerUrl(raw: string): string {
  let value = raw.trim();
  while (value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  if (value.endsWith('/v1')) {
    value = value.substring(0, value.length - 3);
  }
  return value;
}

export function apiBaseUrl(raw: string): string {
  const normalized = normalizeServerUrl(raw);
  return normalized.length === 0 ? '' : `${normalized}/v1`;
}

export function isValidServerUrl(raw: string): boolean {
  const value = normalizeServerUrl(raw);
  if (value.length === 0 || value.indexOf(' ') >= 0 || value.indexOf('\n') >= 0) {
    return false;
  }
  const match = value.match(/^(https?):\/\/([^/?#]+)(?:\/.*)?$/i);
  if (match === null) {
    return false;
  }
  const host = match[2];
  return host.length > 0 && host !== '.' && host !== '..';
}

export function isValidEmail(value: string): boolean {
  const normalized = value.trim();
  return normalized.length <= 254 && EMAIL_PATTERN.test(normalized);
}

export function isValidPassword(value: string): boolean {
  const bytes = utf8ByteLength(value);
  return bytes >= 8 && bytes <= 72;
}

export function validateAuthForm(mode: string, input: AuthFormInput): AuthFormErrors {
  const errors = new AuthFormErrors();
  if (!isValidServerUrl(input.serverUrl)) {
    errors.serverUrl = '请输入以 http:// 或 https:// 开头的服务器地址。';
  }
  if (!isValidEmail(input.email)) {
    errors.email = '请输入有效的邮箱地址。';
  }
  if (!isValidPassword(input.password)) {
    errors.password = '密码需为 8–72 字节。';
  }
  if (mode === AuthFormMode.register && input.displayName.trim().length === 0) {
    errors.displayName = '注册时请填写显示名称。';
  }
  if (mode === AuthFormMode.register && input.displayName.trim().length > 80) {
    errors.displayName = '显示名称不能超过 80 个字符。';
  }
  return errors;
}

export function firstLoginNeedsMergeChoice(
  mode: string,
  hasCurrentAccount: boolean,
  localTaskCount: number
): boolean {
  return mode !== AuthFormMode.register && !hasCurrentAccount && localTaskCount > 0;
}

export function authErrorText(status: number, code: string, networkFailure: boolean = false): string {
  if (networkFailure) {
    return '网络请求失败，任务仍保存在本机，可稍后重试。';
  }
  if (status === 401) {
    return '账号或密码不正确，或会话已失效。';
  }
  if (status === 409 && code === 'EMAIL_EXISTS') {
    return '该邮箱已注册，请切换到登录。';
  }
  if (status === 403 && code === 'REGISTRATION_CLOSED') {
    return '服务器已关闭自助注册。';
  }
  if (status === 429 || code === 'RATE_LIMITED') {
    return '尝试次数过多，请稍后再试。';
  }
  if (status === 404) {
    return '服务器未找到该资源，已按不存在处理。';
  }
  if (status === 400 || code === 'VALIDATION') {
    return '提交内容未通过服务器校验，请检查后重试。';
  }
  if (status >= 500) {
    return '服务器暂时不可用，任务仍保存在本机。';
  }
  return '同步失败，请检查服务器地址和网络后重试。';
}

export function sessionExpiredText(): string {
  return '登录已失效，请重新登录。本地任务完整保留。';
}

export function accountSwitchRequiresSyncText(): string {
  return '切换账号前会先同步当前账号；同步失败时将取消切换并保留本机数据。';
}

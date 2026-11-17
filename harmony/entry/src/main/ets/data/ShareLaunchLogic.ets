export const SHARE_TITLE_LIMIT: number = 300;
export const SHARE_ACTION_SEND: string = 'ohos.want.action.sendData';
export const SHARE_TITLE_PARAMETER: string = 'qh_share_title';
export const SHARE_NOTE_PARAMETER: string = 'qh_share_note';
export const SHARE_ERROR_PARAMETER: string = 'qh_share_error';

export class SharedLaunchContent {
  title: string;
  note: string;
  fullLength: number;
  isUrl: boolean;
  truncated: boolean;

  constructor(
    title: string,
    note: string,
    fullLength: number,
    isUrl: boolean,
    truncated: boolean
  ) {
    this.title = title;
    this.note = note;
    this.fullLength = fullLength;
    this.isUrl = isUrl;
    this.truncated = truncated;
  }
}

export function isShareAction(action: string | undefined): boolean {
  return action === SHARE_ACTION_SEND;
}

export function isHttpUrl(value: string): boolean {
  return /^https?:\/\/\S+$/i.test(value.trim());
}

function safeSlice(value: string, limit: number): string {
  if (value.length <= limit) {
    return value;
  }
  let end = limit;
  const last = value.charCodeAt(end - 1);
  if (last >= 0xD800 && last <= 0xDBFF) {
    end -= 1;
  }
  return value.substring(0, end);
}

export function normalizeSharedText(
  raw: string,
  limit: number = SHARE_TITLE_LIMIT
): SharedLaunchContent {
  const full = raw.trim();
  if (full.length === 0) {
    return new SharedLaunchContent('', '', 0, false, false);
  }
  const boundedLimit = Math.max(1, Math.floor(limit));
  const title = safeSlice(full, boundedLimit);
  const truncated = title.length < full.length;
  return new SharedLaunchContent(
    title,
    truncated ? full : '',
    full.length,
    isHttpUrl(full),
    truncated
  );
}

export function explicitShareFromParameters(
  parameters: Record<string, Object> | undefined
): SharedLaunchContent | undefined {
  if (parameters === undefined) {
    return undefined;
  }
  const title = parameters[SHARE_TITLE_PARAMETER];
  if (typeof title !== 'string' || title.trim().length === 0) {
    return undefined;
  }
  const noteValue = parameters[SHARE_NOTE_PARAMETER];
  const note = typeof noteValue === 'string' ? noteValue : '';
  return new SharedLaunchContent(
    title,
    note,
    title.length + note.length,
    isHttpUrl(title),
    note.length > 0
  );
}

export function explicitShareError(
  parameters: Record<string, Object> | undefined
): string {
  if (parameters === undefined) {
    return '';
  }
  const value = parameters[SHARE_ERROR_PARAMETER];
  return typeof value === 'string' ? value.trim() : '';
}

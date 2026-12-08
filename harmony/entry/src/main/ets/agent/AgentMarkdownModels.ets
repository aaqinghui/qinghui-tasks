export interface MarkdownInline {
  kind: string;
  text?: string;
  href?: string;
  inlines?: MarkdownInline[];
}

export interface MarkdownTask {
  checked?: boolean;
}

export interface MarkdownListItem {
  blocks?: MarkdownBlock[];
  task?: MarkdownTask;
}

export interface MarkdownBlock {
  kind: string;
  level?: number;
  inlines?: MarkdownInline[];
  text?: string;
  lang?: string;
  ordered?: boolean;
  start?: number;
  items?: MarkdownListItem[];
  blocks?: MarkdownBlock[];
  align?: string[];
  header?: MarkdownInline[][];
  rows?: MarkdownInline[][][];
}

export interface MarkdownMessagePayload {
  id?: string;
  blocks?: MarkdownBlock[];
}

export interface MarkdownEvent {
  conversationId?: string;
  reset?: boolean;
  messages?: MarkdownMessagePayload[];
  streaming?: MarkdownMessagePayload | null;
}

export function parseMarkdownEvent(json: string): MarkdownEvent | undefined {
  if (json.length === 0) {
    return undefined;
  }
  try {
    return JSON.parse(json) as MarkdownEvent;
  } catch (_) {
    return undefined;
  }
}

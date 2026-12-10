// Parsed `agentMarkdown` v1 payload and a plain-text projection used for accessibility and
// compact previews. The AST is produced by tools/agent-runtime/src/markdown.mjs and rendered by
// AgentMessageContent.ets; Android renders the same AST in QhMarkdown.kt. Unknown block/inline
// kinds must be ignored, not treated as errors, so a newer runtime degrades gracefully.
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
  truncated?: boolean;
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

function appendInlineText(nodes: MarkdownInline[] | undefined, out: string[]): void {
  if (nodes === undefined) {
    return;
  }
  for (const node of nodes) {
    if (node.kind === 'text' || node.kind === 'code') {
      out.push(node.text ?? '');
    } else if (node.kind === 'break') {
      out.push('\n');
    } else {
      appendInlineText(node.inlines, out);
    }
  }
}

function appendBlockText(blocks: MarkdownBlock[] | undefined, out: string[]): void {
  // Task items keep their checkbox marker in plain text; ordered lists use the AST start
  // value so a list starting at 3 reads correctly in screen readers.
  if (blocks === undefined) {
    return;
  }
  for (const block of blocks) {
    if (block.kind === 'heading' || block.kind === 'paragraph') {
      appendInlineText(block.inlines, out);
      out.push('\n');
    } else if (block.kind === 'list') {
      (block.items ?? []).forEach((item: MarkdownListItem, index: number) => {
        if (item.task !== undefined) {
          out.push(item.task.checked === true ? '☑ ' : '☐ ');
        } else {
          out.push(block.ordered === true ? `${(block.start ?? 1) + index}. ` : '• ');
        }
        appendBlockText(item.blocks, out);
      });
    } else if (block.kind === 'quote') {
      appendBlockText(block.blocks, out);
    } else if (block.kind === 'code') {
      out.push(block.text ?? '');
      out.push('\n');
    } else if (block.kind === 'table') {
      (block.header ?? []).forEach((cell: MarkdownInline[]) => {
        appendInlineText(cell, out);
        out.push(' | ');
      });
      if ((block.header ?? []).length > 0) {
        out.push('\n');
      }
      (block.rows ?? []).forEach((row: MarkdownInline[][]) => {
        row.forEach((cell: MarkdownInline[]) => {
          appendInlineText(cell, out);
          out.push(' | ');
        });
        out.push('\n');
      });
    } else if (block.kind === 'hr') {
      out.push('\n');
    }
  }
}

export function markdownPlainText(blocks: MarkdownBlock[]): string {
  const out: string[] = [];
  appendBlockText(blocks, out);
  return out.join('').trim();
}

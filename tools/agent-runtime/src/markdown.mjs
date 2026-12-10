// Markdown-to-AST conversion for assistant messages (agentMarkdown v1).
//
// The AST is display-only and must be safe for both native renderers (QhMarkdown.kt and
// AgentMessageContent.ets): raw HTML is disabled, links only allow http/https/mailto, and
// every nesting/size dimension is capped. A malformed document must never throw; it degrades
// to plain text. The original text remains the only persisted source of truth
// (docs/AGENT_PAGE_OVERHAUL.md 12.5).
import MarkdownIt from "markdown-it";

// Markdown is display-only. The parser runs in the shared runtime, never in the Pi kernel,
// and the original message text remains the only persisted source of truth.
const MAX_SOURCE = 64 * 1024;
const MAX_BLOCKS = 1000;
const MAX_INLINES = 4000;
const MAX_DEPTH = 32;
const MAX_CODE = 32 * 1024;
const MAX_HREF = 2048;

const md = new MarkdownIt({
  html: false,
  linkify: false,
  typographer: false,
  breaks: false,
  maxNesting: MAX_DEPTH,
});

// Blocking javascript:/data: URLs here protects both renderers from a model-generated link.
function safeHref(raw) {
  const value = String(raw || "").trim();
  if (value.length === 0 || value.length > MAX_HREF) {
    return "";
  }
  if (!/^(https?:|mailto:)/i.test(value)) {
    return "";
  }
  if (/[\u0000-\u001f\u007f]/.test(value)) {
    return "";
  }
  return value;
}

md.validateLink = (url) => safeHref(url).length > 0;

function textNode(value) {
  return { kind: "text", text: String(value || "") };
}

function pushInline(target, node) {
  if (node.kind === "text") {
    const previous = target[target.length - 1];
    if (previous && previous.kind === "text") {
      previous.text += node.text;
      return;
    }
  }
  target.push(node);
}

function parseInlines(children, depth = 0) {
  const root = [];
  if (!Array.isArray(children) || depth > MAX_DEPTH) {
    return root;
  }
  const stack = [{ inlines: root, type: "root" }];
  let count = 0;
  for (const token of children) {
    if (count >= MAX_INLINES) {
      break;
    }
    count += 1;
    const current = stack[stack.length - 1].inlines;
    switch (token.type) {
      case "text":
      case "html_inline":
        pushInline(current, textNode(token.content));
        break;
      case "code_inline":
        pushInline(current, { kind: "code", text: String(token.content || "").slice(0, MAX_CODE) });
        break;
      case "strong_open":
        if (stack.length <= MAX_DEPTH) {
          const node = { kind: "strong", inlines: [] };
          pushInline(current, node);
          stack.push({ inlines: node.inlines, type: "strong_open", node });
        }
        break;
      case "em_open":
        if (stack.length <= MAX_DEPTH) {
          const node = { kind: "em", inlines: [] };
          pushInline(current, node);
          stack.push({ inlines: node.inlines, type: "em_open", node });
        }
        break;
      case "s_open":
        if (stack.length <= MAX_DEPTH) {
          const node = { kind: "strike", inlines: [] };
          pushInline(current, node);
          stack.push({ inlines: node.inlines, type: "s_open", node });
        }
        break;
      case "link_open":
        if (stack.length <= MAX_DEPTH) {
          const node = {
            kind: "link",
            href: safeHref(token.attrGet("href")),
            inlines: [],
          };
          pushInline(current, node);
          stack.push({ inlines: node.inlines, type: "link_open", node });
        }
        break;
      case "strong_close":
      case "em_close":
      case "s_close":
      case "link_close": {
        // Markdown-it can emit a close token without a matching open after a malformed
        // document; unwind to the matching opener instead of popping an unrelated node.
        const openType = token.type.replace("_close", "_open");
        for (let index = stack.length - 1; index > 0; index -= 1) {
          if (stack[index].type === openType) {
            stack.length = index;
            break;
          }
        }
        break;
      }
      case "image": {
        const alt = String(token.content || "").trim();
        if (alt.length > 0) {
          pushInline(current, textNode(alt));
        }
        break;
      }
      case "softbreak":
        pushInline(current, textNode(" "));
        break;
      case "hardbreak":
        pushInline(current, { kind: "break" });
        break;
      default:
        break;
    }
  }
  return root;
}

function matchClose(tokens, start, openType, closeType) {
  let depth = 0;
  for (let index = start; index < tokens.length; index += 1) {
    if (tokens[index].type === openType) {
      depth += 1;
    } else if (tokens[index].type === closeType) {
      depth -= 1;
      if (depth === 0) {
        return index;
      }
    }
  }
  return tokens.length - 1;
}

function parseList(tokens, openIndex, closeIndex, ordered, depth) {
  const items = [];
  let index = openIndex + 1;
  while (index < closeIndex && items.length < MAX_BLOCKS) {
    const token = tokens[index];
    if (token.type !== "list_item_open") {
      index += 1;
      continue;
    }
    const itemClose = matchClose(tokens, index, "list_item_open", "list_item_close");
    const blocks = parseBlocks(tokens, index + 1, itemClose, depth + 1);
    let task = null;
    const first = blocks[0];
    // GitHub task syntax is not parsed by markdown-it, so detect `[ ]`/`[x]` on the first
    // paragraph and strip it from the text to keep the rendered item title clean.
    if (first && first.kind === "paragraph" && first.inlines.length > 0) {
      const firstInline = first.inlines[0];
      if (firstInline.kind === "text") {
        const match = /^\s*\[([ xX])\]\s+/.exec(firstInline.text);
        if (match) {
          task = { checked: match[1].toLowerCase() === "x" };
          firstInline.text = firstInline.text.slice(match[0].length);
        }
      }
    }
    items.push(task ? { blocks, task } : { blocks });
    index = itemClose + 1;
  }
  const start = ordered ? Number(tokens[openIndex].attrGet("start") ?? 1) : 1;
  return {
    kind: "list",
    ordered,
    start: Number.isFinite(start) && start >= 0 ? start : 1,
    items,
  };
}

function parseTable(tokens, openIndex, closeIndex) {
  const headerRows = [];
  const bodyRows = [];
  const align = [];
  let inHead = false;
  let row = null;
  for (let index = openIndex + 1; index < closeIndex; index += 1) {
    const token = tokens[index];
    if (token.type === "thead_open") {
      inHead = true;
    } else if (token.type === "thead_close") {
      inHead = false;
    } else if (token.type === "tr_open") {
      row = [];
    } else if (token.type === "tr_close") {
      if (row) {
        if (inHead) {
          headerRows.push(row);
        } else {
          bodyRows.push(row);
        }
        row = null;
      }
    } else if (token.type === "th_open" || token.type === "td_open") {
      if (!row) {
        row = [];
      }
      const style = token.attrGet("style") || "";
      const match = /text-align:\s*(left|center|right)/.exec(style);
      align[row.length] = match ? match[1] : "left";
      const next = tokens[index + 1];
      row.push(next && next.type === "inline" ? parseInlines(next.children) : []);
    }
  }
  return {
    kind: "table",
    align,
    header: headerRows[0] || [],
    rows: bodyRows,
  };
}

function parseBlocks(tokens, start, end, depth = 0) {
  const blocks = [];
  if (depth > MAX_DEPTH) {
    return blocks;
  }
  let index = start;
  while (index < end && blocks.length < MAX_BLOCKS) {
    const token = tokens[index];
    switch (token.type) {
      case "heading_open": {
        const inline = tokens[index + 1];
        blocks.push({
          kind: "heading",
          level: Number(String(token.tag || "h1").slice(1)) || 1,
          inlines: inline && inline.type === "inline" ? parseInlines(inline.children, depth + 1) : [],
        });
        index += 3;
        break;
      }
      case "paragraph_open": {
        const inline = tokens[index + 1];
        const inlines = inline && inline.type === "inline"
          ? parseInlines(inline.children, depth + 1)
          : [];
        if (inlines.length > 0) {
          blocks.push({ kind: "paragraph", inlines });
        }
        index += 3;
        break;
      }
      case "inline":
        if (Array.isArray(token.children) && token.children.length > 0) {
          blocks.push({ kind: "paragraph", inlines: parseInlines(token.children, depth + 1) });
        }
        index += 1;
        break;
      case "bullet_list_open":
      case "ordered_list_open": {
        const closeType = token.type === "bullet_list_open" ? "bullet_list_close" : "ordered_list_close";
        const closeIndex = matchClose(tokens, index, token.type, closeType);
        blocks.push(parseList(tokens, index, closeIndex, token.type === "ordered_list_open", depth + 1));
        index = closeIndex + 1;
        break;
      }
      case "blockquote_open": {
        const closeIndex = matchClose(tokens, index, "blockquote_open", "blockquote_close");
        blocks.push({
          kind: "quote",
          blocks: parseBlocks(tokens, index + 1, closeIndex, depth + 1),
        });
        index = closeIndex + 1;
        break;
      }
      case "table_open": {
        const closeIndex = matchClose(tokens, index, "table_open", "table_close");
        blocks.push(parseTable(tokens, index, closeIndex));
        index = closeIndex + 1;
        break;
      }
      case "fence":
      case "code_block": {
        const info = String(token.info || "").trim().split(/\s+/)[0] || "";
        const lang = /^[A-Za-z0-9_+.#-]{1,32}$/.test(info) ? info : "";
        blocks.push({
          kind: "code",
          lang,
          text: String(token.content || "").slice(0, MAX_CODE),
        });
        index += 1;
        break;
      }
      case "hr":
        blocks.push({ kind: "hr" });
        index += 1;
        break;
      case "html_block":
        blocks.push({ kind: "paragraph", inlines: [textNode(token.content)] });
        index += 1;
        break;
      default:
        index += 1;
        break;
    }
  }
  return blocks;
}

export function markdownToAst(source) {
  const raw = typeof source === "string" ? source : String(source || "");
  // Truncation happens before parsing so the parser work is bounded as well; the flag tells
  // the UI the text shown is incomplete.
  const text = raw.length > MAX_SOURCE ? raw.slice(0, MAX_SOURCE) : raw;
  if (text.trim().length === 0) {
    return { v: 1, blocks: [] };
  }
  try {
    const tokens = md.parse(text, {});
    return {
      v: 1,
      blocks: parseBlocks(tokens, 0, tokens.length, 0),
      truncated: text.length < raw.length,
    };
  } catch (_) {
    // A parser bug must not lose the message: fall back to one plain paragraph.
    return { v: 1, blocks: [{ kind: "paragraph", inlines: [textNode(text)] }], truncated: text.length < raw.length };
  }
}

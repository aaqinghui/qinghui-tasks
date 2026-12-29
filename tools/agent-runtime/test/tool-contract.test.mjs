// Compare the shipped schema declarations with both native catalogs. Keep this
// offline: importing main.mjs would initialize the WebView host and Pi runtime.
// The historical eight-tool document is not an executable catalog.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { WRITE_TOOLS } from "../src/tools.mjs";

const read = path => readFileSync(new URL(path, import.meta.url), "utf8");
const main = read("../src/main.mjs");
const declarations = main.match(/const QINGHUI_TOOLS = \[([\s\S]*?)\n\];/)[1];
assert.match(declarations, /title: str\(\{ description: "简洁纯文本任务标题/);
assert.match(declarations, /note: opt\(str\(\{ description: "可选 Markdown/);
assert.match(declarations, /patch: unknown\(\{ description: ".*note 为 Markdown/);
assert.match(declarations, /\bcurrentTimeTool,/);
const names = ["current_time", ...Array.from(declarations.matchAll(/nativeTool\("([a-z_]+)"/g), m => m[1])].sort();
assert.equal(names.length, 30);
assert.equal(new Set(names).size, names.length);
const writes = [...WRITE_TOOLS].sort();
assert.deepEqual(names.filter(name => !writes.includes(name)), ["current_time","matrix_analyze","matrix_explain","matrix_rules_get","matrix_rules_preview","metadata_list","task_get","task_list"]);
const triggers = main.match(/const SYNC_TRIGGER_TOOLS = \[([\s\S]*?)\n\];/)[1];
assert.deepEqual(Array.from(triggers.matchAll(/"([a-z_]+)"/g), m => m[1]).sort(), writes);

const catalog = read("../../../lib/domain/models/agent_tool_catalog.dart");
const rows = [...catalog.matchAll(/AgentToolDefinition\(\s*name:\s*'([^']+)'[\s\S]*?write:\s*(true|false),/g)];
assert.deepEqual(rows.map(row => row[1]).sort(), names, "Flutter AgentToolCatalog names");
assert.deepEqual(rows.filter(row => row[2] === "true").map(row => row[1]).sort(), writes, "Flutter AgentToolCatalog writes");

assert.match(declarations, /from: opt\(str\(\{ format: "date", description: "YYYY-MM-DD/);
assert.match(declarations, /completedPreset: opt\(oneOf\(\["this_week"\]/);
assert.match(declarations, /completedFrom: opt\(str\(\{ format: "date"/);
assert.match(declarations, /limit: opt\(int\(\{ minimum: 1, maximum: 1000/);
assert.match(declarations, /from\/to 只筛选任务到期\/结束日期/);
console.log("tool-contract: 30 tools, 22 writes, Flutter catalog, date schema and sync triggers agree");

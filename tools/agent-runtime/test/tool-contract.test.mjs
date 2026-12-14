// Compare the shipped schema declarations with both native catalogs. Keep this
// offline: importing main.mjs would initialize the WebView host and Pi runtime.
// The historical eight-tool document is not an executable catalog.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { WRITE_TOOLS } from "../src/tools.mjs";

const read = path => readFileSync(new URL(path, import.meta.url), "utf8");
const main = read("../src/main.mjs");
const declarations = main.match(/const QINGHUI_TOOLS = \[([\s\S]*?)\n\];/)[1];
assert.match(declarations, /\bcurrentTimeTool,/);
const names = ["current_time", ...Array.from(declarations.matchAll(/nativeTool\("([a-z_]+)"/g), m => m[1])].sort();
assert.equal(names.length, 24);
assert.equal(new Set(names).size, names.length);
const writes = [...WRITE_TOOLS].sort();
assert.deepEqual(names.filter(name => !writes.includes(name)), ["current_time", "metadata_list", "task_get", "task_list"]);
const triggers = main.match(/const SYNC_TRIGGER_TOOLS = \[([\s\S]*?)\n\];/)[1];
assert.deepEqual(Array.from(triggers.matchAll(/"([a-z_]+)"/g), m => m[1]).sort(), writes);

for (const path of [
  "../../../app/src/main/java/com/qinghui/tasks/agent/AgentToolCatalog.kt",
  "../../../harmony/entry/src/main/ets/agent/AgentSettingsModels.ets",
]) {
  const rows = [...read(path).matchAll(/AgentToolInfo\(\s*["']([a-z_]+)["'],[^)]*?,\s*(true|false)\s*[,)]/g)];
  assert.deepEqual(rows.map(row => row[1]).sort(), names, path);
  assert.deepEqual(rows.filter(row => row[2] === "true").map(row => row[1]).sort(), writes, path);
}
console.log("tool-contract: 24 tools, 20 writes, both native catalogs and sync triggers agree");

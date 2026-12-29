import assert from "node:assert/strict";
import { createCurrentTimeTool } from "../src/current-time-tool.mjs";
import { normalizeEnabledTools } from "../src/instructions.mjs";
import { WRITE_TOOLS } from "../src/tools.mjs";

let now = new Date("2026-12-08T12:34:00Z");
const tool = createCurrentTimeTool({
  readConfig: () => ({ timezone: "Asia/Shanghai" }),
  now: () => now,
});

assert.equal(tool.name, "current_time");
assert.equal(tool.replay, "safe");
assert.equal(WRITE_TOOLS.includes(tool.name), false, "current_time must stay read-only");
assert.equal(WRITE_TOOLS.length, 22, "all newly exposed write tools stay in the approval set");
for (const name of [
  "matrix_rules_update", "matrix_rules_restore",
  "task_restore", "task_purge", "task_batch_reschedule", "task_batch_move",
  "project_create", "project_update", "category_create", "category_update", "category_delete",
  "tag_create", "tag_update", "tag_delete", "filter_create", "filter_update", "filter_delete",
]) {
  assert.ok(WRITE_TOOLS.includes(name), `${name} must require approval`);
}

const first = await tool.execute({}, {});
assert.equal(first.details.date, "2026-12-08");
assert.equal(first.details.time, "20:34");
assert.equal(first.details.weekday, "星期二");
assert.equal(first.details.timezone, "Asia/Shanghai");
assert.deepEqual(JSON.parse(first.output[0].text), first.details);

now = new Date("2026-12-09T01:05:00Z");
const second = await tool.execute({}, {});
assert.notEqual(first.details.epochMillis, second.details.epochMillis);
assert.equal(second.details.date, "2026-12-09");
assert.equal(second.details.time, "09:05");
assert.equal(second.details.weekday, "星期三");

const all = ["current_time", "task_list"];
assert.deepEqual(normalizeEnabledTools(undefined, all), all);
assert.deepEqual(normalizeEnabledTools([], all), []);
assert.deepEqual(normalizeEnabledTools(["task_list"], all), ["task_list"]);
assert.deepEqual(normalizeEnabledTools(["current_time"], all), ["current_time"]);

const missingConfig = createCurrentTimeTool({ now: () => new Date("2026-12-08T12:34:00Z") });
const fallback = await missingConfig.execute({}, {});
assert.ok(typeof fallback.details.timezone === "string" && fallback.details.timezone.length > 0);

console.log("current-time-tool.test.mjs: OK");

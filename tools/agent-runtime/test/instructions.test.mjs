import assert from "node:assert/strict";
import {
  MAX_PROMPT_TEMPLATE_LENGTH,
  buildInstructions,
  currentTimeData,
  normalizeEnabledTools,
  renderTemplate,
  timeParts,
  unknownTemplateVariables,
  validatePromptTemplate,
} from "../src/instructions.mjs";

const shanghai = { now: "2026-12-08T12:34:00Z", timezone: "Asia/Shanghai" };

for (const tool of ["task_create", "task_update"]) {
  const prompt = buildInstructions(shanghai, { tools: [tool] });
  assert.match(prompt, /title.*纯文本/);
  assert.match(prompt, /note.*Markdown/);
  assert.match(prompt, /checklistItems/);
}

const parts = timeParts(shanghai);
assert.equal(parts.time, "20:34");
assert.equal(parts.date, "2026-12-08");
assert.equal(parts.datetime, "2026-12-08 20:34");
assert.equal(parts.timezone, "Asia/Shanghai");
assert.equal(parts.weekday, "星期二");

const afterMidnight = timeParts({ now: "2026-12-08T16:30:00Z", timezone: "Asia/Shanghai" });
assert.equal(afterMidnight.date, "2026-12-09");
assert.equal(afterMidnight.time, "00:30");
assert.equal(afterMidnight.weekday, "星期三");

assert.equal(
  renderTemplate("{{time}}|{{date}}|{{datetime}}|{{timezone}}|{{weekday}}", shanghai),
  "20:34|2026-12-08|2026-12-08 20:34|Asia/Shanghai|星期二",
);
assert.equal(renderTemplate("{{ time }} {{unknown}}", shanghai), "20:34 {{unknown}}");
assert.equal(renderTemplate("", shanghai), "");
assert.equal(renderTemplate(undefined, shanghai), "");

assert.deepEqual(unknownTemplateVariables("{{time}} {{foo}} {{bar}}"), ["foo", "bar"]);
assert.deepEqual(unknownTemplateVariables("没有变量"), []);

assert.equal(validatePromptTemplate("").ok, true);
assert.equal(validatePromptTemplate("时间 {{time}}").ok, true);
assert.equal(validatePromptTemplate("{{ time }}").ok, true);
assert.equal(validatePromptTemplate("{{unknown}}").ok, false);
assert.match(validatePromptTemplate("{{unknown}}").error, /未知变量/);
assert.equal(validatePromptTemplate("{{time").ok, false);
assert.equal(validatePromptTemplate("前缀 {{oops 现在 {{time}}").ok, false);
assert.equal(validatePromptTemplate("{{时间}}").ok, false);
assert.equal(validatePromptTemplate("{{}}").ok, false);
assert.equal(validatePromptTemplate("字".repeat(MAX_PROMPT_TEMPLATE_LENGTH)).ok, true);
assert.equal(validatePromptTemplate("字".repeat(MAX_PROMPT_TEMPLATE_LENGTH + 1)).ok, false);

const all = ["current_time", "metadata_list", "task_list", "task_get"];
assert.deepEqual(normalizeEnabledTools(undefined, all), all);
assert.deepEqual(normalizeEnabledTools(null, all), all);
assert.deepEqual(normalizeEnabledTools([], all), []);
assert.deepEqual(normalizeEnabledTools(["task_get", "missing", "task_get"], all), ["task_get"]);
assert.deepEqual(normalizeEnabledTools("task_get", all), all);

const clock = currentTimeData(shanghai, new Date("2026-12-08T12:34:00Z"));
assert.equal(clock.date, "2026-12-08");
assert.equal(clock.time, "20:34");
assert.equal(clock.datetime, "2026-12-08 20:34");
assert.equal(clock.weekday, "星期二");
assert.equal(clock.timezone, "Asia/Shanghai");
assert.equal(clock.iso, "2026-12-08T12:34:00.000Z");
assert.equal(clock.epochMillis, Date.parse("2026-12-08T12:34:00Z"));

const invalidZone = timeParts({ now: shanghai.now, timezone: "Mars/Base" });
assert.notEqual(invalidZone.timezone, "Mars/Base");
assert.match(invalidZone.datetime, /^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$/);
const invalidClock = currentTimeData(
  { timezone: "Mars/Base" },
  new Date("2026-12-08T12:34:00Z"),
);
assert.notEqual(invalidClock.timezone, "Mars/Base");
assert.equal(invalidClock.date, invalidZone.date);

const withTools = buildInstructions(shanghai, { tools: all, promptTemplate: "" });
assert.match(withTools, /时区：Asia\/Shanghai/);
assert.match(withTools, /先调用 current_time/);
assert.match(withTools, /task_list 同时返回 tasks 和 externalEvents/);
assert.match(withTools, /合并成一条时间线/);
assert.match(withTools, /from\/to 只筛选任务到期\/结束日期/);
assert.match(withTools, /completedPreset=this_week/);
assert.match(withTools, /\[\[qh-card:<cardRef>\]\]/);
assert.match(withTools, /仅在需要展示卡片时/);
assert.doesNotMatch(withTools, /当工具结果包含 cardRef 时，在最终回复中把/);
assert.match(withTools, /external\.status 不是 ok/);
assert.doesNotMatch(withTools, /当前时间：/);
assert.doesNotMatch(withTools, /2026-12-08 20:34/);
assert.doesNotMatch(withTools, /本轮没有可用工具/);
assert.doesNotMatch(withTools, /自定义指令/);

const withoutTimeTool = buildInstructions(shanghai, {
  tools: ["metadata_list", "task_list", "task_get"],
  promptTemplate: "",
});
assert.match(withoutTimeTool, /本轮没有 current_time 工具/);
assert.doesNotMatch(withoutTimeTool, /先调用 current_time/);
assert.match(withoutTimeTool, /task_list 同时返回 tasks 和 externalEvents/);

const withoutTools = buildInstructions(shanghai, { tools: [], promptTemplate: "" });
assert.match(withoutTools, /本轮没有可用工具/);

const custom = buildInstructions(shanghai, {
  tools: all,
  promptTemplate: "回答先给结论。\n今天是 {{date}}。",
});
assert.match(custom, /以下自定义指令由用户配置/);
assert.match(custom, /回答先给结论。\n今天是 2026-12-08。/);

const otherZone = buildInstructions(
  { now: "2026-12-09T01:05:00Z", timezone: "UTC" },
  { tools: all, promptTemplate: "" },
);
assert.match(otherZone, /时区：UTC/);
assert.notEqual(withTools, otherZone);

console.log("instructions.test.mjs: OK");

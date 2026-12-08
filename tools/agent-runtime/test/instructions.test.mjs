import assert from "node:assert/strict";
import {
  MAX_PROMPT_TEMPLATE_LENGTH,
  buildInstructions,
  normalizeEnabledTools,
  renderTemplate,
  timeParts,
  unknownTemplateVariables,
  validatePromptTemplate,
} from "../src/instructions.mjs";

const shanghai = { now: "2026-12-08T12:34:00Z", timezone: "Asia/Shanghai" };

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

const all = ["metadata_list", "task_list", "task_get"];
assert.deepEqual(normalizeEnabledTools(undefined, all), all);
assert.deepEqual(normalizeEnabledTools(null, all), all);
assert.deepEqual(normalizeEnabledTools([], all), []);
assert.deepEqual(normalizeEnabledTools(["task_get", "missing", "task_get"], all), ["task_get"]);
assert.deepEqual(normalizeEnabledTools("task_get", all), all);

const withTools = buildInstructions(shanghai, { tools: all, promptTemplate: "" });
assert.match(withTools, /当前时间：2026-12-08 20:34（星期二）/);
assert.doesNotMatch(withTools, /本轮没有可用工具/);
assert.doesNotMatch(withTools, /自定义指令/);

const withoutTools = buildInstructions(shanghai, { tools: [], promptTemplate: "" });
assert.match(withoutTools, /本轮没有可用工具/);

const custom = buildInstructions(shanghai, {
  tools: all,
  promptTemplate: "回答先给结论。\n今天是 {{date}}。",
});
assert.match(custom, /以下自定义指令由用户配置/);
assert.match(custom, /回答先给结论。\n今天是 2026-12-08。/);

const later = buildInstructions(
  { now: "2026-12-09T01:05:00Z", timezone: "Asia/Shanghai" },
  { tools: all, promptTemplate: "" },
);
assert.match(later, /当前时间：2026-12-09 09:05（星期三）/);
assert.notEqual(withTools, later);

console.log("instructions.test.mjs: OK");

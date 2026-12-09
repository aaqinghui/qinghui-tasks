import assert from "node:assert/strict";
import { buildApprovalPreview, previewApproval } from "../src/tools.mjs";

const task = {
  id: "task_1",
  title: "交周报",
  dueDate: "2026-12-09",
  dueTime: "09:00",
  projectId: "work",
  completed: false,
};
const projects = [
  { id: "work", name: "工作" },
  { id: "inbox", name: "收集箱" },
];

const updateArgs = {
  taskId: "task_1",
  expectedVersion: 3,
  patch: { dueDate: "2026-12-10", dueTime: "15:00" },
};
const update = buildApprovalPreview("task_update", updateArgs, { task, projects });
assert.equal(update.label, "修改任务");
assert.equal(update.title, "修改「交周报」");
assert.equal(update.summary, "把截止时间改到 2026-12-10 15:00");
assert.deepEqual(update.fields, [
  { label: "任务", value: "交周报" },
  { label: "清单", value: "工作" },
  { label: "日期", value: "2026-12-10" },
  { label: "时间", value: "15:00" },
]);
assert.equal(update.warning, "");
assert.deepEqual(update.details.arguments, updateArgs);
assert.equal(update.inputSummary, "交周报 · 2026-12-10 15:00 · 工作");
assert.ok(!JSON.stringify(update.fields).includes("task_1"));
assert.ok(!update.title.includes("task_1"));
assert.ok(!update.summary.includes("task_1"));

const move = buildApprovalPreview("task_move", {
  taskId: "task_1",
  projectId: "inbox",
  expectedVersion: 3,
}, { task, projects });
assert.equal(move.label, "移动任务");
assert.equal(move.title, "移动「交周报」");
assert.equal(move.summary, "移动到「收集箱」");
assert.match(move.warning, /清单/);
assert.ok(move.fields.some((field) => field.label === "清单" && field.value === "收集箱"));

const remove = buildApprovalPreview("task_delete", {
  taskId: "task_1",
  expectedVersion: 3,
}, { task, projects });
assert.equal(remove.label, "删除任务");
assert.equal(remove.title, "删除「交周报」");
assert.equal(remove.summary, "移入最近删除");
assert.match(remove.warning, /最近删除/);
assert.ok(remove.fields.some((field) => field.label === "结果"));

const complete = buildApprovalPreview("task_complete", {
  taskId: "task_1",
  completed: true,
  expectedVersion: 3,
}, { task, projects });
assert.equal(complete.label, "完成任务");
assert.equal(complete.title, "完成「交周报」");
assert.equal(complete.summary, "标记为已完成");

const restore = buildApprovalPreview("task_complete", {
  taskId: "task_1",
  completed: false,
  expectedVersion: 3,
}, { task, projects });
assert.equal(restore.label, "恢复任务");
assert.equal(restore.title, "恢复「交周报」");
assert.equal(restore.summary, "恢复为未完成");

const createArgs = {
  title: "交周报",
  dueDate: "2026-12-10",
  dueTime: "15:00",
  projectId: "work",
};
const create = buildApprovalPreview("task_create", createArgs, { projects });
assert.equal(create.label, "创建任务");
assert.equal(create.title, "创建「交周报」");
assert.equal(create.summary, "创建到 2026-12-10 15:00，清单「工作」");
assert.deepEqual(create.fields, [
  { label: "任务", value: "交周报" },
  { label: "清单", value: "工作" },
  { label: "日期", value: "2026-12-10" },
  { label: "时间", value: "15:00" },
]);
assert.equal(create.inputSummary, "交周报 · 2026-12-10 15:00 · 工作");

const checklistCreate = buildApprovalPreview("task_create", {
  title: "交周报",
  projectId: "work",
  checklistItems: [{ title: "一" }, { title: "二" }],
}, { projects });
assert.ok(checklistCreate.fields.some((field) => field.label === "清单项" && field.value === "2 项"));
assert.match(checklistCreate.inputSummary, /清单项 2 项/);

const checklistUpdate = buildApprovalPreview("task_update", {
  taskId: "task_1",
  expectedVersion: 3,
  patch: { checklistItems: [] },
}, { task, projects });
assert.equal(checklistUpdate.summary, "修改清单项");
assert.ok(checklistUpdate.fields.some((field) => field.label === "清单项" && field.value === "清空"));

// Arguments-only fallback when the task lookup did not return anything.
const fallback = buildApprovalPreview("task_update", {
  taskId: "task_1",
  expectedVersion: 3,
  patch: { title: "新标题" },
}, {});
assert.equal(fallback.label, "修改任务");
assert.equal(fallback.title, "修改「新标题」");
assert.equal(fallback.summary, "把标题改为「新标题」");
assert.deepEqual(fallback.fields, [{ label: "任务", value: "新标题" }]);
assert.deepEqual(fallback.details.arguments, {
  taskId: "task_1",
  expectedVersion: 3,
  patch: { title: "新标题" },
});

const empty = buildApprovalPreview("task_delete", { taskId: "task_1", expectedVersion: 1 }, {});
assert.equal(empty.title, "删除任务");
assert.equal(empty.summary, "移入最近删除");

// async preview: read-only lookups enrich the sheet.
const readCalls = [];
const enriched = await previewApproval("task_update", updateArgs, async (name, args) => {
  readCalls.push({ name, args });
  if (name === "task_get") {
    return task;
  }
  if (name === "metadata_list") {
    return { projects };
  }
  return null;
});
assert.deepEqual(readCalls.map((call) => call.name), ["task_get", "metadata_list"]);
assert.equal(enriched.title, "修改「交周报」");
assert.ok(enriched.fields.some((field) => field.label === "清单" && field.value === "工作"));

// The HarmonyOS renderer wraps metadata under `metadata`; the reader accepts it.
const wrapped = await previewApproval("task_move", {
  taskId: "task_1",
  projectId: "inbox",
  expectedVersion: 3,
}, async (name) => {
  if (name === "task_get") {
    return { task, tasks: null, metadata: null };
  }
  if (name === "metadata_list") {
    return { metadata: { projects } };
  }
  return null;
});
assert.equal(wrapped.summary, "移动到「收集箱」");

// Read failures never block the approval: the sheet falls back to arguments.
const failedLookups = await previewApproval("task_delete", {
  taskId: "task_1",
  expectedVersion: 3,
}, async () => {
  throw new Error("tool disabled");
});
assert.equal(failedLookups.title, "删除任务");
assert.equal(failedLookups.summary, "移入最近删除");
assert.match(failedLookups.warning, /最近删除/);
assert.equal(failedLookups.details.arguments.taskId, "task_1");


const purge = buildApprovalPreview("task_purge", {
  taskId: "task_1",
  expectedVersion: 3,
}, { task, projects });
assert.equal(purge.label, "彻底删除任务");
assert.equal(purge.title, "彻底删除「交周报」");
assert.equal(purge.summary, "彻底删除，不可恢复");
assert.match(purge.warning, /无法恢复/);

const restoreTrash = buildApprovalPreview("task_restore", {
  taskId: "task_1",
  expectedVersion: 3,
}, { task, projects });
assert.equal(restoreTrash.title, "恢复「交周报」");
assert.match(restoreTrash.warning, /收集箱/);

const batchSchedule = buildApprovalPreview("task_batch_reschedule", {
  tasks: [{ taskId: "task_1", expectedVersion: 3 }, { taskId: "task_2", expectedVersion: 1 }],
  dueDate: "2026-12-20",
  dueTime: "09:00",
}, { projects });
assert.equal(batchSchedule.title, "批量改期");
assert.match(batchSchedule.summary, /2 个任务/);
assert.ok(batchSchedule.fields.some((field) => field.label === "任务数" && field.value === "2"));
assert.match(batchSchedule.warning, /版本/);
assert.match(batchSchedule.inputSummary, /2 个任务/);

const archive = buildApprovalPreview("project_update", {
  projectId: "work",
  expectedVersion: 5,
  patch: { archived: true },
}, { projects });
assert.equal(archive.title, "修改清单「工作」");
assert.match(archive.warning, /归档/);

const categoryDelete = buildApprovalPreview("category_delete", {
  categoryId: "work",
  expectedVersion: 2,
}, { categories: [{ id: "work", name: "工作" }] });
assert.equal(categoryDelete.title, "删除分类「工作」");
assert.match(categoryDelete.warning, /分类/);

const tagDelete = buildApprovalPreview("tag_delete", {
  tagId: "tag_1",
  expectedVersion: 4,
}, { tags: [{ id: "tag_1", name: "紧急" }] });
assert.equal(tagDelete.title, "删除标签「紧急」");
assert.match(tagDelete.warning, /标签/);

console.log("approval.test.mjs: OK");

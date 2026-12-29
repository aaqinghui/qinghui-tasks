// Human-readable labels and summaries for tool rows and approval sheets.
//
// Pure module: no Pi imports, no host access. Native data shapes differ slightly
// between Android (`metadata_list` returns the map directly) and HarmonyOS
// (`{task|tasks|metadata, ...}` wrapper), so every accessor accepts both.

// Every tool in this list can mutate business data and must pass the native approval gate.
// Keep it identical to the write sets in QINGHUI_TOOLS (main.mjs), Android AgentToolCatalog
// and Harmony AgentSettingsModels; a mismatch would let a write bypass previews or make a
// read wait for an approval sheet.
export const WRITE_TOOLS = [
  "task_create", "task_update", "task_complete", "task_move", "task_delete",
  "task_restore", "task_purge", "task_batch_reschedule", "task_batch_move",
  "project_create", "project_update",
  "category_create", "category_update", "category_delete",
  "tag_create", "tag_update", "tag_delete",
  "filter_create", "filter_update", "filter_delete",
  "matrix_rules_update", "matrix_rules_restore",
];

const TOOL_LABELS = {
  matrix_rules_get: "读取矩阵规则",
  matrix_analyze: "分析矩阵分布",
  matrix_explain: "解释矩阵归类",
  matrix_rules_preview: "试算矩阵变化",
  matrix_rules_update: "应用矩阵方案",
  matrix_rules_restore: "恢复矩阵方案",
  current_time: "获取当前时间",
  metadata_list: "读取清单与分类",
  task_list: "查询任务与日程",
  task_get: "读取任务",
  task_create: "创建任务",
  task_update: "修改任务",
  task_complete: "完成任务",
  task_move: "移动任务",
  task_delete: "删除任务",
  task_restore: "恢复任务",
  task_purge: "彻底删除任务",
  task_batch_reschedule: "批量改期",
  task_batch_move: "批量移动",
  project_create: "创建清单",
  project_update: "修改清单",
  category_create: "创建分类",
  category_update: "修改分类",
  category_delete: "删除分类",
  tag_create: "创建标签",
  tag_update: "修改标签",
  tag_delete: "删除标签",
  filter_create: "创建筛选器",
  filter_update: "修改筛选器",
  filter_delete: "删除筛选器",
};

const PATCH_LABELS = {
  title: "标题",
  note: "备注",
  url: "链接",
  projectId: "清单",
  categoryId: "分类",
  parentId: "父任务",
  checklistItems: "清单项",
  kanbanStatus: "看板状态",
  sortOrder: "手动排序",
  priority: "优先级",
  pinned: "置顶",
  dueDate: "截止日期",
  dueTime: "截止时间",
  timezone: "时区",
  allDay: "全天",
  endDate: "结束日期",
  endTime: "结束时间",
  deadlineDate: "截止日",
  tagNames: "标签",
  reminderTimes: "提醒",
  repeat: "重复",
};

const PRIORITY_LABELS = { none: "无", low: "低", medium: "中", high: "高", urgent: "紧急" };

function text(value) {
  return typeof value === "string" ? value.trim() : "";
}

function object(value) {
  return value && typeof value === "object" && !Array.isArray(value) ? value : null;
}

/** Write-tool check used by tests and preview code; the native host owns the actual gate. */
export function isWriteTool(name) {
  return WRITE_TOOLS.includes(name);
}

export function toolLabel(name) {
  return TOOL_LABELS[name] || name || "工具";
}

export function formatSchedule(date, time) {
  const day = text(date);
  const clock = text(time);
  if (day.length > 0 && clock.length > 0) {
    return `${day} ${clock}`;
  }
  return day || clock;
}

/** `task_get` may return the task map directly (Android) or under `task` (Harmony/write tools). */
export function taskOf(data) {
  const value = object(data);
  if (!value) {
    return null;
  }
  if (value.readOnly === true) {
    return null;
  }
  const nested = object(value.task);
  if (nested) {
    return nested;
  }
  return typeof value.id === "string" && typeof value.title === "string" ? value : null;
}

/** `task_get` returns external calendar events under `externalEvent`, never as a task. */
export function externalEventOf(data) {
  const value = object(data);
  if (!value) {
    return null;
  }
  const nested = object(value.externalEvent);
  if (nested) {
    return nested;
  }
  return value.readOnly === true && typeof value.id === "string" ? value : null;
}

/** Metadata may be returned directly (Android) or under `metadata` (Harmony). */
export function projectsOf(data) {
  const value = object(data);
  if (!value) {
    return null;
  }
  const metadata = object(value.metadata) || value;
  return Array.isArray(metadata.projects) ? metadata.projects : null;
}

export function projectNameFor(id, context = {}) {
  const key = text(id);
  if (key.length === 0) {
    return "";
  }
  if (typeof context.projectName === "function") {
    const resolved = text(context.projectName(key));
    if (resolved.length > 0) {
      return resolved;
    }
  }
  const projects = Array.isArray(context.projects) ? context.projects : null;
  if (projects) {
    const found = projects.find((project) => project && project.id === key);
    if (found && text(found.name).length > 0) {
      return text(found.name);
    }
  }
  return key === "inbox" ? "收集箱" : "";
}

function countText(count, unit) {
  return count > 0 ? `${count} ${unit}` : "";
}

/** Compact checklist progress, e.g. "清单项 2/3"; empty when the task has no checklist. */
function checklistProgress(task) {
  if (!task || !Array.isArray(task.checklistItems) || task.checklistItems.length === 0) {
    return "";
  }
  const done = task.checklistItems.filter((item) => item && item.completed === true).length;
  return `清单项 ${done}/${task.checklistItems.length}`;
}

function metadataCounts(data) {
  const value = object(data);
  if (!value) {
    return null;
  }
  const metadata = object(value.metadata) || value;
  return {
    projects: Array.isArray(metadata.projects) ? metadata.projects.length : 0,
    categories: Array.isArray(metadata.categories) ? metadata.categories.length : 0,
    tags: Array.isArray(metadata.tags) ? metadata.tags.length : 0,
    filters: Array.isArray(metadata.filters) ? metadata.filters.length : 0,
  };
}

/** One-line parameter summary; empty when the arguments carry nothing displayable. */
export function summarizeToolInput(name, args, context = {}) {
  const value = object(args) || {};
  switch (name) {
    case "metadata_list": {
      const kind = text(value.kind);
      if (kind === "projects") return "读取清单";
      if (kind === "categories") return "读取分类";
      if (kind === "tags") return "读取标签";
      if (kind === "filters") return "读取筛选器";
      return "读取清单、分类和标签";
    }
    case "task_list": {
      const parts = [];
      const query = text(value.query);
      if (query.length > 0) parts.push(`「${query}」`);
      if (value.status === "open") parts.push("未完成");
      else if (value.status === "completed") parts.push("已完成");
      else if (value.status === "deleted") parts.push("最近删除");
      const from = text(value.from);
      const to = text(value.to);
      if (from.length > 0 && to.length > 0) parts.push(`${from} 至 ${to}`);
      else if (from.length > 0) parts.push(`${from} 起`);
      else if (to.length > 0) parts.push(`截至 ${to}`);
      if (value.completedPreset === "this_week") parts.push("本周完成");
      const completedFrom = text(value.completedFrom);
      const completedTo = text(value.completedTo);
      if (completedFrom.length > 0 && completedTo.length > 0) {
        parts.push(`完成于 ${completedFrom} 至 ${completedTo}`);
      } else if (completedFrom.length > 0) {
        parts.push(`完成于 ${completedFrom} 起`);
      } else if (completedTo.length > 0) {
        parts.push(`完成截至 ${completedTo}`);
      }
      return parts.length > 0 ? `查询${parts.join(" · ")}` : "查询任务与日程";
    }
    case "task_create": {
      const parts = [];
      if (text(value.title).length > 0) parts.push(text(value.title));
      const when = formatSchedule(value.dueDate, value.dueTime);
      if (when.length > 0) parts.push(when);
      const project = projectNameFor(text(value.projectId) || "inbox", context);
      if (project.length > 0) parts.push(project);
      if (Array.isArray(value.checklistItems) && value.checklistItems.length > 0) {
        parts.push(`清单项 ${value.checklistItems.length} 项`);
      }
      return parts.join(" · ");
    }
    case "task_update": {
      const patch = object(value.patch) || {};
      const parts = [];
      if (text(patch.title).length > 0) parts.push(text(patch.title));
      const when = formatSchedule(patch.dueDate, patch.dueTime);
      if (when.length > 0) parts.push(when);
      if (text(patch.projectId).length > 0) {
        const project = projectNameFor(text(patch.projectId), context);
        if (project.length > 0) parts.push(project);
      }
      if (Array.isArray(patch.checklistItems)) {
        parts.push(patch.checklistItems.length > 0 ? `清单项 ${patch.checklistItems.length} 项` : "清空清单项");
      }
      return parts.join(" · ");
    }
    case "task_move": {
      const project = projectNameFor(text(value.projectId), context);
      return project.length > 0 ? `移到「${project}」` : "";
    }
    case "task_batch_reschedule": {
      const count = Array.isArray(value.tasks) ? value.tasks.length : 0;
      const when = formatSchedule(value.dueDate, value.dueTime);
      return [`${count} 个任务`, when].filter(Boolean).join(" · ");
    }
    case "task_batch_move": {
      const count = Array.isArray(value.tasks) ? value.tasks.length : 0;
      const project = projectNameFor(text(value.projectId), context);
      return project.length > 0 ? `${count} 个任务 · 移到「${project}」` : `${count} 个任务`;
    }
    case "project_create":
      return [text(value.name), text(value.color)].filter(Boolean).join(" · ");
    case "project_update": {
      const patch = object(value.patch) || {};
      const parts = [];
      if (text(patch.name).length > 0) parts.push(text(patch.name));
      if (text(patch.color).length > 0) parts.push(text(patch.color));
      if (patch.archived === true) parts.push("归档");
      return parts.join(" · ");
    }
    case "category_create":
      return [text(value.name), text(value.color), text(value.icon)].filter(Boolean).join(" · ");
    case "category_update": {
      const patch = object(value.patch) || {};
      return ["name", "color", "icon"].map((key) => text(patch[key])).filter(Boolean).join(" · ");
    }
    case "tag_create":
      return [text(value.name), projectNameFor(text(value.projectId), context)].filter(Boolean).join(" · ");
    case "tag_update": {
      const patch = object(value.patch) || {};
      return [text(patch.name), text(patch.color)].filter(Boolean).join(" · ");
    }
    case "filter_create": {
      const criteria = object(value.criteria) || {};
      const parts = [text(value.name)];
      if (text(criteria.dateScope).length > 0) parts.push(criteria.dateScope);
      return parts.filter(Boolean).join(" · ");
    }
    case "filter_update": {
      const patch = object(value.patch) || {};
      return [text(patch.name), patch.criteria ? "更新条件" : ""].filter(Boolean).join(" · ");
    }
    default:
      // task_get/complete/delete/restore/purge and metadata deletes carry only ids;
      // the row fills in the object name from the result (or the approval preview) instead.
      return "";
  }
}

/** One-line result summary; empty when the result has nothing displayable. */
export function summarizeToolResult(name, data, isError, context = {}) {
  if (isError) {
    return "执行失败";
  }
  switch (name) {
    case "current_time": {
      const value = object(data);
      if (!value) return "已读取当前时间";
      const datetime = text(value.datetime);
      const weekday = text(value.weekday);
      return datetime.length > 0
        ? `${datetime}${weekday.length > 0 ? `（${weekday}）` : ""}`
        : "已读取当前时间";
    }
    case "metadata_list": {
      const counts = metadataCounts(data);
      if (!counts) return "";
      const parts = [
        countText(counts.projects, "个清单"),
        countText(counts.categories, "个分类"),
        countText(counts.tags, "个标签"),
        countText(counts.filters, "个筛选器"),
      ].filter(Boolean);
      return parts.join("、");
    }
    case "task_list": {
      const value = object(data);
      const tasks = value && Array.isArray(value.tasks) ? value.tasks : [];
      const events = value && Array.isArray(value.externalEvents) ? value.externalEvents : [];
      const external = value && object(value.external);
      // An unavailable/syncing calendar means "unknown", not "no events": never summarize it
      // as an empty result without the caveat, or the model will claim there is nothing today.
      const externalUnavailable = external &&
        external.status !== "ok" && external.status !== "not_included";
      if (tasks.length === 0 && events.length === 0) {
        if (externalUnavailable) {
          return external.status === "syncing"
            ? "没有匹配的任务，外部日历同步中"
            : "没有匹配的任务，外部日历不可用";
        }
        return "没有匹配的任务或外部日程";
      }
      const parts = [];
      if (tasks.length > 0) parts.push(`${tasks.length} 条任务`);
      if (events.length > 0) parts.push(`${events.length} 条外部日程`);
      const truncated = value && (value.truncated === true || value.externalTruncated === true);
      let unavailable = "";
      if (externalUnavailable) {
        unavailable = external.status === "syncing" ? "，外部日历同步中" : "，外部日历不可用";
      }
      return `共 ${parts.join("、")}${truncated ? "，结果已截断" : ""}${unavailable}`;
    }
    case "task_get": {
      const external = externalEventOf(data);
      if (external) {
        return "外部日程 · 只读";
      }
      const task = taskOf(data);
      if (!task) return "";
      const status = task.completed === true ? "已完成" : "未完成";
      const progress = checklistProgress(task);
      return progress.length > 0 ? `${status} · ${progress}` : status;
    }
    case "task_create": {
      const task = taskOf(data);
      if (!task || text(task.title).length === 0) return "任务已创建";
      const progress = checklistProgress(task);
      return `已创建「${text(task.title)}」${progress.length > 0 ? ` · ${progress}` : ""}`;
    }
    case "task_update": {
      const task = taskOf(data);
      if (!task || text(task.title).length === 0) return "修改已保存";
      const progress = checklistProgress(task);
      return `已更新「${text(task.title)}」${progress.length > 0 ? ` · ${progress}` : ""}`;
    }
    case "task_complete": {
      const task = taskOf(data);
      if (task && typeof task.completed === "boolean") {
        const title = text(task.title);
        const suffix = title.length > 0 ? `「${title}」` : "";
        return task.completed ? `已完成${suffix}` : `已恢复${suffix}`;
      }
      return "状态已更新";
    }
    case "task_move": {
      const task = taskOf(data);
      const project = task ? projectNameFor(text(task.projectId), context) : "";
      return project.length > 0 ? `已移到「${project}」` : "已移动任务";
    }
    case "task_delete":
      return "任务已移到最近删除";
    case "task_restore": {
      const task = taskOf(data);
      const title = task ? text(task.title) : "";
      return title.length > 0 ? `已恢复「${title}」` : "已恢复任务";
    }
    case "task_purge":
      return "已彻底删除任务";
    case "task_batch_reschedule":
    case "task_batch_move": {
      const value = object(data) || {};
      const updated = Array.isArray(value.updated) ? value.updated.length : 0;
      const failed = Array.isArray(value.failed) ? value.failed.length : 0;
      return `已更新 ${updated} 个，失败 ${failed} 个`;
    }
    case "project_create": {
      const project = object(object(data)?.project);
      return project ? `已创建清单「${text(project.name)}」` : "清单已创建";
    }
    case "project_update": {
      const project = object(object(data)?.project);
      return project ? `已更新清单「${text(project.name)}」` : "清单已更新";
    }
    case "category_create": {
      const category = object(object(data)?.category);
      return category ? `已创建分类「${text(category.name)}」` : "分类已创建";
    }
    case "category_update": {
      const category = object(object(data)?.category);
      return category ? `已更新分类「${text(category.name)}」` : "分类已更新";
    }
    case "category_delete":
      return "分类已删除";
    case "tag_create": {
      const tag = object(object(data)?.tag);
      return tag ? `已创建标签「${text(tag.name)}」` : "标签已创建";
    }
    case "tag_update": {
      const tag = object(object(data)?.tag);
      return tag ? `已更新标签「${text(tag.name)}」` : "标签已更新";
    }
    case "tag_delete": {
      const value = object(data) || {};
      const count = typeof value.affectedTasks === "number" ? value.affectedTasks : 0;
      return count > 0 ? `已删除标签，更新 ${count} 个任务` : "标签已删除";
    }
    case "filter_create": {
      const filter = object(object(data)?.filter);
      return filter ? `已创建筛选器「${text(filter.name)}」` : "筛选器已创建";
    }
    case "filter_update": {
      const filter = object(object(data)?.filter);
      return filter ? `已更新筛选器「${text(filter.name)}」` : "筛选器已更新";
    }
    case "filter_delete":
      return "筛选器已删除";
    default:
      return "";
  }
}

function approvalLabel(name, args) {
  if (name === "task_complete") {
    return args.completed === false ? "恢复任务" : "完成任务";
  }
  return TOOL_LABELS[name] || "工具操作";
}

function approvalVerb(name, args) {
  if (name === "task_complete") {
    return args.completed === false ? "恢复" : "完成";
  }
  switch (name) {
    case "task_create": return "创建";
    case "task_update": return "修改";
    case "task_move": return "移动";
    case "task_delete": return "删除";
    case "task_restore": return "恢复";
    case "task_purge": return "彻底删除";
    case "task_batch_reschedule": return "批量改期";
    case "task_batch_move": return "批量移动";
    case "project_create": return "创建清单";
    case "project_update": return "修改清单";
    case "category_create": return "创建分类";
    case "category_update": return "修改分类";
    case "category_delete": return "删除分类";
    case "tag_create": return "创建标签";
    case "tag_update": return "修改标签";
    case "tag_delete": return "删除标签";
    case "filter_create": return "创建筛选器";
    case "filter_update": return "修改筛选器";
    case "filter_delete": return "删除筛选器";
    default: return "执行";
  }
}

function listName(items, id) {
  if (!Array.isArray(items)) {
    return "";
  }
  const key = text(id);
  const found = items.find((item) => item && item.id === key);
  return found ? text(found.name) : "";
}

/** Object name for metadata tools, resolved from the patch or the current metadata. */
function metadataObjectName(name, args, patch, context) {
  if (name === "project_create" || name === "category_create" ||
      name === "tag_create" || name === "filter_create") {
    return text(args.name);
  }
  if (name === "project_update") {
    return text(patch.name) || listName(context.projects, args.projectId);
  }
  if (name === "category_update" || name === "category_delete") {
    return text(patch.name) || listName(context.categories, args.categoryId);
  }
  if (name === "tag_update" || name === "tag_delete") {
    return text(patch.name) || listName(context.tags, args.tagId);
  }
  if (name === "filter_update" || name === "filter_delete") {
    return text(patch.name) || listName(context.filters, args.filterId);
  }
  return "";
}

function projectIdForApproval(name, args, task, patch) {
  if (name === "task_create") {
    return text(args.projectId) || "inbox";
  }
  if (name === "task_move") {
    return text(args.projectId);
  }
  if (name === "task_update" && Object.prototype.hasOwnProperty.call(patch, "projectId")) {
    return text(patch.projectId);
  }
  return task ? text(task.projectId) : "";
}

function effectiveSchedule(name, args, task, patch) {
  const source = name === "task_create" ? args : patch;
  const hasDate = Object.prototype.hasOwnProperty.call(source, "dueDate");
  const hasTime = Object.prototype.hasOwnProperty.call(source, "dueTime");
  return {
    date: hasDate ? text(source.dueDate) : text(task && task.dueDate),
    time: hasTime ? text(source.dueTime) : text(task && task.dueTime),
    dateChanged: hasDate,
    timeChanged: hasTime,
  };
}

function updateSummary(patch, task, context, schedule) {
  const parts = [];
  if (schedule.dateChanged || schedule.timeChanged) {
    const when = formatSchedule(
      schedule.dateChanged ? schedule.date : (task && task.dueDate),
      schedule.timeChanged ? schedule.time : (task && task.dueTime),
    );
    parts.push(when.length > 0 ? `把截止时间改到 ${when}` : "清除截止时间");
  }
  if (Object.prototype.hasOwnProperty.call(patch, "title")) {
    const title = text(patch.title);
    parts.push(title.length > 0 ? `把标题改为「${title}」` : "清除标题");
  }
  if (Object.prototype.hasOwnProperty.call(patch, "projectId")) {
    const project = projectNameFor(text(patch.projectId), context);
    parts.push(project.length > 0 ? `移到「${project}」` : "移动清单");
  }
  if (parts.length > 0) {
    return parts.join("；");
  }
  const labels = Object.keys(patch).map((key) => PATCH_LABELS[key]).filter(Boolean);
  return labels.length > 0 ? `修改${labels.join("、")}` : "保存任务修改";
}

function pushField(fields, label, value) {
  const textValue = text(value);
  if (textValue.length > 0) {
    fields.push({ label, value: textValue });
  }
}

/**
 * Approval preview from arguments plus whatever read-only lookups succeeded.
 * Never includes operationId or taskId in the visible parts. The returned
 * `details.arguments` keeps the raw call (including ids/version) for the collapsed
 * "details" section only; `title`, `fields` and `summary` are what the sheet shows.
 */
export function buildApprovalPreview(name, args, context = {}) {
  const value = object(args) || {};
  const task = object(context.task);
  const patch = object(value.patch) || {};
  const label = approvalLabel(name, value);
  const metadataName = metadataObjectName(name, value, patch, context);
  const isMetadataTool = ["project_create", "project_update",
    "category_create", "category_update", "category_delete",
    "tag_create", "tag_update", "tag_delete",
    "filter_create", "filter_update", "filter_delete"].includes(name);
  const titleName = metadataName || text(task && task.title) || text(patch.title) || text(value.title);
  const verb = approvalVerb(name, value);
  const title = titleName.length > 0 ? `${verb}「${titleName}」` : label;

  const projectId = projectIdForApproval(name, value, task, patch);
  const project = projectNameFor(projectId, context);
  const schedule = effectiveSchedule(name, value, task, patch);
  const fields = [];
  if (isMetadataTool) {
    pushField(fields, "名称", titleName);
    pushField(fields, "颜色", text(value.color) || text(patch.color));
    pushField(fields, "图标", text(value.icon) || text(patch.icon));
    if (patch.archived === true) {
      pushField(fields, "状态", "归档");
    }
  } else {
    pushField(fields, "任务", titleName);
    pushField(fields, "清单", project);
    pushField(fields, "日期", schedule.date);
    pushField(fields, "时间", schedule.time);
  }

  if (name === "task_create") {
    pushField(fields, "截止日期", value.deadlineDate);
    pushField(fields, "结束", formatSchedule(value.endDate, value.endTime));
    if (value.allDay === true) {
      pushField(fields, "全天", "是");
    }
    pushField(fields, "时区", text(value.timezone));
    pushField(fields, "优先级", PRIORITY_LABELS[text(value.priority)] || "");
    pushField(fields, "标签", Array.isArray(value.tagNames) ? value.tagNames.join("、") : "");
    if (Array.isArray(value.checklistItems) && value.checklistItems.length > 0) {
      pushField(fields, "清单项", `${value.checklistItems.length} 项`);
    }
    pushField(fields, "看板", text(value.kanbanStatus));
    if (text(value.note).length > 0) {
      pushField(fields, "备注", text(value.note).slice(0, 80));
    }
  } else if (name === "task_update") {
    pushField(fields, "截止日期", patch.deadlineDate);
    pushField(fields, "结束", formatSchedule(patch.endDate, patch.endTime));
    if (Object.prototype.hasOwnProperty.call(patch, "allDay")) {
      pushField(fields, "全天", patch.allDay === true ? "是" : "否");
    }
    if (Object.prototype.hasOwnProperty.call(patch, "timezone")) {
      pushField(fields, "时区", text(patch.timezone) || "设备时区");
    }
    if (Object.prototype.hasOwnProperty.call(patch, "priority")) {
      pushField(fields, "优先级", PRIORITY_LABELS[text(patch.priority)] || "");
    }
    if (Object.prototype.hasOwnProperty.call(patch, "tagNames") && Array.isArray(patch.tagNames)) {
      pushField(fields, "标签", patch.tagNames.join("、"));
    }
    if (Object.prototype.hasOwnProperty.call(patch, "checklistItems")) {
      const count = Array.isArray(patch.checklistItems) ? patch.checklistItems.length : 0;
      pushField(fields, "清单项", count > 0 ? `${count} 项` : "清空");
    }
    if (Object.prototype.hasOwnProperty.call(patch, "kanbanStatus")) {
      pushField(fields, "看板", text(patch.kanbanStatus) || "清除");
    }
    if (Object.prototype.hasOwnProperty.call(patch, "note")) {
      pushField(fields, "备注", text(patch.note).slice(0, 80));
    }
  } else if (name === "task_complete") {
    pushField(fields, "状态", value.completed === false ? "恢复为未完成" : "标记为已完成");
  } else if (name === "task_delete") {
    pushField(fields, "结果", "移入最近删除");
  } else if (name === "task_restore") {
    pushField(fields, "状态", "从最近删除恢复");
  } else if (name === "task_purge") {
    pushField(fields, "结果", "彻底删除且不可恢复");
  } else if (name === "task_batch_reschedule") {
    pushField(fields, "任务数", String(Array.isArray(value.tasks) ? value.tasks.length : 0));
    pushField(fields, "日期", schedule.date);
    pushField(fields, "时间", schedule.time);
  } else if (name === "task_batch_move") {
    pushField(fields, "任务数", String(Array.isArray(value.tasks) ? value.tasks.length : 0));
    pushField(fields, "清单", project);
  }

  let warning = "";
  if (name === "task_delete") {
    warning = "任务会移到最近删除，可在历史记录中恢复。";
  } else if (name === "task_restore") {
    warning = "恢复后会回到原清单；原清单不可用时进入收集箱。";
  } else if (name === "task_purge") {
    warning = "彻底删除后无法恢复。";
  } else if (name === "task_batch_reschedule") {
    warning = "只修改版本未变化的任务，其余任务会跳过并在结果中列出。";
  } else if (name === "task_batch_move") {
    warning = "只移动版本未变化的任务，其余任务会跳过并在结果中列出。";
  } else if (name === "project_update" && patch.archived === true) {
    warning = "归档后清单会从侧栏隐藏，任务仍保留。";
  } else if (name === "category_delete") {
    warning = "分类仍有任务使用时会被拒绝，请先改用其他分类。";
  } else if (name === "tag_delete") {
    warning = "任务上的该标签会被移除。";
  } else if (name === "filter_delete") {
    warning = "删除后不再出现在筛选器列表。";
  } else if (name === "task_move" || (name === "task_update" &&
      Object.prototype.hasOwnProperty.call(patch, "projectId"))) {
    warning = "任务会从当前清单移到目标清单。";
  }

  let summary = "";
  if (name === "task_create") {
    const when = formatSchedule(schedule.date, schedule.time);
    const parts = [];
    if (when.length > 0) parts.push(when);
    if (project.length > 0) parts.push(`清单「${project}」`);
    summary = parts.length > 0 ? `创建到 ${parts.join("，")}` : "创建新任务";
  } else if (name === "task_update") {
    summary = updateSummary(patch, task, context, schedule);
  } else if (name === "task_complete") {
    summary = value.completed === false ? "恢复为未完成" : "标记为已完成";
  } else if (name === "task_move") {
    summary = project.length > 0 ? `移动到「${project}」` : "移动到其他清单";
  } else if (name === "task_delete") {
    summary = "移入最近删除";
  } else if (name === "task_restore") {
    summary = "从最近删除恢复";
  } else if (name === "task_purge") {
    summary = "彻底删除，不可恢复";
  } else if (name === "task_batch_reschedule") {
    const count = Array.isArray(value.tasks) ? value.tasks.length : 0;
    summary = `把 ${count} 个任务改到 ${formatSchedule(schedule.date, schedule.time)}`;
  } else if (name === "task_batch_move") {
    const count = Array.isArray(value.tasks) ? value.tasks.length : 0;
    summary = project.length > 0 ? `把 ${count} 个任务移到「${project}」` : `移动 ${count} 个任务`;
  } else if (isMetadataTool) {
    summary = titleName.length > 0 ? `${verb}「${titleName}」` : verb;
  }

  const inputParts = [];
  if (titleName.length > 0) inputParts.push(titleName);
  const inputWhen = formatSchedule(schedule.date, schedule.time);
  if (inputWhen.length > 0) inputParts.push(inputWhen);
  if (project.length > 0) inputParts.push(project);
  const checklistInput = Array.isArray(value.checklistItems)
    ? value.checklistItems
    : (Array.isArray(patch.checklistItems) ? patch.checklistItems : null);
  if (checklistInput !== null) {
    inputParts.push(checklistInput.length > 0 ? `清单项 ${checklistInput.length} 项` : "清空清单项");
  }
  const inputSummary = (name === "task_batch_reschedule" || name === "task_batch_move" || isMetadataTool)
    ? summarizeToolInput(name, value, context)
    : (inputParts.length > 0 ? inputParts.join(" · ") : summarizeToolInput(name, value, context));

  return {
    label,
    title,
    summary,
    fields,
    warning,
    details: { arguments: value },
    inputSummary,
    projectName: project,
  };
}

async function safeRead(readTool, name, args) {
  if (typeof readTool !== "function") {
    return null;
  }
  try {
    const data = await readTool(name, args);
    return object(data);
  } catch (_) {
    return null;
  }
}

function metadataList(data, key) {
  const value = object(data);
  if (!value) {
    return null;
  }
  const metadata = object(value.metadata) || value;
  return Array.isArray(metadata[key]) ? metadata[key] : null;
}

/**
 * Enrich a write-tool approval with read-only lookups. Any failure falls back to
 * the arguments-only preview and never blocks the approval event.
 */
export async function previewApproval(name, args, readTool) {
  const value = object(args) || {};
  const patch = object(value.patch) || {};
  // The host resolves the live proposal and builds the approval itself.
  if (name === "matrix_rules_update" || name === "matrix_rules_restore") {
    return {label:toolLabel(name), title:toolLabel(name), summary:"在本机核对矩阵规则", fields:[], details:{}};
  }
  let task = null;
  const taskId = text(value.taskId);
  if (taskId.length > 0) {
    const data = await safeRead(readTool, "task_get", { taskId, includeDeleted: true });
    task = data ? taskOf(data) : null;
  }
  const metadata = await safeRead(readTool, "metadata_list", {});
  const projects = metadata ? metadataList(metadata, "projects") : null;
  return buildApprovalPreview(name, value, {
    task,
    projects,
    categories: metadata ? metadataList(metadata, "categories") : null,
    tags: metadata ? metadataList(metadata, "tags") : null,
    filters: metadata ? metadataList(metadata, "filters") : null,
  });
}

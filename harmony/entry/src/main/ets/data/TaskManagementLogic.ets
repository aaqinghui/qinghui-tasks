// Metadata management helpers: name normalization/duplicate checks, usage counts, tag removal from
// tasks (including recurrence-instance overrides) and grouping for the management UI. Shared rules
// with the closest Android surfaces, WorkspaceManagementScreen.kt and TaskFilterUi.kt: deletes are
// blocked while a category/tag is in use, and tag
// removal must also clean config.instances so a series does not keep a deleted tag.
import { Task, TaskCategory, TaskProject, TaskTag } from './TaskModels';
import { cloneTask } from './TaskLogic';

export class ManagementSection {
  static readonly lists: string = 'lists';
  static readonly filters: string = 'filters';
  static readonly categories: string = 'categories';
  static readonly tags: string = 'tags';

  static values(): string[] {
    return [
      ManagementSection.lists,
      ManagementSection.filters,
      ManagementSection.categories,
      ManagementSection.tags
    ];
  }

  static label(value: string): string {
    if (value === ManagementSection.filters) {
      return '筛选器';
    }
    if (value === ManagementSection.categories) {
      return '分类';
    }
    if (value === ManagementSection.tags) {
      return '标签';
    }
    return '清单';
  }
}

export class CategoryIconOption {
  symbol: string;
  label: string;

  constructor(symbol: string, label: string) {
    this.symbol = symbol;
    this.label = label;
  }
}

export class CategoryIconGroup {
  title: string;
  options: CategoryIconOption[];

  constructor(title: string, options: CategoryIconOption[]) {
    this.title = title;
    this.options = options;
  }
}

export const CATEGORY_COLORS: string[] = ['#E26D68', '#E3A645', '#5479D4', '#61B69E', '#8A6FD1', '#27AE60'];

export const CATEGORY_ICON_GROUPS: CategoryIconGroup[] = [
  new CategoryIconGroup('工作', [
    new CategoryIconOption('💼', '公文包'),
    new CategoryIconOption('🎯', '目标'),
    new CategoryIconOption('📊', '数据'),
    new CategoryIconOption('📈', '增长'),
    new CategoryIconOption('🧑‍💻', '开发'),
    new CategoryIconOption('🖥️', '电脑'),
    new CategoryIconOption('📅', '日历'),
    new CategoryIconOption('📌', '图钉'),
    new CategoryIconOption('🛠️', '工具'),
    new CategoryIconOption('🏢', '公司')
  ]),
  new CategoryIconGroup('学习', [
    new CategoryIconOption('📚', '书籍'),
    new CategoryIconOption('📖', '阅读'),
    new CategoryIconOption('✏️', '铅笔'),
    new CategoryIconOption('📝', '笔记'),
    new CategoryIconOption('🎓', '毕业'),
    new CategoryIconOption('🧠', '思考'),
    new CategoryIconOption('💡', '灵感'),
    new CategoryIconOption('🔬', '研究'),
    new CategoryIconOption('🧪', '实验'),
    new CategoryIconOption('🧮', '计算')
  ]),
  new CategoryIconGroup('生活', [
    new CategoryIconOption('☘️', '幸运草'),
    new CategoryIconOption('🏠', '家'),
    new CategoryIconOption('🛒', '购物'),
    new CategoryIconOption('🍳', '烹饪'),
    new CategoryIconOption('☕', '咖啡'),
    new CategoryIconOption('🧺', '家务'),
    new CategoryIconOption('🚗', '出行'),
    new CategoryIconOption('✈️', '旅行'),
    new CategoryIconOption('🎵', '音乐'),
    new CategoryIconOption('🎬', '电影'),
    new CategoryIconOption('📷', '摄影'),
    new CategoryIconOption('🎁', '礼物')
  ]),
  new CategoryIconGroup('健康', [
    new CategoryIconOption('🏃', '跑步'),
    new CategoryIconOption('🏋️', '健身'),
    new CategoryIconOption('🧘', '冥想'),
    new CategoryIconOption('🥗', '饮食'),
    new CategoryIconOption('💊', '用药'),
    new CategoryIconOption('😴', '睡眠'),
    new CategoryIconOption('🩺', '健康'),
    new CategoryIconOption('⚽', '运动'),
    new CategoryIconOption('🚴', '骑行'),
    new CategoryIconOption('🥾', '徒步')
  ]),
  new CategoryIconGroup('财务', [
    new CategoryIconOption('💰', '储蓄'),
    new CategoryIconOption('💳', '支付'),
    new CategoryIconOption('🧾', '账单'),
    new CategoryIconOption('🏦', '银行'),
    new CategoryIconOption('🪙', '硬币')
  ]),
  new CategoryIconGroup('其他', [
    new CategoryIconOption('⭐', '星标'),
    new CategoryIconOption('❤️', '喜欢'),
    new CategoryIconOption('🔥', '重要'),
    new CategoryIconOption('✅', '完成'),
    new CategoryIconOption('⏰', '时间'),
    new CategoryIconOption('🧩', '拼图'),
    new CategoryIconOption('🐾', '宠物'),
    new CategoryIconOption('🌱', '成长'),
    new CategoryIconOption('🏷️', '标签')
  ])
];

interface RepeatTagInstance {
  tagIds?: string[];
}

interface RepeatTagConfig {
  instances?: Record<string, RepeatTagInstance>;
}

export class TagRemovalResult {
  task: Task;
  changed: boolean;

  constructor(task: Task, changed: boolean) {
    this.task = task;
    this.changed = changed;
  }
}

export class ProjectTagGroup {
  project: TaskProject;
  tags: TaskTag[];

  constructor(project: TaskProject, tags: TaskTag[]) {
    this.project = project;
    this.tags = tags;
  }
}

export function normalizeMetadataName(value: string): string {
  return value.trim().replace(/\s+/g, ' ');
}

export function hasDuplicateName(
  names: string[],
  candidate: string,
  ignoredId: string = '',
  ids: string[] = []
): boolean {
  const normalized = normalizeMetadataName(candidate).toLocaleLowerCase();
  for (let index = 0; index < names.length; index += 1) {
    if (ids.length > index && ids[index] === ignoredId) {
      continue;
    }
    if (normalizeMetadataName(names[index]).toLocaleLowerCase() === normalized) {
      return true;
    }
  }
  return false;
}

export function categoryUsageCount(tasks: Task[], categoryId: string): number {
  return tasks.filter((task: Task) =>
    !task.deleted && task.categoryId === categoryId).length;
}

export function taskReferencesTag(task: Task, tagId: string): boolean {
  if (task.tagIds.indexOf(tagId) >= 0) {
    return true;
  }
  // Recurrence overrides can hold tag ids independently of the series, so usage and removal must
  // scan config.instances too.
  if (task.repeatJson.trim().length === 0) {
    return false;
  }
  try {
    const config = JSON.parse(task.repeatJson) as RepeatTagConfig;
    const instances = config.instances;
    if (instances === undefined) {
      return false;
    }
    return Object.keys(instances).some((key: string) => {
      const state = instances[key];
      return Array.isArray(state.tagIds) && state.tagIds.indexOf(tagId) >= 0;
    });
  } catch (error) {
    return false;
  }
}

export function tagUsageCount(tasks: Task[], tagId: string): number {
  return tasks.filter((task: Task) =>
    !task.deleted && taskReferencesTag(task, tagId)).length;
}

export function withoutTagId(values: string[], tagId: string): string[] {
  return values.filter((value: string, index: number, source: string[]) =>
    value !== tagId && source.indexOf(value) === index);
}

export function removeTagFromTask(
  task: Task,
  tagId: string,
  now: number = Date.now()
): TagRemovalResult {
  if (!taskReferencesTag(task, tagId)) {
    return new TagRemovalResult(task, false);
  }
  const updated = cloneTask(task);
  updated.tagIds = withoutTagId(task.tagIds, tagId);
  if (task.repeatJson.trim().length > 0) {
    try {
      const config = JSON.parse(task.repeatJson) as RepeatTagConfig;
      const instances = config.instances;
      if (instances !== undefined) {
        Object.keys(instances).forEach((key: string) => {
          const state = instances[key];
          if (Array.isArray(state.tagIds)) {
            state.tagIds = withoutTagId(state.tagIds, tagId);
          }
        });
        updated.repeatJson = JSON.stringify(config);
      }
    } catch (error) {
      // A malformed repeat config must not block tag deletion; leave that series JSON untouched.
      updated.repeatJson = task.repeatJson;
    }
  }
  updated.version = task.version + 1;
  updated.updatedAt = now;
  updated.dirty = true;
  return new TagRemovalResult(updated, true);
}

export function groupTagsByProject(
  projects: TaskProject[],
  tags: TaskTag[]
): ProjectTagGroup[] {
  // Inbox first, then active lists by name, archived lists last (mirrors the Android manager).
  return projects.slice()
    .sort((left: TaskProject, right: TaskProject): number => {
      if (left.id === 'inbox') {
        return -1;
      }
      if (right.id === 'inbox') {
        return 1;
      }
      if (left.archived !== right.archived) {
        return left.archived ? 1 : -1;
      }
      return left.name.localeCompare(right.name);
    })
    .map((project: TaskProject) => new ProjectTagGroup(
      project,
      tags
        .filter((tag: TaskTag) => tag.projectId === project.id)
        .sort((left: TaskTag, right: TaskTag): number =>
          left.name.localeCompare(right.name))
    ));
}

export function defaultCategoryIcon(): string {
  return CATEGORY_ICON_GROUPS[2].options[0].symbol;
}

export function validCategoryColor(color: string): string {
  return /^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(color) ? color : '#27AE60';
}

export function nextMetadataId(prefix: string, now: number = Date.now()): string {
  // IDs only need local uniqueness; the server treats them as opaque and syncs them verbatim.
  return `${prefix}_${now}_${Math.floor(Math.random() * 1000000)}`;
}

export function projectCanRename(project: TaskProject): boolean {
  return project.id !== 'inbox';
}

export function projectCanArchive(project: TaskProject): boolean {
  return project.id !== 'inbox';
}

export function categorySummary(category: TaskCategory, usage: number): string {
  return usage > 0 ? `${category.name} · ${usage} 个任务正在使用` : category.name;
}

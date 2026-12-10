// Preferences wrapper for qinghui_settings (UI state only, not task metadata). Themes, view modes,
// filters selection and per-workspace drawer/task-home keys live here; task metadata's source of
// truth stays in TaskRepository. Key names and migration fallbacks must stay compatible with
// Android AppPreferences.kt, and account clears call clearTaskScopedState so no old-workspace
// selection survives.
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { CompletedTasksMode, TaskPriority } from './TaskModels';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { TaskSortMode } from './TaskOrderLogic';
import {
  decodeTaskFilterState,
  encodeTaskFilterState,
  TaskFilterCriteria,
  TaskFilterState
} from './TaskFilterLogic';

const PREFERENCES_NAME: string = 'qinghui_settings';
const THEME_MODE_KEY: string = 'theme_mode';
const CALENDAR_VIEW_KEY: string = 'calendar_view';
const CALENDAR_SELECTED_DATE_KEY: string = 'calendar_selected_date';
const CALENDAR_CATEGORY_KEY: string = 'calendar_category';
const CALENDAR_PROJECT_KEY: string = 'calendar_project';
const CALENDAR_TAG_KEY: string = 'calendar_tag';
const MATRIX_CATEGORIES_KEY: string = 'matrix_categories';
const MATRIX_PROJECT_KEY: string = 'matrix_project';
const MATRIX_TAG_KEY: string = 'matrix_tag';
const MATRIX_PRIORITY_KEY: string = 'matrix_priority';
const CALENDAR_MONTH_STYLE_KEY: string = 'calendar_month_style';
const CALENDAR_WEEK_GRID_KEY: string = 'calendar_week_grid';
const CALENDAR_SHOW_LUNAR_KEY: string = 'calendar_show_lunar';
const CALENDAR_SHOW_HOLIDAYS_KEY: string = 'calendar_show_holidays';
const CALENDAR_SHOW_OBSERVANCES_KEY: string = 'calendar_show_observances';
const COMPLETED_TASKS_MODE_KEY: string = 'completed_tasks_mode';
const TRASH_RETENTION_DAYS_KEY: string = 'trash_retention_days';
const TASK_FILTER_STATE_KEY: string = 'task_filter_state';
const THEME_PALETTE_KEY: string = 'theme_palette';
const APP_TEXT_SIZE_KEY: string = 'app_text_size';
const DYNAMIC_COLOR_KEY: string = 'dynamic_color';
const CALENDAR_MAX_TASKS_KEY: string = 'calendar_max_tasks';
const CALENDAR_TITLE_CHARS_KEY: string = 'calendar_title_chars';
const MAIN_SECTIONS_KEY: string = 'main_sections';

export class ThemeMode {
  static readonly system: string = 'system';
  static readonly light: string = 'light';
  static readonly dark: string = 'dark';
}

export class ThemePalette {
  static readonly qinghui: string = 'qinghui';
  static readonly ocean: string = 'ocean';
  static readonly amber: string = 'amber';
  static readonly rose: string = 'rose';

  static values(): string[] {
    return [ThemePalette.qinghui, ThemePalette.ocean, ThemePalette.amber, ThemePalette.rose];
  }

  static isValid(value: string): boolean {
    return ThemePalette.values().indexOf(value) >= 0;
  }
}

export class AppTextSize {
  static readonly compact: string = 'compact';
  static readonly standard: string = 'standard';
  static readonly large: string = 'large';

  static values(): string[] {
    return [AppTextSize.compact, AppTextSize.standard, AppTextSize.large];
  }

  static isValid(value: string): boolean {
    return AppTextSize.values().indexOf(value) >= 0;
  }

  static scale(value: string): number {
    const index = AppTextSize.values().indexOf(value);
    return index >= 0 ? QhControlPolicy.fontScaleMultipliers[index] : 1;
  }
}

export class MainSection {
  static readonly tasks: string = 'tasks';
  static readonly profile: string = 'profile';
  static readonly matrix: string = 'matrix';
  static readonly calendar: string = 'calendar';
  static readonly assistant: string = 'assistant';

  static defaults(): string[] {
    return [MainSection.tasks, MainSection.matrix, MainSection.calendar, MainSection.profile, MainSection.assistant];
  }

  static isValid(value: string): boolean {
    return MainSection.defaults().indexOf(value) >= 0;
  }

  static label(value: string): string {
    if (value === MainSection.profile) { return '我的'; }
    if (value === MainSection.matrix) {
      return '矩阵';
    }
    if (value === MainSection.calendar) {
      return '日历';
    }
    if (value === MainSection.assistant) {
      return '助手';
    }
    return '任务';
  }
}

interface TaskSortSettingsData {
  mode: string;
  manualProjects: string[];
}

export class TaskSortSettings {
  readonly mode: string;
  readonly manualProjects: string[];
  readonly needsMigration: boolean;

  constructor(mode: string = TaskSortMode.date, manualProjects: string[] = [], needsMigration: boolean = false) {
    this.mode = mode;
    this.manualProjects = manualProjects;
    this.needsMigration = needsMigration;
  }

  private static validGlobal(mode: string): boolean {
    return mode !== TaskSortMode.manual && TaskSortMode.values().includes(mode);
  }

  static decode(raw: string): TaskSortSettings {
    const data = JSON.parse(raw) as TaskSortSettingsData;
    if (!data || !TaskSortSettings.validGlobal(data.mode) || !Array.isArray(data.manualProjects) ||
      !data.manualProjects.every((project: string) => typeof project === 'string' && project.length > 0)) {
      throw new Error('Invalid task sort settings');
    }
    return new TaskSortSettings(data.mode, data.manualProjects);
  }

  static migrate(legacy: Map<string, string>, preferredProject: string): TaskSortSettings {
    // Pre-v12 installs stored one task_sort_[workspace, project] key per project; fold that legacy
    // layout into one scoped JSON document on first read and report needsMigration so the caller
    // persists it, which also stops the legacy scan.
    const preferred = legacy.get(preferredProject) ?? '';
    const inbox = legacy.get('inbox') ?? '';
    const mode = TaskSortSettings.validGlobal(preferred) ? preferred :
      (TaskSortSettings.validGlobal(inbox) ? inbox : TaskSortMode.date);
    const manualProjects: string[] = [];
    legacy.forEach((value: string, id: string) => {
      if (value === TaskSortMode.manual && id.length > 0) { manualProjects.push(id); }
    });
    return new TaskSortSettings(mode, manualProjects, true);
  }

  effective(project: string): string {
    return this.manualProjects.includes(project) ? TaskSortMode.manual : this.mode;
  }

  withSelection(project: string, mode: string): TaskSortSettings {
    const manualProjects = this.manualProjects.filter((id: string) => id !== project);
    if (mode === TaskSortMode.manual) {
      manualProjects.push(project);
      return new TaskSortSettings(this.mode, manualProjects);
    }
    return new TaskSortSettings(mode, manualProjects);
  }

  encode(): string {
    const data: TaskSortSettingsData = { mode: this.mode, manualProjects: this.manualProjects };
    return JSON.stringify(data);
  }
}

export class AppPreferences {
  private static instance: AppPreferences | undefined = undefined;
  private store: preferences.Preferences | undefined = undefined;

  static shared(): AppPreferences {
    if (AppPreferences.instance === undefined) {
      AppPreferences.instance = new AppPreferences();
    }
    return AppPreferences.instance;
  }

  async initialize(context: common.Context): Promise<void> {
    if (this.store !== undefined) {
      return;
    }
    this.store = await preferences.getPreferences(context, PREFERENCES_NAME);
  }

  async getThemeMode(): Promise<string> {
    if (this.store === undefined) {
      return ThemeMode.system;
    }
    const value = await this.store.get(THEME_MODE_KEY, ThemeMode.system);
    return typeof value === 'string' ? value : ThemeMode.system;
  }

  async setThemeMode(value: string): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(THEME_MODE_KEY, value);
    await this.store.flush();
  }

  private async getString(key: string, fallback: string): Promise<string> {
    if (this.store === undefined) {
      return fallback;
    }
    const value = await this.store.get(key, fallback);
    return typeof value === 'string' ? value : fallback;
  }

  private async setString(key: string, value: string): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(key, value);
    await this.store.flush();
  }

  async getCalendarView(): Promise<string> {
    return this.getString(CALENDAR_VIEW_KEY, 'month');
  }

  async setCalendarView(value: string): Promise<void> {
    await this.setString(CALENDAR_VIEW_KEY, value);
  }

  async getCalendarSelectedDate(): Promise<string> {
    return this.getString(CALENDAR_SELECTED_DATE_KEY, '');
  }

  async setCalendarSelectedDate(value: string): Promise<void> {
    await this.setString(CALENDAR_SELECTED_DATE_KEY, value);
  }

  async getCalendarCategories(): Promise<string[]> {
    const raw = await this.getString('calendar_categories', '');
    if (raw) {
      try {
        const ids = JSON.parse(raw) as string[];
        if (Array.isArray(ids)) {
          return ids.filter((id: string) => typeof id === 'string' && id.length > 0 && id !== 'all');
        }
      } catch (_) { /* Fall back to the last selected category from older installs. */ }
    }
    const old = await this.getString(CALENDAR_CATEGORY_KEY, 'all');
    return old && old !== 'all' ? [old] : [];
  }

  async setCalendarCategories(ids: string[]): Promise<void> {
    await this.setString('calendar_categories', JSON.stringify(ids));
  }

  async getCalendarProject(): Promise<string> {
    return this.getString(CALENDAR_PROJECT_KEY, 'all');
  }

  async setCalendarProject(value: string): Promise<void> {
    await this.setString(CALENDAR_PROJECT_KEY, value);
  }

  async getCalendarTag(): Promise<string> {
    return this.getString(CALENDAR_TAG_KEY, 'all');
  }

  async setCalendarTag(value: string): Promise<void> {
    await this.setString(CALENDAR_TAG_KEY, value);
  }

  async getMatrixCategories(): Promise<string[]> {
    const raw = await this.getString(MATRIX_CATEGORIES_KEY, '');
    return raw.split(',').filter((value: string) => value.length > 0);
  }

  async setMatrixCategories(value: string[]): Promise<void> {
    await this.setString(MATRIX_CATEGORIES_KEY, value.join(','));
  }

  async getMatrixProject(): Promise<string> {
    return this.getString(MATRIX_PROJECT_KEY, 'all');
  }

  async setMatrixProject(value: string): Promise<void> {
    await this.setString(MATRIX_PROJECT_KEY, value);
  }

  async getMatrixTag(): Promise<string> {
    return this.getString(MATRIX_TAG_KEY, 'all');
  }

  async setMatrixTag(value: string): Promise<void> {
    await this.setString(MATRIX_TAG_KEY, value);
  }

  async getMatrixPriority(): Promise<string> {
    const value = await this.getString(MATRIX_PRIORITY_KEY, 'all');
    return [TaskPriority.none, TaskPriority.low, TaskPriority.medium, TaskPriority.high].includes(value) ? value : 'all';
  }

  async setMatrixPriority(value: string): Promise<void> {
    await this.setString(MATRIX_PRIORITY_KEY, value);
  }

  async getCalendarMonthStyle(): Promise<string> {
    return this.getString(CALENDAR_MONTH_STYLE_KEY, 'schedule');
  }

  async setCalendarMonthStyle(value: string): Promise<void> {
    await this.setString(CALENDAR_MONTH_STYLE_KEY, value);
  }

  async getCalendarWeekGrid(): Promise<boolean> {
    if (this.store === undefined) {
      return true;
    }
    const value = await this.store.get(CALENDAR_WEEK_GRID_KEY, true);
    return typeof value === 'boolean' ? value : true;
  }

  async setCalendarWeekGrid(value: boolean): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(CALENDAR_WEEK_GRID_KEY, value);
    await this.store.flush();
  }

  async getCalendarShowLunar(): Promise<boolean> {
    if (this.store === undefined) {
      return false;
    }
    const value = await this.store.get(CALENDAR_SHOW_LUNAR_KEY, false);
    return value === true;
  }

  async setCalendarShowLunar(value: boolean): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(CALENDAR_SHOW_LUNAR_KEY, value);
    await this.store.flush();
  }

  async getCalendarShowHolidays(): Promise<boolean> {
    if (this.store === undefined) {
      return false;
    }
    const value = await this.store.get(CALENDAR_SHOW_HOLIDAYS_KEY, false);
    return value === true;
  }

  async setCalendarShowHolidays(value: boolean): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(CALENDAR_SHOW_HOLIDAYS_KEY, value);
    await this.store.flush();
  }

  async getCalendarShowObservances(): Promise<boolean> {
    if (this.store === undefined) {
      return false;
    }
    const value = await this.store.get(CALENDAR_SHOW_OBSERVANCES_KEY, false);
    return value === true;
  }

  async setCalendarShowObservances(value: boolean): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(CALENDAR_SHOW_OBSERVANCES_KEY, value);
    await this.store.flush();
  }

  async getCompletedTasksMode(): Promise<string> {
    const value = await this.getString(
      COMPLETED_TASKS_MODE_KEY,
      CompletedTasksMode.collapse
    );
    return CompletedTasksMode.isValid(value) ? value : CompletedTasksMode.collapse;
  }

  async setCompletedTasksMode(value: string): Promise<void> {
    await this.setString(
      COMPLETED_TASKS_MODE_KEY,
      CompletedTasksMode.isValid(value) ? value : CompletedTasksMode.collapse
    );
  }

  async getTrashRetentionDays(): Promise<number> {
    if (this.store === undefined) {
      return QhInteractionRules.trashRetentionDefaultDays;
    }
    const value = await this.store.get(TRASH_RETENTION_DAYS_KEY, QhInteractionRules.trashRetentionDefaultDays);
    return typeof value === 'number' && QhInteractionRules.trashRetentionDays.indexOf(value) >= 0
      ? value : QhInteractionRules.trashRetentionDefaultDays;
  }

  async setTrashRetentionDays(value: number): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    const normalized = QhInteractionRules.trashRetentionDays.indexOf(value) >= 0
      ? value : QhInteractionRules.trashRetentionDefaultDays;
    await this.store.put(TRASH_RETENTION_DAYS_KEY, normalized);
    await this.store.flush();
  }

  async getThemePalette(): Promise<string> {
    const value = await this.getString(THEME_PALETTE_KEY, ThemePalette.qinghui);
    return ThemePalette.isValid(value) ? value : ThemePalette.qinghui;
  }

  async setThemePalette(value: string): Promise<void> {
    await this.setString(
      THEME_PALETTE_KEY,
      ThemePalette.isValid(value) ? value : ThemePalette.qinghui
    );
  }

  async getAppTextSize(): Promise<string> {
    const value = await this.getString(APP_TEXT_SIZE_KEY, AppTextSize.standard);
    return AppTextSize.isValid(value) ? value : AppTextSize.standard;
  }

  async setAppTextSize(value: string): Promise<void> {
    await this.setString(
      APP_TEXT_SIZE_KEY,
      AppTextSize.isValid(value) ? value : AppTextSize.standard
    );
  }

  async getDynamicColor(): Promise<boolean> {
    if (this.store === undefined) {
      return false;
    }
    const value = await this.store.get(DYNAMIC_COLOR_KEY, false);
    return value === true;
  }

  async setDynamicColor(value: boolean): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(DYNAMIC_COLOR_KEY, value);
    await this.store.flush();
  }

  async getCalendarMaxTasks(): Promise<number> {
    if (this.store === undefined) {
      return QhInteractionRules.calendarTaskLimitDefault;
    }
    const value = await this.store.get(
      CALENDAR_MAX_TASKS_KEY,
      QhInteractionRules.calendarTaskLimitDefault
    );
    return typeof value === 'number'
      ? QhInteractionRules.calendarMonthTaskLimit(value)
      : QhInteractionRules.calendarTaskLimitDefault;
  }

  async setCalendarMaxTasks(value: number): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(
      CALENDAR_MAX_TASKS_KEY,
      QhInteractionRules.calendarMonthTaskLimit(value)
    );
    await this.store.flush();
  }

  async getCalendarTitleChars(): Promise<number> {
    if (this.store === undefined) {
      return QhInteractionRules.calendarTitleCharsLong;
    }
    const value = await this.store.get(
      CALENDAR_TITLE_CHARS_KEY,
      QhInteractionRules.calendarTitleCharsLong
    );
    return typeof value === 'number'
      ? QhInteractionRules.calendarMonthTitleChars(value)
      : QhInteractionRules.calendarTitleCharsLong;
  }

  async setCalendarTitleChars(value: number): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(
      CALENDAR_TITLE_CHARS_KEY,
      QhInteractionRules.calendarMonthTitleChars(value)
    );
    await this.store.flush();
  }

  async getMainSections(): Promise<string[]> {
    const raw = await this.getString(MAIN_SECTIONS_KEY, MainSection.defaults().join(','));
    const parsed = raw.split(',').filter((section: string) =>
      MainSection.isValid(section) && raw.split(',').indexOf(section) === raw.split(',').lastIndexOf(section));
    if (parsed.length > 0) {
      const oldDefault = [MainSection.tasks, MainSection.matrix, MainSection.calendar, MainSection.profile];
      if (parsed.length === oldDefault.length && oldDefault.every((section: string) => parsed.indexOf(section) >= 0)) {
        // Early builds shipped four default sections; append 助手 once so existing users see the
        // new tab without resetting their custom ordering.
        const migrated = parsed.concat([MainSection.assistant]);
        await this.setString(MAIN_SECTIONS_KEY, migrated.join(','));
        return migrated;
      }
      return parsed;
    }
    return MainSection.defaults();
  }

  async setMainSections(sections: string[]): Promise<void> {
    const unique: string[] = [];
    sections.forEach((section: string) => {
      if (MainSection.isValid(section) && unique.indexOf(section) < 0) {
        unique.push(section);
      }
    });
    await this.setString(
      MAIN_SECTIONS_KEY,
      (unique.length > 0 ? unique : MainSection.defaults()).join(',')
    );
  }

  async hiddenDrawerFilters(workspace: string): Promise<string[]> {
    // Drawer and task-home state is stored per workspace (JSON-quoted key suffix) so accounts do
    // not inherit each other's navigation.
    const stored = await this.getString('drawer_hidden_' + JSON.stringify(workspace), '[]');
    try {
      const keys: string[] = JSON.parse(stored) as string[];
      return Array.isArray(keys) ? keys.filter((key: string) => typeof key === 'string') : [];
    } catch (_) { return []; }
  }

  async setHiddenDrawerFilters(workspace: string, keys: string[]): Promise<void> {
    await this.setString('drawer_hidden_' + JSON.stringify(workspace), JSON.stringify(keys));
  }

  async taskHome(workspace: string): Promise<string> {
    return this.getString('task_home_' + JSON.stringify(workspace), '');
  }

  async setTaskHome(workspace: string, key: string): Promise<void> {
    await this.setString('task_home_' + JSON.stringify(workspace), key);
  }

  async getTaskSortSettings(workspace: string, preferredProject: string): Promise<TaskSortSettings> {
    const store = this.store;
    if (store === undefined) { throw new Error('Task sort preferences unavailable'); }
    const key = 'task_sort_scope_' + JSON.stringify(workspace);
    const raw = await store.get(key, '');
    if (typeof raw === 'string' && raw.length > 0) {
      try {
        return TaskSortSettings.decode(raw);
      } catch (_) {
        console.warn('QH task sort settings could not be read; recovering saved legacy preferences');
      }
    }
    const existing = await store.getAll() as Record<string, preferences.ValueType>;
    const legacy = new Map<string, string>();
    Object.keys(existing).forEach((oldKey: string) => {
      if (oldKey.startsWith('task_sort_[')) {
        try {
          const parts = JSON.parse(oldKey.substring('task_sort_'.length)) as string[];
          const mode = existing[oldKey];
          if (parts.length === 2 && parts[0] === workspace && typeof parts[1] === 'string' && typeof mode === 'string') {
            legacy.set(parts[1], mode);
          }
        } catch (_) {
          // Unknown legacy keys do not belong to this workspace's sorting preference.
        }
      }
    });
    return TaskSortSettings.migrate(legacy, preferredProject);
  }

  async setTaskSortSettings(workspace: string, settings: TaskSortSettings): Promise<void> {
    if (this.store === undefined) { throw new Error('Task sort preferences unavailable'); }
    await this.setString('task_sort_scope_' + JSON.stringify(workspace), settings.encode());
  }

  async getTaskFilterState(): Promise<TaskFilterState> {
    return decodeTaskFilterState(await this.getString(TASK_FILTER_STATE_KEY, ''));
  }

  async setTaskFilterState(
    activeFilterId: string,
    criteria: TaskFilterCriteria
  ): Promise<void> {
    await this.setString(
      TASK_FILTER_STATE_KEY,
      encodeTaskFilterState(activeFilterId, criteria)
    );
  }

  async clearTaskScopedState(): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    const keys: string[] = [
      TASK_FILTER_STATE_KEY,
      CALENDAR_VIEW_KEY,
      CALENDAR_SELECTED_DATE_KEY,
      CALENDAR_CATEGORY_KEY,
      CALENDAR_PROJECT_KEY,
      CALENDAR_TAG_KEY,
      MATRIX_CATEGORIES_KEY,
      MATRIX_PROJECT_KEY,
      MATRIX_TAG_KEY,
      MATRIX_PRIORITY_KEY,
      'active_main_section'
    ];
    // These selections reference the old workspace's ids; drop them so the next account starts
    // from defaults instead of showing dangling filters.
    for (const key of keys) {
      await this.store.delete(key);
    }
    await this.store.flush();
  }

  async getActiveMainSection(): Promise<string> {
    return this.getString('active_main_section', '');
  }

  async setActiveMainSection(section: string): Promise<void> {
    await this.setString('active_main_section', section);
  }
}

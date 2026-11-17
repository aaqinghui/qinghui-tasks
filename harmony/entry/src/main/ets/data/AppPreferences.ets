import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { CompletedTasksMode } from './TaskModels';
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
const CALENDAR_MONTH_STYLE_KEY: string = 'calendar_month_style';
const CALENDAR_WEEK_GRID_KEY: string = 'calendar_week_grid';
const COMPLETED_TASKS_MODE_KEY: string = 'completed_tasks_mode';
const TASK_FILTER_STATE_KEY: string = 'task_filter_state';

export class ThemeMode {
  static readonly system: string = 'system';
  static readonly light: string = 'light';
  static readonly dark: string = 'dark';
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

  async initialize(context: common.UIAbilityContext): Promise<void> {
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

  async getCalendarCategory(): Promise<string> {
    return this.getString(CALENDAR_CATEGORY_KEY, 'all');
  }

  async setCalendarCategory(value: string): Promise<void> {
    await this.setString(CALENDAR_CATEGORY_KEY, value);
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
}

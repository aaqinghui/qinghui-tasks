// Loads persisted tasks and appearance rules into immutable form snapshots.
// Snapshot JSON is the contract with the ArkUI cards and is treated as
// untrusted when decoded. The workspace hash is read before and after the task
// read so an account switch during loading triggers a retry instead of a
// snapshot whose label and rows may come from different accounts.
// Android counterpart: WidgetTaskData.kt / WeekCalendarWidgetData.kt.
import { AppPreferences } from '../data/AppPreferences';
import { readAppearanceProfile } from '../theme/AppearancePreferences';
import { AppearanceRules, ResolvedAppearancePage, appearanceDevicePreferences } from '../theme/AppearanceRules';
import { qhColors } from '../theme/QinghuiTheme';
import { TaskFormAppearance } from './TaskFormAppearance';
import { common } from '@kit.AbilityKit';
import { Task } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { HttpSettingsStore } from '../data/HttpSettingsStore';
import { todayIso } from '../data/TaskLogic';
import {
  buildTaskFormSnapshot,
  TaskFormSnapshot,
  taskFormAccountScope
} from './TaskFormProjection';
import {
  buildWeekFormSnapshot,
  WeekFormSnapshot
} from './WeekFormProjection';

async function currentAccountScope(): Promise<string> {
  // The raw workspace id must never enter form binding data; the hash only
  // lets the card detect that a snapshot belongs to another account.
  const account = await HttpSettingsStore.shared().getAccount();
  return taskFormAccountScope(account === undefined ? '' : account.workspaceId);
}

async function loadFormAppearance(context: common.Context, systemDark: boolean): Promise<TaskFormAppearance> {
  // Appearance rules are shared with the app UI. Profiles written before the v2
  // appearance store fall back to AppPreferences so cards do not render with
  // default colors after an upgrade.
  const profile = await readAppearanceProfile(context);
  const rules = profile?.rules ?? new AppearanceRules();
  const legacy = AppPreferences.shared();
  if (profile === undefined) {
    await legacy.initialize(context);
  }
  const display = profile?.display ?? appearanceDevicePreferences(rules, await legacy.getThemeMode(),
    await legacy.getThemePalette(), await legacy.getDynamicColor());
  const page = new ResolvedAppearancePage(rules, 'widget');
  const widget = page.role('widget');
  const action = page.role('button');
  const dark = display.mode === 'dark' || (display.mode === 'system' && systemDark);
  const surface = qhColors(dark, display.brand, widget.accent);
  const button = qhColors(dark, display.brand, action.accent || widget.accent);
  const appearance = new TaskFormAppearance();
  appearance.surface = surface.surface;
  appearance.ink = surface.ink;
  appearance.muted = surface.muted;
  appearance.mutedStrong = surface.mutedStrong;
  appearance.line = surface.line;
  appearance.danger = surface.highRed;
  appearance.action = button.primary;
  appearance.onAction = button.onPrimary;
  appearance.actionSoft = button.primarySoft;
  appearance.event = dark ? '#24384D' : '#CEE3FF';
  appearance.radius = widget.radius;
  appearance.gap = widget.gap;
  appearance.rowRadius = page.role('row').radius;
  appearance.actionRadius = action.radius;
  appearance.eventRadius = 2;
  return appearance;
}

export async function loadTaskFormSnapshot(
  context: common.Context,
  dimension: string,
  fontScale: number = 1,
  dark: boolean = false
): Promise<TaskFormSnapshot> {
  await TaskRepository.shared().initialize(context);
  await HttpSettingsStore.shared().initialize(context);

  const appearance = await loadFormAppearance(context, dark);

  // An account switch can land between the scope read and the task read. Retry
  // once to avoid emitting a snapshot whose label and rows came from different
  // accounts.
  for (let attempt = 0; attempt < 2; attempt += 1) {
    const before = await currentAccountScope();
    const tasks: Task[] = await TaskRepository.shared().getAllTasks();
    const after = await currentAccountScope();
    if (before === after) {
      const snapshot = buildTaskFormSnapshot(tasks, todayIso(), after, dimension, fontScale);
      snapshot.appearance = appearance;
      return snapshot;
    }
  }

  const accountScope = await currentAccountScope();
  const tasks = await TaskRepository.shared().getAllTasks();
  const snapshot = buildTaskFormSnapshot(tasks, todayIso(), accountScope, dimension, fontScale);
  snapshot.appearance = appearance;
  return snapshot;
}

export async function loadWeekFormSnapshot(
  context: common.Context,
  fontScale: number = 1,
  dark: boolean = false
): Promise<WeekFormSnapshot> {
  await TaskRepository.shared().initialize(context);
  await HttpSettingsStore.shared().initialize(context);

  const appearance = await loadFormAppearance(context, dark);

  // Same scope-switch guard as the today card: the week snapshot must describe
  // one workspace even if sign-in changes mid-read.
  for (let attempt = 0; attempt < 2; attempt += 1) {
    const before = await currentAccountScope();
    const tasks: Task[] = await TaskRepository.shared().getAllTasks();
    const after = await currentAccountScope();
    if (before === after) {
      const snapshot = buildWeekFormSnapshot(tasks, todayIso(), after);
      snapshot.appearance = appearance;
      return snapshot;
    }
  }

  const accountScope = await currentAccountScope();
  const tasks = await TaskRepository.shared().getAllTasks();
  const snapshot = buildWeekFormSnapshot(tasks, todayIso(), accountScope);
  snapshot.appearance = appearance;
  return snapshot;
}

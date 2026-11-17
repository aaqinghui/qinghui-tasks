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

async function currentAccountScope(): Promise<string> {
  const account = await HttpSettingsStore.shared().getAccount();
  return taskFormAccountScope(account === undefined ? '' : account.workspaceId);
}

export async function loadTaskFormSnapshot(
  context: common.Context,
  dimension: string,
  fontScale: number = 1
): Promise<TaskFormSnapshot> {
  await TaskRepository.shared().initialize(context);
  await HttpSettingsStore.shared().initialize(context);

  for (let attempt = 0; attempt < 2; attempt += 1) {
    const before = await currentAccountScope();
    const tasks: Task[] = await TaskRepository.shared().getAllTasks();
    const after = await currentAccountScope();
    if (before === after) {
      return buildTaskFormSnapshot(tasks, todayIso(), after, dimension, fontScale);
    }
  }

  const accountScope = await currentAccountScope();
  const tasks = await TaskRepository.shared().getAllTasks();
  return buildTaskFormSnapshot(tasks, todayIso(), accountScope, dimension, fontScale);
}

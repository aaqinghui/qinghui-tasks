// Coalescing publisher for Form Kit updates. Task writes, foreground entry and
// background sync can request a refresh in the same tick, so requests collapse
// into one drain and snapshots load once per formName/dimension pair. Publishing
// is best-effort: card failures are logged and never block the task write.
// Android counterpart: WidgetRefreshExecutor.kt.
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { loadTaskFormSnapshot, loadWeekFormSnapshot } from './TaskFormData';
import {
  TASK_FORM_NAME,
  TaskFormLayout,
  TaskFormSnapshot
} from './TaskFormProjection';
import {
  WEEK_FORM_NAME,
  WeekFormSnapshot
} from './WeekFormProjection';

const DOMAIN: number = 0x0000;
const TAG: string = 'QinghuiTaskForm';

export class TaskFormPublisher {
  // Single-flight state: a request made while a drain is running only sets
  // pending, which folds into one extra pass instead of a second drain.
  private static running: boolean = false;
  private static pending: boolean = false;
  private static queuedContext: common.UIAbilityContext | undefined = undefined;

  static request(context: common.UIAbilityContext): void {
    TaskFormPublisher.queuedContext = context;
    TaskFormPublisher.pending = true;
    if (!TaskFormPublisher.running) {
      TaskFormPublisher.drain();
    }
  }

  static async refreshNow(context: common.UIAbilityContext): Promise<void> {
    const fontScale = typeof context.config.fontSizeScale === 'number'
      ? context.config.fontSizeScale
      : 1;
    const dark = context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    await TaskFormPublisher.refreshAll(context, fontScale, dark);
  }

  static async refreshBackground(
    context: common.Context,
    fontScale: number,
    dark: boolean
  ): Promise<void> {
    await TaskFormPublisher.refreshAll(context, fontScale, dark);
  }

  private static async refreshAll(
    context: common.Context,
    fontScale: number,
    dark: boolean
  ): Promise<void> {
    const infos = await formProvider.getPublishedRunningFormInfos();
    const snapshotKeys: string[] = [];
    const targetInfos: formInfo.RunningFormInfo[] = [];
    infos.forEach((info: formInfo.RunningFormInfo) => {
      if (info.formName !== TASK_FORM_NAME && info.formName !== WEEK_FORM_NAME) {
        return;
      }
      const key = TaskFormPublisher.snapshotKey(info.formName, info.dimension);
      if (snapshotKeys.indexOf(key) < 0) {
        snapshotKeys.push(key);
      }
      targetInfos.push(info);
    });
    if (targetInfos.length === 0) {
      return;
    }

    const snapshots: Record<string, TaskFormSnapshot | WeekFormSnapshot> = {};
    // Two card instances with the same form name and size share one snapshot;
    // repeat expansion is the expensive part, so load each pair only once.
    for (let index = 0; index < snapshotKeys.length; index += 1) {
      const key = snapshotKeys[index];
      snapshots[key] = key.startsWith(`${WEEK_FORM_NAME}:`)
        ? await loadWeekFormSnapshot(context, fontScale, dark)
        : await loadTaskFormSnapshot(
          context,
          TaskFormLayout.fromDimensionNumber(TaskFormPublisher.dimensionFromKey(key)),
          fontScale,
          dark
        );
    }
    for (let index = 0; index < targetInfos.length; index += 1) {
      const info = targetInfos[index];
      const snapshot = snapshots[TaskFormPublisher.snapshotKey(info.formName, info.dimension)];
      if (snapshot === undefined) {
        continue;
      }
      try {
        await formProvider.updateForm(
          info.formId,
          formBindingData.createFormBindingData(snapshot.bindingData())
        );
      } catch (error) {
        const businessError = error as BusinessError;
        hilog.warn(
          DOMAIN,
          TAG,
          'Task form update failed: %{public}d',
          typeof businessError.code === 'number' ? businessError.code : 0
        );
      }
    }
  }

  private static snapshotKey(formName: string, dimension: number): string {
    return `${formName}:${dimension}`;
  }

  private static dimensionFromKey(key: string): number {
    const separator = key.lastIndexOf(':');
    return separator < 0 ? 2 : Number(key.substring(separator + 1));
  }

  private static async drain(): Promise<void> {
    TaskFormPublisher.running = true;
    // A failed pass must not wedge future refreshes: running resets in finally
    // and a request queued during the failure starts another drain immediately.
    try {
      while (TaskFormPublisher.pending) {
        TaskFormPublisher.pending = false;
        const context = TaskFormPublisher.queuedContext;
        if (context !== undefined) {
          await TaskFormPublisher.refreshNow(context);
        }
      }
    } catch (error) {
      const businessError = error as BusinessError;
      hilog.warn(
        DOMAIN,
        TAG,
        'Task form refresh failed: %{public}d',
        typeof businessError.code === 'number' ? businessError.code : 0
      );
    } finally {
      TaskFormPublisher.running = false;
      if (TaskFormPublisher.pending) {
        TaskFormPublisher.drain();
      }
    }
  }
}

import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { loadTaskFormSnapshot } from './TaskFormData';
import {
  TASK_FORM_NAME,
  TaskFormLayout,
  TaskFormSnapshot
} from './TaskFormProjection';

const DOMAIN: number = 0x0000;
const TAG: string = 'QinghuiTaskForm';

export class TaskFormPublisher {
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
    const infos = await formProvider.getPublishedRunningFormInfos();
    const dimensions: string[] = [];
    const targetInfos: formInfo.RunningFormInfo[] = [];
    infos.forEach((info: formInfo.RunningFormInfo) => {
      if (info.formName !== TASK_FORM_NAME) {
        return;
      }
      const dimension = TaskFormLayout.fromDimensionNumber(info.dimension);
      if (dimensions.indexOf(dimension) < 0) {
        dimensions.push(dimension);
      }
      targetInfos.push(info);
    });
    if (targetInfos.length === 0) {
      return;
    }

    const snapshots: Record<string, TaskFormSnapshot> = {};
    for (let index = 0; index < dimensions.length; index += 1) {
      const dimension = dimensions[index];
      const fontScale = typeof context.config.fontSizeScale === 'number'
        ? context.config.fontSizeScale
        : 1;
      snapshots[dimension] = await loadTaskFormSnapshot(context, dimension, fontScale,
        context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    }
    for (let index = 0; index < targetInfos.length; index += 1) {
      const info = targetInfos[index];
      const dimension = TaskFormLayout.fromDimensionNumber(info.dimension);
      const snapshot = snapshots[dimension];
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

  private static async drain(): Promise<void> {
    TaskFormPublisher.running = true;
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

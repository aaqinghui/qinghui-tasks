import {
  WorkSchedulerExtensionAbility,
  workScheduler
} from '@kit.BackgroundTasksKit';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  BACKGROUND_SYNC_IMMEDIATE_WORK_ID,
  BACKGROUND_SYNC_WORK_ID
} from '../data/BackgroundSyncPolicy';
import { SyncEngine } from '../data/SyncEngine';
import { BackgroundSyncScheduler } from './BackgroundSyncScheduler';
import { TaskFormPublisher } from '../forms/TaskFormPublisher';

const DOMAIN: number = 0x0000;

export default class BackgroundSyncAbility extends WorkSchedulerExtensionAbility {
  private running: Promise<void> | undefined = undefined;

  onWorkStart(work: workScheduler.WorkInfo): void {
    hilog.info(
      DOMAIN,
      'QinghuiWorkScheduler',
      'wake workId=%{public}d',
      work.workId
    );
    if (work.workId !== BACKGROUND_SYNC_WORK_ID &&
      work.workId !== BACKGROUND_SYNC_IMMEDIATE_WORK_ID) {
      hilog.warn(
        DOMAIN,
        'QinghuiWorkScheduler',
        'ignored unexpected workId=%{public}d',
        work.workId
      );
      return;
    }
    const run = this.execute(work);
    this.running = run;
    const clear = (): void => {
      if (this.running === run) {
        this.running = undefined;
      }
    };
    run.then(clear, clear);
  }

  onWorkStop(work: workScheduler.WorkInfo): void {
    hilog.info(
      DOMAIN,
      'QinghuiWorkScheduler',
      'stop workId=%{public}d',
      work.workId
    );
  }

  private async execute(work: workScheduler.WorkInfo): Promise<void> {
    try {
      await SyncEngine.shared().initialize(this.context, false);
      const outcome = await SyncEngine.shared().runBackgroundSync();
      hilog.info(
        DOMAIN,
        'QinghuiWorkScheduler',
        'finish workId=%{public}d status=%{public}s pulled=%{public}d pushed=%{public}d ' +
          'revision=%{public}d',
        work.workId,
        outcome.status,
        outcome.pulled,
        outcome.pushed,
        outcome.revision
      );
      const fontScale = typeof this.context.config.fontSizeScale === 'number'
        ? this.context.config.fontSizeScale
        : 1;
      const dark = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      try {
        await TaskFormPublisher.refreshBackground(this.context, fontScale, dark);
      } catch (error) {
        const message = error instanceof Error ? error.message : 'unknown';
        hilog.warn(
          DOMAIN,
          'QinghuiWorkScheduler',
          'form refresh skipped after sync: %{public}s',
          message
        );
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : 'unknown';
      hilog.error(
        DOMAIN,
        'QinghuiWorkScheduler',
        'failed workId=%{public}d message=%{public}s',
        work.workId,
        message
      );
    } finally {
      BackgroundSyncScheduler.shared().releaseCurrent(work.workId);
    }
  }
}

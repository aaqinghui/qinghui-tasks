import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError, commonEventManager } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { ReminderLaunchIntents } from '../data/ReminderLaunchIntents';
import { ReminderService } from '../reminders/ReminderService';
import { ShareLaunchIntents } from '../data/ShareLaunchIntents';
import { FormLaunchIntents } from '../data/FormLaunchIntents';
import {
  subscribeTaskChanged,
  TaskChangeEvent,
  TaskChangeListener,
  unsubscribeTaskChanged
} from '../data/TaskChangeBus';
import { TaskFormPublisher } from '../forms/TaskFormPublisher';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private timeSubscriber: commonEventManager.CommonEventSubscriber | undefined = undefined;
  private readonly taskFormChangeListener: TaskChangeListener =
    (event: TaskChangeEvent): void => {
      TaskFormPublisher.request(this.context);
    };

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'Qinghui', 'EntryAbility created');
    FormLaunchIntents.capture(want);
    ReminderLaunchIntents.capture(want);
    ShareLaunchIntents.capture(want);
    ShareLaunchIntents.captureExplicit(want);
    subscribeTaskChanged(this.taskFormChangeListener);
    ReminderService.shared().initialize(this.context).catch((error: Error) => {
      hilog.error(DOMAIN, 'QinghuiReminder', 'Reminder service init failed: %{public}s', error.message);
    });
    this.subscribeTimeChanges();
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    FormLaunchIntents.capture(want);
    ReminderLaunchIntents.capture(want);
    ShareLaunchIntents.capture(want);
    ShareLaunchIntents.captureExplicit(want);
    ReminderService.shared().reconcile(false).catch((error: Error) => {
      hilog.error(DOMAIN, 'QinghuiReminder', 'Reminder reconcile failed: %{public}s', error.message);
    });
  }

  onDestroy(): void {
    unsubscribeTaskChanged(this.taskFormChangeListener);
    if (this.timeSubscriber !== undefined) {
      commonEventManager.unsubscribe(this.timeSubscriber);
      this.timeSubscriber = undefined;
    }
    hilog.info(DOMAIN, 'Qinghui', 'EntryAbility destroyed');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'Qinghui', 'Failed to load task shell: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'Qinghui', 'Task shell loaded');
    });
  }

  onWindowStageDestroy(): void {
  }

  onForeground(): void {
    TaskFormPublisher.request(this.context);
    ReminderService.shared().reconcile(false).catch((error: Error) => {
      hilog.error(DOMAIN, 'QinghuiReminder', 'Foreground reconcile failed: %{public}s', error.message);
    });
  }

  onBackground(): void {
  }

  private subscribeTimeChanges(): void {
    try {
      this.timeSubscriber = commonEventManager.createSubscriberSync({
        events: [
          commonEventManager.Support.COMMON_EVENT_TIME_CHANGED,
          commonEventManager.Support.COMMON_EVENT_TIMEZONE_CHANGED
        ]
      });
      commonEventManager.subscribeToEvent(this.timeSubscriber, () => {
        TaskFormPublisher.request(this.context);
        ReminderService.shared().reconcile(false).catch((error: Error) => {
          hilog.error(
            DOMAIN,
            'QinghuiReminder',
            'Time change reconcile failed: %{public}s',
            error.message
          );
        });
      }).catch((error: BusinessError) => {
        hilog.warn(
          DOMAIN,
          'QinghuiReminder',
          'Time change subscription failed: %{public}d %{public}s',
          error.code,
          error.message
        );
      });
    } catch (error) {
      const businessError = error as BusinessError;
      hilog.warn(
        DOMAIN,
        'QinghuiReminder',
        'Time change subscriber unavailable: %{public}d %{public}s',
        businessError.code,
        businessError.message
      );
    }
  }

}

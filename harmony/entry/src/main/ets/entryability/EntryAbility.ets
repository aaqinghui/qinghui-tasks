// UIAbility entry for the task shell and the single product destination for
// form-card, reminder and share launch intents. Every launch channel is
// captured here before pages/Index loads. Reminder and form refresh work is
// driven by task/time changes and foreground entry instead of page lifecycle
// callbacks.
// Android counterpart: MainActivity plus BootReceiver/NotificationScheduler.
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
  // Every task write can change today/week card content; request() coalesces
  // bursts, so subscribing to all changes is cheaper than filtering here.
  private readonly taskFormChangeListener: TaskChangeListener =
    (event: TaskChangeEvent): void => {
      TaskFormPublisher.request(this.context);
    };

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'Qinghui', 'EntryAbility created');
    // Capture every channel before the ArkUI page loads: these brokers are the
    // only hand-off for Want data and the page consumes each intent once.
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
    // A warm ability reuses the existing ArkUI tree and receives onNewWant
    // instead of onCreate; without re-capturing, the latest card, reminder or
    // share intent would be lost.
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
    // Covers edits made while suspended plus reminders that expired in the
    // background; false because returning to the app is not a permission ask.
    TaskFormPublisher.request(this.context);
    ReminderService.shared().reconcile(false).catch((error: Error) => {
      hilog.error(DOMAIN, 'QinghuiReminder', 'Foreground reconcile failed: %{public}s', error.message);
    });
  }

  onBackground(): void {
  }

  // "Today" projections and reminder wall-clock times both depend on the device
  // clock; reconcile on date/timezone changes so neither drifts silently.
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

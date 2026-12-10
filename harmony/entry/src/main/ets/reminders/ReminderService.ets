import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Task } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { BackgroundSyncScheduler } from '../workscheduler/BackgroundSyncScheduler';
import {
  buildReminderPlans,
  buildSnoozePlan,
  preservedSnoozePlans,
  reconcileSignature,
  ReminderPlan,
  ReminderPlanOptions,
  reminderPlanKey
} from '../data/ReminderPlan';
import { ReminderBinding, ReminderRegistry } from '../data/ReminderRegistry';
import {
  publishReminderNotice,
  subscribeTaskChanged,
  TaskChangeEvent
} from '../data/TaskChangeBus';
import {
  supportsRepeatExpansion,
  withRepeatInstanceCompleted
} from '../data/RepeatProjection';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

const DOMAIN: number = 0x0000;
const TAG: string = 'QinghuiReminder';
const BUNDLE_NAME: string = 'com.qinghui.tasks';
const ABILITY_NAME: string = 'EntryAbility';
const SNOOZE_SECONDS: number = QhControlPolicy.reminderSnoozeMinutes * 60;
const REMINDER_WINDOW_DAYS: number = QhControlPolicy.reminderWindowDays;
const MAX_REMINDERS_PER_TASK: number = QhControlPolicy.reminderMaxPerTask;
const MAX_REMINDERS_TOTAL: number = QhControlPolicy.reminderMaxTotal;

export class ReminderReconcileResult {
  ok: boolean;
  scheduled: number;
  message: string;

  constructor(ok: boolean, scheduled: number = 0, message: string = '') {
    this.ok = ok;
    this.scheduled = scheduled;
    this.message = message;
  }
}

function errorCode(error: BusinessError): number {
  return typeof error.code === 'number' ? error.code : -1;
}

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function stableNotificationId(key: string): number {
  let hash = 17;
  for (let index = 0; index < key.length; index += 1) {
    hash = (hash * 31 + key.charCodeAt(index)) % 2147483647;
  }
  return hash <= 0 ? 1 : hash;
}

export class ReminderService {
  private static instance: ReminderService | undefined = undefined;
  private permissionContext: common.UIAbilityContext | undefined = undefined;
  private registry: ReminderRegistry = new ReminderRegistry();
  private initializing: Promise<void> | undefined = undefined;
  private initialized: boolean = false;
  private subscriptionInstalled: boolean = false;
  private reconciling: boolean = false;
  private rerunRequested: boolean = false;
  private rerunPermission: boolean = false;
  private lastResult: ReminderReconcileResult = new ReminderReconcileResult(true);

  private readonly taskListener = (event: TaskChangeEvent): void => {
    if (event.reason === 'task-order') {
      return;
    }
    this.reconcile(event.requestPermission).then((result: ReminderReconcileResult) => {
      if (!result.ok && event.requestPermission) {
        publishReminderNotice(result.message);
      }
    }).catch((error: Error) => {
      hilog.error(DOMAIN, TAG, 'Task reminder reconcile failed: %{public}s', error.message);
      if (event.requestPermission) {
        publishReminderNotice('提醒登记失败，请稍后重试。');
      }
    });
  };

  private readonly stateListener =
    (states: reminderAgentManager.ReminderState[]): void => {
      this.handleReminderStates(states).catch((error: Error) => {
        hilog.error(DOMAIN, TAG, 'Reminder action failed: %{public}s', error.message);
      });
    };

  static shared(): ReminderService {
    if (ReminderService.instance === undefined) {
      ReminderService.instance = new ReminderService();
    }
    return ReminderService.instance;
  }

  async initialize(context: common.UIAbilityContext): Promise<void> {
    this.permissionContext = context;
    if (this.initialized) {
      return;
    }
    if (this.initializing !== undefined) {
      await this.initializing;
      return;
    }
    this.initializing = this.open(context, context);
    try {
      await this.initializing;
    } finally {
      this.initializing = undefined;
    }
  }

  async initializeBackground(context: common.Context): Promise<void> {
    if (this.initialized) {
      return;
    }
    if (this.initializing !== undefined) {
      await this.initializing;
      return;
    }
    this.initializing = this.open(context, undefined);
    try {
      await this.initializing;
    } finally {
      this.initializing = undefined;
    }
  }

  private async open(
    context: common.Context,
    permissionContext: common.UIAbilityContext | undefined
  ): Promise<void> {
    this.permissionContext = permissionContext;
    await TaskRepository.shared().initialize(context);
    await this.registry.initialize(context);
    if (!this.subscriptionInstalled) {
      subscribeTaskChanged(this.taskListener);
      try {
        await reminderAgentManager.subscribeReminderState(this.stateListener);
      } catch (error) {
        const businessError = error as BusinessError;
        hilog.warn(
          DOMAIN,
          TAG,
          'Reminder state subscription unavailable: %{public}d %{public}s',
          errorCode(businessError),
          businessError.message
        );
      }
      this.subscriptionInstalled = true;
    }
    this.initialized = true;
    hilog.info(DOMAIN, TAG, 'Reminder service initialized');
    await this.reconcile(false);
  }

  async reconcile(requestPermission: boolean = false): Promise<ReminderReconcileResult> {
    if (!this.initialized) {
      return new ReminderReconcileResult(
        false,
        0,
        '提醒服务尚未初始化，请重新打开应用。'
      );
    }
    if (this.reconciling) {
      this.rerunRequested = true;
      this.rerunPermission = this.rerunPermission || requestPermission;
      return this.lastResult;
    }
    this.reconciling = true;
    try {
      let result = new ReminderReconcileResult(true);
      do {
        this.rerunRequested = false;
        const permission = this.rerunPermission || requestPermission;
        this.rerunPermission = false;
        result = await this.performReconcile(permission);
        this.lastResult = result;
      } while (this.rerunRequested);
      return result;
    } finally {
      this.reconciling = false;
    }
  }

  private async performReconcile(
    requestPermission: boolean
  ): Promise<ReminderReconcileResult> {
    const existing = await this.registry.loadBindings();
    await this.cancelBindings(existing);

    const tasks = await TaskRepository.shared().getAllTasks();
    const plans = buildReminderPlans(
      tasks,
      Date.now(),
      new ReminderPlanOptions(
        REMINDER_WINDOW_DAYS,
        MAX_REMINDERS_PER_TASK,
        MAX_REMINDERS_TOTAL
      )
    );
    const snoozes = preservedSnoozePlans(existing, tasks, Date.now());
    snoozes.forEach((plan: ReminderPlan) => plans.push(plan));
    plans.sort((left: ReminderPlan, right: ReminderPlan): number => {
      if (left.triggerAt !== right.triggerAt) {
        return left.triggerAt - right.triggerAt;
      }
      return reminderPlanKey(left).localeCompare(reminderPlanKey(right));
    });
    plans.splice(MAX_REMINDERS_TOTAL);
    hilog.info(
      DOMAIN,
      TAG,
      'Reminder reconcile: tasks=%{public}d plans=%{public}d',
      tasks.length,
      plans.length
    );
    if (plans.length === 0) {
      await this.registry.saveBindings([]);
      await this.registry.setLastReconcileSignature(reconcileSignature(Date.now()));
      return new ReminderReconcileResult(true, 0);
    }

    const enabled = await this.ensureNotificationPermission(requestPermission);
    if (!enabled) {
      await this.registry.saveBindings([]);
      hilog.info(
        DOMAIN,
        TAG,
        'Reminder reconcile blocked: notification permission disabled'
      );
      return new ReminderReconcileResult(
        false,
        0,
        '提醒未开启：任务已保存，请在系统设置中允许清辉清单通知。'
      );
    }

    const bindings: ReminderBinding[] = [];
    let failureMessage = '';
    for (let index = 0; index < plans.length; index += 1) {
      try {
        const binding = await this.publishPlan(plans[index]);
        bindings.push(binding);
      } catch (error) {
        const businessError = error as BusinessError;
        const code = errorCode(businessError);
        hilog.error(
          DOMAIN,
          TAG,
          'Reminder publish failed: %{public}d %{public}s',
          code,
          businessError.message
        );
        if (code === 1700002) {
          await this.logReminderCapacity();
          failureMessage = '系统未开放代理提醒或提醒数量已达上限，任务已保存但提醒未登记。';
        } else if (code === 1700001) {
          failureMessage = '提醒未开启：请在系统设置中允许清辉清单通知。';
        } else if (code === 201 || code === 801) {
          failureMessage = '当前设备暂不支持代理提醒，任务和提醒时间已保留。';
        } else {
          failureMessage = '部分提醒登记失败，请重新打开应用后重试。';
        }
        break;
      }
    }
    await this.registry.saveBindings(bindings);
    await this.registry.setLastReconcileSignature(reconcileSignature(Date.now()));
    return new ReminderReconcileResult(
      failureMessage.length === 0,
      bindings.length,
      failureMessage
    );
  }

  private async logReminderCapacity(): Promise<void> {
    try {
      const valid = await reminderAgentManager.getAllValidReminders();
      hilog.warn(
        DOMAIN,
        TAG,
        'Reminder capacity rejected: valid=%{public}d',
        valid.length
      );
    } catch (error) {
      const businessError = error as BusinessError;
      hilog.warn(
        DOMAIN,
        TAG,
        'Reminder capacity unavailable: %{public}d %{public}s',
        errorCode(businessError),
        businessError.message
      );
    }
  }

  private async ensureNotificationPermission(requestPermission: boolean): Promise<boolean> {
    try {
      if (await notificationManager.isNotificationEnabled()) {
        return true;
      }
      if (!requestPermission || this.permissionContext === undefined) {
        return false;
      }
      if (await this.registry.permissionAsked()) {
        return false;
      }
      await this.registry.markPermissionAsked();
      await notificationManager.requestEnableNotification(this.permissionContext);
      return await notificationManager.isNotificationEnabled();
    } catch (error) {
      const businessError = error as BusinessError;
      hilog.warn(
        DOMAIN,
        TAG,
        'Notification permission unavailable: %{public}d %{public}s',
        errorCode(businessError),
        businessError.message
      );
      return false;
    }
  }

  private reminderRequest(plan: ReminderPlan): reminderAgentManager.ReminderRequestCalendar {
    const trigger = new Date(plan.triggerAt);
    const dateTime: reminderAgentManager.LocalDateTime = {
      year: trigger.getFullYear(),
      month: trigger.getMonth() + 1,
      day: trigger.getDate(),
      hour: trigger.getHours(),
      minute: trigger.getMinutes(),
      second: 0
    };
    const parameters: Record<string, Object> = {};
    parameters['qh_task_id'] = plan.taskId;
    parameters['qh_occurrence_date'] = plan.occurrenceDate;
    const wantAgent: reminderAgentManager.WantAgent = {
      pkgName: BUNDLE_NAME,
      abilityName: ABILITY_NAME,
      parameters: parameters
    };
    const completeButton: reminderAgentManager.ActionButton = {
      title: '完成',
      type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE
    };
    const snoozeButton: reminderAgentManager.ActionButton = {
      title: '稍后 10 分钟',
      type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_SNOOZE
    };
    const actionButton: [reminderAgentManager.ActionButton?, reminderAgentManager.ActionButton?] = [
      completeButton,
      snoozeButton
    ];
    return {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
      dateTime: dateTime,
      wantAgent: wantAgent,
      actionButton: actionButton,
      title: plan.title,
      content: plan.isSnooze ? '任务提醒 · 已稍后 10 分钟' : '任务提醒',
      expiredContent: '任务提醒已过期',
      snoozeContent: '已稍后 10 分钟',
      snoozeTimes: 1,
      timeInterval: SNOOZE_SECONDS,
      notificationId: stableNotificationId(reminderPlanKey(plan)),
      groupId: 'qinghui_task_reminders',
      slotType: notificationManager.SlotType.SERVICE_INFORMATION,
      tapDismissed: true,
      fixedTimeZone: reminderAgentManager.TimeZoneType.SYSTEM_TIME_ZONE
    };
  }

  private async publishPlan(plan: ReminderPlan): Promise<ReminderBinding> {
    const request = this.reminderRequest(plan);
    const reminderId = await reminderAgentManager.publishReminder(request);
    const binding = new ReminderBinding(
      reminderId,
      request.notificationId === undefined ? 0 : request.notificationId,
      plan.taskId,
      plan.occurrenceDate,
      plan.scheduleDate,
      plan.reminderTime,
      plan.triggerAt,
      plan.title,
      plan.slot,
      plan.isSnooze
    );
    hilog.info(
      DOMAIN,
      TAG,
      'Reminder published: id=%{public}d task=%{public}s at=%{public}s',
      binding.reminderId,
      binding.taskId,
      new Date(binding.triggerAt).toISOString()
    );
    return binding;
  }

  async cancelAll(): Promise<void> {
    const bindings = await this.registry.loadBindings();
    await this.cancelBindings(bindings);
    await this.registry.saveBindings([]);
  }

  private async cancelBindings(bindings: ReminderBinding[]): Promise<void> {
    for (let index = 0; index < bindings.length; index += 1) {
      await this.cancelBinding(bindings[index]);
    }
  }

  private async cancelBinding(binding: ReminderBinding): Promise<void> {
    try {
      await reminderAgentManager.cancelReminder(binding.reminderId);
    } catch (error) {
      const businessError = error as BusinessError;
      if (errorCode(businessError) !== 1700003) {
        hilog.warn(
          DOMAIN,
          TAG,
          'Reminder cancel failed: %{public}d %{public}s',
          errorCode(businessError),
          businessError.message
        );
      }
    }
    try {
      await notificationManager.cancel(binding.notificationId);
    } catch (error) {
      hilog.debug(DOMAIN, TAG, 'Displayed notification already removed');
    }
  }

  private async handleReminderStates(
    states: reminderAgentManager.ReminderState[]
  ): Promise<void> {
    if (states.length === 0) {
      return;
    }
    const bindings = await this.registry.loadBindings();
    for (let index = 0; index < states.length; index += 1) {
      const state = states[index];
      if (state.isMessageResent) {
        continue;
      }
      let matched: ReminderBinding | undefined = undefined;
      for (let bindingIndex = 0; bindingIndex < bindings.length; bindingIndex += 1) {
        if (bindings[bindingIndex].reminderId === state.reminderId) {
          matched = bindings[bindingIndex];
          break;
        }
      }
      if (matched === undefined) {
        continue;
      }
      if (state.buttonType ===
        reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE) {
        await this.completeFromReminder(matched);
      } else if (state.buttonType ===
        reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_SNOOZE) {
        await this.snoozeFromReminder(matched);
      }
    }
  }

  private async completeFromReminder(binding: ReminderBinding): Promise<void> {
    const repository = TaskRepository.shared();
    const task = await repository.getTask(binding.taskId);
    if (task === undefined) {
      await this.reconcile(false);
      return;
    }
    if (binding.occurrenceDate.length > 0 && supportsRepeatExpansion(task)) {
      const updated = withRepeatInstanceCompleted(
        task,
        binding.occurrenceDate,
        true
      );
      await repository.saveTask(updated, false);
    } else if (!task.completed) {
      await repository.setTaskCompleted(task.id, true);
    }
    await this.cancelBinding(binding);
    if (QhControlPolicy.reminderSyncAfterComplete) {
      BackgroundSyncScheduler.shared().requestImmediateSync();
    }
    hilog.info(
      DOMAIN,
      TAG,
      'Reminder completed task=%{public}s occurrence=%{public}s',
      binding.taskId,
      binding.occurrenceDate
    );
  }

  private async snoozeFromReminder(binding: ReminderBinding): Promise<void> {
    await this.cancelBinding(binding);
    const plan = buildSnoozePlan(
      binding.taskId,
      binding.occurrenceDate,
      binding.title,
      binding.slot,
      Date.now(),
      QhControlPolicy.reminderSnoozeMinutes
    );
    try {
      const snoozed = await this.publishPlan(plan);
      const current = await this.registry.loadBindings();
      const remaining = current.filter((item: ReminderBinding) =>
        item.reminderId !== binding.reminderId);
      remaining.push(snoozed);
      await this.registry.saveBindings(remaining);
      publishReminderNotice('已稍后 10 分钟');
    } catch (error) {
      const businessError = error as BusinessError;
      publishReminderNotice('稍后提醒失败，请重新打开任务设置提醒。');
      hilog.error(
        DOMAIN,
        TAG,
        'Snooze publish failed: %{public}d %{public}s',
        errorCode(businessError),
        businessError.message
      );
    }
  }
}

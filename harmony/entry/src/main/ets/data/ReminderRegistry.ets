import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREFERENCES_NAME: string = 'qinghui_reminders';
const BINDINGS_KEY: string = 'bindings';
const PERMISSION_ASKED_KEY: string = 'permission_asked';
const LAST_RECONCILE_KEY: string = 'last_reconcile_signature';

export class ReminderBinding {
  reminderId: number;
  notificationId: number;
  taskId: string;
  occurrenceDate: string;
  scheduleDate: string;
  reminderTime: string;
  triggerAt: number;
  title: string;
  slot: number;
  isSnooze: boolean;

  constructor(
    reminderId: number,
    notificationId: number,
    taskId: string,
    occurrenceDate: string,
    scheduleDate: string,
    reminderTime: string,
    triggerAt: number,
    title: string,
    slot: number,
    isSnooze: boolean = false
  ) {
    this.reminderId = reminderId;
    this.notificationId = notificationId;
    this.taskId = taskId;
    this.occurrenceDate = occurrenceDate;
    this.scheduleDate = scheduleDate;
    this.reminderTime = reminderTime;
    this.triggerAt = triggerAt;
    this.title = title;
    this.slot = slot;
    this.isSnooze = isSnooze;
  }
}

export class ReminderRegistry {
  private store: preferences.Preferences | undefined = undefined;

  async initialize(context: common.UIAbilityContext): Promise<void> {
    if (this.store !== undefined) {
      return;
    }
    this.store = await preferences.getPreferences(context, PREFERENCES_NAME);
  }

  async loadBindings(): Promise<ReminderBinding[]> {
    if (this.store === undefined) {
      return [];
    }
    const raw = await this.store.get(BINDINGS_KEY, '[]');
    if (typeof raw !== 'string' || raw.length === 0) {
      return [];
    }
    try {
      const decoded = JSON.parse(raw) as ReminderBinding[];
      return Array.isArray(decoded) ? decoded : [];
    } catch (error) {
      return [];
    }
  }

  async saveBindings(bindings: ReminderBinding[]): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(BINDINGS_KEY, JSON.stringify(bindings));
    await this.store.flush();
  }

  async permissionAsked(): Promise<boolean> {
    if (this.store === undefined) {
      return false;
    }
    const value = await this.store.get(PERMISSION_ASKED_KEY, false);
    return value === true;
  }

  async markPermissionAsked(): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(PERMISSION_ASKED_KEY, true);
    await this.store.flush();
  }

  async lastReconcileSignature(): Promise<string> {
    if (this.store === undefined) {
      return '';
    }
    const value = await this.store.get(LAST_RECONCILE_KEY, '');
    return typeof value === 'string' ? value : '';
  }

  async setLastReconcileSignature(value: string): Promise<void> {
    if (this.store === undefined) {
      return;
    }
    await this.store.put(LAST_RECONCILE_KEY, value);
    await this.store.flush();
  }
}

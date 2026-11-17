export class TaskChangeEvent {
  taskId: string;
  reason: string;
  requestPermission: boolean;

  constructor(taskId: string, reason: string, requestPermission: boolean = false) {
    this.taskId = taskId;
    this.reason = reason;
    this.requestPermission = requestPermission;
  }
}

export type TaskChangeListener = (event: TaskChangeEvent) => void;
export type ReminderNoticeListener = (message: string) => void;
export type ReminderLaunchListener = () => void;
export type ShareLaunchListener = () => void;
export type FormLaunchListener = () => void;

let taskListeners: TaskChangeListener[] = [];
let noticeListeners: ReminderNoticeListener[] = [];
let launchListeners: ReminderLaunchListener[] = [];
let shareLaunchListeners: ShareLaunchListener[] = [];
let formLaunchListeners: FormLaunchListener[] = [];

export function publishTaskChanged(
  taskId: string,
  reason: string,
  requestPermission: boolean = false
): void {
  const event = new TaskChangeEvent(
    taskId,
    reason,
    requestPermission
  );
  const listeners = taskListeners.slice();
  listeners.forEach((listener: TaskChangeListener) => {
    listener(event);
  });
}

export function subscribeTaskChanged(listener: TaskChangeListener): void {
  if (taskListeners.indexOf(listener) < 0) {
    taskListeners.push(listener);
  }
}

export function unsubscribeTaskChanged(listener: TaskChangeListener): void {
  taskListeners = taskListeners.filter((item: TaskChangeListener) => item !== listener);
}

export function publishReminderNotice(message: string): void {
  if (message.length === 0) {
    return;
  }
  const listeners = noticeListeners.slice();
  listeners.forEach((listener: ReminderNoticeListener) => {
    listener(message);
  });
}

export function subscribeReminderNotice(listener: ReminderNoticeListener): void {
  if (noticeListeners.indexOf(listener) < 0) {
    noticeListeners.push(listener);
  }
}

export function unsubscribeReminderNotice(listener: ReminderNoticeListener): void {
  noticeListeners = noticeListeners.filter((item: ReminderNoticeListener) => item !== listener);
}

export function publishReminderLaunch(): void {
  const listeners = launchListeners.slice();
  listeners.forEach((listener: ReminderLaunchListener) => {
    listener();
  });
}

export function subscribeReminderLaunch(listener: ReminderLaunchListener): void {
  if (launchListeners.indexOf(listener) < 0) {
    launchListeners.push(listener);
  }
}

export function unsubscribeReminderLaunch(listener: ReminderLaunchListener): void {
  launchListeners = launchListeners.filter((item: ReminderLaunchListener) => item !== listener);
}

export function publishShareLaunch(): void {
  const listeners = shareLaunchListeners.slice();
  listeners.forEach((listener: ShareLaunchListener) => {
    listener();
  });
}

export function subscribeShareLaunch(listener: ShareLaunchListener): void {
  if (shareLaunchListeners.indexOf(listener) < 0) {
    shareLaunchListeners.push(listener);
  }
}

export function unsubscribeShareLaunch(listener: ShareLaunchListener): void {
  shareLaunchListeners = shareLaunchListeners.filter((item: ShareLaunchListener) => item !== listener);
}

export function publishFormLaunch(): void {
  const listeners = formLaunchListeners.slice();
  listeners.forEach((listener: FormLaunchListener) => {
    listener();
  });
}

export function subscribeFormLaunch(listener: FormLaunchListener): void {
  if (formLaunchListeners.indexOf(listener) < 0) {
    formLaunchListeners.push(listener);
  }
}

export function unsubscribeFormLaunch(listener: FormLaunchListener): void {
  formLaunchListeners = formLaunchListeners.filter((item: FormLaunchListener) => item !== listener);
}

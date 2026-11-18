export const BACKGROUND_SYNC_WORK_ID: number = 91001;
export const BACKGROUND_SYNC_ABILITY_NAME: string = 'QinghuiBackgroundSyncAbility';
export const BACKGROUND_SYNC_BUNDLE_NAME: string = 'com.qinghui.tasks';
export const BACKGROUND_SYNC_MIN_CYCLE_MS: number = 2 * 60 * 60 * 1000;
export const BACKGROUND_SYNC_REPEAT_CYCLE_MS: number = BACKGROUND_SYNC_MIN_CYCLE_MS;
export const BACKGROUND_SYNC_NETWORK_ANY: string = 'any';

export class BackgroundSyncWorkSpec {
  workId: number;
  bundleName: string;
  abilityName: string;
  repeatCycleTime: number;
  networkType: string;
  isRepeat: boolean;
  isPersisted: boolean;
  purpose: string;

  constructor(
    workId: number = BACKGROUND_SYNC_WORK_ID,
    bundleName: string = BACKGROUND_SYNC_BUNDLE_NAME,
    abilityName: string = BACKGROUND_SYNC_ABILITY_NAME,
    repeatCycleTime: number = BACKGROUND_SYNC_REPEAT_CYCLE_MS,
    networkType: string = BACKGROUND_SYNC_NETWORK_ANY,
    isRepeat: boolean = true,
    isPersisted: boolean = true,
    purpose: string = 'http_revision_sync_v1'
  ) {
    this.workId = workId;
    this.bundleName = bundleName;
    this.abilityName = abilityName;
    this.repeatCycleTime = Math.max(BACKGROUND_SYNC_MIN_CYCLE_MS, repeatCycleTime);
    this.networkType = networkType;
    this.isRepeat = isRepeat;
    this.isPersisted = isPersisted;
    this.purpose = purpose;
  }
}

export class BackgroundSyncDecision {
  shouldRegister: boolean;
  shouldCancel: boolean;
  reason: string;

  constructor(
    shouldRegister: boolean = false,
    shouldCancel: boolean = true,
    reason: string = ''
  ) {
    this.shouldRegister = shouldRegister;
    this.shouldCancel = shouldCancel;
    this.reason = reason;
  }
}

export class BackgroundWakeDecision {
  shouldSync: boolean;
  shouldCancelWork: boolean;
  reason: string;

  constructor(
    shouldSync: boolean = false,
    shouldCancelWork: boolean = false,
    reason: string = ''
  ) {
    this.shouldSync = shouldSync;
    this.shouldCancelWork = shouldCancelWork;
    this.reason = reason;
  }
}

export class BackgroundPostRunAction {
  static readonly none: string = 'none';
  static readonly waitForSystem: string = 'wait_for_system';
  static readonly cancelWork: string = 'cancel_work';
}

export function backgroundSyncDecision(
  autoSyncEnabled: boolean,
  authenticated: boolean,
  accountAvailable: boolean,
  sessionAvailable: boolean
): BackgroundSyncDecision {
  if (!autoSyncEnabled) {
    return new BackgroundSyncDecision(false, true, 'auto-sync-disabled');
  }
  if (!authenticated || !accountAvailable) {
    return new BackgroundSyncDecision(false, true, 'logged-out');
  }
  if (!sessionAvailable) {
    return new BackgroundSyncDecision(false, true, 'session-unavailable');
  }
  return new BackgroundSyncDecision(true, false, 'eligible');
}

export function backgroundWakeDecision(
  autoSyncEnabled: boolean,
  authenticated: boolean,
  accountAvailable: boolean,
  sessionAvailable: boolean
): BackgroundWakeDecision {
  if (!autoSyncEnabled) {
    return new BackgroundWakeDecision(false, true, 'auto-sync-disabled');
  }
  if (!authenticated || !accountAvailable) {
    return new BackgroundWakeDecision(false, true, 'no-session');
  }
  if (!sessionAvailable) {
    return new BackgroundWakeDecision(false, true, 'session-unavailable');
  }
  return new BackgroundWakeDecision(true, false, 'ready');
}

export function backgroundPostRunAction(status: string): string {
  if (status === 'authRequired') {
    return BackgroundPostRunAction.cancelWork;
  }
  if (status === 'idle') {
    return BackgroundPostRunAction.none;
  }
  return BackgroundPostRunAction.waitForSystem;
}

export function backgroundRetriesImmediately(status: string): boolean {
  return false;
}

export function backgroundSyncWorkSpec(): BackgroundSyncWorkSpec {
  return new BackgroundSyncWorkSpec(
    BACKGROUND_SYNC_WORK_ID,
    BACKGROUND_SYNC_BUNDLE_NAME,
    BACKGROUND_SYNC_ABILITY_NAME,
    BACKGROUND_SYNC_REPEAT_CYCLE_MS,
    BACKGROUND_SYNC_NETWORK_ANY,
    true,
    true,
    'http_revision_sync_v1'
  );
}

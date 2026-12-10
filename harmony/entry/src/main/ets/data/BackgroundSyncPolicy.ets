import { QhControlPolicy } from '../interaction/QhControlPolicy';

export const BACKGROUND_SYNC_WORK_ID: number = 91001;
export const BACKGROUND_SYNC_IMMEDIATE_WORK_ID: number = BACKGROUND_SYNC_WORK_ID + 1;
export const BACKGROUND_SYNC_ABILITY_NAME: string = 'QinghuiBackgroundSyncAbility';
export const BACKGROUND_SYNC_BUNDLE_NAME: string = 'com.qinghui.tasks';
export const BACKGROUND_SYNC_MIN_CYCLE_MS: number = QhControlPolicy.syncBackgroundCycleMinutes('harmony') * 60 * 1000;
export const BACKGROUND_SYNC_REPEAT_CYCLE_MS: number = BACKGROUND_SYNC_MIN_CYCLE_MS;
export const BACKGROUND_SYNC_NETWORK_ANY: string = 'any';

export class AutoSyncTarget {
  static readonly none: string = 'none';
  static readonly http: string = 'http';
  static readonly s3: string = 's3';
}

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
  target: string;

  constructor(
    shouldRegister: boolean = false,
    shouldCancel: boolean = true,
    reason: string = '',
    target: string = AutoSyncTarget.none
  ) {
    this.shouldRegister = shouldRegister;
    this.shouldCancel = shouldCancel;
    this.reason = reason;
    this.target = target;
  }
}

export class BackgroundWakeDecision {
  shouldSync: boolean;
  shouldCancelWork: boolean;
  reason: string;
  target: string;

  constructor(
    shouldSync: boolean = false,
    shouldCancelWork: boolean = false,
    reason: string = '',
    target: string = AutoSyncTarget.none
  ) {
    this.shouldSync = shouldSync;
    this.shouldCancelWork = shouldCancelWork;
    this.reason = reason;
    this.target = target;
  }
}

export class BackgroundPostRunAction {
  static readonly none: string = 'none';
  static readonly waitForSystem: string = 'wait_for_system';
  static readonly cancelWork: string = 'cancel_work';
}

/**
 * HTTP owns automatic sync whenever it is logged in and enabled. S3 only takes over
 * when HTTP does not claim the run, so the two transports never fire for one wake-up.
 * A logged-in HTTP account with a missing session cancels instead of falling back to
 * S3: the account-scoped S3 scope is not the active data path.
 */
export function resolveAutoSyncTarget(
  httpAutoSyncEnabled: boolean,
  authenticated: boolean,
  accountAvailable: boolean,
  sessionAvailable: boolean,
  s3Configured: boolean,
  s3AutoSyncEnabled: boolean,
  httpConfigured: boolean = false
): string {
  if (QhControlPolicy.syncHttpConfiguredExclusive && httpConfigured) {
    return httpAutoSyncEnabled && authenticated && accountAvailable
      ? (sessionAvailable ? AutoSyncTarget.http : AutoSyncTarget.none)
      : AutoSyncTarget.none;
  }
  if (httpAutoSyncEnabled && authenticated && accountAvailable) {
    return sessionAvailable ? AutoSyncTarget.http : AutoSyncTarget.none;
  }
  if (s3Configured && s3AutoSyncEnabled) {
    return AutoSyncTarget.s3;
  }
  return AutoSyncTarget.none;
}

export function autoSyncPreference(value: boolean | undefined): boolean {
  return typeof value === 'boolean' ? value : true;
}

function noTargetReason(
  httpAutoSyncEnabled: boolean,
  authenticated: boolean,
  accountAvailable: boolean,
  sessionAvailable: boolean,
  s3AutoSyncEnabled: boolean,
  wake: boolean
): string {
  if (httpAutoSyncEnabled && authenticated && accountAvailable && !sessionAvailable) {
    return 'session-unavailable';
  }
  if (!httpAutoSyncEnabled && !s3AutoSyncEnabled) {
    return 'auto-sync-disabled';
  }
  if (!authenticated || !accountAvailable) {
    return wake ? 'no-session' : 'logged-out';
  }
  return 'no-target';
}

export function backgroundSyncDecision(
  autoSyncEnabled: boolean,
  authenticated: boolean,
  accountAvailable: boolean,
  sessionAvailable: boolean,
  s3Configured: boolean = false,
  s3AutoSyncEnabled: boolean = false,
  httpConfigured: boolean = false
): BackgroundSyncDecision {
  const target = resolveAutoSyncTarget(
    autoSyncEnabled,
    authenticated,
    accountAvailable,
    sessionAvailable,
    s3Configured,
    s3AutoSyncEnabled,
    httpConfigured
  );
  if (target !== AutoSyncTarget.none) {
    return new BackgroundSyncDecision(true, false, target, target);
  }
  return new BackgroundSyncDecision(
    false,
    true,
    noTargetReason(
      autoSyncEnabled,
      authenticated,
      accountAvailable,
      sessionAvailable,
      s3AutoSyncEnabled,
      false
    ),
    AutoSyncTarget.none
  );
}

export function backgroundWakeDecision(
  autoSyncEnabled: boolean,
  authenticated: boolean,
  accountAvailable: boolean,
  sessionAvailable: boolean,
  s3Configured: boolean = false,
  s3AutoSyncEnabled: boolean = false,
  httpConfigured: boolean = false
): BackgroundWakeDecision {
  const target = resolveAutoSyncTarget(
    autoSyncEnabled,
    authenticated,
    accountAvailable,
    sessionAvailable,
    s3Configured,
    s3AutoSyncEnabled,
    httpConfigured
  );
  if (target !== AutoSyncTarget.none) {
    return new BackgroundWakeDecision(true, false, target, target);
  }
  return new BackgroundWakeDecision(
    false,
    true,
    noTargetReason(
      autoSyncEnabled,
      authenticated,
      accountAvailable,
      sessionAvailable,
      s3AutoSyncEnabled,
      true
    ),
    AutoSyncTarget.none
  );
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

// Owns the WorkScheduler registration for background sync. Registration follows
// the shared auto-sync target (HTTP owns the run when configured and enabled; S3
// only takes over when HTTP does not claim it and never masks a missing HTTP
// session). HarmonyOS enforces a minimum repeat cycle from control-policy
// sync.backgroundFloorMinutes.harmony and may clamp it upward.
// Android counterpart: sync/SyncWorkScheduler + BackgroundSyncWorker.
import { common } from '@kit.AbilityKit';
import { workScheduler } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  BackgroundSyncDecision,
  backgroundSyncDecision,
  backgroundSyncWorkSpec,
  BackgroundSyncWorkSpec,
  BACKGROUND_SYNC_NETWORK_ANY,
  BACKGROUND_SYNC_IMMEDIATE_WORK_ID
} from '../data/BackgroundSyncPolicy';
import { HttpSettingsStore } from '../data/HttpSettingsStore';
import { S3Preferences } from '../data/S3Preferences';
import { SecureSessionStore } from '../data/SecureSessionStore';

const DOMAIN: number = 0x0000;

export class BackgroundSyncRegistration {
  workId: number = 0;
  registered: boolean = false;
  repeatCycleTime: number = 0;
  networkType: string = '';
  isRepeat: boolean = false;
  isPersisted: boolean = false;
  matchesRequirements: boolean = false;
}

export class BackgroundSyncScheduler {
  private static instance: BackgroundSyncScheduler | undefined = undefined;
  private context: common.Context | undefined = undefined;
  private s3Preferences: S3Preferences = S3Preferences.shared();

  static shared(): BackgroundSyncScheduler {
    if (BackgroundSyncScheduler.instance === undefined) {
      BackgroundSyncScheduler.instance = new BackgroundSyncScheduler();
    }
    return BackgroundSyncScheduler.instance;
  }

  async initialize(context: common.Context): Promise<void> {
    this.context = context;
    await HttpSettingsStore.shared().initialize(context);
    await this.s3Preferences.initialize(context);
  }

  async reconcile(): Promise<BackgroundSyncDecision> {
    const settings = HttpSettingsStore.shared();
    if (this.context !== undefined) {
      await this.s3Preferences.initialize(this.context);
    }
    const autoSyncEnabled = await settings.getAutoSyncEnabled();
    const authenticated = await settings.isAuthenticated();
    const httpConfigured = (await settings.getServerUrl()).trim().length > 0;
    const account = await settings.getAccount();
    let sessionAvailable = false;
    if (authenticated && account !== undefined) {
      const secure = await SecureSessionStore.shared().read();
      sessionAvailable = secure.found && secure.error.length === 0;
    }
    const s3Configured = (await this.s3Preferences.loadConfig()) !== undefined;
    const s3AutoSyncEnabled = await this.s3Preferences.getAutoSyncEnabled();
    // One wake-up must resolve to exactly one transport; the shared policy keeps
    // HTTP and S3 from both running for the same schedule.
    const decision = backgroundSyncDecision(
      autoSyncEnabled,
      authenticated,
      account !== undefined,
      sessionAvailable,
      s3Configured,
      s3AutoSyncEnabled,
      httpConfigured
    );
    if (decision.shouldRegister) {
      const registration = await this.registration();
      if (!registration.registered) {
        this.start();
      } else if (!registration.matchesRequirements) {
        this.cancel();
        this.start();
      }
    } else if (decision.shouldCancel) {
      // A missing secret can be temporary (locked device, first unlock). Keep the
      // registered work so the next wake-up can retry, but only while S3 auto-sync
      // is actually on.
      const s3AutoSyncEnabled = await this.s3Preferences.getAutoSyncEnabled();
      if (!s3AutoSyncEnabled || !await this.s3Preferences.hasStoredConfig()) {
        this.cancel();
      }
    }
    return decision;
  }

  requestImmediateSync(): void {
    // One-shot wake used after a completion that should sync now; not persisted
    // because the regular repeating work item remains the durable retry path.
    const spec = backgroundSyncWorkSpec();
    try {
      workScheduler.startWork({
        workId: BACKGROUND_SYNC_IMMEDIATE_WORK_ID,
        bundleName: spec.bundleName,
        abilityName: spec.abilityName,
        isPersisted: false,
        networkType: workScheduler.NetworkType.NETWORK_TYPE_ANY,
        isRepeat: false,
        parameters: {
          purpose: spec.purpose
        }
      });
      hilog.info(DOMAIN, 'QinghuiWorkScheduler', 'immediate sync requested workId=%{public}d', BACKGROUND_SYNC_IMMEDIATE_WORK_ID);
    } catch (error) {
      const businessError = error as BusinessError;
      hilog.warn(
        DOMAIN,
        'QinghuiWorkScheduler',
        'immediate sync skipped code=%{public}d message=%{public}s',
        typeof businessError.code === 'number' ? businessError.code : -1,
        businessError.message
      );
    }
  }

  start(): void {
    try {
      workScheduler.startWork(this.workInfo());
      hilog.info(
        DOMAIN,
        'QinghuiWorkScheduler',
        'registered workId=%{public}d cycleMs=%{public}d network=%{public}s persisted=true',
        backgroundSyncWorkSpec().workId,
        backgroundSyncWorkSpec().repeatCycleTime,
        backgroundSyncWorkSpec().networkType
      );
    } catch (error) {
      const businessError = error as BusinessError;
      hilog.error(
        DOMAIN,
        'QinghuiWorkScheduler',
        'register failed workId=%{public}d code=%{public}d message=%{public}s',
        backgroundSyncWorkSpec().workId,
        typeof businessError.code === 'number' ? businessError.code : -1,
        businessError.message
      );
    }
  }

  cancel(): void {
    try {
      workScheduler.stopWork(this.workInfo(), true);
      hilog.info(
        DOMAIN,
        'QinghuiWorkScheduler',
        'cancelled workId=%{public}d',
        backgroundSyncWorkSpec().workId
      );
    } catch (error) {
      const businessError = error as BusinessError;
      hilog.warn(
        DOMAIN,
        'QinghuiWorkScheduler',
        'cancel skipped workId=%{public}d code=%{public}d message=%{public}s',
        backgroundSyncWorkSpec().workId,
        typeof businessError.code === 'number' ? businessError.code : -1,
        businessError.message
      );
    }
  }

  releaseCurrent(workId: number = backgroundSyncWorkSpec().workId): void {
    // Called after one execution with stopWork(..., false): false releases only
    // the current run, keeping the repeating registration for future wakes.
    try {
      const info = this.workInfo();
      info.workId = workId;
      workScheduler.stopWork(info, false);
      hilog.info(
        DOMAIN,
        'QinghuiWorkScheduler',
        'released current execution workId=%{public}d',
        workId
      );
    } catch (error) {
      const businessError = error as BusinessError;
      hilog.warn(
        DOMAIN,
        'QinghuiWorkScheduler',
        'release current skipped workId=%{public}d code=%{public}d message=%{public}s',
        workId,
        typeof businessError.code === 'number' ? businessError.code : -1,
        businessError.message
      );
    }
  }

  async registration(): Promise<BackgroundSyncRegistration> {
    const spec = backgroundSyncWorkSpec();
    const result = new BackgroundSyncRegistration();
    result.workId = spec.workId;
    result.repeatCycleTime = spec.repeatCycleTime;
    result.networkType = spec.networkType;
    result.isRepeat = spec.isRepeat;
    result.isPersisted = spec.isPersisted;
    // getWorkStatus throws when the work id is unknown; any error is treated as
    // "not registered" so reconcile can start it again.
    try {
      const info = await workScheduler.getWorkStatus(spec.workId);
      result.registered = true;
      result.repeatCycleTime = typeof info.repeatCycleTime === 'number'
        ? info.repeatCycleTime
        : spec.repeatCycleTime;
      result.isRepeat = info.isRepeat === true;
      result.isPersisted = info.isPersisted === true;
      result.networkType = info.networkType === workScheduler.NetworkType.NETWORK_TYPE_ANY
        ? BACKGROUND_SYNC_NETWORK_ANY
        : `${info.networkType}`;
      // The platform may clamp the cycle upward; a longer cycle is fine, but a
      // missing repeat/persistence/network match requires re-registration.
      result.matchesRequirements = result.repeatCycleTime >= spec.repeatCycleTime &&
        result.isRepeat &&
        result.isPersisted &&
        result.networkType === spec.networkType;
      hilog.info(
        DOMAIN,
        'QinghuiWorkScheduler',
        'status workId=%{public}d registered=true repeat=%{public}s persisted=%{public}s',
        spec.workId,
        String(result.isRepeat),
        String(result.isPersisted)
      );
    } catch (error) {
      const businessError = error as BusinessError;
      hilog.info(
        DOMAIN,
        'QinghuiWorkScheduler',
        'status workId=%{public}d registered=false code=%{public}d',
        spec.workId,
        typeof businessError.code === 'number' ? businessError.code : -1
      );
    }
    return result;
  }

  private workInfo(): workScheduler.WorkInfo {
    const spec: BackgroundSyncWorkSpec = backgroundSyncWorkSpec();
    return {
      workId: spec.workId,
      bundleName: spec.bundleName,
      abilityName: spec.abilityName,
      isPersisted: spec.isPersisted,
      networkType: spec.networkType === BACKGROUND_SYNC_NETWORK_ANY
        ? workScheduler.NetworkType.NETWORK_TYPE_ANY
        : workScheduler.NetworkType.NETWORK_TYPE_ANY,
      repeatCycleTime: spec.repeatCycleTime,
      isRepeat: spec.isRepeat,
      parameters: {
        purpose: spec.purpose
      }
    };
  }
}

// Account lifecycle and HTTP sync orchestration for HarmonyOS. A run restores pending deletions,
// pulls pages until the server cursor is exhausted, then pushes organizer rows and dirty tasks
// parent-first; the server revision is the only durable cursor (docs/API.md).
// Session changes are serialized by SyncProcessLock + sessionChanging and always clear local rows
// before writing the new session, so workspaces never mix (docs/USER_SYSTEM.md). Conflict
// snapshots are stored, never silently overwritten. Counterpart: Android sync/HttpSyncClient.kt.
import { syncCategories } from './CategorySync';
import { readRestoreIntent } from './TaskRestoreLogic';
import { canonicalBoardColumn } from './TaskBoardLogic';
import { tasksWithParentsFirst } from './ListTemplateLogic';
import { OrganizerSync, pendingNewIds } from './OrganizerSync';
import { BoardColumn, BoardColumnsData, OrganizerKind, OrganizerPending } from './OrganizerModels';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  AuthFormInput,
  AuthFormMode,
  firstLoginNeedsMergeChoice,
  normalizeServerUrl,
  sessionExpiredText
} from './AuthFormLogic';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import {
  ConflictSnapshot,
  FiltersRequestJson,
  MetadataFolderJson,
  MetadataResponseJson,
  MetadataKanbanStatusJson,
  MetadataTagJson,
  PullChangeJson,
  PushConflictJson,
  PushMutationJson,
  PushRequestJson,
  SavedFilterJson,
  SyncAccount,
  SyncAccountState,
  SyncOutcome,
  SyncSession,
  SyncTaskStatus,
  TaskApiJson
} from './HttpSyncModels';
import {
  HttpErrorKind,
  HttpSyncClient,
  HttpSyncError,
  PushHttpResult
} from './HttpSyncClient';
import { HttpSettingsStore } from './HttpSettingsStore';
import { SecureSessionStore } from './SecureSessionStore';
import { SessionOwner } from './SessionOwner';
import {
  filterFromRemote,
  filterToRemote,
  remoteCategory,
  remoteFolder,
  remoteProject,
  taskApiHasPurgedAt,
  taskFromApiJson,
  taskToApiJson
} from './TaskHttpMapper';
import {
  parseStoredConflict,
  RemoteApplyDecision,
  remoteApplyDecision,
  remoteReplacementTask,
  serializeConflict
} from './SyncConflictLogic';
import {
  pullAdvance,
  applyPullPage,
  pushMutationCanSettle,
  shouldPushTask,
  stableMutationId,
  syncSummaryText
} from './SyncCursorLogic';
import { ProjectFolder, TaskProject, TaskTag } from './TaskModels';
import { TaskRepository } from './TaskRepository';
import { SavedTaskFilter } from './TaskFilterLogic';
import { publishTaskChanged } from './TaskChangeBus';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { ExternalCalendarCache } from './ExternalCalendarCache';
import { publishExternalCalendarChanged } from './ExternalCalendarChangeBus';
import { AgentRuntimeHost } from '../agent/AgentRuntimeHost';
import {
  AutoSyncTarget,
  backgroundPostRunAction,
  BackgroundPostRunAction,
  backgroundWakeDecision,
  BackgroundWakeDecision,
  resolveAutoSyncTarget
} from './BackgroundSyncPolicy';
import { SyncProcessLease, SyncProcessLock } from './SyncProcessLock';
import { SyncRunCoordinator } from './SyncRunCoordinator';
import { BackgroundSyncScheduler } from '../workscheduler/BackgroundSyncScheduler';
import { ReminderService } from '../reminders/ReminderService';
import { S3Preferences } from './S3Preferences';
import { runS3Exclusive } from './S3BackupService';
import { S3Config } from './RemoteStoreTransport';

const EXTERNAL_LOG_DOMAIN: number = 0x0000;

const MAX_PULL_PAGES: number = QhControlPolicy.syncPullMaxPages;
const AUTO_SYNC_INTERVAL_MS: number = QhControlPolicy.syncForegroundThrottleSeconds * 1000;

export type SyncStatusListener = (outcome: SyncOutcome) => void;

export class AuthOperationResult {
  requiresSwitchConfirmation: boolean = false;
  requiresFirstLoginMerge: boolean = false;
  requiresOfflineLogoutConfirmation: boolean = false;
  requiresOfflineSwitchConfirmation: boolean = false;
  sessionActive: boolean = false;
  outcome: SyncOutcome = new SyncOutcome();
  message: string = '';

  constructor(
    requiresSwitchConfirmation: boolean = false,
    sessionActive: boolean = false,
    outcome: SyncOutcome = new SyncOutcome(),
    message: string = '',
    requiresOfflineLogoutConfirmation: boolean = false,
    requiresOfflineSwitchConfirmation: boolean = false
  ) {
    this.requiresSwitchConfirmation = requiresSwitchConfirmation;
    this.sessionActive = sessionActive;
    this.outcome = outcome;
    this.message = message;
    this.requiresOfflineLogoutConfirmation = requiresOfflineLogoutConfirmation;
    this.requiresOfflineSwitchConfirmation = requiresOfflineSwitchConfirmation;
  }
}

class PendingFirstLoginMerge {
  readonly session: SyncSession;
  readonly serverUrl: string;

  constructor(session: SyncSession, serverUrl: string) {
    this.session = session;
    this.serverUrl = serverUrl;
  }
}

class PendingOfflineSwitch {
  readonly session: SyncSession;
  readonly serverUrl: string;

  constructor(session: SyncSession, serverUrl: string) {
    this.session = session;
    this.serverUrl = serverUrl;
  }
}

class RestorePushResult {
  readonly revision: number;
  readonly restored: boolean;
  readonly conflict: boolean;

  constructor(revision: number, restored: boolean, conflict: boolean) {
    this.revision = revision;
    this.restored = restored;
    this.conflict = conflict;
  }
}

function taskDtoDeleted(dto: TaskApiJson): boolean {
  return typeof dto.deletedAt === 'string' && dto.deletedAt.length > 0;
}

function taskDtoPurged(dto: TaskApiJson): boolean {
  return taskDtoDeleted(dto) && typeof dto.purgedAt === 'string' && dto.purgedAt.length > 0;
}

function finiteRevision(value: number | undefined): number {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0
    ? Math.floor(value)
    : 0;
}

function asHttpError(error: Object): HttpSyncError | undefined {
  return error instanceof HttpSyncError ? error as HttpSyncError : undefined;
}

export class SyncEngine {
  private static instance: SyncEngine | undefined = undefined;
  private settings: HttpSettingsStore = HttpSettingsStore.shared();
  private secure: SecureSessionStore = SecureSessionStore.shared();
  private repository: TaskRepository = TaskRepository.shared();
  private externalCache: ExternalCalendarCache = ExternalCalendarCache.shared();
  private backgroundScheduler: BackgroundSyncScheduler = BackgroundSyncScheduler.shared();
  private s3Preferences: S3Preferences = S3Preferences.shared();
  private processLock: SyncProcessLock = SyncProcessLock.shared();
  private syncCoordinator: SyncRunCoordinator = new SyncRunCoordinator();
  private context: common.Context | undefined = undefined;
  private initializing: Promise<void> | undefined = undefined;
  private initialized: boolean = false;
  private sessionChanging: boolean = false;
  private pendingFirstLoginMerge: PendingFirstLoginMerge | undefined = undefined;
  private pendingOfflineSwitch: PendingOfflineSwitch | undefined = undefined;
  private lastAutoSyncAt: number = 0;
  private listeners: SyncStatusListener[] = [];

  static shared(): SyncEngine {
    if (SyncEngine.instance === undefined) {
      SyncEngine.instance = new SyncEngine();
    }
    return SyncEngine.instance;
  }

  async initialize(
    context: common.Context,
    restoreBackgroundWork: boolean = true
  ): Promise<void> {
    this.context = context;
    if (this.initialized) {
      return;
    }
    if (this.initializing !== undefined) {
      await this.initializing;
      return;
    }
    const initializing = this.initializeStores(context, restoreBackgroundWork);
    this.initializing = initializing;
    try {
      await initializing;
      this.initialized = true;
    } finally {
      this.initializing = undefined;
    }
  }

  private async initializeStores(
    context: common.Context,
    restoreBackgroundWork: boolean
  ): Promise<void> {
    await this.repository.initialize(context);
    await this.settings.initialize(context);
    await this.s3Preferences.initialize(context);
    await this.externalCache.initialize(context);
    await this.backgroundScheduler.initialize(context);
    if (restoreBackgroundWork) {
      await this.backgroundScheduler.reconcile();
    }
  }

  subscribe(listener: SyncStatusListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unsubscribe(listener: SyncStatusListener): void {
    this.listeners = this.listeners.filter((item: SyncStatusListener) => item !== listener);
  }

  private publish(outcome: SyncOutcome): void {
    this.persistSyncSummary(outcome).catch(() => {});
    const listeners = this.listeners.slice();
    listeners.forEach((listener: SyncStatusListener) => listener(outcome));
  }

  private async pushWithRetry(
    client: HttpSyncClient,
    token: string,
    payload: PushRequestJson
  ): Promise<PushHttpResult> {
    let lastError: Error | undefined = undefined;
    for (let attempt = 0; attempt <= QhControlPolicy.syncMaxRetries; attempt += 1) {
      try {
        return await client.push(token, payload);
      } catch (error) {
        const thrown = error instanceof Error ? error : new Error(String(error));
        lastError = thrown;
        const httpError = asHttpError(thrown);
        const retryable = httpError !== undefined &&
          [HttpErrorKind.network, HttpErrorKind.rateLimited, HttpErrorKind.server].indexOf(httpError.kind) >= 0;
        if (!retryable || attempt >= QhControlPolicy.syncMaxRetries) {
          throw thrown;
        }
        await new Promise<void>((resolve: () => void) => {
          setTimeout(resolve, 200 * (attempt + 1));
        });
      }
    }
    throw lastError ?? new Error('push failed');
  }

  private async clearLocalAccountData(requireSynced: boolean): Promise<boolean> {
    const cleared = await this.repository.clearAllLocalAccountData(requireSynced);
    if (cleared && QhControlPolicy.stateCancelNotificationsAfterClear) {
      if (this.context !== undefined) {
        await ReminderService.shared().initializeBackground(this.context);
      }
      await ReminderService.shared().cancelAll();
    }
    return cleared;
  }

  private async persistSyncSummary(outcome: SyncOutcome): Promise<void> {
    if ([SyncTaskStatus.success, SyncTaskStatus.conflict, SyncTaskStatus.offline,
      SyncTaskStatus.failed].indexOf(outcome.status) < 0) {
      return;
    }
    const at = Date.now();
    await this.settings.setLastSyncStatus(syncSummaryText(
      outcome.status,
      outcome.message,
      outcome.pulled,
      outcome.pushed,
      outcome.conflicts
    ));
    await this.settings.setLastSyncAt(at);
  }

  private requireContext(): common.Context {
    if (this.context === undefined) {
      throw new Error('Sync engine is not initialized');
    }
    return this.context;
  }

  async accountState(): Promise<SyncAccountState> {
    const account = await this.settings.getAccount();
    const authenticated = await this.settings.isAuthenticated();
    return new SyncAccountState(account, authenticated && account !== undefined, '');
  }

  async restoreSession(): Promise<SyncAccountState> {
    const state = await this.accountState();
    if (state.account === undefined || !state.authenticated || this.sessionChanging) { return state; }

    // Read a coherent address, account and credential. Release before the request.
    const lease = await this.processLock.tryAcquire(this.requireContext());
    if (!lease.acquired) { return this.accountState(); }
    let account: SyncAccount;
    let owner: SessionOwner;
    let deviceId: string;
    try {
      const current = await this.accountState();
      if (current.account === undefined || !current.authenticated || this.sessionChanging) { return current; }
      account = current.account;
      const secure = await this.secure.read();
      if (secure.error) { return new SyncAccountState(account, false, secure.error); }
      owner = new SessionOwner(account, await this.settings.getServerUrl(), secure.found ? secure.token : '');
      deviceId = await this.settings.getDeviceId();
    } finally {
      lease.release();
    }
    if (owner.token.length === 0) {
      const expired = await this.expireSessionOwner(owner);
      return expired ? new SyncAccountState(account, false, sessionExpiredText()) : this.accountState();
    }
    try {
      const me = await new HttpSyncClient(owner.serverUrl, deviceId).me(owner.token);
      if ((typeof me.userId === 'string' && me.userId !== owner.userId) ||
          (typeof me.workspaceId === 'string' && me.workspaceId !== owner.workspaceId)) {
        return this.accountState();
      }
      return await this.withCurrentSession(async (current: SessionOwner, currentAccount: SyncAccount): Promise<SyncAccountState | undefined> => {
        if (!owner.matches(current)) { return undefined; }
        const refreshed = new SyncAccount(
          currentAccount.userId, currentAccount.email,
          typeof me.displayName === 'string' ? me.displayName : currentAccount.displayName,
          currentAccount.workspaceId,
          typeof me.workspaceName === 'string' ? me.workspaceName : currentAccount.workspaceName,
          Math.max(currentAccount.revision, finiteRevision(me.revision))
        );
        await this.settings.setAccount(refreshed, true);
        return new SyncAccountState(refreshed, true, '');
      }) ?? await this.accountState();
    } catch (error) {
      const httpError = asHttpError(error);
      if (httpError !== undefined && httpError.kind === HttpErrorKind.unauthorized) {
        const expired = await this.expireSessionOwner(owner);
        return expired ? new SyncAccountState(account, false, sessionExpiredText()) : this.accountState();
      }
      const message = httpError !== undefined && httpError.kind === HttpErrorKind.network
        ? '网络暂不可用，当前账号可继续离线使用。'
        : '账号状态暂时无法刷新，可稍后同步重试。';
      return await this.withCurrentSession(async (current: SessionOwner, currentAccount: SyncAccount): Promise<SyncAccountState | undefined> =>
        owner.matches(current) ? new SyncAccountState(currentAccount, true, message) : undefined) ?? await this.accountState();
    }
  }

  private async withCurrentSession<T>(
    operation: (owner: SessionOwner, account: SyncAccount) => Promise<T | undefined>
  ): Promise<T | undefined> {
    if (this.sessionChanging) { return undefined; }
    // Re-read account and token under the process lock so an account switch cannot act on the old
    // workspace between the check and the write.
    const lease = await this.processLock.tryAcquire(this.requireContext());
    if (!lease.acquired) { return undefined; }
    try {
      const state = await this.accountState();
      if (this.sessionChanging || state.account === undefined || !state.authenticated) { return undefined; }
      const address = await this.settings.getServerUrl();
      const secure = await this.secure.read();
      if (secure.error) { return undefined; }
      const owner = new SessionOwner(state.account, address, secure.found ? secure.token : '');
      return await operation(owner, state.account);
    } finally {
      lease.release();
    }
  }

  private async expireSessionOwner(owner: SessionOwner): Promise<boolean> {
    return await this.withCurrentSession(async (current: SessionOwner): Promise<boolean> => {
      if (!owner.matches(current)) { return false; }
      await this.clearExpiredSession();
      return true;
    }) ?? false;
  }

  private async changeSession(operation: () => Promise<AuthOperationResult>): Promise<AuthOperationResult> {
    if (this.sessionChanging) { throw new Error('Another account operation is in progress'); }
    // Login/logout/switch are mutually exclusive; helpers also check this flag before writing.
    this.sessionChanging = true;
    try {
      return await operation();
    } finally {
      this.sessionChanging = false;
      // Login, logout and account switches all change which workspace the Agent may read.
      AgentRuntimeHost.shared().refreshExternalCalendar();
    }
  }

  private async writeSession(operation: () => Promise<void>): Promise<void> {
    const lease = await this.processLock.tryAcquire(this.requireContext());
    if (!lease.acquired) {
      throw new HttpSyncError(HttpErrorKind.network, 'Sync owns the session state', 0, '', '正在同步，请稍后再试。');
    }
    try {
      await operation();
    } finally {
      lease.release();
    }
  }

  private async client(): Promise<HttpSyncClient> {
    const serverUrl = await this.settings.getServerUrl();
    const deviceId = await this.settings.getDeviceId();
    return new HttpSyncClient(serverUrl, deviceId);
  }

  private async clearExpiredSession(): Promise<void> {
    try {
      await this.secure.clear();
    } catch (error) {
      // The local account is marked signed out even if secure storage cleanup fails.
    }
    try {
      AgentRuntimeHost.shared().clearExternalCalendarSnapshot();
      await this.externalCache.clearAll();
      hilog.info(EXTERNAL_LOG_DOMAIN, 'QinghuiExternal',
        'external cache cleared reason=session-expired');
    } catch (error) {
      // Task data remains isolated even if the optional external cache cannot be cleared.
    }
    await this.settings.markSessionExpired();
    this.backgroundScheduler.cancel();
    publishExternalCalendarChanged();
  }

  private async hasUnsyncedData(): Promise<boolean> {
    if (await this.repository.dirtyTaskCount() > 0) {
      return true;
    }
    if (await this.repository.dirtyCategoryCount() > 0 || await this.repository.dirtyTaskFilterCount() > 0) {
      return true;
    }
    return (await this.repository.getConflictedTasks()).length > 0 ||
      (await this.repository.pendingOrganization()).length > 0;
  }

  private async reconcileRemindersAfterAccountClear(): Promise<void> {
    try {
      await ReminderService.shared().reconcile(false);
    } catch (_) {
    }
  }

  async authenticate(mode: string, input: AuthFormInput, switchConfirmed: boolean): Promise<AuthOperationResult> {
    return this.changeSession(() => this.authenticateOnce(mode, input, switchConfirmed));
  }

  private async authenticateOnce(
    mode: string,
    input: AuthFormInput,
    switchConfirmed: boolean
  ): Promise<AuthOperationResult> {
    if (this.pendingFirstLoginMerge !== undefined || this.pendingOfflineSwitch !== undefined) {
      throw new Error('请先选择本机任务的处理方式');
    }
    const serverUrl = normalizeServerUrl(input.serverUrl);
    if (serverUrl.length === 0) {
      throw new HttpSyncError(
        HttpErrorKind.validation,
        'Server URL is empty',
        0,
        '',
        '请先填写清辉服务器地址。'
      );
    }
    const current = await this.settings.getAccount();
    const currentAuthenticated = await this.settings.isAuthenticated();
    const email = input.email.trim().toLowerCase();
    const currentServer = normalizeServerUrl(await this.settings.getServerUrl());
    const changesAccount = current !== undefined &&
      QhInteractionRules.accountIdentityChanges(current.email, currentServer, email, serverUrl);
    if (changesAccount && !switchConfirmed) {
      return new AuthOperationResult(
        true,
        false,
        new SyncOutcome(),
        QhInteractionRules.accountSwitchConfirmBody
      );
    }
    let preSyncFailure = false;
    let preSyncError = '';
    if (changesAccount) {
      if (!currentAuthenticated) {
        preSyncFailure = true;
        preSyncError = '旧账号会话已失效';
      } else {
        try {
          const syncOutcome = await this.syncNow(false);
          const syncFailed = syncOutcome.status !== SyncTaskStatus.success;
          const unsynced = await this.hasUnsyncedData();
          preSyncFailure = QhInteractionRules.accountSyncRequiresRiskConfirmation(
            syncFailed,
            syncOutcome.conflicts,
            unsynced
          );
          if (preSyncFailure) {
            preSyncError = syncFailed
              ? (syncOutcome.message.length > 0
                ? syncOutcome.message : QhInteractionRules.accountOfflineDefaultDetail)
              : QhInteractionRules.accountOfflinePendingDetail;
          }
        } catch (error) {
          preSyncFailure = true;
          preSyncError = error instanceof HttpSyncError
            ? (error as HttpSyncError).userMessage
            : '旧服务器暂时无法连接';
        }
      }
    }
    const deviceId = await this.settings.getDeviceId();
    const deviceName = await this.settings.getDeviceName();
    const client = new HttpSyncClient(serverUrl, deviceId);
    const oldClient = changesAccount ? await this.client() : undefined;
    let oldToken = '';
    if (changesAccount) {
      const oldSecure = await this.secure.read();
      oldToken = oldSecure.found ? oldSecure.token : '';
    }
    const session = mode === AuthFormMode.register
      ? await client.register(email, input.password, input.displayName, deviceName)
      : await client.login(email, input.password, deviceName);

    const localTaskCount = current === undefined && mode !== AuthFormMode.register
      ? (await this.repository.getAllTasks(false)).length
      : 0;
    if (firstLoginNeedsMergeChoice(mode, current !== undefined, localTaskCount)) {
        this.pendingFirstLoginMerge = new PendingFirstLoginMerge(session, serverUrl);
        const result = new AuthOperationResult(
          false,
          false,
          new SyncOutcome(),
          '请选择本机任务的处理方式。'
        );
        result.requiresFirstLoginMerge = true;
        return result;
    }

    if (changesAccount && preSyncFailure) {
      this.pendingOfflineSwitch = new PendingOfflineSwitch(session, serverUrl);
      const result = new AuthOperationResult(
        false,
        false,
        new SyncOutcome(),
        QhInteractionRules.accountOfflineMessage('切换', preSyncError),
        false,
        true
      );
      return result;
    }

    try {
      await this.writeSession(async () => {
        if (changesAccount && !await this.clearLocalAccountData(true)) {
          throw new HttpSyncError(HttpErrorKind.network, 'Local changes after account sync', 0, '',
            '旧账号刚有新改动，请同步后再切换。');
        }
        if (changesAccount) {
          await this.reconcileRemindersAfterAccountClear();
        }
        // Never leave an old credential active when moving to a different server.
        await this.settings.markSessionExpired();
        if (changesAccount) {
          this.backgroundScheduler.cancel();
          AgentRuntimeHost.shared().clearExternalCalendarSnapshot();
          await this.externalCache.clearAll();
          hilog.info(EXTERNAL_LOG_DOMAIN, 'QinghuiExternal', 'external cache cleared reason=account-switch');
          publishExternalCalendarChanged();
          await this.settings.clearActiveAccount(true);
        } else if (current === undefined) {
          await this.settings.setLastRevision(0);
        }
        await this.secure.save(session.token);
        await this.settings.setServerUrl(serverUrl);
        await this.settings.setAccount(session.account, true);
      });
    } catch (error) {
      try { await client.logout(session.token); } catch (_) {}
      throw error as Error;
    }
    if (oldClient !== undefined && oldToken.length > 0) {
      oldClient.logout(oldToken).catch(() => {});
    }
    const outcome = await this.syncNow(false);
    await this.backgroundScheduler.reconcile();
    return new AuthOperationResult(false, true, outcome, outcome.message);
  }

  async resolveFirstLoginMerge(mergeLocal: boolean): Promise<AuthOperationResult> {
    return this.changeSession(() => this.resolveFirstLoginMergeOnce(mergeLocal));
  }

  private async resolveFirstLoginMergeOnce(mergeLocal: boolean): Promise<AuthOperationResult> {
    const pending = this.pendingFirstLoginMerge;
    if (pending === undefined) {
      throw new Error('没有待处理的本机任务');
    }
    const client = new HttpSyncClient(pending.serverUrl, await this.settings.getDeviceId());
    try {
      await this.writeSession(async () => {
        await this.settings.markSessionExpired();
        await this.settings.setLastRevision(0);
        await this.secure.save(pending.session.token);
        await this.settings.setServerUrl(pending.serverUrl);
        await this.settings.setAccount(pending.session.account, true);
        if (!mergeLocal && !await this.clearLocalAccountData(false)) {
          throw new HttpSyncError(HttpErrorKind.network, 'Local data could not be cleared', 0, '',
            '无法清理本机任务，登录已取消，本机数据未改变。');
        }
        if (!mergeLocal) {
          await this.reconcileRemindersAfterAccountClear();
        }
      });
    } catch (error) {
      try { await client.logout(pending.session.token); } catch (_) {}
      throw error as Error;
    }
    this.pendingFirstLoginMerge = undefined;
    const outcome = await this.syncNow(false);
    await this.backgroundScheduler.reconcile();
    return new AuthOperationResult(false, true, outcome, outcome.message);
  }

  async cancelFirstLoginMerge(): Promise<void> {
    const pending = this.pendingFirstLoginMerge;
    this.pendingFirstLoginMerge = undefined;
    if (pending === undefined) {
      return;
    }
    const client = new HttpSyncClient(pending.serverUrl, await this.settings.getDeviceId());
    try {
      await client.logout(pending.session.token);
    } catch (_) {
    }
  }

  async logout(): Promise<AuthOperationResult> {
    return this.changeSession(() => this.logoutOnce());
  }

  private async logoutOnce(): Promise<AuthOperationResult> {
    const account = await this.settings.getAccount();
    if (account === undefined) {
      await this.writeSession(async () => {
        this.backgroundScheduler.cancel();
        await this.clearLocalAccountData(false);
        await this.reconcileRemindersAfterAccountClear();
        AgentRuntimeHost.shared().clearExternalCalendarSnapshot();
        await this.externalCache.clearAll();
        hilog.info(EXTERNAL_LOG_DOMAIN, 'QinghuiExternal',
          'external cache cleared reason=logout-no-account');
        publishExternalCalendarChanged();
        await this.secure.clear();
        await this.settings.clearActiveAccount(true);
      });
      return new AuthOperationResult(false, false, new SyncOutcome(SyncTaskStatus.success, '已退出登录'));
    }
    let token: string = '';
    const authenticated = await this.settings.isAuthenticated();
    if (authenticated) {
      try {
        const outcome = await this.syncNow(false);
        const syncFailed = outcome.status !== SyncTaskStatus.success;
        const unsynced = await this.hasUnsyncedData();
        if (QhInteractionRules.accountSyncRequiresRiskConfirmation(
          syncFailed,
          outcome.conflicts,
          unsynced
        )) {
          const detail = syncFailed
            ? (outcome.message.length > 0
              ? outcome.message : QhInteractionRules.accountOfflineDefaultDetail)
            : QhInteractionRules.accountOfflinePendingDetail;
          return new AuthOperationResult(
            false,
            false,
            outcome,
            QhInteractionRules.accountOfflineMessage('退出', detail),
            true
          );
        }
      } catch (error) {
        const message = error instanceof HttpSyncError
          ? (error as HttpSyncError).userMessage
          : '旧服务器暂时无法连接';
        return new AuthOperationResult(
          false,
          false,
          new SyncOutcome(SyncTaskStatus.offline, message),
          QhInteractionRules.accountOfflineMessage('退出', message),
          true
        );
      }
      const secure = await this.secure.read();
      if (secure.found) { token = secure.token; }
    }
    const oldClient = await this.client();
    await this.writeSession(async () => {
      if (!await this.repository.clearAllLocalAccountData(authenticated)) {
        throw new HttpSyncError(HttpErrorKind.network, 'Local changes after logout sync', 0, '',
          '刚有新改动，请同步后再退出。');
      }
      await this.reconcileRemindersAfterAccountClear();
      this.backgroundScheduler.cancel();
      await this.settings.markSessionExpired();
      await this.secure.clear();
      AgentRuntimeHost.shared().clearExternalCalendarSnapshot();
      await this.externalCache.clearAll();
      hilog.info(EXTERNAL_LOG_DOMAIN, 'QinghuiExternal',
        'external cache cleared reason=logout');
      publishExternalCalendarChanged();
      await this.settings.clearActiveAccount(true);
    });
    if (token) {
      try { await oldClient.logout(token); } catch (_) {}
    }
    const outcome = new SyncOutcome(
      SyncTaskStatus.success,
      QhInteractionRules.accountLogoutSuccess
    );
    this.publish(outcome);
    return new AuthOperationResult(false, false, outcome, outcome.message);
  }

  async forceLogout(): Promise<AuthOperationResult> {
    return this.changeSession(() => this.forceLogoutOnce());
  }

  private async forceLogoutOnce(): Promise<AuthOperationResult> {
    const oldClient = await this.client();
    const oldSecure = await this.secure.read();
    const oldToken = oldSecure.found ? oldSecure.token : '';
    await this.writeSession(async () => {
      this.backgroundScheduler.cancel();
      if (!await this.clearLocalAccountData(false)) {
        throw new HttpSyncError(
          HttpErrorKind.network,
          'Local data could not be cleared',
          0,
          '',
          '无法清理本机旧账号数据，请重新打开应用后再试。'
        );
      }
      await this.reconcileRemindersAfterAccountClear();
      await this.settings.markSessionExpired();
      await this.secure.clear();
      AgentRuntimeHost.shared().clearExternalCalendarSnapshot();
      await this.externalCache.clearAll();
      hilog.info(EXTERNAL_LOG_DOMAIN, 'QinghuiExternal',
        'external cache cleared reason=forced-logout');
      publishExternalCalendarChanged();
      await this.settings.clearActiveAccount(true);
    });
    if (oldToken.length > 0) {
      oldClient.logout(oldToken).catch(() => {});
    }
    const outcome = new SyncOutcome(
      SyncTaskStatus.success,
      QhInteractionRules.accountForcedLogoutSuccess
    );
    this.publish(outcome);
    return new AuthOperationResult(false, false, outcome, outcome.message);
  }

  async confirmOfflineSwitch(): Promise<AuthOperationResult> {
    return this.changeSession(() => this.confirmOfflineSwitchOnce());
  }

  private async confirmOfflineSwitchOnce(): Promise<AuthOperationResult> {
    const pending = this.pendingOfflineSwitch;
    if (pending === undefined) {
      throw new Error('没有待确认的账号切换');
    }
    const oldClient = await this.client();
    const oldSecure = await this.secure.read();
    const oldToken = oldSecure.found ? oldSecure.token : '';
    const client = new HttpSyncClient(pending.serverUrl, await this.settings.getDeviceId());
    try {
      await this.writeSession(async () => {
        if (!await this.clearLocalAccountData(false)) {
          throw new HttpSyncError(
            HttpErrorKind.network,
            'Local data could not be cleared',
            0,
            '',
            '无法清理本机旧账号数据，切换已取消。'
          );
        }
        await this.reconcileRemindersAfterAccountClear();
        this.backgroundScheduler.cancel();
        await this.settings.markSessionExpired();
        await this.secure.clear();
        AgentRuntimeHost.shared().clearExternalCalendarSnapshot();
        await this.externalCache.clearAll();
        hilog.info(EXTERNAL_LOG_DOMAIN, 'QinghuiExternal',
          'external cache cleared reason=forced-account-switch');
        publishExternalCalendarChanged();
        await this.settings.clearActiveAccount(true);
        await this.secure.save(pending.session.token);
        await this.settings.setServerUrl(pending.serverUrl);
        await this.settings.setAccount(pending.session.account, true);
      });
    } catch (error) {
      try { await client.logout(pending.session.token); } catch (_) {}
      throw error as Error;
    }
    this.pendingOfflineSwitch = undefined;
    if (oldToken.length > 0) {
      oldClient.logout(oldToken).catch(() => {});
    }
    const outcome = await this.syncNow(false);
    await this.backgroundScheduler.reconcile();
    return new AuthOperationResult(false, true, outcome, outcome.message);
  }

  async cancelOfflineSwitch(): Promise<void> {
    const pending = this.pendingOfflineSwitch;
    this.pendingOfflineSwitch = undefined;
    if (pending === undefined) {
      return;
    }
    const client = new HttpSyncClient(pending.serverUrl, await this.settings.getDeviceId());
    try { await client.logout(pending.session.token); } catch (_) {}
  }

  async invalidateExpiredSession(serverUrl: string, token: string, workspaceId: string): Promise<boolean> {
    return await this.withCurrentSession(async (current: SessionOwner): Promise<boolean> => {
      if (!current.matchesRequest(serverUrl, token, workspaceId)) { return false; }
      await this.clearExpiredSession();
      const outcome = new SyncOutcome(SyncTaskStatus.authRequired, sessionExpiredText());
      outcome.authExpired = true;
      this.publish(outcome);
      return true;
    }) ?? false;
  }

  async autoSync(): Promise<SyncOutcome> {
    const now = Date.now();
    if (now - this.lastAutoSyncAt < AUTO_SYNC_INTERVAL_MS) {
      return new SyncOutcome(SyncTaskStatus.idle, '');
    }
    const httpAutoSyncEnabled = await this.settings.getAutoSyncEnabled();
    const authenticated = await this.settings.isAuthenticated();
    const httpConfigured = (await this.settings.getServerUrl()).trim().length > 0;
    if (QhControlPolicy.syncHttpConfiguredExclusive && httpConfigured) {
      if (!httpAutoSyncEnabled || !authenticated) {
        return new SyncOutcome(SyncTaskStatus.idle, '');
      }
      this.lastAutoSyncAt = now;
      return this.syncNow(true);
    }
    if (httpAutoSyncEnabled && authenticated) {
      this.lastAutoSyncAt = now;
      return this.syncNow(true);
    }
    if (this.context !== undefined) {
      await this.s3Preferences.initialize(this.context);
    }
    if (!await this.s3Preferences.getAutoSyncEnabled()) {
      return new SyncOutcome(SyncTaskStatus.idle, '');
    }
    const config = await this.s3Preferences.loadConfig();
    if (config === undefined) {
      return new SyncOutcome(SyncTaskStatus.idle, '');
    }
    this.lastAutoSyncAt = now;
    return this.runS3Sync(config);
  }

  async syncNow(foregroundOnly: boolean = false): Promise<SyncOutcome> {
    return this.syncCoordinator.run(() => this.runExclusiveSync(foregroundOnly));
  }

  private async runExclusiveSync(foregroundOnly: boolean): Promise<SyncOutcome> {
    let lease: SyncProcessLease;
    try {
      lease = await this.processLock.tryAcquire(this.requireContext());
    } catch (error) {
      return new SyncOutcome(
        SyncTaskStatus.failed,
        '无法建立同步互斥锁，本次同步已停止；本机任务未受影响。'
      );
    }
    if (!lease.acquired) {
      return new SyncOutcome(
        SyncTaskStatus.idle,
        lease.busy ? '同步已在另一进程中执行，本次已跳过。' : '同步互斥状态不可用，本次已跳过。'
      );
    }
    try {
      return await this.runSync(foregroundOnly);
    } finally {
      lease.release();
    }
  }

  async runBackgroundSync(): Promise<SyncOutcome> {
    if (this.context !== undefined) {
      await this.s3Preferences.initialize(this.context);
    }
    const autoSyncEnabled = await this.settings.getAutoSyncEnabled();
    const authenticated = await this.settings.isAuthenticated();
    const account = await this.settings.getAccount();
    const httpConfigured = (await this.settings.getServerUrl()).trim().length > 0;
    const revisionBefore = await this.settings.getLastRevision();
    let sessionAvailable = false;
    if (authenticated && account !== undefined) {
      const secure = await this.secure.read();
      sessionAvailable = secure.found && secure.error.length === 0;
    }
    const s3Config = await this.s3Preferences.loadConfig();
    const s3AutoSyncEnabled = await this.s3Preferences.getAutoSyncEnabled();
    const target = resolveAutoSyncTarget(
      autoSyncEnabled,
      authenticated,
      account !== undefined,
      sessionAvailable,
      s3Config !== undefined,
      s3AutoSyncEnabled,
      httpConfigured
    );
    if (target === AutoSyncTarget.none) {
      const decision: BackgroundWakeDecision = backgroundWakeDecision(
        autoSyncEnabled,
        authenticated,
        account !== undefined,
        sessionAvailable,
        s3Config !== undefined,
        s3AutoSyncEnabled,
        httpConfigured
      );
      if (decision.shouldCancelWork) {
        const s3AutoSyncEnabled = await this.s3Preferences.getAutoSyncEnabled();
        if (!s3AutoSyncEnabled || !await this.s3Preferences.hasStoredConfig()) {
          this.backgroundScheduler.cancel();
        }
      }
      return new SyncOutcome(SyncTaskStatus.idle, decision.reason);
    }
    if (target === AutoSyncTarget.s3 && s3Config !== undefined) {
      console.info('QH background sync target=s3');
      return this.runS3Sync(s3Config);
    }
    console.info(
      `QH background sync start revision=${revisionBefore} ` +
      `workspace=${account === undefined ? '' : account.workspaceId}`
    );
    const outcome = await this.syncNow(false);
    console.info(
      `QH background sync finish status=${outcome.status} pulled=${outcome.pulled} ` +
      `pushed=${outcome.pushed} conflicts=${outcome.conflicts} revision=${outcome.revision} ` +
      `message=${outcome.message}`
    );
    if (backgroundPostRunAction(outcome.status) === BackgroundPostRunAction.cancelWork) {
      this.backgroundScheduler.cancel();
    }
    return outcome;
  }

  private async runS3Sync(config: S3Config): Promise<SyncOutcome> {
    try {
      const message = await runS3Exclusive(this.requireContext(), config, false);
      await this.s3Preferences.setLastSyncAt(Date.now());
      await this.s3Preferences.setLastSyncStatus(message);
      console.info(`QH s3 sync finish message=${message}`);
      return new SyncOutcome(SyncTaskStatus.success, message);
    } catch (error) {
      const message = error instanceof Error ? error.message : 'S3 同步失败';
      await this.s3Preferences.setLastSyncStatus(message);
      console.error(`QH s3 sync failed message=${message}`);
      return new SyncOutcome(SyncTaskStatus.failed, message);
    }
  }

  private async runSync(foregroundOnly: boolean): Promise<SyncOutcome> {
    if (this.context === undefined) {
      return new SyncOutcome(
        SyncTaskStatus.failed,
        '同步尚未初始化，请重试。'
      );
    }
    const account = await this.settings.getAccount();
    if (account === undefined || !await this.settings.isAuthenticated()) {
      return new SyncOutcome(
        SyncTaskStatus.authRequired,
        '请先登录清辉服务器。'
      );
    }
    const secure = await this.secure.read();
    if (secure.error.length > 0) {
      return new SyncOutcome(SyncTaskStatus.failed, secure.error);
    }
    if (!secure.found) {
      await this.clearExpiredSession();
      return new SyncOutcome(
        SyncTaskStatus.authRequired,
        sessionExpiredText()
      );
    }
    const runningOutcome = new SyncOutcome(SyncTaskStatus.running, '正在同步…');
    this.publish(runningOutcome);
    try {
      const result = await this.executeSync(secure.token, account, foregroundOnly);
      this.publish(result);
      return result;
    } catch (error) {
      const httpError = asHttpError(error);
      if (httpError !== undefined && httpError.kind === HttpErrorKind.unauthorized) {
        await this.clearExpiredSession();
        const expired = new SyncOutcome(
          SyncTaskStatus.authRequired,
          sessionExpiredText()
        );
        expired.authExpired = true;
        this.publish(expired);
        return expired;
      }
      const status = httpError !== undefined && httpError.kind === HttpErrorKind.network
        ? SyncTaskStatus.offline
        : SyncTaskStatus.failed;
      const fallbackMessage = httpError === undefined
        ? '同步失败，任务仍保存在本机，请稍后重试。'
        : httpError.userMessage;
      const failed = new SyncOutcome(status, fallbackMessage);
      failed.revision = await this.settings.getLastRevision();
      this.publish(failed);
      return failed;
    }
  }

  private async pushRestore(
    client: HttpSyncClient,
    token: string,
    taskId: string,
    deviceId: string,
    revision: number
  ): Promise<RestorePushResult> {
    const intent = await this.repository.prepareRestore(taskId);
    if (intent === undefined || intent.baseVersion <= 0) {
      return new RestorePushResult(revision, false, false);
    }
    const mutation: PushMutationJson = {
      mutationId: intent.mutationId, entityType: 'task', entityId: taskId,
      op: 'restore', baseVersion: intent.baseVersion, entity: { projectId: intent.projectId }
    };
    let response: PushHttpResult;
    try {
      response = await this.pushWithRetry(client, token, { baseRevision: revision, deviceId: deviceId, mutations: [mutation] });
    } catch (error) {
      const failure = asHttpError(error as Object);
      if (failure?.status === 409 && failure?.code === 'TASK_PURGED') {
        await this.repository.confirmRestorePurged(taskId, intent);
        return new RestorePushResult(revision, false, false);
      }
      // The destination list is gone or archived: release the row back to the trash instead of
      // retrying a restore that can never succeed.
      if (failure?.status === 404 || failure?.status === 422 || failure?.status === 400) {
        await this.repository.rejectRestoreDestination(taskId, intent);
        throw new HttpSyncError(HttpErrorKind.validation, 'Restore destination refused', failure.status, failure.code,
          '服务器无法还原到原目标。任务仍在最近删除，请重新选择可用清单。');
      }
      throw error as Error;
    }
    const entity = response.conflict ? this.firstConflict(response)?.serverEntity : this.acceptedEntity(taskId, response);
    if (entity === undefined || !pushMutationCanSettle(entity.version)) {
      throw new HttpSyncError(HttpErrorKind.protocol, 'Restore response misses task version', 0, '',
        '还原回执缺少版本，联网后会确认同一次写入。');
    }
    const revisionAfter = Math.max(revision, response.revision);
    if (response.conflict || taskDtoDeleted(entity)) {
      await this.repository.saveConflictSnapshot(taskId, serializeConflict(new ConflictSnapshot(response.revision, entity)));
      return new RestorePushResult(revisionAfter, false, true);
    }
    await this.repository.settleRestore(taskId, intent, entity, response.revision, await this.repository.getTags(), deviceId);
    return new RestorePushResult(revisionAfter, true, false);
  }

  private async executeSync(
    token: string,
    account: SyncAccount,
    foregroundOnly: boolean
  ): Promise<SyncOutcome> {
    const client = await this.client();
    // Order matters: metadata first so category/tag ids exist, restore intents before tombstones
    // so a local restore is not mistaken for a server deletion, then pull, then push.
    const initialMetadata = await client.metadata(token);
    const categoryPushed = initialMetadata.categoryWrites === true
      ? await syncCategories(this.repository, client, token, initialMetadata, await this.settings.getDeviceId()) : 0;
    await this.mergeMetadata(initialMetadata);
    const organizer = new OrganizerSync(this.repository, client, token);
    const organizationPulled = await organizer.pull();

    let revision = await this.settings.getLastRevision();
    const deviceId = await this.settings.getDeviceId();
    let restoreRevision = revision;
    let restoredCount = 0;
    let restoreConflicts = 0;
    // Confirm previously sent restore intents before evaluating any newer tombstones.
    for (const task of await this.repository.pendingRestores(true)) {
      const outcome = await this.pushRestore(client, token, task.id, deviceId, restoreRevision);
      restoreRevision = outcome.revision;
      restoredCount += outcome.restored ? 1 : 0;
      restoreConflicts += outcome.conflict ? 1 : 0;
    }
    let pulled = 0;
    try {
      for (let page = 0; page < MAX_PULL_PAGES; page += 1) {
        const previousRevision = revision;
        const response = await client.pull(token, revision);
        await applyPullPage(response, revision,
          async (change: PullChangeJson, rowRevision: number): Promise<number> => {
            const count = await this.applyPullChange(change, rowRevision);
            pulled += count;
            return count;
          },
          (next: number) => this.settings.setLastRevision(next));
        const advance = pullAdvance(
          previousRevision,
          finiteRevision(response.revision),
          response.hasMore === true,
          page,
          MAX_PULL_PAGES
        );
        revision = advance.revision;
        if (!advance.continuePulling) {
          break;
        }
      }
    } finally {
      // Previously committed rows must become visible even when a later row fails.
      if (pulled > 0) { publishTaskChanged('', 'sync-pull', false); }
    }

    revision = Math.max(revision, restoreRevision);
    let pushed = restoredCount + await organizer.push([OrganizerKind.project, OrganizerKind.tag, OrganizerKind.boardColumns]);
    // Unsent project/tag rows must land before any task that references them, otherwise the
    // server rejects the foreign key; skip such tasks until the next run.
    const pending = await this.repository.pendingOrganization();
    const unsentProjects = pendingNewIds(pending, OrganizerKind.project);
    const unsentTags = pendingNewIds(pending, OrganizerKind.tag);
    let pushConflicts = restoreConflicts;
    const dirtyTasks = tasksWithParentsFirst(await this.repository.getDirtySyncTasks());
    const unconfirmedTasks = new Set<string>();
    for (const task of dirtyTasks) {
      if (task.serverVersion === 0) {
        unconfirmedTasks.add(task.id);
      }
    }
    for (const snapshot of dirtyTasks) {
      // Re-read before pushing: a local edit committed after the query must not be acknowledged
      // with a stale version.
      const latest = await this.repository.getTaskIncludingDeleted(snapshot.id);
      if (latest === undefined || latest.version !== snapshot.version) {
        continue;
      }
      let task = latest;
      if (!shouldPushTask(task) || unsentProjects.has(task.projectId) || unconfirmedTasks.has(task.parentId) ||
        task.tagIds.some((tagId: string) => unsentTags.has(tagId))) {
        continue;
      }
      const intent = readRestoreIntent(task.restoreJson);
      if (intent !== undefined && (task.serverDeleted || intent.baseVersion > 0)) {
        if (unsentProjects.has(intent.projectId)) {
          continue;
        }
        const outcome = await this.pushRestore(client, token, task.id, deviceId, revision);
        revision = outcome.revision;
        if (!outcome.restored) {
          pushConflicts += outcome.conflict ? 1 : 0;
          continue;
        }
        pushed += 1;
        const active = await this.repository.getTaskIncludingDeleted(task.id);
        if (active === undefined || !shouldPushTask(active)) {
          continue;
        }
        task = active;
      }
      const tags = await this.repository.getTags();
      // One mutation per request keeps conflict attribution exact; stableMutationId makes retries
      // idempotent on the server.
      const mutation: PushMutationJson = {
        mutationId: stableMutationId(task),
        entityType: 'task',
        entityId: task.id,
        op: task.deleted ? 'delete' : 'upsert',
        baseVersion: Math.max(0, task.serverVersion),
        entity: taskToApiJson(task, tags, deviceId)
      };
      const payload: PushRequestJson = {
        baseRevision: revision,
        deviceId: deviceId,
        mutations: [mutation]
      };
      const response = await this.pushWithRetry(client, token, payload);
      if (response.conflict) {
        const serverEntity = this.firstConflict(response)?.serverEntity;
        if (serverEntity !== undefined) {
          const observed = !task.deleted && taskDtoDeleted(serverEntity) &&
            await this.repository.observeDeletionForRestore(task.id, finiteRevision(serverEntity.version), response.revision);
          if (!observed) {
            await this.repository.saveConflictSnapshot(task.id,
              serializeConflict(new ConflictSnapshot(response.revision, serverEntity)));
            pushConflicts += 1;
          }
        }
        revision = Math.max(revision, response.revision);
        continue;
      }
      const entity = this.acceptedEntity(task.id, response);
      if (entity !== undefined) {
        if (response.revision > revision) {
          revision = response.revision;
        }
        const serverVersion = finiteRevision(entity.version);
        if (!pushMutationCanSettle(entity.version) || serverVersion < 1) {
          throw new HttpSyncError(
            HttpErrorKind.protocol,
            'Push entity version is missing',
            0,
            '',
            '同步响应缺少有效版本，已保留本机待同步状态。'
          );
        }
        await this.repository.markTaskSynced(
          task.id,
          task.version,
          serverVersion,
          response.revision,
          typeof entity.updatedBy === 'string' ? entity.updatedBy : account.userId,
          taskDtoDeleted(entity), taskDtoPurged(entity), taskApiHasPurgedAt(entity), entity.createdAt
        );
        unconfirmedTasks.delete(task.id);
        pushed += 1;
      } else {
        throw new HttpSyncError(
          HttpErrorKind.protocol,
          'Push accepted without entity echo',
          0,
          '',
          '同步响应缺少任务版本，已停止推送以避免重复。'
        );
      }
    }

    pushed += await organizer.push([OrganizerKind.dayPlan, OrganizerKind.listTemplate]);
    const localFilters = await this.repository.getDirtyTaskFilters();
    const filterPayload: FiltersRequestJson = {
      filters: localFilters.map((filter: SavedTaskFilter) => filterToRemote(filter))
    };
    const filterResponse = await client.syncFilters(token, filterPayload);
    const remoteFilters: SavedTaskFilter[] = [];
    if (!Array.isArray(filterResponse.filters)) { throw new Error('筛选器同步回执不完整'); }
    const filterRows = filterResponse.filters;
    filterRows.forEach((row: SavedFilterJson) => {
      const mapped = filterFromRemote(row);
      if (mapped !== undefined) {
        remoteFilters.push(mapped);
      }
    });
    const receipts = new Map<string, number>();
    remoteFilters.forEach((item: SavedTaskFilter) => { receipts.set(item.id, item.updatedAt); });
    if (localFilters.some((item: SavedTaskFilter) => (receipts.get(item.id) ?? -1) < item.updatedAt)) {
      throw new Error('筛选器同步回执不完整');
    }
    await this.repository.mergeTaskFilters(remoteFilters);

    await this.mergeMetadata(await client.metadata(token));
    const conflicts = await this.repository.getConflictedTasks();
    const remainingDirty = await this.repository.dirtyTaskCount();
    const pendingMetadata = await this.repository.dirtyTaskFilterCount() +
      (initialMetadata.categoryWrites === true ? await this.repository.dirtyCategoryCount() : 0);
    if (pendingMetadata > 0) { throw new Error('分类或筛选器已更新，请重新同步。'); }
    const remainingOrganization = await this.repository.pendingOrganization();
    const organizerConflicts = remainingOrganization.filter((item: OrganizerPending) => item.remote !== undefined);
    const conflictCount = Math.max(pushConflicts, conflicts.length) + organizerConflicts.length;
    pushed += categoryPushed;
    pulled += organizationPulled;
    const template = conflictCount > 0
      ? QhControlPolicy.syncSummaryTemplate
      : QhControlPolicy.syncSummaryTemplateNoConflicts;
    const message = template
      .replace('{pull}', `${pulled}`)
      .replace('{push}', `${pushed}`)
      .replace('{conflicts}', `${conflictCount}`);
    const outcome = new SyncOutcome(
      conflictCount > 0 ? SyncTaskStatus.conflict : SyncTaskStatus.success,
      (remainingDirty > 0 || remainingOrganization.length > 0) && conflictCount === 0
        ? `仍有 ${remainingDirty} 个任务和 ${remainingOrganization.length} 条组织数据等待同步。`
        : message,
      pulled,
      pushed,
      conflictCount,
      revision
    );
    if (outcome.status === SyncTaskStatus.success) {
      const refreshed = await this.settings.getAccount();
      if (refreshed !== undefined) {
        refreshed.revision = Math.max(refreshed.revision, revision);
        await this.settings.setAccount(refreshed, true);
      }
    }
    return outcome;
  }

  private firstConflict(response: PushHttpResult): PushConflictJson | undefined {
    const envelope = response.conflictEnvelope;
    if (envelope === undefined || !Array.isArray(envelope.conflicts) ||
      envelope.conflicts.length === 0) {
      return undefined;
    }
    return envelope.conflicts[0];
  }

  private acceptedEntity(taskId: string, response: PushHttpResult): TaskApiJson | undefined {
    if (response.response === undefined || !Array.isArray(response.response.entities)) {
      return undefined;
    }
    return response.response.entities.find((entity: TaskApiJson) => entity.id === taskId);
  }

  private async applyPullChange(change: PullChangeJson, changeRevision: number): Promise<number> {
    if (!change.entity || !change.entityId) { throw new Error('任务数据不完整'); }
    const entity = change.entity;
    if (entity.id === undefined) { entity.id = change.entityId; }
    if (change.operation === 'delete' && !taskDtoDeleted(entity)) {
      // Older servers send delete changes without a tombstone timestamp; synthesize one so the
      // local row is ordered correctly in the trash.
      entity.deletedAt = entity.updatedAt ?? new Date().toISOString();
    }
    const tags = await this.repository.getTags();
    const deviceId = await this.settings.getDeviceId();
    // Retry the read-decide-write with a fresh local snapshot; the CAS in applyPulledTask fails
    // when a local edit commits in between.
    for (let attempt = 0; attempt < 3; attempt += 1) {
      const existing = await this.repository.getTaskIncludingDeleted(change.entityId);
      if (existing !== undefined) {
        if (taskDtoDeleted(entity) && !existing.deleted &&
          await this.repository.observeDeletionForRestore(existing.id, finiteRevision(entity.version), changeRevision)) {
          return 1;
        }
        const decision = remoteApplyDecision(existing, entity, changeRevision, deviceId);
        if (decision === RemoteApplyDecision.ignore) {
          return 0;
        }
        if (decision === RemoteApplyDecision.acknowledge) {
          await this.repository.acknowledgeSelfChange(
            existing.id,
            finiteRevision(entity.version),
            changeRevision,
            typeof entity.updatedBy === 'string' ? entity.updatedBy : '',
            taskDtoDeleted(entity), taskDtoPurged(entity), taskApiHasPurgedAt(entity), entity.createdAt
          );
          return 1;
        }
        if (decision === RemoteApplyDecision.conflict) {
          const previous = parseStoredConflict(existing.conflictJson);
          if (previous !== undefined && previous.revision >= changeRevision) {
            return 0;
          }
          await this.repository.saveConflictSnapshot(
            existing.id,
            serializeConflict(new ConflictSnapshot(changeRevision, entity))
          );
          return 1;
        }
      }
      const mapped = taskFromApiJson(entity, tags, changeRevision, existing, Date.now());
      if (mapped === undefined) {
        // An unseen legacy tombstone has no title from which to build a local row.
        if (existing === undefined && change.operation === 'delete') { return 0; }
        throw new Error('任务数据不完整');
      }
      if (await this.repository.applyPulledTask(mapped, existing)) {
        return 1;
      }
    }
    throw new Error('任务正在更新，请稍后同步。');
  }

  private async mergeMetadata(metadata: MetadataResponseJson): Promise<void> {
    const projects = Array.isArray(metadata.projects) ? metadata.projects : [];
    const revision = finiteRevision(metadata.revision);
    for (let projectIndex = 0; projectIndex < projects.length; projectIndex += 1) {
      const row = projects[projectIndex];
      const project = remoteProject(row);
      if (project === undefined) {
        continue;
      }
      await this.repository.upsertSyncProject(project, finiteRevision(row.version), revision, row.color ?? '');
      const tags: MetadataTagJson[] = Array.isArray(row.tags) ? row.tags : [];
      for (const tag of tags) {
        if (typeof tag.id !== 'string' || tag.id.length === 0 ||
          typeof tag.name !== 'string' || tag.name.trim().length === 0) {
          continue;
        }
        await this.repository.upsertSyncTag(new TaskTag(tag.id, project.id, tag.name.trim(), tag.color ?? ''),
          finiteRevision(tag.version), revision, finiteRevision(tag.modifiedAt));
      }
    }
    const folders = Array.isArray(metadata.folders) ? metadata.folders : [];
    if (folders.length > 0) {
      const mappedFolders: ProjectFolder[] = [];
      folders.forEach((row: MetadataFolderJson) => {
        const folder = remoteFolder(row);
        if (folder !== undefined) {
          mappedFolders.push(folder);
        }
      });
      await this.repository.upsertSyncFolders(mappedFolders);
    }
    const columns = Array.isArray(metadata.kanbanStatuses) ? metadata.kanbanStatuses : [];
    const byProject = new Map<string, BoardColumn[]>();
    columns.forEach((column: MetadataKanbanStatusJson) => {
      if (typeof column.projectId !== 'string' || typeof column.id !== 'string' || typeof column.name !== 'string') {
        return;
      }
      const group = byProject.get(column.projectId) ?? [];
      group.push({
        id: canonicalBoardColumn(column.id, column.projectId), name: column.name,
        color: column.color ?? '', icon: column.icon ?? '', sort: column.sort ?? 0, isFixed: column.isFixed === true
      });
      byProject.set(column.projectId, group);
    });
    for (const projectId of byProject.keys()) {
      const data: BoardColumnsData = { columns: byProject.get(projectId) ?? [] };
      await this.repository.seedBoardMetadata(projectId, data);
    }
    const categories = (metadata.categories ?? []).concat(metadata.categoryTombstones ?? []);
    for (let categoryIndex = 0; categoryIndex < categories.length; categoryIndex += 1) {
      const row = categories[categoryIndex];
      const category = remoteCategory(row);
      if (category !== undefined) {
        await this.repository.upsertSyncCategory(category);
      }
    }
    const filterRows = Array.isArray(metadata.filters) ? metadata.filters : [];
    const mappedFilters: SavedTaskFilter[] = [];
    filterRows.forEach((row: SavedFilterJson) => {
      const mapped = filterFromRemote(row);
      if (mapped !== undefined) {
        mappedFilters.push(mapped);
      }
    });
    if (mappedFilters.length > 0) {
      try {
        // Filter metadata is best effort: a malformed row must not abort the whole sync run.
        await this.repository.mergeTaskFilters(mappedFilters);
      } catch (error) {
      }
    }
  }

  async resolveConflict(taskId: string, keepLocal: boolean): Promise<SyncOutcome> {
    const task = await this.repository.getTaskIncludingDeleted(taskId);
    if (task === undefined) {
      throw new Error('Conflict task is no longer available');
    }
    const snapshot = parseStoredConflict(task.conflictJson);
    if (snapshot === undefined) {
      throw new Error('Conflict snapshot is invalid');
    }
    if (keepLocal) {
      await this.repository.resolveConflictKeepLocal(
        task,
        finiteRevision(snapshot.serverEntity.version),
        snapshot.revision,
        taskDtoDeleted(snapshot.serverEntity)
      );
    } else {
      const tags = await this.repository.getTags();
      const remote = remoteReplacementTask(task, snapshot, tags);
      if (remote === undefined) {
        throw new Error('Remote conflict entity is invalid');
      }
      await this.repository.resolveConflictUseRemote(remote);
      publishTaskChanged(task.id, 'sync-adopt-remote', false);
    }
    return this.syncNow(false);
  }
}

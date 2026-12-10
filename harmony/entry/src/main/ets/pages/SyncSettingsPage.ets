// Account, sync and backup settings child page. Auth, account switch and logout are
// gated by confirmations; normal logout/switch syncs first, while an offline clear is allowed
// only after explicit confirmation. Android mirror: design/QhSyncSettings.kt
// and sync/SyncController.kt; protocol and session rules: docs/API.md, docs/USER_SYSTEM.md.
import { QhFormHost } from '../components/QhFormHost';
import { S3SettingsPage } from './S3SettingsPage';
import { S3Preferences } from '../data/S3Preferences';
import { runS3Exclusive } from '../data/S3BackupService';
import { QhAppearanceScope } from '../components/QhAppearanceScope';
import { qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { OrganizerKind, BoardColumn } from '../data/OrganizerModels';
import { common } from '@kit.AbilityKit';
import { QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import {
  QhButton,
  QhChip,
  QhDivider,
  QhSwitch,
  QhTextButton,
  QhTextField
} from '../components/QhPrimitives';
import { QhDialog } from '../components/QhFeedback';
import { QhEmptyState } from '../components/QhBusiness';
import { QhIcon } from '../components/QhIcon';
import {
  AuthFormErrors,
  AuthFormInput,
  AuthFormMode,
  validateAuthForm
} from '../data/AuthFormLogic';
import {
  ConflictDisplay,
  ConflictSnapshot,
  SyncAccount,
  SyncOutcome,
  SyncTaskStatus
} from '../data/HttpSyncModels';
import { HttpSyncError } from '../data/HttpSyncClient';
import { HttpSettingsStore } from '../data/HttpSettingsStore';
import {
  conflictDifferences,
  conflictRemoteDeleted,
  parseStoredConflict
} from '../data/SyncConflictLogic';
import {
  AuthOperationResult,
  SyncEngine,
  SyncStatusListener
} from '../data/SyncEngine';
import { Task, TaskTag } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { canonicalBoardColumn, visibleBoardColumns } from '../data/TaskBoardLogic';
import {
  BackupPayload,
  BackupSnapshot,
  backupFileName,
  decodeTaskBackup,
  encodeTaskBackup
} from '../data/TaskBackup';
import {
  BackupFileResult,
  BackupFileStatus,
  exportBackupFile,
  selectBackupFile
} from '../data/BackupFileService';
import { BackgroundSyncScheduler } from '../workscheduler/BackgroundSyncScheduler';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { QhSettingsSurface } from '../components/QhSettings';

@ComponentV2
export struct SyncSettingsPage {
  @Provider('qhAppearancePage') appearancePage: string = 'sync';
  @Param dark: boolean = false;
  @Param entry: string = 'sync';
  @Local section: string = '';
  @Local sessionReady: boolean = false;
  @Local sessionLoadFailed: boolean = false;
  private mounted: boolean = false;
  private sessionRead: number = 0;
  @Event onClose: () => void = () => {};
  @Local account: SyncAccount | undefined = undefined;
  @Local serverUrl: string = '';
  @Local email: string = '';
  @Local password: string = '';
  @Local displayName: string = '';
  @Local formMode: string = AuthFormMode.login;
  @Local formErrors: AuthFormErrors = new AuthFormErrors();
  @Local authenticated: boolean = false;
  @Local s3Configured: boolean = false;
  @Local showAuthForm: boolean = true;
  @Local busy: boolean = false;
  @Local statusMessage: string = '';
  @Local statusTone: string = 'muted';
  @Local lastSyncAt: number = 0;
  @Local lastSyncStatus: string = '';
  @Local conflicts: Task[] = [];
  @Local tags: TaskTag[] = [];
  private projectNames: Map<string, string> = new Map<string, string>();
  private categoryNames: Map<string, string> = new Map<string, string>();
  private boardColumns: Map<string, BoardColumn[]> = new Map<string, BoardColumn[]>();
  @Local pendingAuthInput: AuthFormInput | undefined = undefined;
  @Local switchConfirmOpen: boolean = false;
  @Local firstLoginMergeOpen: boolean = false;
  @Local logoutConfirmOpen: boolean = false;
  @Local offlineLogoutConfirmOpen: boolean = false;
  @Local offlineSwitchConfirmOpen: boolean = false;
  @Local recoveryHint: string = '';
  @Local backupBusy: boolean = false;
  @Local backupAction: string = '';
  @Local backupStatus: string = '';
  @Local backupTone: string = 'muted';
  @Local backupConfirmOpen: boolean = false;
  @Local pendingBackup: BackupPayload | undefined = undefined;
  @Local pendingBackupSummary: string = '';
  @Local autoSyncEnabled: boolean = true;
  @Local autoSyncBusy: boolean = false;
  @Local backgroundSyncStatus: string = '';
  @Local syncHelpOpen: boolean = false;

  private readonly syncListener: SyncStatusListener = (outcome: SyncOutcome): void => {
    if (!this.mounted) { return; }
    if (outcome.status !== SyncTaskStatus.running) {
      this.statusMessage = outcome.message;
      this.statusTone = this.toneForStatus(outcome.status);
    } else {
      this.statusMessage = '正在同步任务与元数据…';
      this.statusTone = 'primary';
    }
    if (outcome.status === SyncTaskStatus.authRequired) {
      if (this.sessionReady) { this.sessionRead += 1; }
      this.authenticated = false;
      this.showAuthForm = true;
      this.recoveryHint = outcome.message;
      this.loadLocalState();
    } else if (outcome.status === SyncTaskStatus.success ||
      outcome.status === SyncTaskStatus.conflict) {
      this.loadLocalState();
    }
  };

  aboutToAppear(): void {
    this.mounted = true;
    this.section = this.entry;
    SyncEngine.shared().subscribe(this.syncListener);
    this.initialize();
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.sessionRead += 1;
    SyncEngine.shared().unsubscribe(this.syncListener);
  }

  // sessionRead is a generation token: async account reads (persisted state first,
  // network verification second) can finish after the page closes or another sign-in,
  // so stale results are dropped instead of overwriting the newer session's UI.
  private async initialize(): Promise<void> {
    const read = ++this.sessionRead;
    this.sessionReady = false;
    this.sessionLoadFailed = false;
    try {
      const hostContext = this.getUIContext().getHostContext();
      if (hostContext === undefined) { throw new Error('Sync context is unavailable'); }
      const engine = SyncEngine.shared();
      const settings = HttpSettingsStore.shared();
      await engine.initialize(hostContext as common.UIAbilityContext);
      const server = await settings.getServerUrl();
      const autoSync = await settings.getAutoSyncEnabled();
      const state = await engine.accountState();
      if (!this.mounted || read !== this.sessionRead) { return; }

      this.serverUrl = server;
      this.autoSyncEnabled = autoSync;
      this.account = state.account;
      this.authenticated = state.authenticated;
      this.showAuthForm = !state.authenticated;
      this.email = state.account?.email ?? '';
      this.lastSyncAt = await settings.getLastSyncAt();
      this.lastSyncStatus = await settings.getLastSyncStatus();
      this.sessionReady = true;
      this.loadLocalState();

      // The persisted session determines the first frame. Network refresh follows it.
      if (state.authenticated) {
        const verified = await engine.restoreSession();
        if (!this.mounted || read !== this.sessionRead || this.busy) { return; }
        this.account = verified.account;
        this.authenticated = verified.authenticated;
        if (!verified.authenticated) { this.showAuthForm = true; }
        if (verified.account !== undefined && !this.showAuthForm) { this.email = verified.account.email; }
        this.recoveryHint = verified.tokenRecoveryError;
        if (this.recoveryHint) {
          this.statusMessage = this.recoveryHint;
          this.statusTone = verified.authenticated ? 'warning' : 'danger';
        }
      }
      await this.refreshBackgroundSyncStatus(this.authenticated);
    } catch (error) {
      if (!this.mounted || read !== this.sessionRead) { return; }
      if (!this.sessionReady) {
        this.sessionLoadFailed = true;
        this.sessionReady = true;
      } else {
        this.statusMessage = '账号状态暂时无法刷新，请稍后重试。';
        this.statusTone = 'warning';
      }
    }
  }

  private async refreshBackgroundSyncStatus(authenticated: boolean): Promise<void> {
    if (!authenticated || !this.autoSyncEnabled) {
      this.backgroundSyncStatus = this.autoSyncEnabled
        ? '登录后由系统延迟调度，不保证准时执行。'
        : '自动同步已关闭，后台调度已取消。';
      return;
    }
    try {
      const registration = await BackgroundSyncScheduler.shared().registration();
      this.backgroundSyncStatus = registration.registered
        ? `后台工作 ${registration.workId} 已登记；系统将按网络与资源情况择机执行。`
        : '后台同步等待系统登记；可重新开启自动同步后重试。';
    } catch (error) {
      this.backgroundSyncStatus = '暂时无法读取后台调度状态，不影响本机任务。';
    }
  }

  private async changeAutoSync(enabled: boolean): Promise<void> {
    if (this.autoSyncBusy) {
      return;
    }
    const previous = this.autoSyncEnabled;
    this.autoSyncEnabled = enabled;
    this.autoSyncBusy = true;
    try {
      await HttpSettingsStore.shared().setAutoSyncEnabled(enabled);
      await BackgroundSyncScheduler.shared().reconcile();
      this.backgroundSyncStatus = enabled
        ? '自动同步已开启，后台工作会按系统延迟调度。'
        : '自动同步已关闭，后台工作已取消。';
    } catch (error) {
      this.autoSyncEnabled = previous;
      await HttpSettingsStore.shared().setAutoSyncEnabled(previous);
      this.backgroundSyncStatus = '自动同步设置保存失败，请重试。';
    } finally {
      this.autoSyncBusy = false;
    }
  }

  private async loadLocalState(): Promise<void> {
    try {
      const repository = TaskRepository.shared();
      this.conflicts = await repository.getConflictedTasks();
      this.tags = await repository.getTags();
      const projects = await repository.getProjects();
      this.projectNames = new Map<string, string>(
        projects.map((project): [string, string] => [project.id, project.name]));
      const categories = await repository.getCategories();
      this.categoryNames = new Map<string, string>(
        categories.map((category): [string, string] => [category.id, category.name]));
      this.boardColumns = repository.getBoardColumnsSync();
      this.lastSyncAt = await HttpSettingsStore.shared().getLastSyncAt();
      this.lastSyncStatus = await HttpSettingsStore.shared().getLastSyncStatus();
      const hostContext = this.getUIContext().getHostContext();
      if (hostContext !== undefined) {
        await S3Preferences.shared().initialize(hostContext);
      }
      this.s3Configured = (await S3Preferences.shared().loadConfig()) !== undefined;
    } catch (error) {
      this.statusMessage = '本地同步状态读取失败，请重试。';
      this.statusTone = 'danger';
    }
  }

  private toneForStatus(status: string): string {
    if (status === SyncTaskStatus.success) {
      return 'success';
    }
    if (status === SyncTaskStatus.conflict) {
      return 'warning';
    }
    if (status === SyncTaskStatus.offline) {
      return 'warning';
    }
    if (status === SyncTaskStatus.authRequired || status === SyncTaskStatus.failed) {
      return 'danger';
    }
    return 'muted';
  }

  private statusColor(): string {
    if (this.statusTone === 'success') {
      return qhColors(this.dark).green;
    }
    if (this.statusTone === 'warning' || this.statusTone === 'primary') {
      return qhColors(this.dark).primary;
    }
    if (this.statusTone === 'danger') {
      return qhColors(this.dark).highRed;
    }
    return qhColors(this.dark).mutedStrong;
  }

  private syncSummaryText(): string {
    if (this.statusMessage.length > 0) {
      return this.statusMessage;
    }
    if (this.lastSyncStatus.length > 0) {
      return this.lastSyncStatus;
    }
    return this.lastSyncAt > 0 ? '同步已完成' : '尚未同步';
  }

  private setBackupStatus(message: string, tone: string): void {
    this.backupStatus = message;
    this.backupTone = tone;
  }

  private backupStatusColor(): string {
    if (this.backupTone === 'success') {
      return qhColors(this.dark).green;
    }
    if (this.backupTone === 'danger') {
      return qhColors(this.dark).highRed;
    }
    if (this.backupTone === 'warning') {
      return qhColors(this.dark).amber;
    }
    return qhColors(this.dark).mutedStrong;
  }

  private backupContext(): common.UIAbilityContext | undefined {
    const hostContext = this.getUIContext().getHostContext();
    return hostContext === undefined
      ? undefined
      : hostContext as common.UIAbilityContext;
  }

  private async exportBackup(): Promise<void> {
    if (this.backupBusy) {
      return;
    }
    const context = this.backupContext();
    if (context === undefined) {
      this.setBackupStatus('无法访问本机文件，请重新打开应用后重试。', 'danger');
      return;
    }
    this.backupBusy = true;
    this.backupAction = 'export';
    this.setBackupStatus('正在生成 JSON 备份…', 'muted');
    try {
      const repository = TaskRepository.shared();
      const snapshot = await repository.backupSnapshot();
      const json = encodeTaskBackup(snapshot);
      const result = await exportBackupFile(context, json, backupFileName());
      this.applyExportResult(result, snapshot);
    } catch (error) {
      this.setBackupStatus('导出失败：无法读取本机数据或写入文件。', 'danger');
    } finally {
      this.backupBusy = false;
      this.backupAction = '';
    }
  }

  private applyExportResult(result: BackupFileResult, snapshot: BackupSnapshot): void {
    if (result.status === BackupFileStatus.cancelled) {
      this.setBackupStatus(result.message, 'muted');
      return;
    }
    if (result.status !== BackupFileStatus.success) {
      this.setBackupStatus(result.message, 'danger');
      return;
    }
    const kb = Math.max(1, Math.round(result.bytes / 1024));
    this.setBackupStatus(
      `${result.message}：${result.fileName}（${kb} KB）。包含任务 ${snapshot.tasks.length} 条、` +
        `分类 ${snapshot.categories.length} 个、清单 ${snapshot.projects.length} 个、` +
        `标签 ${snapshot.tags.length} 个、筛选器 ${snapshot.taskFilters.length} 个。`,
      'success'
    );
  }

  private async chooseBackup(): Promise<void> {
    if (this.backupBusy) {
      return;
    }
    const context = this.backupContext();
    if (context === undefined) {
      this.setBackupStatus('无法访问本机文件，请重新打开应用后重试。', 'danger');
      return;
    }
    this.backupBusy = true;
    this.backupAction = 'import';
    this.setBackupStatus('请选择清辉清单 JSON 备份…', 'muted');
    try {
      const file = await selectBackupFile(context);
      if (file.status === BackupFileStatus.cancelled) {
        this.setBackupStatus(file.message, 'muted');
        return;
      }
      if (file.status !== BackupFileStatus.success) {
        this.setBackupStatus(file.message, 'danger');
        return;
      }
      const payload = decodeTaskBackup(file.text, file.bytes);
      this.pendingBackup = payload;
      this.pendingBackupSummary = `已校验 ${file.fileName}：${payload.counts()}。` +
        '导入只补入本机不存在的 ID，不覆盖已有任务或元数据。';
      this.backupConfirmOpen = true;
      this.setBackupStatus('备份校验通过，等待确认导入。', 'warning');
    } catch (error) {
      const message = error instanceof Error ? error.message : '备份文件无效';
      this.setBackupStatus(`无法导入：${message}`, 'danger');
    } finally {
      this.backupBusy = false;
      this.backupAction = '';
    }
  }

  private cancelBackupImport(): void {
    this.backupConfirmOpen = false;
    this.pendingBackup = undefined;
    this.pendingBackupSummary = '';
    this.setBackupStatus('已取消导入，本机数据未变化。', 'muted');
  }

  private async confirmBackupImport(): Promise<void> {
    const payload = this.pendingBackup;
    this.backupConfirmOpen = false;
    if (payload === undefined || this.backupBusy) {
      return;
    }
    this.backupBusy = true;
    this.backupAction = 'import';
    this.setBackupStatus('正在合并备份并重排提醒…', 'muted');
    try {
      const result = await TaskRepository.shared().mergeBackup(payload);
      this.setBackupStatus(
        `${result.description()} 导入未自动写服务器，下一次同步按现有规则处理。`,
        'success'
      );
    } catch (error) {
      const message = error instanceof Error ? error.message : '写入本机数据失败';
      this.setBackupStatus(`恢复失败：${message}`, 'danger');
    } finally {
      this.pendingBackup = undefined;
      this.pendingBackupSummary = '';
      this.backupBusy = false;
      this.backupAction = '';
    }
  }

  private formInput(): AuthFormInput {
    return new AuthFormInput(
      this.serverUrl,
      this.email,
      this.password,
      this.displayName
    );
  }

  private async submitAuth(forceSwitch: boolean = false): Promise<void> {
    if (this.busy) {
      return;
    }
    const input = this.formInput();
    const errors = validateAuthForm(this.formMode, input);
    this.formErrors = errors;
    if (errors.hasError()) {
      return;
    }
    this.sessionRead += 1;
    this.busy = true;
    this.statusMessage = this.formMode === AuthFormMode.register
      ? '正在注册并准备同步…'
      : '正在登录并同步…';
    this.statusTone = 'primary';
    try {
      const result = await SyncEngine.shared().authenticate(
        this.formMode,
        input,
        forceSwitch
      );
      if (result.requiresSwitchConfirmation) {
        this.pendingAuthInput = input;
        this.switchConfirmOpen = true;
        this.statusMessage = result.message;
        this.statusTone = 'warning';
        return;
      }
      if (result.requiresFirstLoginMerge) {
        this.firstLoginMergeOpen = true;
        this.statusMessage = result.message;
        this.statusTone = 'warning';
        return;
      }
      this.applyAuthResult(result);
    } catch (error) {
      this.showError(error);
    } finally {
      this.busy = false;
    }
  }

  private async confirmSwitchAccount(): Promise<void> {
    const input = this.pendingAuthInput;
    this.switchConfirmOpen = false;
    if (input === undefined || this.busy) {
      return;
    }
    this.sessionRead += 1;
    this.busy = true;
    this.statusMessage = QhInteractionRules.accountSwitchProgress;
    this.statusTone = 'primary';
    try {
      const result = await SyncEngine.shared().authenticate(
        this.formMode,
        input,
        true
      );
      if (result.requiresOfflineSwitchConfirmation) {
        this.offlineSwitchConfirmOpen = true;
        this.statusMessage = result.message;
        this.statusTone = 'warning';
        return;
      }
      this.applyAuthResult(result);
    } catch (error) {
      this.showError(error);
    } finally {
      this.pendingAuthInput = undefined;
      this.busy = false;
    }
  }

  private async confirmFirstLoginMerge(mergeLocal: boolean): Promise<void> {
    if (this.busy) {
      return;
    }
    this.firstLoginMergeOpen = false;
    this.busy = true;
    this.statusMessage = mergeLocal
      ? '正在合并本机任务…'
      : '正在使用账号云端数据…';
    this.statusTone = 'primary';
    try {
      const result = await SyncEngine.shared().resolveFirstLoginMerge(mergeLocal);
      this.applyAuthResult(result);
    } catch (error) {
      this.firstLoginMergeOpen = true;
      this.showError(error);
    } finally {
      this.busy = false;
    }
  }

  private async cancelFirstLoginMerge(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.firstLoginMergeOpen = false;
    this.pendingAuthInput = undefined;
    this.statusMessage = '已取消登录，本机任务未改变。';
    this.statusTone = 'muted';
    try {
      await SyncEngine.shared().cancelFirstLoginMerge();
    } catch (_) {
    }
  }

  private applyAuthResult(result: AuthOperationResult): void {
    this.password = '';
    this.authenticated = true;
    this.showAuthForm = false;
    this.recoveryHint = '';
    this.statusMessage = result.outcome.message;
    this.statusTone = this.toneForStatus(result.outcome.status);
    this.refreshAccount();
    this.refreshBackgroundSyncStatus(true);
    this.loadLocalState();
  }

  private async refreshAccount(): Promise<void> {
    const state = await SyncEngine.shared().accountState();
    this.account = state.account;
    this.authenticated = state.authenticated;
    if (state.account !== undefined) {
      this.email = state.account.email;
    }
  }

  private showError(error: Object): void {
    if (error instanceof HttpSyncError) {
      this.statusMessage = error.userMessage;
    } else {
      this.statusMessage = '操作失败，请检查网络和账号后重试；本地数据未受影响。';
    }
    this.statusTone = 'danger';
  }

  private async manualSync(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      const outcome = await SyncEngine.shared().syncNow(false);
      this.statusMessage = outcome.message;
      this.statusTone = this.toneForStatus(outcome.status);
      if (outcome.authExpired) {
        this.authenticated = false;
        this.showAuthForm = true;
        this.recoveryHint = outcome.message;
      }
      await this.loadLocalState();
    } catch (error) {
      this.showError(error);
    } finally {
      this.busy = false;
    }
  }

  private async confirmLogout(): Promise<void> {
    this.logoutConfirmOpen = false;
    if (this.busy) {
      return;
    }
    this.sessionRead += 1;
    this.busy = true;
    this.statusMessage = QhInteractionRules.accountLogoutProgress;
    this.statusTone = 'primary';
    try {
      const result = await SyncEngine.shared().logout();
      if (result.requiresOfflineLogoutConfirmation) {
        this.offlineLogoutConfirmOpen = true;
        this.statusMessage = result.message;
        this.statusTone = 'warning';
        return;
      }
      this.authenticated = false;
      this.account = undefined;
      this.showAuthForm = true;
      this.displayName = '';
      this.password = '';
      this.conflicts = [];
      this.statusMessage = result.outcome.message;
      this.statusTone = 'success';
      this.refreshBackgroundSyncStatus(false);
    } catch (error) {
      this.showError(error);
    } finally {
      this.busy = false;
    }
  }

  private async confirmOfflineLogout(): Promise<void> {
    this.offlineLogoutConfirmOpen = false;
    if (this.busy) {
      return;
    }
    this.sessionRead += 1;
    this.busy = true;
    this.statusMessage = QhInteractionRules.accountForcedLogoutProgress;
    this.statusTone = 'primary';
    try {
      const result = await SyncEngine.shared().forceLogout();
      this.authenticated = false;
      this.account = undefined;
      this.showAuthForm = true;
      this.displayName = '';
      this.password = '';
      this.conflicts = [];
      this.statusMessage = result.outcome.message;
      this.statusTone = 'success';
      this.refreshBackgroundSyncStatus(false);
    } catch (error) {
      this.showError(error);
      this.offlineLogoutConfirmOpen = true;
    } finally {
      this.busy = false;
    }
  }

  private cancelOfflineLogout(): void {
    this.offlineLogoutConfirmOpen = false;
    this.statusMessage = QhInteractionRules.accountOfflineLogoutCancelled;
    this.statusTone = 'muted';
  }

  private async confirmOfflineSwitch(): Promise<void> {
    this.offlineSwitchConfirmOpen = false;
    if (this.busy) {
      return;
    }
    this.sessionRead += 1;
    this.busy = true;
    this.statusMessage = QhInteractionRules.accountForcedSwitchProgress;
    this.statusTone = 'primary';
    try {
      const result = await SyncEngine.shared().confirmOfflineSwitch();
      this.applyAuthResult(result);
    } catch (error) {
      this.showError(error);
      this.offlineSwitchConfirmOpen = true;
    } finally {
      this.pendingAuthInput = undefined;
      this.busy = false;
    }
  }

  private async cancelOfflineSwitch(): Promise<void> {
    this.offlineSwitchConfirmOpen = false;
    this.pendingAuthInput = undefined;
    this.statusMessage = QhInteractionRules.accountOfflineSwitchCancelled;
    this.statusTone = 'muted';
    try {
      await SyncEngine.shared().cancelOfflineSwitch();
    } catch (_) {
    }
  }

  private async requestConflictResolution(taskId: string, keepLocal: boolean): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    this.statusMessage = keepLocal ? '正在保留本机版本…' : '正在采用远端版本…';
    this.statusTone = 'primary';
    try {
      const outcome = await SyncEngine.shared().resolveConflict(
        taskId,
        keepLocal
      );
      this.statusMessage = outcome.message;
      this.statusTone = this.toneForStatus(outcome.status);
      await this.loadLocalState();
    } catch (error) {
      this.showError(error);
    } finally {
      this.busy = false;
    }
  }

  private conflictSnapshot(task: Task): ConflictSnapshot | undefined {
    return parseStoredConflict(task.conflictJson);
  }

  private conflictRemoteVersion(task: Task): number {
    const snapshot = this.conflictSnapshot(task);
    if (snapshot === undefined || snapshot.serverEntity.version === undefined) {
      return 0;
    }
    return snapshot.serverEntity.version;
  }

  private boardColumnName = (projectId: string, status: string): string => {
    const columns = this.boardColumns.get(projectId) ?? [];
    const visible = visibleBoardColumns(columns);
    const id = canonicalBoardColumn(status, projectId);
    const found = visible.find((column: BoardColumn): boolean => column.id === id);
    if (found !== undefined) {
      return found.name;
    }
    if (status.length === 0) {
      const doing = visible.find((column: BoardColumn): boolean => column.id === 'doing');
      return `默认（${doing !== undefined ? doing.name : '进行中'}）`;
    }
    return status;
  };

  private conflictRows(task: Task): ConflictDisplay[] {
    const snapshot = this.conflictSnapshot(task);
    return snapshot === undefined ? [] : conflictDifferences(
      task, snapshot, this.tags, this.projectNames, this.categoryNames, this.boardColumnName);
  }

  private conflictIsRemoteDeleted(task: Task): boolean {
    const snapshot = this.conflictSnapshot(task);
    return snapshot !== undefined && conflictRemoteDeleted(snapshot);
  }

  private modeIndex(): number {
    return this.formMode === AuthFormMode.register ? 1 : 0;
  }

  private changeMode(index: number): void {
    this.formMode = index === 1 ? AuthFormMode.register : AuthFormMode.login;
    this.formErrors = new AuthFormErrors();
    this.password = '';
  }

  private openSwitchForm(): void {
    this.showAuthForm = true;
    this.password = '';
    this.displayName = '';
    if (this.account !== undefined) {
      this.email = this.account.email;
    }
  }

  private openLoginForm(): void {
    this.showAuthForm = true;
    this.password = '';
    if (this.account !== undefined) {
      this.email = this.account.email;
    }
  }

  private serverHost(): string {
    return this.serverUrl
      .replace(/^https?:\/\//i, '')
      .split('/')[0];
  }

  @Builder
  accountAutoSyncRow() {
    Row({ space: QhSpacing.sm }) {
      Column({ space: 2 }) {
        Text('自动同步').fontSize(QhType.bodyMediumSize).fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        Text('启动、任务变更和后台联网时同步').fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).mutedStrong)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      QhSwitch({
        checked: this.autoSyncEnabled,
        dark: this.dark,
        isEnabled: !this.busy && !this.autoSyncBusy,
        onCheckedChange: (enabled: boolean) => { this.changeAutoSync(enabled); }
      })
    }.width('100%')
  }

  @Builder
  syncStatus() {
    if (this.busy) {
      Row({ space: QhSpacing.xs }) {
        QhIcon({ name: 'refresh', color: qhColors(this.dark).primary, iconSize: 18 })
        Text(this.statusMessage || '正在同步任务与元数据…')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).primary)
      }.width('100%')
    } else if (this.syncSummaryText() !== '尚未同步') {
      Text(this.syncSummaryText())
        .width('100%')
        .fontSize(QhType.bodySmallSize)
        .lineHeight(QhType.bodySmallLine)
        .fontColor(this.statusColor())
    } else {
      Text('尚未同步')
        .width('100%')
        .fontSize(QhType.bodySmallSize)
        .fontColor(qhColors(this.dark).muted)
    }
    if (this.recoveryHint.length > 0) {
      Text(this.recoveryHint).width('100%').fontSize(QhType.bodySmallSize)
        .fontColor(qhColors(this.dark).mutedStrong)
    }
  }

  @Builder
  accountArea() {
    Column({ space: qhRole('account', 'card').gap }) {
      ForEach(qhOrder('account'), (slot: string) => {
        if (slot === 'account') {
          this.accountSlot()
        } else if (slot === 'server') {
          this.accountServer()
        } else {
          this.syncStatus()
        }
      }, (slot: string) => slot)
    }
    .width('100%')
  }

  @Builder
  accountSlot() {
    if (this.account !== undefined && !this.showAuthForm) {
      this.accountCard()
    } else {
      this.authForm()
    }
  }

  @Builder
  accountCard() {
    if (this.account !== undefined && !this.showAuthForm) {
      Column({ space: QhSpacing.xs }) {
        QhSettingsSurface({ page: 'account', dark: this.dark }) {
          Column({ space: 2 }) {
            Text(this.account.displayName.length > 0 ? this.account.displayName : '清辉账号')
              .width('100%')
              .fontWeight(QhWeights.semibold)
              .fontColor(qhColors(this.dark).ink)
            Text(this.account.email)
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).mutedStrong)
            Text(`工作区：${this.account.workspaceName.length > 0
              ? this.account.workspaceName : this.account.workspaceId}`)
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).mutedStrong)
          }
          .width('100%')
          .padding(14)
          .alignItems(HorizontalAlign.Start)
        }
        Row({ space: QhSpacing.xs }) {
          QhTextButton({
            label: QhInteractionRules.accountSwitchEntry,
            dark: this.dark,
            onTap: () => { this.openSwitchForm(); }
          })
          QhTextButton({
            label: QhInteractionRules.accountLogoutEntry,
            tone: 'danger',
            dark: this.dark,
            isEnabled: !this.busy,
            onTap: () => {
              this.logoutConfirmOpen = true;
            }
          })
        }
        .width('100%')
      }
      .width('100%')
    }
  }

  @Builder
  accountServer() {
    if (this.account !== undefined && !this.showAuthForm) {
      QhSettingsSurface({ page: 'account', dark: this.dark }) {
        Column({ space: QhSpacing.xs }) {
          Text('服务器').width('100%').fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          Text(this.serverHost() || this.serverUrl).width('100%').fontSize(QhType.bodyMediumSize)
            .fontColor(qhColors(this.dark).mutedStrong)
          this.accountAutoSyncRow()
        }
        .width('100%')
        .padding(14)
        .alignItems(HorizontalAlign.Start)
      }
    } else {
      QhTextField({
        value: this.serverUrl,
        label: '服务器地址',
        labelInside: true,
        placeholder: 'https://tasks.example.com',
        helper: this.formErrors.serverUrl,
        isError: this.formErrors.serverUrl.length > 0,
        dark: this.dark,
        isEnabled: !this.busy,
        inputType: InputType.URL,
        onValueChange: (value: string) => {
          this.serverUrl = value;
        }
      })
    }
  }

  @Builder
  authForm() {
    if (this.showAuthForm) {
      Column({ space: QhSpacing.sm }) {
        Row({ space: QhSpacing.xs }) {
          QhChip({
            label: '登录',
            selected: this.formMode === AuthFormMode.login,
            dark: this.dark,
            onTap: () => { this.changeMode(0); }
          })
          QhChip({
            label: '注册',
            selected: this.formMode === AuthFormMode.register,
            dark: this.dark,
            onTap: () => { this.changeMode(1); }
          })
        }
        if (this.formMode === AuthFormMode.register) {
          QhTextField({
            value: this.displayName,
            label: '显示名称',
            labelInside: true,
            helper: this.formErrors.displayName,
            isError: this.formErrors.displayName.length > 0,
            dark: this.dark,
            isEnabled: !this.busy,
            maxLength: 80,
            onValueChange: (value: string) => {
              this.displayName = value;
            }
          })
        }
        QhTextField({
          value: this.email,
          label: '邮箱',
          labelInside: true,
          helper: this.formErrors.email,
          isError: this.formErrors.email.length > 0,
          dark: this.dark,
          isEnabled: !this.busy,
          inputType: InputType.Email,
          maxLength: 254,
          onValueChange: (value: string) => {
            this.email = value;
          }
        })
        QhTextField({
          value: this.password,
          label: '密码',
          labelInside: true,
          helper: this.formErrors.password.length > 0 ? this.formErrors.password : '至少 8 个字符',
          isError: this.formErrors.password.length > 0,
          dark: this.dark,
          isEnabled: !this.busy,
          inputType: InputType.Password,
          maxLength: 72,
          onValueChange: (value: string) => {
            this.password = value;
          }
        })
        if (this.authenticated) {
          Row() {
            QhTextButton({
              label: '取消切换',
              dark: this.dark,
              onTap: () => { this.showAuthForm = false; }
            })
          }.width('100%')
        }
      }
      .width('100%')
    }
  }

  @Builder
  backupSection() {
    Column({ space: QhSpacing.xs }) {
      QhDivider({ dark: this.dark })
      Text('本地 JSON 备份').width('100%').fontSize(QhType.titleSmallSize)
        .fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
      Text('备份任务、分类、项目及同步状态，不包含服务器地址和 Token。恢复时只添加本机没有的数据。')
        .width('100%')
        .fontSize(QhType.bodySmallSize)
        .lineHeight(QhType.bodySmallLine)
        .fontColor(qhColors(this.dark).muted)
      Row({ space: QhSpacing.xs }) {
        QhTextButton({
          label: '导出备份',
          dark: this.dark,
          isEnabled: !this.backupBusy,
          onTap: () => {
            this.exportBackup();
          }
        })
        QhTextButton({
          label: '导入备份',
          dark: this.dark,
          isEnabled: !this.backupBusy,
          onTap: () => {
            this.chooseBackup();
          }
        })
      }
      .width('100%')
      if (this.backupStatus.length > 0) {
        Text(this.backupStatus)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .lineHeight(QhType.bodySmallLine)
          .fontColor(this.backupStatusColor())
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  conflictSection() {
    Column({ space: QhSpacing.sm }) {
      if (this.conflicts.length === 0) {
        QhEmptyState({
          dark: this.dark,
          title: '没有待处理冲突',
          body: '远端与本机版本冲突时会停在这里，不会静默覆盖。',
          emptyHeight: 150,
          iconKind: 'check',
          tone: 'primary'
        })
      } else {
        ForEach(this.conflicts, (task: Task) => {
          Column({ space: QhSpacing.sm }) {
            Row({ space: QhSpacing.xs }) {
              QhIcon({
                name: 'flag',
                color: qhColors(this.dark).highRed,
                iconSize: 18
              })
              Column({ space: 2 }) {
                Text(task.title)
                  .width('100%')
                  .fontSize(QhType.titleSmallSize)
                  .fontWeight(QhWeights.semibold)
                  .fontColor(qhColors(this.dark).ink)
                Text(`本机 v${task.version} · 远端 v${this.conflictRemoteVersion(task)}`)
                  .width('100%')
                  .fontSize(QhType.labelMediumSize)
                  .fontColor(qhColors(this.dark).muted)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            if (this.conflictRows(task).length === 0) {
              Text('冲突主要来自版本或更新时间变化。')
                .width('100%')
                .fontSize(QhType.bodySmallSize)
                .fontColor(qhColors(this.dark).muted)
            } else {
              ForEach(this.conflictRows(task), (row: ConflictDisplay) => {
                Column({ space: 3 }) {
                  Text(row.label)
                    .width('100%')
                    .fontSize(QhType.labelMediumSize)
                    .fontWeight(QhWeights.medium)
                    .fontColor(qhColors(this.dark).mutedStrong)
                  ForEach(qhOrder('conflict'), (slot: string) => {
                    Text(slot === 'device' ? `手机：${row.localValue}` : `服务器：${row.remoteValue}`)
                      .width('100%')
                      .fontSize(QhType.bodySmallSize)
                      .fontColor(slot === 'device' ? qhColors(this.dark).ink :
                        qhRoleColors(this.dark, 'conflict', 'row').primary)
                      .maxLines(3)
                  }, (slot: string) => slot)
                }
                .width('100%')
                .padding({ top: 6, bottom: 6 })
              }, (row: ConflictDisplay) => `${task.id}-${row.label}`)
            }
            Row({ space: QhSpacing.xs }) {
              QhButton({
                label: '保留手机版',
                tone: 'secondary',
                dark: this.dark,
                isEnabled: !this.busy,
                onTap: () => {
                  this.requestConflictResolution(task.id, true);
                }
              })
              Blank()
              QhButton({
                label: this.conflictIsRemoteDeleted(task) ? '采用远端删除' : '采用远端版',
                tone: 'primary',
                dark: this.dark,
                isEnabled: !this.busy,
                onTap: () => {
                  this.requestConflictResolution(task.id, false);
                }
              })
            }
            .width('100%')
          }
          .width('100%')
          .padding(QhSpacing.md)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(qhRole('conflict', 'card').radius)
        }, (task: Task) => task.id)
      }
    }
    .width('100%')
  }

  @Builder
  dialogs() {
    if (this.firstLoginMergeOpen) {
      QhDialog({
        dark: this.dark,
        page: 'account',
        title: '本机任务如何处理？',
        body: '',
        confirmLabel: '合并到账号',
        cancelLabel: '仅使用云端',
        confirmTone: 'primary',
        cancelTone: 'dangerOutline',
        onConfirm: () => {
          this.confirmFirstLoginMerge(true);
        },
        onCancel: () => {
          this.confirmFirstLoginMerge(false);
        },
        onDismiss: () => {
          if (!this.busy) {
            this.cancelFirstLoginMerge();
          }
        }
      })
    } else if (this.switchConfirmOpen) {
      QhDialog({
        dark: this.dark,
        page: 'account',
        title: QhInteractionRules.accountSwitchConfirmTitle,
        body: QhInteractionRules.accountSwitchConfirmBody,
        confirmLabel: QhInteractionRules.accountSwitchConfirmAction,
        cancelLabel: '取消',
        onCancel: () => {
          this.switchConfirmOpen = false;
          this.pendingAuthInput = undefined;
        },
        onConfirm: () => {
          this.confirmSwitchAccount();
        }
      })
    } else if (this.logoutConfirmOpen) {
      QhDialog({
        dark: this.dark,
        page: 'account',
        title: QhInteractionRules.accountLogoutConfirmTitle,
        body: QhInteractionRules.accountLogoutConfirmBody,
        confirmLabel: QhInteractionRules.accountLogoutConfirmAction,
        cancelLabel: '取消',
        onCancel: () => {
          this.logoutConfirmOpen = false;
        },
        onConfirm: () => {
          this.confirmLogout();
        }
      })
    } else if (this.offlineLogoutConfirmOpen) {
      QhDialog({
        dark: this.dark,
        page: 'account',
        title: QhInteractionRules.accountOfflineLogoutTitle,
        body: QhInteractionRules.accountOfflineWarning('退出'),
        confirmLabel: QhInteractionRules.accountOfflineLogoutAction,
        cancelLabel: '取消',
        onCancel: () => {
          this.cancelOfflineLogout();
        },
        onConfirm: () => {
          this.confirmOfflineLogout();
        }
      })
    } else if (this.offlineSwitchConfirmOpen) {
      QhDialog({
        dark: this.dark,
        page: 'account',
        title: QhInteractionRules.accountOfflineSwitchTitle,
        body: QhInteractionRules.accountOfflineWarning('切换'),
        confirmLabel: QhInteractionRules.accountOfflineSwitchAction,
        cancelLabel: '取消',
        onCancel: () => {
          this.cancelOfflineSwitch();
        },
        onConfirm: () => {
          this.confirmOfflineSwitch();
        }
      })
    } else if (this.backupConfirmOpen) {
      QhDialog({
        dark: this.dark,
        page: 'backup',
        title: '合并导入备份？',
        body: this.pendingBackupSummary,
        confirmLabel: '合并恢复',
        cancelLabel: '取消',
        confirmTone: 'primary',
        onCancel: () => {
          this.cancelBackupImport();
        },
        onConfirm: () => {
          this.confirmBackupImport();
        }
      })
    }
  }

  private closeSection(): void {
    if (this.section === this.entry) { this.onClose(); } else { this.section = this.entry; }
  }

  private async saveAndSync(): Promise<void> {
    if (this.authenticated) {
      await this.manualSync();
      return;
    }
    const hostContext = this.getUIContext().getHostContext();
    const config = await S3Preferences.shared().loadConfig();
    if (hostContext === undefined || config === undefined) {
      this.statusTone = 'warning';
      this.statusMessage = '请配置清辉服务器或 S3 兼容存储后再同步。';
      return;
    }
    this.busy = true;
    try {
      const message = await runS3Exclusive(hostContext as common.UIAbilityContext, config, false);
      this.statusTone = 'success';
      this.statusMessage = message;
    } catch (error) {
      this.statusTone = 'danger';
      this.statusMessage = error instanceof Error ? error.message : 'S3 同步失败，请稍后重试。';
    } finally {
      this.busy = false;
    }
  }

  @Builder
  providers() {
    Text('清辉服务器').width('100%').fontSize(QhType.titleSmallSize)
      .fontWeight(QhWeights.semibold).fontColor(qhColors(this.dark).ink)
    Row({ space: QhSpacing.xs }) {
      Text(this.authenticated ? '服务器已配置' : '尚未配置服务器')
        .layoutWeight(1)
        .fontSize(QhType.bodyMediumSize)
        .fontColor(this.authenticated ? qhColors(this.dark).green : qhColors(this.dark).muted)
      QhTextButton({
        label: this.authenticated ? '管理' : '配置',
        dark: this.dark,
        onTap: () => { this.section = 'account'; }
      })
    }.width('100%')
    if (this.authenticated) {
      Row({ space: QhSpacing.sm }) {
        Text('启动与任务变更时自动同步').layoutWeight(1)
          .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink)
        QhSwitch({
          checked: this.autoSyncEnabled,
          dark: this.dark,
          isEnabled: !this.busy && !this.autoSyncBusy,
          onCheckedChange: (enabled: boolean) => { this.changeAutoSync(enabled); }
        })
      }.width('100%')
    }
    QhDivider({ dark: this.dark })
    Text('S3 兼容存储（可选）').width('100%').fontSize(QhType.titleSmallSize)
      .fontWeight(QhWeights.semibold).fontColor(qhColors(this.dark).ink)
    Text('未登录清辉服务器时，可按「自动同步」开关在后台同步，也可手动同步任务、清单和元数据。')
      .width('100%')
      .fontSize(QhType.bodySmallSize)
      .lineHeight(QhType.bodySmallLine)
      .fontColor(qhColors(this.dark).muted)
    Row({ space: QhSpacing.xs }) {
      Text(this.s3Configured ? 'S3 已配置' : '尚未配置 S3')
        .layoutWeight(1)
        .fontSize(QhType.bodyMediumSize)
        .fontColor(this.s3Configured ? qhColors(this.dark).green : qhColors(this.dark).muted)
      QhTextButton({
        label: this.s3Configured ? '管理' : '配置',
        dark: this.dark,
        onTap: () => { this.section = 's3'; }
      })
    }.width('100%')
  }

  @Builder
  syncFields() {
    ForEach(qhOrder('sync'), (slot: string) => {
      if (slot === 'status') {
        this.syncStatus()
      } else if (slot === 'providers') {
        this.providers()
      } else {
        QhAppearanceScope({ page: 'backup' }) { this.backupSection() }
        if (this.conflicts.length > 0) {
          QhTextButton({ label: `处理同步冲突（${this.conflicts.length}）`, dark: this.dark,
            onTap: () => { this.section = 'conflicts'; } })
        }
      }
    }, (slot: string) => slot)
  }

  @Builder
  accountFields() {
    QhAppearanceScope({ page: 'account' }) { this.accountArea() }
  }

  @Builder
  accountContent() {
    if (this.sessionReady) {
      if (this.sessionLoadFailed) { this.sessionReadError() } else { this.accountFields() }
    }
  }

  @Builder
  syncContent() {
    if (this.sessionReady) {
      if (this.sessionLoadFailed) { this.sessionReadError() } else { this.syncFields() }
    }
  }

  @Builder
  sessionReadError() {
    Text('账号与同步模块初始化失败，请重试。')
      .width('100%').fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).highRed)
  }

  build() {
    if (this.syncHelpOpen) {
      QhDialog({
        dark: this.dark,
        page: 'sync',
        title: '同步方式说明',
        body: '登录清辉服务器后，同一账号的设备通过服务器同步。未登录时可用 S3 兼容存储同步任务和元数据。',
        confirmLabel: '知道了',
        cancelLabel: '',
        onCancel: () => { this.syncHelpOpen = false; },
        onConfirm: () => { this.syncHelpOpen = false; }
      })
    } else if (this.firstLoginMergeOpen || this.switchConfirmOpen || this.logoutConfirmOpen ||
      this.offlineLogoutConfirmOpen || this.offlineSwitchConfirmOpen || this.backupConfirmOpen) {
      this.dialogs()
    } else if (this.section === 's3') {
      S3SettingsPage({ dark: this.dark, onClose: () => { this.closeSection(); } })
    } else if (this.section === 'account') {
      QhFormHost({ presentation: 'dialog', page: 'account', title: '清辉服务器', dark: this.dark, ready: this.sessionReady,
        primaryLabel: this.sessionLoadFailed ? '重试' : this.showAuthForm ? (this.formMode === AuthFormMode.register ? '注册并同步' : '登录并同步') : '完成',
        primaryEnabled: this.sessionReady && (this.sessionLoadFailed || (!this.busy &&
          (!this.showAuthForm || !validateAuthForm(this.formMode, this.formInput()).hasError()))),
        secondaryLabel: '取消', onPrimary: () => {
          if (this.sessionLoadFailed) { this.initialize(); }
          else if (this.showAuthForm) { this.submitAuth(); } else { this.closeSection(); }
        }, onDismiss: () => { this.closeSection(); }, body: () => { this.accountContent() } })
    } else if (this.section === 'conflicts') {
      QhFormHost({ presentation: 'dialog', page: 'conflict', title: `同步冲突（${this.conflicts.length}）`, dark: this.dark,
        primaryLabel: '完成', secondaryLabel: '', onPrimary: () => { this.closeSection(); }, onDismiss: () => { this.closeSection(); },
        body: () => { this.conflictSection() } })
    } else if (this.section === 'sync') {
      QhFormHost({ presentation: 'dialog', page: 'sync',
        title: QhInteractionRules.settingsHomeLabel('sync'), dark: this.dark,
        titleActionIcon: 'info', titleActionLabel: '同步方式说明',
        onTitleAction: () => { this.syncHelpOpen = true; },
        ready: this.sessionReady, secondaryLabel: '关闭',
        primaryLabel: this.sessionLoadFailed ? '重试' : this.busy ? '同步中…' : '立即同步',
        primaryEnabled: this.sessionReady && (this.sessionLoadFailed || !this.busy),
        onPrimary: () => { if (this.sessionLoadFailed) { this.initialize(); } else { this.saveAndSync(); } },
        onDismiss: () => { this.closeSection(); }, body: () => { this.syncContent() } })
    }
  }
}

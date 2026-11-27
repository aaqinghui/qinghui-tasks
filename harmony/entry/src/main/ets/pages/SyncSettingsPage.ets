import { QhFormHost } from '../components/QhFormHost';
import { S3SettingsPage } from './S3SettingsPage';
import { SiyuanConnection, SiyuanConnectionFields } from './SiyuanSettingsPage';
import { QhAppearanceScope } from '../components/QhAppearanceScope';
import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { OrganizerKind } from '../data/OrganizerModels';
import { common } from '@kit.AbilityKit';
import { QhBorder, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhSegmented } from '../components/QhNavigation';
import {
  QhButton,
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
  parseStoredConflict
} from '../data/SyncConflictLogic';
import {
  AuthOperationResult,
  SyncEngine,
  SyncStatusListener
} from '../data/SyncEngine';
import { Task, TaskTag } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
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
  @Local siyuan: SiyuanConnection = new SiyuanConnection();
  @Event onClose: () => void = () => {};
  @Local account: SyncAccount | undefined = undefined;
  @Local serverUrl: string = '';
  @Local email: string = '';
  @Local password: string = '';
  @Local displayName: string = '';
  @Local formMode: string = AuthFormMode.login;
  @Local formErrors: AuthFormErrors = new AuthFormErrors();
  @Local authenticated: boolean = false;
  @Local showAuthForm: boolean = true;
  @Local busy: boolean = false;
  @Local statusMessage: string = '';
  @Local statusTone: string = 'muted';
  @Local lastRevision: number = 0;
  @Local conflicts: Task[] = [];
  @Local tags: TaskTag[] = [];
  @Local pendingAuthInput: AuthFormInput | undefined = undefined;
  @Local switchConfirmOpen: boolean = false;
  @Local logoutConfirmOpen: boolean = false;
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

  private readonly syncListener: SyncStatusListener = (outcome: SyncOutcome): void => {
    if (!this.mounted) { return; }
    if (outcome.status !== SyncTaskStatus.running) {
      this.statusMessage = outcome.message;
      this.statusTone = this.toneForStatus(outcome.status);
      this.lastRevision = outcome.revision;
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
      this.lastRevision = state.account?.revision ?? 0;
      this.sessionReady = true;
      this.reloadSiyuan();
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
      this.lastRevision = await HttpSettingsStore.shared().getLastRevision();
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
    this.statusMessage = '正在同步旧账号并切换…';
    this.statusTone = 'primary';
    try {
      const result = await SyncEngine.shared().authenticate(
        this.formMode,
        input,
        true
      );
      this.applyAuthResult(result);
    } catch (error) {
      this.showError(error);
    } finally {
      this.pendingAuthInput = undefined;
      this.busy = false;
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
    this.reloadSiyuan();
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
      this.lastRevision = outcome.revision;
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
    this.statusMessage = '正在同步并退出…';
    this.statusTone = 'primary';
    try {
      const result = await SyncEngine.shared().logout();
      this.authenticated = false;
      this.account = undefined;
      this.showAuthForm = true;
      this.displayName = '';
      this.password = '';
      this.conflicts = [];
      this.statusMessage = result.outcome.message;
      this.statusTone = 'success';
      this.reloadSiyuan();
      this.refreshBackgroundSyncStatus(false);
    } catch (error) {
      this.showError(error);
    } finally {
      this.busy = false;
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

  private conflictRows(task: Task): ConflictDisplay[] {
    const snapshot = this.conflictSnapshot(task);
    return snapshot === undefined ? [] : conflictDifferences(task, snapshot, this.tags);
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

  @Builder
  settingsSectionTitle(title: string) {
    Text(title)
      .width('100%')
      .padding({ left: QhSpacing.xxs, top: QhSpacing.sm, bottom: 3 })
      .fontSize(QhType.labelLargeSize)
      .fontWeight(QhWeights.medium)
      .fontColor(qhColors(this.dark).mutedStrong)
  }

  @Builder
  statusCard() {
    Column({ space: QhSpacing.sm }) {
      Row({ space: QhSpacing.sm }) {
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width(42)
            .height(42)
            .borderRadius(14)
            .backgroundColor(this.statusTone === 'danger'
              ? qhColors(this.dark).redSoft
              : qhColors(this.dark).primarySoft)
          QhIcon({
            name: this.busy ? 'refresh' : 'cloud_sync',
            color: this.statusColor(),
            iconSize: 23
          })
        }
        Column({ space: 2 }) {
          Text(this.busy ? '同步进行中' : (this.authenticated ? '清辉服务器已连接' : '尚未登录'))
            .width('100%')
            .fontSize(QhType.titleMediumSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          Text(this.statusMessage.length > 0
            ? this.statusMessage
            : '登录后可手动同步；自动同步由本页开关控制。')
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .fontColor(this.statusColor())
            .lineHeight(QhType.bodySmallLine)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      if (this.recoveryHint.length > 0) {
        Text(this.recoveryHint)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).mutedStrong)
      }
      Row({ space: QhSpacing.xs }) {
        Text(`同步游标 revision ${this.lastRevision}`)
          .layoutWeight(1)
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
        if (this.authenticated) {
          QhTextButton({
            label: this.busy ? '同步中' : '立即同步',
            dark: this.dark,
            isEnabled: !this.busy,
            onTap: () => {
              this.manualSync();
            }
          })
        } else {
          QhTextButton({
            label: '登录',
            dark: this.dark,
            onTap: () => {
              if (this.section === 'sync') { this.section = 'account'; } else { this.openLoginForm(); }
            }
          })
        }
      }
      .width('100%')
      QhDivider({ dark: this.dark })
      Row({ space: QhSpacing.sm }) {
        Column({ space: 2 }) {
          Text('自动同步')
            .width('100%')
            .fontSize(QhType.titleSmallSize)
            .fontWeight(QhWeights.medium)
            .fontColor(qhColors(this.dark).ink)
          Text('登录后使用系统延迟任务，每 2 小时最早尝试一次，不保证准时。')
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .lineHeight(QhType.bodySmallLine)
            .fontColor(qhColors(this.dark).mutedStrong)
          if (this.backgroundSyncStatus.length > 0) {
            Text(this.backgroundSyncStatus)
              .width('100%')
              .fontSize(QhType.labelMediumSize)
              .lineHeight(QhType.labelMediumLine)
              .fontColor(qhColors(this.dark).muted)
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        QhSwitch({
          checked: this.autoSyncEnabled,
          dark: this.dark,
          isEnabled: this.authenticated && !this.busy && !this.autoSyncBusy,
          onCheckedChange: (enabled: boolean) => {
            this.changeAutoSync(enabled);
          }
        })
      }
      .width('100%')
      .accessibilityText('自动同步')
    }
    .width('100%')
    .padding(QhSpacing.md)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('sync', 'card').radius)
  }

  @Builder
  accountArea() {
    Column({ space: qhRole('account', 'card').gap }) {
      ForEach(qhOrder('account'), (slot: string) => {
        if (slot === 'account') {
          this.accountCard()
        } else if (slot === 'server') {
          this.authForm()
        }
      }, (slot: string) => slot)
    }
    .width('100%')
  }

  @Builder
  accountCard() {
    if (this.account !== undefined) {
      Column({ space: QhSpacing.sm }) {
        Row({ space: QhSpacing.sm }) {
          Stack({ alignContent: Alignment.Center }) {
            Row()
              .width(42)
              .height(42)
              .borderRadius(21)
              .backgroundColor(qhColors(this.dark).primarySoft)
            Text(this.account.displayName.length > 0
              ? this.account.displayName.substring(0, 1).toUpperCase()
              : 'Q')
              .fontSize(QhType.titleMediumSize)
              .fontWeight(QhWeights.bold)
              .fontColor(qhColors(this.dark).primary)
          }
          Column({ space: 2 }) {
            Text(this.account.displayName.length > 0 ? this.account.displayName : '清辉账号')
              .width('100%')
              .fontSize(QhType.titleSmallSize)
              .fontWeight(QhWeights.semibold)
              .fontColor(qhColors(this.dark).ink)
            Text(this.account.email)
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).mutedStrong)
            Text(this.account.workspaceName.length > 0
              ? this.account.workspaceName
              : this.account.workspaceId)
              .width('100%')
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        QhDivider({ dark: this.dark })
        Row({ space: QhSpacing.xs }) {
          QhTextButton({
            label: this.showAuthForm ? '收起登录表单' : '切换账号',
            dark: this.dark,
            onTap: () => {
              if (this.showAuthForm) {
                this.showAuthForm = false;
              } else {
                this.openSwitchForm();
              }
            }
          })
          Blank()
          QhTextButton({
            label: '退出登录',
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
      .padding(QhSpacing.md)
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(qhRole('account', 'card').radius)
    }
  }

  @Builder
  authForm() {
    if (this.showAuthForm) {
      Column({ space: QhSpacing.md }) {
        Column({ space: QhSpacing.xs }) {
          Text(this.account === undefined ? '连接清辉服务器' : '登录其他账号')
            .width('100%')
            .fontSize(QhType.titleMediumSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          Text('会话令牌写入系统安全存储，不写入普通偏好设置，也不会出现在日志中。')
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        QhSegmented({
          labels: ['登录', '注册'],
          selected: this.modeIndex(),
          dark: this.dark,
          onSelect: (index: number) => {
            this.changeMode(index);
          }
        })
        QhTextField({
          value: this.serverUrl,
          label: '服务器地址',
          placeholder: 'https://tasks.example.com',
          helper: this.formErrors.serverUrl.length > 0
            ? this.formErrors.serverUrl
            : '只接受 http:// 或 https:// 地址',
          isError: this.formErrors.serverUrl.length > 0,
          dark: this.dark,
          isEnabled: !this.busy,
          inputType: InputType.URL,
          onValueChange: (value: string) => {
            this.serverUrl = value;
          }
        })
        QhTextField({
          value: this.email,
          label: '邮箱',
          placeholder: 'name@example.com',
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
          placeholder: '至少 8 字节，最多 72 字节',
          helper: this.formErrors.password,
          isError: this.formErrors.password.length > 0,
          dark: this.dark,
          isEnabled: !this.busy,
          inputType: InputType.Password,
          maxLength: 72,
          onValueChange: (value: string) => {
            this.password = value;
          }
        })
        if (this.formMode === AuthFormMode.register) {
          QhTextField({
            value: this.displayName,
            label: '显示名称',
            placeholder: '例如：小林',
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

      }
      .width('100%')
      .padding(QhSpacing.md)
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(qhRole('account', 'card').radius)
    }
  }

  @Builder
  backupSection() {
    Column({ space: QhSpacing.sm }) {
      Row({ space: QhSpacing.sm }) {
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width(34)
            .height(34)
            .borderRadius(11)
            .backgroundColor(qhColors(this.dark).primarySoft)
          QhIcon({
            name: 'system_update',
            color: qhColors(this.dark).primary,
            iconSize: 19
          })
        }
        .width(34)
        .height(34)
        Column({ space: 1 }) {
          Text('本地 JSON 备份')
            .width('100%')
            .fontSize(QhType.titleSmallSize)
            .fontWeight(QhWeights.medium)
            .fontColor(qhColors(this.dark).ink)
          Text('任务、重复实例、提醒、检查项、标签、分类、清单和筛选器')
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .lineHeight(QhType.bodySmallLine)
            .fontColor(qhColors(this.dark).mutedStrong)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      Row({ space: QhSpacing.xs }) {
        QhButton({
          label: '导出备份',
          tone: 'primary',
          dark: this.dark,
          isEnabled: !this.backupBusy,
          loading: this.backupBusy && this.backupAction === 'export',
          onTap: () => {
            this.exportBackup();
          }
        })
        QhButton({
          label: '导入备份',
          tone: 'secondary',
          dark: this.dark,
          isEnabled: !this.backupBusy,
          loading: this.backupBusy && this.backupAction === 'import',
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
      Text('导入只补入本机缺少的 ID，不覆盖已有数据；备份不包含服务器 Token 或密码。')
        .width('100%')
        .fontSize(QhType.labelMediumSize)
        .lineHeight(QhType.labelMediumLine)
        .fontColor(qhColors(this.dark).muted)
    }
    .width('100%')
    .padding(QhSpacing.md)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('backup', 'card').radius)
  }

  @Builder
  s3Row() {
    Row({ space: QhSpacing.sm }) {
      Stack({ alignContent: Alignment.Center }) {
        Row()
          .width(34)
          .height(34)
          .borderRadius(11)
          .backgroundColor(qhColors(this.dark).primarySoft)
        QhIcon({
          name: 'folder_open',
          color: qhColors(this.dark).primary,
          iconSize: 19
        })
      }
      .width(34)
      .height(34)
      Column({ space: 1 }) {
        Text('S3 兼容存储')
          .width('100%')
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
        Text('连接对象存储，同步任务与备份')
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).mutedStrong)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      QhIcon({
        name: 'chevron_right',
        color: qhColors(this.dark).mutedStrong,
        iconSize: 16
      })
    }
    .width('100%')
    .padding(QhSpacing.md)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('sync', 'card').radius)
    .onClick(() => {
      this.section = 's3';
    })
    .accessibilityText('S3 兼容存储')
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
                    Text(slot === 'device' ? `本机：${row.localValue}` : `远端：${row.remoteValue}`)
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
                label: '保留本机',
                tone: 'secondary',
                dark: this.dark,
                isEnabled: !this.busy,
                onTap: () => {
                  this.requestConflictResolution(task.id, true);
                }
              })
              Blank()
              QhButton({
                label: '采用远端',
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
    if (this.switchConfirmOpen) {
      QhDialog({
        dark: this.dark,
        page: 'account',
        title: '切换清辉账号？',
        body: '切换前会先同步当前账号；只有同步成功且没有冲突时才会清理本机旧账号数据。失败会取消切换并保留数据。',
        confirmLabel: '同步并切换',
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
        title: '退出并清理本机数据？',
        body: '会先同步当前账号；成功后退出会话并清理本机旧账号任务、筛选器和元数据。同步失败或仍有冲突时会取消退出。',
        confirmLabel: '同步并退出',
        cancelLabel: '取消',
        onCancel: () => {
          this.logoutConfirmOpen = false;
        },
        onConfirm: () => {
          this.confirmLogout();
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

  private reloadSiyuan(): void {
    const context = this.getUIContext().getHostContext();
    if (this.entry === 'sync' && context !== undefined) { this.siyuan.load(context as common.UIAbilityContext); }
  }

  private async saveAndSync(): Promise<void> {
    if (this.siyuan.address.trim()) {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      if (!await this.siyuan.run(context, this.authenticated ? 'save' : 'sync')) { return; }
    }
    if (this.authenticated) {
      await this.manualSync();
    } else if (!this.siyuan.address.trim()) {
      this.statusTone = 'warning';
      this.statusMessage = '请配置清辉服务器或思源连接后再同步。';
    }
  }

  @Builder
  providers() {
    QhButton({ label: this.authenticated ? '管理清辉服务器' : '配置清辉服务器', tone: 'secondary',
      dark: this.dark, stretch: true, onTap: () => { this.section = 'account'; } })
    SiyuanConnectionFields({ connection: this.siyuan, dark: this.dark })
    this.s3Row()
  }

  @Builder
  syncFields() {
    ForEach(qhOrder('sync'), (slot: string) => {
      if (slot === 'status') {
        this.statusCard()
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
    if (this.statusMessage) {
      Text(this.statusMessage).width('100%').fontSize(QhType.bodySmallSize).fontColor(this.statusColor())
    }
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
    if (this.switchConfirmOpen || this.logoutConfirmOpen || this.backupConfirmOpen) {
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
      QhFormHost({ presentation: 'dialog', page: 'sync', title: '同步与备份', dark: this.dark,
        ready: this.sessionReady, secondaryLabel: '关闭',
        primaryLabel: this.sessionLoadFailed ? '重试' : this.busy || this.siyuan.busy ? '同步中…' : '保存并同步',
        primaryEnabled: this.sessionReady && (this.sessionLoadFailed || (!this.busy && !this.siyuan.busy)),
        onPrimary: () => { if (this.sessionLoadFailed) { this.initialize(); } else { this.saveAndSync(); } },
        onDismiss: () => { this.closeSection(); }, body: () => { this.syncContent() } })
    }
  }
}

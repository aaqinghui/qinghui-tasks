import { common } from '@kit.AbilityKit';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhButton, QhChip, QhTextButton } from '../components/QhPrimitives';
import { QhDialog } from '../components/QhFeedback';
import { QhIcon } from '../components/QhIcon';
import { ThemeMode } from '../data/AppPreferences';
import { CompletedTasksMode } from '../data/TaskModels';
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

@ComponentV2
export struct SettingsPlaceholderPage {
  @Param dark: boolean = false;
  @Param themeMode: string = ThemeMode.system;
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Event onClose: () => void = () => {};
  @Event onThemeModeChange: (mode: string) => void = (mode: string) => {};
  @Event onCompletedModeChange: (mode: string) => void = (mode: string) => {};
  @Event onOpenCompleted: () => void = () => {};
  @Event onOpenSync: () => void = () => {};
  @Event onOpenExternalCalendar: () => void = () => {};
  @Local backupBusy: boolean = false;
  @Local backupAction: string = '';
  @Local backupStatus: string = '';
  @Local backupTone: string = 'muted';
  @Local backupConfirmOpen: boolean = false;
  @Local pendingBackup: BackupPayload | undefined = undefined;
  @Local pendingBackupSummary: string = '';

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
      const snapshot = new BackupSnapshot(
        await repository.getAllTasks(true),
        await repository.getCategories(),
        await repository.getProjects(),
        await repository.getTags(),
        await repository.getTaskFilters(true)
      );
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
    const counts = `任务 ${snapshot.tasks.length} 条、分类 ${snapshot.categories.length} 个、` +
      `清单 ${snapshot.projects.length} 个、标签 ${snapshot.tags.length} 个、` +
      `筛选器 ${snapshot.taskFilters.length} 个`;
    this.setBackupStatus(
      `${result.message}：${result.fileName}（${kb} KB）。包含${counts}。`,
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

  @Builder
  backupImportDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.cancelBackupImport();
        })
      QhDialog({
        dark: this.dark,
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
    .width('100%')
    .height('100%')
  }

  build() {
    Stack() {
      Column() {
      QhTopBar({
        title: '设置',
        subtitle: '外观偏好保存在本机',
        dark: this.dark,
        showBack: true,
        showSearch: false,
        showMore: false,
        onBack: () => {
          this.onClose();
        }
      })
      Scroll() {
        Column({ space: QhSpacing.md }) {
          Column({ space: QhSpacing.sm }) {
            Row({ space: QhSpacing.sm }) {
              Stack({ alignContent: Alignment.Center }) {
                Row()
                  .width(42)
                  .height(42)
                  .borderRadius(14)
                  .backgroundColor(qhColors(this.dark).primarySoft)
                QhIcon({
                  name: 'cloud_sync',
                  color: qhColors(this.dark).primary,
                  iconSize: 23
                })
              }
              Column({ space: 2 }) {
                Text('同步与备份')
                  .width('100%')
                  .fontSize(QhType.titleSmallSize)
                  .fontWeight(QhWeights.semibold)
                  .fontColor(qhColors(this.dark).ink)
                Text('登录清辉服务器，手动同步任务、清单、标签和筛选器')
                  .width('100%')
                  .fontSize(QhType.bodySmallSize)
                  .fontColor(qhColors(this.dark).muted)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              QhIcon({
                name: 'chevron_right',
                color: qhColors(this.dark).muted,
                iconSize: 20
              })
            }
            .width('100%')
            .constraintSize({ minHeight: 58 })
            .onClick(() => {
              this.onOpenSync();
            })
            .accessibilityText('同步与备份')
            Text('清辉服务器负责账号、任务同步和外部日历连接；后台定时同步仍由前台同步补足。')
              .width('100%')
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .width('100%')
          .padding(QhSpacing.md)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)
          Column({ space: QhSpacing.sm }) {
            Row({ space: QhSpacing.sm }) {
              Stack({ alignContent: Alignment.Center }) {
                Row()
                  .width(42)
                  .height(42)
                  .borderRadius(14)
                  .backgroundColor(qhColors(this.dark).primarySoft)
                QhIcon({
                  name: 'system_update',
                  color: qhColors(this.dark).primary,
                  iconSize: 23
                })
              }
              Column({ space: 2 }) {
                Text('数据与备份')
                  .width('100%')
                  .fontSize(QhType.titleSmallSize)
                  .fontWeight(QhWeights.semibold)
                  .fontColor(qhColors(this.dark).ink)
                Text('使用系统文档选择器导出或合并导入 Android 兼容 JSON')
                  .width('100%')
                  .fontSize(QhType.bodySmallSize)
                  .fontColor(qhColors(this.dark).muted)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            Text('备份包含任务、重复实例、提醒、检查项、标签、分类、清单和筛选器；' +
              '不包含服务器 Token、密码或外部日历凭据。')
              .width('100%')
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).muted)
            QhButton({
              label: '导出 JSON 备份',
              tone: 'primary',
              dark: this.dark,
              loading: this.backupBusy && this.backupAction === 'export',
              isEnabled: !this.backupBusy,
              stretch: true,
              onTap: () => {
                this.exportBackup();
              }
            })
            QhButton({
              label: '导入并合并备份',
              tone: 'secondary',
              dark: this.dark,
              loading: this.backupBusy && this.backupAction === 'import',
              isEnabled: !this.backupBusy,
              stretch: true,
              onTap: () => {
                this.chooseBackup();
              }
            })
            if (this.backupStatus.length > 0) {
              Text(this.backupStatus)
                .width('100%')
                .fontSize(QhType.bodySmallSize)
                .lineHeight(QhType.bodySmallLine)
                .fontColor(this.backupStatusColor())
                .accessibilityText(this.backupStatus)
            }
            Text('导入只补入本机缺少的 ID，不覆盖已有数据；完成后会刷新提醒与本地同步标记。')
              .width('100%')
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .width('100%')
          .padding(QhSpacing.md)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)
          Column({ space: QhSpacing.sm }) {
            Row({ space: QhSpacing.sm }) {
              Stack({ alignContent: Alignment.Center }) {
                Row()
                  .width(42)
                  .height(42)
                  .borderRadius(14)
                  .backgroundColor(qhColors(this.dark).greenSoft)
                QhIcon({
                  name: 'calendar',
                  color: qhColors(this.dark).green,
                  iconSize: 23
                })
              }
              Column({ space: 2 }) {
                Text('外部日历')
                  .width('100%')
                  .fontSize(QhType.titleSmallSize)
                  .fontWeight(QhWeights.semibold)
                  .fontColor(qhColors(this.dark).ink)
                Text('订阅 ICS / WebCal 或 CalDAV，只读显示在日历视图')
                  .width('100%')
                  .fontSize(QhType.bodySmallSize)
                  .fontColor(qhColors(this.dark).muted)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              QhIcon({
                name: 'chevron_right',
                color: qhColors(this.dark).muted,
                iconSize: 20
              })
            }
            .width('100%')
            .constraintSize({ minHeight: 58 })
            .onClick(() => {
              this.onOpenExternalCalendar();
            })
            .accessibilityText('外部日历')
            Text('外部日程不会进入任务、矩阵、今天统计或任务备份。')
              .width('100%')
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .width('100%')
          .padding(QhSpacing.md)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)
          Text('外观')
            .width('100%')
            .fontSize(QhType.titleMediumSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          Row({ space: QhSpacing.xs }) {
            QhChip({
              label: '跟随系统',
              selected: this.themeMode === ThemeMode.system,
              dark: this.dark,
              onTap: () => {
                this.onThemeModeChange(ThemeMode.system);
              }
            })
            QhChip({
              label: '浅色',
              selected: this.themeMode === ThemeMode.light,
              dark: this.dark,
              onTap: () => {
                this.onThemeModeChange(ThemeMode.light);
              }
            })
            QhChip({
              label: '深色',
              selected: this.themeMode === ThemeMode.dark,
              dark: this.dark,
              onTap: () => {
                this.onThemeModeChange(ThemeMode.dark);
              }
            })
          }
          .width('100%')
          Column({ space: QhSpacing.sm }) {
            Row({ space: QhSpacing.sm }) {
              QhIcon({
                name: 'completed',
                color: qhColors(this.dark).primary,
                iconSize: 20
              })
              Column({ space: 2 }) {
                Text('已完成任务显示')
                  .width('100%')
                  .fontSize(QhType.titleSmallSize)
                  .fontWeight(QhWeights.semibold)
                  .fontColor(qhColors(this.dark).ink)
                Text(CompletedTasksMode.description(this.completedMode))
                  .width('100%')
                  .fontSize(QhType.bodySmallSize)
                  .fontColor(qhColors(this.dark).muted)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            Row({ space: QhSpacing.xs }) {
              ForEach(CompletedTasksMode.values(), (mode: string) => {
                QhChip({
                  label: CompletedTasksMode.label(mode),
                  selected: this.completedMode === mode,
                  dark: this.dark,
                  onTap: () => {
                    this.onCompletedModeChange(mode);
                  }
                })
              }, (mode: string) => mode)
            }
            .width('100%')
            Row() {
              QhTextButton({
                label: '查看已完成任务',
                dark: this.dark,
                onTap: () => {
                  this.onOpenCompleted();
                }
              })
              Blank()
            }
            .width('100%')
          }
          .width('100%')
          .padding(QhSpacing.md)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)
          Column({ space: QhSpacing.xs }) {
            Text('本地优先')
              .width('100%')
              .fontSize(QhType.titleSmallSize)
              .fontWeight(QhWeights.semibold)
              .fontColor(qhColors(this.dark).ink)
            Text('任务、重复规则和日历投影都先保存在本机。清辉服务器同步失败或会话失效时，本地任务仍会保留。')
              .width('100%')
              .fontSize(QhType.bodyMediumSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .width('100%')
          .padding(QhSpacing.md)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)
        }
        .width('100%')
        .padding(QhSpacing.lg)
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .backgroundColor(qhColors(this.dark).canvas)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
      if (this.backupConfirmOpen) {
        this.backupImportDialog()
      }
    }
    .width('100%')
    .height('100%')
  }
}

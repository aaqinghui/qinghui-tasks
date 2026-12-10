import { remoteEndpoint, remoteSecret, S3Config } from '../data/RemoteStoreTransport';
import { runS3Exclusive } from '../data/S3BackupService';
import { TaskRepository } from '../data/TaskRepository';
import { common } from '@kit.AbilityKit';
import { QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhFormHost } from '../components/QhFormHost';
import { QhSwitch, QhTextButton, QhTextField } from '../components/QhPrimitives';
import { QhDialog } from '../components/QhFeedback';
import { QhSettingsSurface } from '../components/QhSettings';
import { S3Preferences } from '../data/S3Preferences';
import { BackgroundSyncScheduler } from '../workscheduler/BackgroundSyncScheduler';

@ComponentV2
export struct S3SettingsPage {
  @Provider('qhAppearancePage') appearancePage: string = 'backup';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Local endpoint: string = '';
  @Local bucket: string = '';
  @Local objectKey: string = 'qinghui/tasks.json';
  @Local region: string = 'us-east-1';
  private generation: number = -1;
  @Local secret: string = '';
  @Local accessKeyId: string = '';
  @Local savedSecretAvailable: boolean = false;
  @Local autoSyncEnabled: boolean = true;
  @Local status: string = '';
  @Local statusTone: string = 'muted';
  @Local busy: boolean = false;
  @Local clearConfirmOpen: boolean = false;
  @Local helpOpen: boolean = false;

  aboutToAppear(): void {
    this.generation = TaskRepository.shared().accountGeneration;
    this.load();
  }

  private async load(): Promise<void> {
    const hostContext = this.getUIContext().getHostContext();
    if (hostContext === undefined) {
      this.setStatus('无法读取本机设置，请重新打开页面。', 'danger');
      return;
    }
    try {
      const store = S3Preferences.shared();
      await store.initialize(hostContext as common.UIAbilityContext);
      this.endpoint = await store.getEndpoint();
      this.bucket = await store.getBucket();
      this.objectKey = await store.getObjectKey();
      this.region = await store.getRegion();
      this.accessKeyId = await store.getAccessKeyId();
      this.autoSyncEnabled = await store.getAutoSyncEnabled();
      const lastStatus = await store.getLastSyncStatus();
      if (lastStatus.length > 0 && this.status.length === 0) {
        this.setStatus(lastStatus, this.storedStatusTone(lastStatus));
      }
      if (this.endpoint.trim() && this.accessKeyId.trim()) {
        const saved = await (await remoteSecret(
          's3',
          remoteEndpoint(this.endpoint).href.replace(/\/+$/, ''),
          this.accessKeyId.trim()
        )).read();
        this.savedSecretAvailable = saved.found && saved.error.length === 0;
      } else {
        this.savedSecretAvailable = false;
      }
    } catch (error) {
      this.setStatus('读取 S3 界面配置失败。', 'danger');
    }
  }

  private setStatus(message: string, tone: string): void {
    this.status = message;
    this.statusTone = tone;
  }

  private storedStatusTone(message: string): string {
    if (message.indexOf('失败') >= 0 || message.indexOf('无法') >= 0 || message.indexOf('错误') >= 0) {
      return 'danger';
    }
    return 'muted';
  }

  private statusColor(): string {
    if (this.statusTone === 'success') {
      return qhColors(this.dark).green;
    }
    if (this.statusTone === 'danger') {
      return qhColors(this.dark).highRed;
    }
    return qhColors(this.dark).mutedStrong;
  }

  private valid(): boolean {
    return (this.endpoint.trim().startsWith('https://') ||
      this.endpoint.trim().startsWith('http://')) &&
      this.bucket.trim().length > 0 &&
      this.objectKey.trim().length > 0 &&
      this.region.trim().length > 0;
  }

  private async changeAutoSync(enabled: boolean): Promise<void> {
    if (this.busy) { return; }
    const previous = this.autoSyncEnabled;
    this.autoSyncEnabled = enabled;
    try {
      await S3Preferences.shared().setAutoSyncEnabled(enabled);
      await BackgroundSyncScheduler.shared().reconcile();
      this.setStatus(
        enabled ? '自动同步已开启，未登录清辉服务器时应用启动和任务变更后同步。' : '自动同步已关闭，后台 S3 调度已取消。',
        'muted'
      );
    } catch (error) {
      this.autoSyncEnabled = previous;
      await S3Preferences.shared().setAutoSyncEnabled(previous);
      this.setStatus('自动同步设置保存失败，请重试。', 'danger');
    }
  }

  private async run(action: string): Promise<void> {
    if (!this.valid() || this.busy) { return; }
    this.busy = true;
    try {
      const hostContext = this.getUIContext().getHostContext();
      if (hostContext === undefined) { throw new Error('无法读取本机设置，请重新打开页面'); }
      if (this.generation !== TaskRepository.shared().accountGeneration) { throw new Error('账号已切换，请重新打开'); }
      const endpoint = remoteEndpoint(this.endpoint).href.replace(/\/+$/, '');
      const store = await remoteSecret('s3', endpoint, this.accessKeyId.trim());
      let secret = this.secret;
      if (!secret) { secret = (await store.read()).token; }
      if (!this.accessKeyId.trim() || !secret) { throw new Error('请填写 Access Key ID 和 Secret Access Key'); }
      const config: S3Config = { endpoint: endpoint, bucket: this.bucket.trim(), key: this.objectKey.trim(), region: this.region.trim(), id: this.accessKeyId.trim(), secret: secret };
      if (this.secret) { await store.save(secret); }
      this.savedSecretAvailable = true;
      const prefs = S3Preferences.shared();
      await prefs.save(endpoint, config.bucket, config.key, config.region, config.id);
      this.secret = '';
      await BackgroundSyncScheduler.shared().reconcile();
      const message = await runS3Exclusive(hostContext as common.UIAbilityContext, config, action === 'check');
      if (action !== 'check') {
        await prefs.setLastSyncAt(Date.now());
        await prefs.setLastSyncStatus(message);
      }
      this.setStatus(message, 'success');
    } catch (error) {
      const message = (error as Error).message || '操作失败，请重试';
      if (action !== 'check') {
        await S3Preferences.shared().setLastSyncStatus(message);
      }
      this.setStatus(message, 'danger');
    }
    finally { this.busy = false; }
  }

  private async clear(): Promise<void> {
    try {
      const prefs = S3Preferences.shared();
      const endpoint = await prefs.getEndpoint();
      if (endpoint) { await (await remoteSecret('s3', remoteEndpoint(endpoint).href.replace(/\/+$/, ''), await prefs.getAccessKeyId())).clear(); }
      await prefs.clear();
      this.secret = '';
      this.endpoint = '';
      this.bucket = '';
      this.objectKey = 'qinghui/tasks.json';
      this.region = 'us-east-1';
      this.accessKeyId = '';
      this.savedSecretAvailable = false;
      this.autoSyncEnabled = true;
      await BackgroundSyncScheduler.shared().reconcile();
      this.setStatus('已清除本机 S3 界面配置。', 'muted');
    } catch (error) {
      this.setStatus('清除失败，请重试。', 'danger');
    } finally {
      this.clearConfirmOpen = false;
    }
  }

  @Builder
  formCard() {
    QhSettingsSurface({ page: 'backup', dark: this.dark }) {
      Column({ space: QhSpacing.sm }) {
        QhTextField({
          value: this.endpoint,
          label: 'Endpoint',
          labelInside: true,
          placeholder: 'https://s3.example.com',
          dark: this.dark,
          isEnabled: !this.busy,
          inputType: InputType.URL,
          onValueChange: (value: string) => {
            this.endpoint = value;
          }
        })
        QhTextField({
          value: this.bucket,
          label: 'Bucket',
          labelInside: true,
          dark: this.dark,
          isEnabled: !this.busy,
          onValueChange: (value: string) => {
            this.bucket = value;
          }
        })
        QhTextField({
          value: this.objectKey,
          label: '对象路径',
          labelInside: true,
          placeholder: 'qinghui/tasks.json',
          dark: this.dark,
          isEnabled: !this.busy,
          onValueChange: (value: string) => {
            this.objectKey = value;
          }
        })
        QhTextField({
          value: this.region,
          label: 'Region',
          labelInside: true,
          dark: this.dark,
          isEnabled: !this.busy,
          onValueChange: (value: string) => {
            this.region = value;
          }
        })
        QhTextField({
          value: this.accessKeyId,
          label: 'Access Key ID',
          labelInside: true,
          dark: this.dark,
          isEnabled: !this.busy,
          onValueChange: (value: string) => {
            this.accessKeyId = value;
          }
        })
        QhTextField({
          value: this.secret,
          label: this.savedSecretAvailable
            ? 'Secret Access Key（留空保留已保存值）'
            : 'Secret Access Key',
          labelInside: true,
          dark: this.dark,
          isEnabled: !this.busy,
          inputType: InputType.Password,
          onValueChange: (value: string) => { this.secret = value; }
        })
        Row() {
          QhTextButton({
            label: '清除配置',
            tone: 'danger',
            dark: this.dark,
            isEnabled: !this.busy,
            onTap: () => {
              this.clearConfirmOpen = true;
            }
          })
          Blank()
          QhTextButton({
            label: '测试连接',
            dark: this.dark,
            isEnabled: this.valid() && !this.busy,
            onTap: () => { this.run('check'); }
          })
        }.width('100%').alignItems(VerticalAlign.Center)
        Row({ space: QhSpacing.sm }) {
          Column({ space: 2 }) {
            Text('自动同步').fontSize(QhType.bodyMediumSize).fontWeight(QhWeights.semibold)
              .fontColor(qhColors(this.dark).ink)
            Text('未登录清辉服务器时，应用启动和本机任务变更后同步')
              .fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          QhSwitch({
            checked: this.autoSyncEnabled,
            dark: this.dark,
            isEnabled: !this.busy,
            onCheckedChange: (enabled: boolean) => { this.changeAutoSync(enabled); }
          })
        }.width('100%').alignItems(VerticalAlign.Center)
        if (this.status.length > 0) {
          Text(this.status)
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .lineHeight(QhType.bodySmallLine)
            .fontColor(this.statusColor())
        }
      }
      .width('100%')
      .padding(QhSpacing.md)
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  clearDialog() {
    Stack({ alignContent: Alignment.Center }) {
      QhDialog({
        dark: this.dark,
        title: '清除 S3 配置？',
        body: '将删除本机保存的 Endpoint、Bucket、Access Key 和加密密钥。已上传的云端对象不会被删除。',
        confirmLabel: '清除',
        cancelLabel: '取消',
        confirmTone: 'danger',
        onCancel: () => {
          this.clearConfirmOpen = false;
        },
        onConfirm: () => {
          this.clear();
        }
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  fields() {
    this.formCard()
  }

  build() {
    if (this.helpOpen) {
      QhDialog({
        dark: this.dark,
        page: 'backup',
        title: 'S3 连接说明',
        body: '任务、分类、清单和看板以一个 JSON 对象保存。存储服务需支持 SigV4 条件写入。密钥在本机加密保存。仅本地 MinIO 测试使用 HTTP。开启自动同步后，未登录清辉服务器时应用启动和本机任务变更后同步。',
        confirmLabel: '知道了',
        cancelLabel: '',
        onCancel: () => { this.helpOpen = false; },
        onConfirm: () => { this.helpOpen = false; }
      })
    } else if (this.clearConfirmOpen) {
      this.clearDialog()
    } else {
      QhFormHost({ presentation: 'dialog', page: 'backup', title: 'S3 兼容存储', dark: this.dark,
        titleActionIcon: 'info', titleActionLabel: 'S3 连接说明',
        onTitleAction: () => { this.helpOpen = true; },
        primaryLabel: this.busy ? '同步中…' : '保存并同步', primaryEnabled: this.valid() && !this.busy,
        secondaryLabel: '关闭', onPrimary: () => { this.run('sync'); }, onDismiss: this.onClose,
        body: () => { this.fields() } })
    }
  }
}

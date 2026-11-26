import { remoteEndpoint, remoteSecret, S3Config } from '../data/RemoteStoreTransport';
import { exchangeS3 } from '../data/S3BackupService';
import { TaskRepository } from '../data/TaskRepository';
import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { common } from '@kit.AbilityKit';
import { QhBorder, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhButton, QhTextButton, QhTextField } from '../components/QhPrimitives';
import { QhDialog } from '../components/QhFeedback';
import { QhIcon } from '../components/QhIcon';
import { S3Preferences } from '../data/S3Preferences';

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
  @Local status: string = '';
  @Local statusTone: string = 'muted';
  @Local busy: boolean = false;
  @Local clearConfirmOpen: boolean = false;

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
    } catch (error) {
      this.setStatus('读取 S3 界面配置失败。', 'danger');
    }
  }

  private setStatus(message: string, tone: string): void {
    this.status = message;
    this.statusTone = tone;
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

  private async run(action: string): Promise<void> {
    if (!this.valid() || this.busy) { return; }
    this.busy = true;
    try {
      if (this.generation !== TaskRepository.shared().accountGeneration) { throw new Error('账号已切换，请重新打开'); }
      const endpoint = remoteEndpoint(this.endpoint).href.replace(/\/+$/, '');
      const store = await remoteSecret('s3', endpoint, this.accessKeyId.trim());
      let secret = this.secret;
      if (!secret) { secret = (await store.read()).token; }
      if (!this.accessKeyId.trim() || !secret) { throw new Error('请填写 Access Key ID 和 Secret Access Key'); }
      const config: S3Config = { endpoint: endpoint, bucket: this.bucket.trim(), key: this.objectKey.trim(), region: this.region.trim(), id: this.accessKeyId.trim(), secret: secret };
      if (action === 'save') {
        if (this.secret) { await store.save(secret); }
        await S3Preferences.shared().save(endpoint, config.bucket, config.key, config.region, config.id);
        this.secret = '';
        this.setStatus('S3 连接已保存', 'success');
      } else { this.setStatus(await exchangeS3(config, action === 'check'), 'success'); }
    } catch (error) { this.setStatus((error as Error).message || '操作失败，请重试', 'danger'); }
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
      this.setStatus('已清除本机 S3 界面配置。', 'muted');
    } catch (error) {
      this.setStatus('清除失败，请重试。', 'danger');
    } finally {
      this.clearConfirmOpen = false;
    }
  }

  @Builder
  warningCard() {
    Row({ space: QhSpacing.sm }) {
      QhIcon({
        name: 'info',
        color: qhColors(this.dark).primary,
        iconSize: 20
      })
      Text('任务、清单和分类存入同一个备份对象。同步会核对远端版本，密钥保存在系统保险库。')
        .layoutWeight(1)
        .fontSize(QhType.bodySmallSize)
        .lineHeight(QhType.bodySmallLine)
        .fontColor(qhColors(this.dark).mutedStrong)
    }
    .width('100%')
    .padding(QhSpacing.md)
    .backgroundColor(qhColors(this.dark).surface)
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
    .borderRadius(qhRole('backup', 'card').radius)
  }

  @Builder
  formCard() {
    Column({ space: QhSpacing.sm }) {
      QhTextField({
        value: this.endpoint,
        label: 'Endpoint',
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
        dark: this.dark,
        isEnabled: !this.busy,
        onValueChange: (value: string) => {
          this.bucket = value;
        }
      })
      QhTextField({
        value: this.objectKey,
        label: '对象路径',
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
        dark: this.dark,
        isEnabled: !this.busy,
        onValueChange: (value: string) => {
          this.region = value;
        }
      })
      QhTextField({
        value: this.accessKeyId,
        label: 'Access Key ID',
        dark: this.dark,
        isEnabled: !this.busy,
        onValueChange: (value: string) => {
          this.accessKeyId = value;
        }
      })
      QhTextField({
        value: this.secret,
        label: 'Secret Access Key',
        placeholder: '输入密钥，已保存时可留空',
        dark: this.dark,
        isEnabled: !this.busy,
        inputType: InputType.Password,
        onValueChange: (value: string) => { this.secret = value; }
      })
      Row({ space: QhSpacing.sm }) {
        QhTextButton({ label: '测试连接', dark: this.dark, isEnabled: this.valid() && !this.busy, onTap: () => { this.run('check'); } })
        QhButton({ label: '立即同步', dark: this.dark, isEnabled: this.valid() && !this.busy, onTap: () => { this.run('sync'); } })
      }.width('100%')
      if (this.status.length > 0) {
        Text(this.status)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .lineHeight(QhType.bodySmallLine)
          .fontColor(this.statusColor())
      }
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
        QhButton({
          label: '保存配置',
          tone: 'primary',
          dark: this.dark,
          isEnabled: this.valid() && !this.busy,
          onTap: () => {
            this.run('save');
          }
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(QhSpacing.md)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('backup', 'card').radius)
  }

  @Builder
  clearDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.clearConfirmOpen = false;
        })
      QhDialog({
        dark: this.dark,
        title: '清除 S3 配置？',
        body: '将删除本机保存的 Endpoint、Bucket、对象路径、Region 和已保存的密钥。',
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

  build() {
    Stack() {
      Column() {
        QhTopBar({
          title: 'S3 兼容存储',
          dark: this.dark,
          showBack: true,
          showSearch: false,
          showMore: false,
          boldTitle: true,
          onBack: () => {
            this.onClose();
          }
        })
        Scroll() {
          Column({ space: 10 }) {
            Text('对象存储')
              .width('100%')
              .padding({ left: QhSpacing.xxs, top: QhSpacing.sm, bottom: 3 })
              .fontSize(QhType.labelLargeSize)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).mutedStrong)
            ForEach(qhOrder('backup'), (slot: string) => {
              if (slot === 'remote') { this.formCard() }
              else { this.warningCard() }
            }, (slot: string) => slot)
            Row().height(QhSpacing.xxl)
          }
          .width('100%')
          .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
      if (this.clearConfirmOpen) {
        this.clearDialog()
      }
    }
    .width('100%')
    .height('100%')
  }
}

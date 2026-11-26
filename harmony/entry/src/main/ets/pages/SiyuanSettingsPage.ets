import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { QhTopBar } from '../components/QhNavigation';
import { QhButton, QhTextButton, QhTextField } from '../components/QhPrimitives';
import { TaskRepository } from '../data/TaskRepository';
import { remoteEndpoint, remoteScope, remoteSecret, sha256 } from '../data/RemoteStoreTransport';
import { exchangeSiyuan } from '../data/SiyuanExchange';
import { QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';

@ComponentV2
export struct SiyuanSettingsPage {
  @Provider('qhAppearancePage') appearancePage: string = 'sync';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Local address: string = '';
  @Local token: string = '';
  @Local status: string = '';
  @Local failed: boolean = false;
  @Local busy: boolean = false;
  private store: preferences.Preferences | undefined = undefined;
  private generation: number = -1;

  aboutToAppear(): void { this.generation = TaskRepository.shared().accountGeneration; this.load(); }

  private async load(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.store = await preferences.getPreferences(context, `qh_siyuan_settings_${await sha256(await remoteScope())}`);
      this.address = String(await this.store.get('address', ''));
    } catch (_) { this.failed = true; this.status = '读取思源连接失败'; }
  }

  private async run(action: string): Promise<void> {
    if (!this.store || this.busy || !this.address.trim()) { return; }
    this.busy = true; this.status = ''; this.failed = false;
    try {
      if (this.generation !== TaskRepository.shared().accountGeneration) { throw new Error('账号已切换，请重新打开'); }
      const base = remoteEndpoint(this.address).href.replace(/\/+$/, '');
      const vault = await remoteSecret('siyuan', base, '');
      let token = this.token;
      if (!token) { token = (await vault.read()).token; }
      if (!token.trim()) { throw new Error('请填写思源 API Token'); }
      if (action === 'save') {
        if (this.token) { await vault.save(token); }
        await this.store.put('address', base); await this.store.flush(); this.token = '';
        this.status = '思源连接已保存';
      } else {
        this.status = await exchangeSiyuan(this.getUIContext().getHostContext() as common.UIAbilityContext, base, token, action === 'check');
      }
    } catch (error) { this.failed = true; this.status = (error as Error).message || '操作失败，请重试'; }
    finally { this.busy = false; }
  }

  build() {
    Column() {
      QhTopBar({ title: '思源兼容同步', showBack: true, showMore: false, showSearch: false, dark: this.dark, onBack: this.onClose })
      Scroll() {
        Column({ space: QhSpacing.md }) {
          QhTextField({ label: '思源服务器地址', value: this.address, placeholder: 'https://', dark: this.dark,
            isEnabled: !this.busy, onValueChange: (value: string) => { this.address = value; } })
          QhTextField({ label: 'API Token', value: this.token, placeholder: '输入令牌，已保存时可留空', dark: this.dark,
            inputType: InputType.Password, isEnabled: !this.busy, onValueChange: (value: string) => { this.token = value; } })
          Row({ space: QhSpacing.sm }) {
            QhTextButton({ label: '测试连接', dark: this.dark, isEnabled: !this.busy, onTap: () => { this.run('check'); } })
            QhTextButton({ label: '保存配置', dark: this.dark, isEnabled: !this.busy, onTap: () => { this.run('save'); } })
            QhButton({ label: '立即同步', dark: this.dark, isEnabled: !this.busy, onTap: () => { this.run('sync'); } })
          }.width('100%')
          if (this.status) { Text(this.status).fontSize(QhType.bodyMediumSize).fontColor(this.failed ? qhColors(this.dark).highRed : qhColors(this.dark).ink) }
        }.width('100%').padding(QhSpacing.md).alignItems(HorizontalAlign.Start)
      }.width('100%').layoutWeight(1).align(Alignment.TopStart)
    }.width('100%').height('100%').backgroundColor(qhColors(this.dark).canvas)
  }
}

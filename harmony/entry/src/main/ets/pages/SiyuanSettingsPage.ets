import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { QhTextButton, QhTextField } from '../components/QhPrimitives';
import { TaskRepository } from '../data/TaskRepository';
import { remoteEndpoint, remoteScope, remoteSecret, sha256 } from '../data/RemoteStoreTransport';
import { exchangeSiyuan } from '../data/SiyuanExchange';
import { QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';

@ObservedV2
export class SiyuanConnection {
  @Trace address: string = '';
  @Trace token: string = '';
  @Trace status: string = '';
  @Trace failed: boolean = false;
  @Trace busy: boolean = false;
  private store: preferences.Preferences | undefined = undefined;
  private generation: number = -1;

  async load(context: common.UIAbilityContext): Promise<void> {
    const generation = TaskRepository.shared().accountGeneration;
    if (generation === this.generation && this.store !== undefined) { return; }
    this.generation = generation;
    this.store = undefined;
    this.address = '';
    this.token = '';
    this.status = '';
    try {
      const store = await preferences.getPreferences(context, `qh_siyuan_settings_${await sha256(await remoteScope())}`);
      const address = String(await store.get('address', ''));
      if (generation === this.generation && generation === TaskRepository.shared().accountGeneration) {
        this.store = store;
        this.address = address;
      }
    } catch (_) { this.failed = true; this.status = '读取思源连接失败'; }
  }

  async run(context: common.UIAbilityContext, action: string): Promise<boolean> {
    if (!this.store || this.busy || !this.address.trim()) { return false; }
    this.busy = true; this.status = ''; this.failed = false;
    try {
      if (this.generation !== TaskRepository.shared().accountGeneration) { throw new Error('账号已切换，请重新打开'); }
      const base = remoteEndpoint(this.address).href.replace(/\/+$/, '');
      const vault = await remoteSecret('siyuan', base, '');
      let token = this.token;
      if (!token) { token = (await vault.read()).token; }
      if (!token.trim()) { throw new Error('请填写思源 API Token'); }
      if (action !== 'check') {
        if (this.token) { await vault.save(token); }
        await this.store.put('address', base); await this.store.flush(); this.token = '';
        this.status = '思源连接已保存';
      }
      if (action !== 'save') { this.status = await exchangeSiyuan(context, base, token, action === 'check'); }
      return true;
    } catch (error) { this.failed = true; this.status = (error as Error).message || '操作失败，请重试'; return false; }
    finally { this.busy = false; }
  }
}

@ComponentV2
export struct SiyuanConnectionFields {
  @Param connection: SiyuanConnection = new SiyuanConnection();
  @Param dark: boolean = false;

  build() {
    Column({ space: QhSpacing.sm }) {
      Text('思源兼容同步（可选）').fontSize(QhType.titleSmallSize).fontColor(qhColors(this.dark).ink)
      QhTextField({ label: '思源服务器地址', value: this.connection.address, placeholder: 'https://', dark: this.dark,
        isEnabled: !this.connection.busy, onValueChange: (value: string) => { this.connection.address = value; } })
      QhTextField({ label: 'API Token', value: this.connection.token, placeholder: '输入令牌，已保存时可留空',
        dark: this.dark, inputType: InputType.Password, isEnabled: !this.connection.busy,
        onValueChange: (value: string) => { this.connection.token = value; } })
      QhTextButton({ label: '测试连接', dark: this.dark, isEnabled: !this.connection.busy && this.connection.address.trim().length > 0,
        onTap: () => { this.connection.run(this.getUIContext().getHostContext() as common.UIAbilityContext, 'check'); } })
      if (this.connection.status) {
        Text(this.connection.status).fontSize(QhType.bodyMediumSize)
          .fontColor(this.connection.failed ? qhColors(this.dark).highRed : qhColors(this.dark).ink)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

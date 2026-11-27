import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { QhIconButton, QhTextButton, QhTextField } from '../components/QhPrimitives';
import { TaskRepository } from '../data/TaskRepository';
import { remoteEndpoint, remoteScope, remoteSecret, sha256 } from '../data/RemoteStoreTransport';
import { exchangeSiyuan } from '../data/SiyuanExchange';
import { QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';

@ObservedV2
export class SiyuanConnection {
  @Trace address: string = '';
  @Trace token: string = '';
  @Trace tokenSaved: boolean = false;
  @Trace autoSyncEnabled: boolean = true;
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
      const autoSyncEnabled = await store.get('auto_sync_enabled', true);
      let tokenSaved = false;
      if (address.trim()) {
        const base = remoteEndpoint(address).href.replace(/\/+$/, '');
        const saved = await (await remoteSecret('siyuan', base, '')).read();
        tokenSaved = saved.found && saved.error.length === 0;
      }
      if (generation === this.generation && generation === TaskRepository.shared().accountGeneration) {
        this.store = store;
        this.address = address;
        this.autoSyncEnabled = autoSyncEnabled === true;
        this.tokenSaved = tokenSaved;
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
      if (action !== 'check') { this.tokenSaved = true; }
      return true;
    } catch (error) { this.failed = true; this.status = (error as Error).message || '操作失败，请重试'; return false; }
    finally { this.busy = false; }
  }

  async setAutoSync(context: common.UIAbilityContext, enabled: boolean): Promise<void> {
    const previous = this.autoSyncEnabled;
    this.autoSyncEnabled = enabled;
    try {
      if (!this.store) {
        this.store = await preferences.getPreferences(
          context,
          `qh_siyuan_settings_${await sha256(await remoteScope())}`
        );
      }
      await this.store.put('auto_sync_enabled', enabled);
      await this.store.flush();
    } catch (error) {
      this.autoSyncEnabled = previous;
      this.failed = true;
      this.status = '思源自动同步设置保存失败';
    }
  }
}

@ComponentV2
export struct SiyuanConnectionFields {
  @Param connection: SiyuanConnection = new SiyuanConnection();
  @Param dark: boolean = false;
  @Param showHelpButton: boolean = false;
  @Param showTestButton: boolean = false;
  @Event onHelp: () => void = () => {};

  build() {
    Column({ space: QhSpacing.sm }) {
      Text('思源兼容同步（可选）').fontSize(QhType.titleSmallSize).fontWeight(FontWeight.Medium)
        .fontColor(qhColors(this.dark).ink)
      QhTextField({ label: '思源服务器地址', labelInside: true, value: this.connection.address,
        dark: this.dark,
        isEnabled: !this.connection.busy, onValueChange: (value: string) => { this.connection.address = value; } })
      QhTextField({
        label: `API Token${this.connection.tokenSaved ? '（留空保留已保存值）' : ''}`,
        labelInside: true,
        value: this.connection.token,
        dark: this.dark, inputType: InputType.Password, isEnabled: !this.connection.busy,
        onValueChange: (value: string) => { this.connection.token = value; }
      })
      if (this.showHelpButton) {
        Row() {
          QhIconButton({
            icon: 'info',
            label: '思源连接说明',
            dark: this.dark,
            onTap: this.onHelp
          })
        }.width('100%')
      }
      if (this.showTestButton) {
        Row() {
          QhTextButton({
            label: '测试连接',
            dark: this.dark,
            isEnabled: !this.connection.busy && this.connection.address.trim().length > 0,
            onTap: () => {
              this.connection.run(this.getUIContext().getHostContext() as common.UIAbilityContext, 'check');
            }
          })
        }.width('100%')
      }
      if (this.connection.status) {
        Text(this.connection.status).fontSize(QhType.bodyMediumSize)
          .fontColor(this.connection.failed ? qhColors(this.dark).highRed : qhColors(this.dark).ink)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

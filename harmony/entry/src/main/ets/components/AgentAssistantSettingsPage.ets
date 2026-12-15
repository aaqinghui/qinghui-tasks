// Provider-profile settings for the assistant: models, API protocol, base URL and key.
// Edits stay local until Save; remote model discovery runs only after an explicit refresh
// confirmation, so opening the page never fetches the model directory.
// Android mirror: AgentAssistantSettingsPage.kt.
import { AgentModelEntry, AgentProviderProfile } from '../agent/AgentProviderProfiles';
import { AgentApis, AgentModelInfo, AgentProviderTable } from '../agent/AgentModelCatalog';
import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhAssistantPage } from './QhAssistantPage';
import { QhDialogWindow, QhDialogWindowBody } from './QhDialogWindow';
import { QhDialogResult } from './QhDialogLifecycle';
import { QhIcon } from './QhIcon';
import { QhIconButton, QhTextField, QhTextButton } from './QhPrimitives';
import { QhSettingsSectionTitle, QhSettingsSurface } from './QhSettings';
import { QhSpinner } from './QhSpinner';
import { QhMenu, QhMenuItem } from './QhMenu';

const DIALOG_PROTOCOL: string = 'protocol';
const DIALOG_REFRESH: string = 'refresh';
const DIALOG_ADD_MODEL: string = 'addModel';
const DIALOG_DELETE_MODEL: string = 'deleteModel';

/**
 * Settings for one provider profile. Models are local until the user explicitly adds them or
 * confirms a remote refresh; entering this page never fetches the model directory.
 */
@ComponentV2
export struct AgentAssistantSettingsPage {
  @Param dark: boolean = false;
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Param initial: AgentProviderProfile = new AgentProviderProfile(
    '', 'opencode-go', 'OpenCode Go', 'openai-completions', '', true, [], '');
  @Param hasApiKey: boolean = false;
  @Param remoteModels: AgentModelInfo[] = [];
  @Param loading: boolean = false;
  @Param catalogError: string = '';
  @Event onBack: () => void = () => {};
  @Event onOpenProviders: () => void = () => {};
  @Event onRefresh: () => void = () => {};
  @Event onSave: (profile: AgentProviderProfile, apiKey: string) => Promise<string> =
    (_profile: AgentProviderProfile, _apiKey: string) => Promise.resolve('');

  @Local name: string = '';
  @Local api: string = 'openai-completions';
  @Local baseUrl: string = '';
  @Local model: string = '';
  @Local models: AgentModelEntry[] = [];
  @Local apiKey: string = '';
  @Local query: string = '';
  @Local searchOpen: boolean = false;
  @Local error: string = '';
  @Local saving: boolean = false;
  @Local dialog: string = '';
  @Local addId: string = '';
  @Local addName: string = '';
  @Local addError: string = '';
  @Local deleteModelId: string = '';
  private dialogWindow: QhDialogWindow = new QhDialogWindow();

  aboutToAppear(): void {
    this.resetFromProfile();
  }

  aboutToDisappear(): void {
    this.dialogWindow.close(this.getUIContext());
  }

  @Monitor('initial')
  onInitialChanged(): void {
    this.resetFromProfile();
  }

  private resetFromProfile(): void {
    this.name = this.initial.name;
    this.api = this.initial.api;
    this.baseUrl = this.initial.baseUrl;
    this.model = this.initial.selectedModel;
    this.models = this.initial.models.slice();
    this.apiKey = '';
    this.query = '';
    this.searchOpen = false;
    this.error = '';
    this.saving = false;
    this.dialog = '';
    this.addId = '';
    this.addName = '';
    this.addError = '';
    this.deleteModelId = '';
  }

  private providerApis(): string[] {
    const apis = AgentProviderTable.apis(this.initial.preset);
    return apis.length > 0 ? apis : AgentApis.all();
  }

  private defaultBaseUrl(api: string): string {
    return AgentProviderTable.defaultBaseUrl(this.initial.preset, api);
  }

  private keyStored(): boolean {
    return this.hasApiKey || this.apiKey.trim().length > 0;
  }

  private selectedDisplayName(): string {
    const entry = this.models.find((item: AgentModelEntry) => item.id === this.model);
    if (entry !== undefined) {
      return entry.displayName();
    }
    return this.model.length > 0 ? this.model : '未选择';
  }

  private filteredModels(): AgentModelEntry[] {
    const needle = this.query.trim().toLowerCase();
    if (needle.length === 0) {
      return this.models;
    }
    return this.models.filter((entry: AgentModelEntry) =>
      entry.id.toLowerCase().indexOf(needle) >= 0 ||
      entry.displayName().toLowerCase().indexOf(needle) >= 0);
  }

  private remoteAvailable(): AgentModelInfo[] {
    return this.remoteModels.filter((remote: AgentModelInfo) =>
      !this.models.some((entry: AgentModelEntry) => entry.id === remote.id));
  }

  private openDialog(name: string): void {
    if (this.dialogWindow.isActive()) { return; }
    this.dialog = name;
    this.dialogWindow.show(
      this.getUIContext(),
      this.dark,
      () => { this.dialogPanel(); },
      () => { this.dialog = ''; },
      'dialog',
    ).then((result: QhDialogResult): void => {
      if (result === QhDialogResult.Failed) {
        this.dialog = '';
        this.getUIContext().getPromptAction().showToast({ message: '窗口暂时无法打开，请重试。' });
      }
    });
  }

  private closeDialog(): void {
    this.dialogWindow.close(this.getUIContext());
  }

  private selectProtocol(next: string): void {
    this.api = next;
    const defaultUrl = this.defaultBaseUrl(next);
    if (defaultUrl.length > 0) {
      this.baseUrl = defaultUrl;
    }
    this.error = '';
    this.closeDialog();
  }

  private save(): void {
    if (this.saving) {
      return;
    }
    const trimmedName = this.name.trim();
    const url = this.baseUrl.trim();
    if (trimmedName.length === 0) {
      this.error = '名称不能为空';
      return;
    }
    if (url.length === 0) {
      this.error = 'API 地址不能为空';
      return;
    }
    if (!url.toLowerCase().startsWith('http://') && !url.toLowerCase().startsWith('https://')) {
      this.error = 'API 地址必须以 http:// 或 https:// 开头';
      return;
    }
    if (this.models.length === 0) {
      this.error = '请先添加至少一个模型';
      return;
    }
    if (!this.keyStored()) {
      this.error = '请填写 API Key';
      return;
    }
    const selected = this.models.some((entry: AgentModelEntry) => entry.id === this.model)
      ? this.model : this.models[0].id;
    const updated = new AgentProviderProfile(
      this.initial.id,
      this.initial.preset,
      trimmedName,
      this.api,
      url,
      this.initial.enabled,
      this.models.slice(),
      selected,
    );
    this.saving = true;
    this.onSave(updated, this.apiKey.trim()).then((message: string) => {
      this.saving = false;
      if (message.length > 0) {
        this.error = message;
      } else {
        this.error = '';
        this.onBack();
      }
    }).catch((reason: Error) => {
      this.saving = false;
      this.error = reason.message.length > 0 ? reason.message : '保存失败，请稍后重试';
    });
  }

  private addModel(): void {
    const id = this.addId.trim();
    if (id.length === 0) {
      this.addError = '模型 ID 不能为空';
      return;
    }
    if (this.models.some((entry: AgentModelEntry) => entry.id === id)) {
      this.addError = '模型已存在';
      return;
    }
    this.models = this.models.concat([new AgentModelEntry(id, this.addName.trim())]);
    this.model = id;
    this.error = '';
    this.closeDialog();
  }

  private deleteModel(): void {
    const id = this.deleteModelId;
    this.closeDialog();
    if (id.length === 0) {
      return;
    }
    this.models = this.models.filter((entry: AgentModelEntry) => entry.id !== id);
    if (this.model === id) {
      this.model = this.models.length > 0 ? this.models[0].id : '';
    }
  }

  private modelMenuItems(entry: AgentModelEntry): QhMenuItem[] {
    return [
      {
        id: 'select',
        label: '设为当前',
        enabled: entry.id !== this.model,
        action: () => {
          this.model = entry.id;
          this.error = '';
        }
      },
      {
        id: 'delete',
        label: '删除',
        icon: 'delete',
        action: () => {
          this.deleteModelId = entry.id;
          this.openDialog(DIALOG_DELETE_MODEL);
        }
      },
    ];
  }

  @Builder
  header() {
    Row({ space: QhSpacing.xs }) {
      QhTextButton({
        label: '取消',
        dark: this.dark,
        onTap: () => { this.onBack(); }
      })
      Text('助手设置')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(QhType.titleLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      QhTextButton({
        label: '保存',
        dark: this.dark,
        isEnabled: !this.saving,
        onTap: () => { this.save(); }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
    .background(qhColors(this.dark).surface, {
      ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.TOP]
    })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  valueRow(label: string, value: string, onTap: () => void) {
    Row({ space: QhSpacing.xs }) {
      Text(label)
        .layoutWeight(1)
        .fontSize(QhType.bodyLargeSize)
        .fontColor(qhColors(this.dark).ink)
      Text(value)
        .constraintSize({ maxWidth: 190 })
        .fontSize(QhType.bodyMediumSize)
        .fontColor(qhColors(this.dark).mutedStrong)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      QhIcon({ name: 'chevron_right', color: qhColors(this.dark).muted, iconSize: 18 })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .alignItems(VerticalAlign.Center)
    .onClick(onTap)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(`${label}，${value}`)
  }

  @Builder
  modelRow(entry: AgentModelEntry) {
    Row({ space: QhSpacing.xs }) {
      Column({ space: 1 }) {
        Text(entry.displayName())
          .width('100%')
          .fontSize(QhType.bodyLargeSize)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (entry.displayName() !== entry.id) {
          Text(entry.id)
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (entry.id === this.model) {
        Text('当前')
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).primary)
      }
      QhMenu({
        triggerId: `agent-model-menu-${entry.id}`,
        triggerLabel: '模型操作',
        dark: this.dark,
        items: this.modelMenuItems(entry)
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: QhSpacing.md, right: QhSpacing.xxs, top: QhSpacing.xxs, bottom: QhSpacing.xxs })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.model = entry.id;
      this.error = '';
    })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.RADIO)
    .accessibilityText(entry.displayName())
    .accessibilitySelected(entry.id === this.model)
  }

  @Builder
  remoteModelRow(remote: AgentModelInfo) {
    Row({ space: QhSpacing.xs }) {
      Column({ space: 1 }) {
        Text(remote.displayName())
          .width('100%')
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (remote.name.length > 0 && remote.name !== remote.id) {
          Text(remote.id)
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      QhIconButton({
        icon: 'add',
        label: `添加 ${remote.displayName()}`,
        dark: this.dark,
        iconSize: 20,
        onTap: () => {
          this.models = this.models.concat([
            new AgentModelEntry(remote.id, remote.name.length > 0 ? remote.name : remote.id)
          ]);
          if (this.model.length === 0) {
            this.model = remote.id;
          }
          this.error = '';
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 52 })
    .padding({ left: QhSpacing.md, right: QhSpacing.xxs })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  protocolPickerBody() {
    Column() {
      ForEach(this.providerApis(), (option: string) => {
        Row() {
          Text(AgentApis.shortName(option))
            .layoutWeight(1)
            .fontSize(QhType.bodyLargeSize)
            .fontColor(qhColors(this.dark).ink)
          if (option === this.api) {
            QhIcon({ name: 'check', color: qhColors(this.dark).primary, iconSize: 18 })
          }
        }
        .width('100%')
        .constraintSize({ minHeight: QhControl.minTouch })
        .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs, bottom: QhSpacing.xs })
        .backgroundColor(option === this.api
          ? qhColors(this.dark).primarySoft : qhColors(this.dark).transparent)
        .borderRadius(QhRadius.sm)
        .onClick(() => { this.selectProtocol(option); })
        .accessibilityGroup(true)
        .accessibilityRole(AccessibilityRoleType.RADIO)
        .accessibilityText(AgentApis.shortName(option))
        .accessibilitySelected(option === this.api)
      }, (option: string) => option)
    }
    .width('100%')
  }

  @Builder
  refreshPanel() {
    Column({ space: QhSpacing.md }) {
      Text('从远端拉取模型？')
        .width('100%')
        .fontSize(QhType.titleLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
      Text('将使用当前 API 地址和密钥向提供商读取模型列表。只有确认后才会发起这次请求。')
        .width('100%')
        .fontSize(QhType.bodyLargeSize)
        .lineHeight(QhType.bodyLargeLine)
        .fontColor(qhColors(this.dark).mutedStrong)
      Row({ space: QhSpacing.xs }) {
        Blank()
        QhTextButton({
          label: '取消',
          dark: this.dark,
          onTap: () => { this.closeDialog(); }
        })
        QhTextButton({
          label: '拉取',
          dark: this.dark,
          onTap: () => {
            this.closeDialog();
            this.onRefresh();
          }
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(QhSpacing.xl)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.xl)
  }

  @Builder
  addModelPanel() {
    Column({ space: QhSpacing.md }) {
      Text('添加模型')
        .width('100%')
        .fontSize(QhType.titleLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
      QhTextField({
        value: this.addId,
        label: '模型 ID',
        dark: this.dark,
        labelInside: true,
        filled: true,
        multiline: false,
        maxLength: 100,
        onValueChange: (value: string) => {
          this.addId = value;
          this.addError = '';
        }
      })
      QhTextField({
        value: this.addName,
        label: '显示名称（可选）',
        dark: this.dark,
        labelInside: true,
        filled: true,
        multiline: false,
        maxLength: 100,
        onValueChange: (value: string) => { this.addName = value; }
      })
      if (this.addError.length > 0) {
        Text(this.addError)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).highRed)
      }
      Row({ space: QhSpacing.xs }) {
        Blank()
        QhTextButton({
          label: '取消',
          dark: this.dark,
          onTap: () => { this.closeDialog(); }
        })
        QhTextButton({
          label: '保存',
          dark: this.dark,
          onTap: () => { this.addModel(); }
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(QhSpacing.lg)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.xl)
  }

  @Builder
  deleteModelPanel() {
    Column({ space: QhSpacing.md }) {
      Text('删除模型？')
        .width('100%')
        .fontSize(QhType.titleLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
      Text('只会从本机模型列表移除，不会删除提供商上的模型。')
        .width('100%')
        .fontSize(QhType.bodyLargeSize)
        .lineHeight(QhType.bodyLargeLine)
        .fontColor(qhColors(this.dark).mutedStrong)
      Row({ space: QhSpacing.xs }) {
        Blank()
        QhTextButton({
          label: '取消',
          dark: this.dark,
          onTap: () => { this.closeDialog(); }
        })
        QhTextButton({
          label: '删除',
          tone: 'danger',
          dark: this.dark,
          onTap: () => { this.deleteModel(); }
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(QhSpacing.xl)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.xl)
  }

  @Builder
  protocolPanel() {
    Column({ space: QhSpacing.sm }) {
      Text('选择接口协议')
        .width('100%')
        .fontSize(QhType.titleLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
      Scroll() {
        this.protocolPickerBody()
      }
      .width('100%')
      .constraintSize({ maxHeight: 420 })
      .align(Alignment.TopStart)
      .scrollBar(BarState.Auto)
      Row() {
        Blank()
        QhTextButton({
          label: '关闭',
          dark: this.dark,
          onTap: () => { this.closeDialog(); }
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(QhSpacing.lg)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.xl)
  }

  @Builder
  dialogPanel() {
    QhDialogWindowBody({ themePage: 'assistant', content: () => { this.dialogContent(); } })
  }

  @Builder
  dialogContent() {
    if (this.dialog === DIALOG_PROTOCOL) {
      this.protocolPanel()
    } else if (this.dialog === DIALOG_REFRESH) {
      this.refreshPanel()
    } else if (this.dialog === DIALOG_ADD_MODEL) {
      this.addModelPanel()
    } else if (this.dialog === DIALOG_DELETE_MODEL) {
      this.deleteModelPanel()
    }
  }

  @Builder
  apiSection() {
    Column({ space: QhSpacing.xs }) {
      QhTextField({
        value: this.baseUrl,
        label: 'API 地址',
        placeholder: 'https://',
        dark: this.dark,
        labelInside: true,
        filled: true,
        multiline: false,
        maxLength: 300,
        onValueChange: (value: string) => {
          this.baseUrl = value;
          this.error = '';
        }
      })
      QhTextField({
        value: this.apiKey,
        label: 'API Key',
        placeholder: this.keyStored() ? '留空表示不修改' : '必填',
        dark: this.dark,
        labelInside: true,
        filled: true,
        multiline: false,
        maxLength: 400,
        inputType: InputType.Password,
        onValueChange: (value: string) => {
          this.apiKey = value;
          this.error = '';
        }
      })
      if (this.keyStored()) {
        Text('已保存，留空表示不修改')
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
      }
    }
    .width('100%')
    .padding(QhSpacing.sm)
  }

  @Builder
  modelSection() {
    Column({ space: QhSpacing.xs }) {
      Row({ space: QhSpacing.xxs }) {
        Text(`当前：${this.selectedDisplayName()}`)
          .layoutWeight(1)
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).mutedStrong)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        QhIconButton({
          icon: 'search',
          label: '搜索模型',
          dark: this.dark,
          iconSize: 19,
          active: this.searchOpen,
          onTap: () => {
            this.searchOpen = !this.searchOpen;
            if (!this.searchOpen) {
              this.query = '';
            }
          }
        })
        QhIconButton({
          icon: 'refresh',
          label: '从远端拉取模型',
          dark: this.dark,
          iconSize: 19,
          onTap: () => { this.openDialog(DIALOG_REFRESH); }
        })
        QhIconButton({
          icon: 'add',
          label: '添加模型',
          dark: this.dark,
          iconSize: 19,
          onTap: () => {
            this.addId = '';
            this.addName = '';
            this.addError = '';
            this.openDialog(DIALOG_ADD_MODEL);
          }
        })
      }
      .width('100%')
      .padding({ left: QhSpacing.md, right: QhSpacing.xs, top: QhSpacing.xxs })
      .alignItems(VerticalAlign.Center)
      if (this.searchOpen) {
        QhTextField({
          value: this.query,
          placeholder: '搜索模型',
          dark: this.dark,
          filled: true,
          multiline: false,
          maxLength: 60,
          onValueChange: (value: string) => { this.query = value; }
        })
          .margin({ left: QhSpacing.md, right: QhSpacing.md })
      }
      if (this.loading) {
        Row({ space: QhSpacing.xs }) {
          QhSpinner({ dark: this.dark })
          Text('正在从远端拉取模型')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
        }
        .width('100%')
        .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs, bottom: QhSpacing.xs })
        .alignItems(VerticalAlign.Center)
      }
      if (this.catalogError.length > 0) {
        Text(this.catalogError)
          .width('100%')
          .padding({ left: QhSpacing.md, right: QhSpacing.md })
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).highRed)
      }
      if (this.filteredModels().length === 0) {
        Text(this.models.length === 0 ? '还没有模型，点加号添加' : '没有匹配的模型')
          .width('100%')
          .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.sm, bottom: QhSpacing.sm })
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).muted)
      } else {
        ForEach(this.filteredModels(), (entry: AgentModelEntry) => {
          this.modelRow(entry)
        }, (entry: AgentModelEntry) => entry.id)
      }
      if (this.remoteAvailable().length > 0) {
        Row().height(QhSpacing.xs)
        Text('远端模型')
          .width('100%')
          .padding({ left: QhSpacing.md, right: QhSpacing.md })
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).mutedStrong)
        ForEach(this.remoteAvailable(), (remote: AgentModelInfo) => {
          this.remoteModelRow(remote)
        }, (remote: AgentModelInfo) => remote.id)
      }
    }
    .width('100%')
    .padding({ top: QhSpacing.xs, bottom: QhSpacing.sm })
  }

  build() {
    QhAssistantPage({ dark: this.dark }) {
      Column() {
        this.header()
        Scroll() {
          Column({ space: QhSpacing.xs }) {
            QhSettingsSectionTitle({ title: '提供商', dark: this.dark })
            QhSettingsSurface({ dark: this.dark }) {
              Column() {
                this.valueRow('提供商', this.name.length > 0 ? this.name : this.initial.name, () => {
                  this.onOpenProviders();
                })
                Row()
                  .width('100%')
                  .height(1)
                  .backgroundColor(qhColors(this.dark).line)
                  .margin({ left: QhSpacing.md })
                this.valueRow('接口协议', AgentApis.shortName(this.api), () => {
                  this.openDialog(DIALOG_PROTOCOL);
                })
              }
              .width('100%')
            }
            QhSettingsSectionTitle({ title: '接口', dark: this.dark })
            QhSettingsSurface({ dark: this.dark }) {
              this.apiSection()
            }
            QhSettingsSectionTitle({ title: '模型', dark: this.dark })
            QhSettingsSurface({ dark: this.dark }) {
              this.modelSection()
            }
            if (this.error.length > 0) {
              Text(this.error)
                .width('100%')
                .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs })
                .fontSize(QhType.bodyMediumSize)
                .fontColor(qhColors(this.dark).highRed)
            }
            Row().height(QhSpacing.xl)
          }
          .width('100%')
          .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs,
            bottom: this.bottomInset + QhSpacing.lg })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')
    }
  }
}

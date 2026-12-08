import { AgentCustomModel, AgentSettingsDraft } from '../agent/AgentSettingsModels';
import {
  AgentApis,
  AgentModelCatalog,
  AgentProviderDefinition,
  AgentProviderTable
} from '../agent/AgentModelCatalog';
import { AgentConfigDefaults, AgentModelConfigLogic } from '../agent/AgentModelConfigModels';
import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhDialogWindow } from './QhDialogWindow';
import { QhIcon } from './QhIcon';
import { QhIconButton, QhTextField, QhTextButton } from './QhPrimitives';
import { QhSettingsSectionTitle, QhSettingsSurface } from './QhSettings';
import { QhSpinner } from './QhSpinner';

const DIALOG_PROVIDER: string = 'provider';
const DIALOG_PROTOCOL: string = 'protocol';
const DIALOG_ADD_MODEL: string = 'addModel';
const DIALOG_DELETE_MODEL: string = 'deleteModel';

class AgentModelChoice {
  id: string;
  name: string;
  api: string;
  custom: boolean;

  constructor(id: string, name: string, api: string, custom: boolean) {
    this.id = id;
    this.name = name;
    this.api = api;
    this.custom = custom;
  }

  displayName(): string {
    return this.name.length > 0 ? this.name : this.id;
  }
}

/** Provider / protocol / address / key / model directory form. */
@ComponentV2
export struct AgentAssistantSettingsPage {
  @Param dark: boolean = false;
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Param initial: AgentSettingsDraft = new AgentSettingsDraft(
    AgentConfigDefaults.PROVIDER,
    AgentConfigDefaults.API,
    AgentConfigDefaults.BASE_URL,
    AgentConfigDefaults.MODEL,
    false,
    AgentConfigDefaults.PROVIDER,
    AgentConfigDefaults.THINKING_LEVEL,
    [],
    [],
    '',
  );
  @Param catalog: AgentModelCatalog = AgentModelCatalog.parse('');
  @Param loading: boolean = false;
  @Param catalogError: string = '';
  @Event onBack: () => void = () => {};
  @Event onRefresh: () => void = () => {};
  @Event onSave: (draft: AgentSettingsDraft, apiKey: string) => Promise<string> =
    (_draft: AgentSettingsDraft, _apiKey: string) => Promise.resolve('');
  @Local provider: string = AgentConfigDefaults.PROVIDER;
  @Local api: string = AgentConfigDefaults.API;
  @Local baseUrl: string = AgentConfigDefaults.BASE_URL;
  @Local model: string = AgentConfigDefaults.MODEL;
  @Local apiKey: string = '';
  @Local apiKeyVisible: boolean = false;
  @Local query: string = '';
  @Local searchOpen: boolean = false;
  @Local error: string = '';
  @Local saving: boolean = false;
  @Local dialog: string = '';
  @Local addId: string = '';
  @Local addName: string = '';
  @Local addError: string = '';
  @Local deleteId: string = '';
  @Local deleteApi: string = '';
  @Local customModels: AgentCustomModel[] = [];
  private dialogWindow: QhDialogWindow = new QhDialogWindow();

  aboutToAppear(): void {
    this.provider = this.initial.provider.length > 0 ? this.initial.provider : AgentConfigDefaults.PROVIDER;
    this.api = this.initial.api.length > 0 ? this.initial.api : AgentProviderTable.defaultApi(this.provider);
    this.baseUrl = this.initial.baseUrl;
    this.model = this.initial.model;
    this.customModels = this.initial.customModels.slice();
    this.apiKey = '';
    this.query = '';
    this.error = '';
  }

  aboutToDisappear(): void {
    this.dialogWindow.close(this.getUIContext());
  }

  private openDialog(name: string): void {
    this.dialog = name;
    this.dialogWindow.show(
      this.getUIContext(),
      this.dark,
      () => { this.dialogPanel(); },
      () => { this.dialog = ''; },
      'dialog',
    );
  }

  private closeDialog(): void {
    this.dialogWindow.close(this.getUIContext());
  }

  private providerInfo(): AgentProviderDefinition {
    const found = AgentProviderTable.find(this.provider);
    if (found !== undefined) {
      return found;
    }
    return new AgentProviderDefinition(this.provider, this.provider, AgentApis.all(), {});
  }

  private providerApis(): string[] {
    const apis = AgentProviderTable.apis(this.provider);
    return apis.length > 0 ? apis : AgentApis.all();
  }

  private defaultBaseUrl(api: string): string {
    const value = this.catalog.defaultBaseUrl(this.provider, api);
    return value.length > 0 ? value : AgentProviderTable.defaultBaseUrl(this.provider, api);
  }

  private keyForProvider(): boolean {
    return this.initial.hasApiKey && this.initial.keyProvider === this.provider;
  }

  private apiShortLabel(api: string): string {
    return api === AgentApis.OPENAI_COMPLETIONS ? '聊天' : AgentApis.shortName(api);
  }

  private choices(): AgentModelChoice[] {
    const result: AgentModelChoice[] = [];
    const seen: string[] = [];
    const customIds: string[] = this.customModels
      .filter((item: AgentCustomModel) => item.provider === this.provider && item.api === this.api)
      .map((item: AgentCustomModel) => item.id);
    const models = this.catalog.models(this.provider, this.api);
    for (const info of models) {
      if (seen.indexOf(info.id) >= 0) {
        continue;
      }
      seen.push(info.id);
      result.push(new AgentModelChoice(info.id, info.displayName(), info.api, customIds.indexOf(info.id) >= 0));
    }
    for (const custom of this.customModels) {
      if (custom.provider !== this.provider || custom.api !== this.api || seen.indexOf(custom.id) >= 0) {
        continue;
      }
      seen.push(custom.id);
      result.push(new AgentModelChoice(custom.id, custom.displayName(), custom.api, true));
    }
    if (this.model.length > 0 && seen.indexOf(this.model) < 0) {
      result.push(new AgentModelChoice(this.model, this.model, this.api, false));
    }
    return result;
  }

  private filteredChoices(): AgentModelChoice[] {
    const needle = this.query.trim().toLowerCase();
    if (needle.length === 0) {
      return this.choices();
    }
    return this.choices().filter((choice: AgentModelChoice) =>
      choice.id.toLowerCase().indexOf(needle) >= 0 || choice.name.toLowerCase().indexOf(needle) >= 0);
  }

  private firstModel(provider: string, api: string): string {
    const models = this.catalog.models(provider, api);
    if (models.length > 0) {
      return models[0].id;
    }
    const custom = this.customModels.find((item: AgentCustomModel) =>
      item.provider === provider && item.api === api);
    return custom === undefined ? '' : custom.id;
  }

  private selectProvider(next: AgentProviderDefinition): void {
    this.provider = next.id;
    const apis = AgentProviderTable.apis(next.id);
    this.api = apis.length > 0 ? apis[0] : AgentApis.OPENAI_COMPLETIONS;
    this.baseUrl = this.defaultBaseUrl(this.api);
    this.model = this.firstModel(this.provider, this.api);
    this.query = '';
    this.error = '';
    this.apiKey = '';
  }

  private selectProtocol(next: string): void {
    this.api = next;
    this.baseUrl = this.defaultBaseUrl(next);
    this.model = this.firstModel(this.provider, next);
    this.query = '';
    this.error = '';
  }

  private save(): void {
    if (this.saving) {
      return;
    }
    const urlError = AgentModelConfigLogic.validateBaseUrl(this.baseUrl);
    if (urlError.length > 0) {
      this.error = urlError;
      return;
    }
    const modelValue = this.model.trim();
    if (modelValue.length === 0) {
      this.error = '模型不能为空';
      return;
    }
    const keyForProvider = this.keyForProvider();
    const keyValue = this.apiKey.trim();
    if (!keyForProvider && keyValue.length === 0) {
      this.error = '请填写 API Key';
      return;
    }
    const draft = new AgentSettingsDraft(
      this.provider,
      this.api,
      this.baseUrl.trim(),
      modelValue,
      keyForProvider || keyValue.length > 0,
      keyValue.length > 0 || keyForProvider ? this.provider : this.initial.keyProvider,
      this.initial.thinkingLevel,
      this.customModels,
      this.initial.enabledTools,
      this.initial.promptTemplate,
    );
    this.saving = true;
    this.onSave(draft, keyValue).then((message: string) => {
      this.saving = false;
      if (message.length > 0) {
        this.error = message;
      } else {
        this.error = '';
        this.onBack();
      }
    }).catch((reason: Error) => {
      this.saving = false;
      this.error = reason.message;
    });
  }

  private addModel(): void {
    const id = this.addId.trim();
    if (id.length === 0) {
      this.addError = '模型 ID 不能为空';
      return;
    }
    const exists = this.choices().some((choice: AgentModelChoice) => choice.id === id);
    if (exists) {
      this.addError = '模型已存在';
      return;
    }
    this.customModels = [...this.customModels,
      new AgentCustomModel(this.provider, this.api, id, this.addName.trim())];
    this.model = id;
    this.error = '';
    this.closeDialog();
  }

  private deleteModel(): void {
    const id = this.deleteId;
    const api = this.deleteApi;
    this.closeDialog();
    if (id.length === 0) {
      return;
    }
    this.customModels = this.customModels.filter((item: AgentCustomModel) =>
      !(item.provider === this.provider && item.api === api && item.id === id));
    if (this.model === id) {
      const remaining: string[] = [];
      for (const info of this.catalog.models(this.provider, api)) {
        if (info.id !== id && remaining.indexOf(info.id) < 0) {
          remaining.push(info.id);
        }
      }
      for (const item of this.customModels) {
        if (item.provider === this.provider && item.api === api && remaining.indexOf(item.id) < 0) {
          remaining.push(item.id);
        }
      }
      this.model = remaining.length > 0 ? remaining[0] : '';
    }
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
    .padding({ top: this.topInset, left: QhSpacing.xs, right: QhSpacing.xs })
    .backgroundColor(qhColors(this.dark).surface)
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
  modelRow(choice: AgentModelChoice) {
    Row({ space: QhSpacing.xs }) {
      Column({ space: 1 }) {
        Text(choice.displayName())
          .width('100%')
          .fontSize(QhType.bodyLargeSize)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (choice.name.length > 0 && choice.name !== choice.id) {
          Text(choice.id)
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Text(this.apiShortLabel(choice.api))
        .fontSize(QhType.labelMediumSize)
        .fontColor(qhColors(this.dark).muted)
      if (choice.id === this.model) {
        QhIcon({ name: 'check', color: qhColors(this.dark).primary, iconSize: 18 })
      }
      if (choice.custom) {
        QhIconButton({
          icon: 'delete',
          label: '删除自定义模型',
          dark: this.dark,
          iconSize: 18,
          onTap: () => {
            this.deleteId = choice.id;
            this.deleteApi = choice.api;
            this.openDialog(DIALOG_DELETE_MODEL);
          }
        })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: QhSpacing.md, right: QhSpacing.xs, top: QhSpacing.xxs, bottom: QhSpacing.xxs })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.model = choice.id;
      this.error = '';
    })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.RADIO)
    .accessibilityText(choice.displayName())
    .accessibilitySelected(choice.id === this.model)
  }

  @Builder
  pickerRow(label: string, selected: boolean, onTap: () => void) {
    Row() {
      Text(label)
        .layoutWeight(1)
        .fontSize(QhType.bodyLargeSize)
        .fontColor(qhColors(this.dark).ink)
      if (selected) {
        QhIcon({ name: 'check', color: qhColors(this.dark).primary, iconSize: 18 })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .backgroundColor(selected ? qhColors(this.dark).primarySoft : qhColors(this.dark).transparent)
    .borderRadius(QhRadius.sm)
    .onClick(onTap)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.RADIO)
    .accessibilityText(label)
    .accessibilitySelected(selected)
  }

  @Builder
  providerPickerBody() {
    Column() {
      ForEach(AgentProviderTable.all(), (option: AgentProviderDefinition) => {
        this.pickerRow(option.name, option.id === this.provider, () => {
          this.selectProvider(option);
          this.closeDialog();
        })
      }, (option: AgentProviderDefinition) => option.id)
    }
    .width('100%')
  }

  @Builder
  protocolPickerBody() {
    Column() {
      ForEach(this.providerApis(), (option: string) => {
        this.pickerRow(AgentApis.shortName(option), option === this.api, () => {
          this.selectProtocol(option);
          this.closeDialog();
        })
      }, (option: string) => option)
    }
    .width('100%')
  }

  @Builder
  addModelBody() {
    Column({ space: QhSpacing.sm }) {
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
    }
    .width('100%')
  }

  @Builder
  dialogPanel() {
    if (this.dialog === DIALOG_PROVIDER) {
      Column({ space: QhSpacing.sm }) {
        Text('选择提供商')
          .width('100%')
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        Scroll() {
          this.providerPickerBody()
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
    } else if (this.dialog === DIALOG_PROTOCOL) {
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
    } else if (this.dialog === DIALOG_ADD_MODEL) {
      Column({ space: QhSpacing.md }) {
        Text('添加模型')
          .width('100%')
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        this.addModelBody()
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
    } else if (this.dialog === DIALOG_DELETE_MODEL) {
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
      Row({ space: QhSpacing.xs }) {
        QhTextField({
          value: this.apiKey,
          label: 'API Key',
          placeholder: this.keyForProvider() ? '留空表示不修改' : '必填',
          dark: this.dark,
          labelInside: true,
          filled: true,
          multiline: false,
          maxLength: 400,
          inputType: this.apiKeyVisible ? InputType.Normal : InputType.Password,
          onValueChange: (value: string) => {
            this.apiKey = value;
            this.error = '';
          }
        })
          .layoutWeight(1)
        QhIconButton({
          icon: this.apiKeyVisible ? 'visibility_off' : 'visibility',
          label: this.apiKeyVisible ? '隐藏密码' : '显示密码',
          dark: this.dark,
          iconSize: 20,
          onTap: () => { this.apiKeyVisible = !this.apiKeyVisible; }
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(QhSpacing.sm)
  }

  @Builder
  modelSection() {
    Column({ space: QhSpacing.xs }) {
      Row({ space: QhSpacing.xxs }) {
        Text(`当前：${this.model.length > 0 ? this.model : '未选择'}`)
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
          onTap: () => { this.searchOpen = !this.searchOpen; }
        })
        QhIconButton({
          icon: 'refresh',
          label: '刷新模型',
          dark: this.dark,
          iconSize: 19,
          onTap: () => { this.onRefresh(); }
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
          Text('正在读取模型列表')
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
      if (this.filteredChoices().length === 0) {
        Text('没有匹配的模型')
          .width('100%')
          .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.sm, bottom: QhSpacing.sm })
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).muted)
      } else {
        ForEach(this.filteredChoices(), (choice: AgentModelChoice) => {
          this.modelRow(choice)
        }, (choice: AgentModelChoice) => `${choice.id}:${choice.api}:${choice.custom}`)
      }
    }
    .width('100%')
    .padding({ top: QhSpacing.xs, bottom: QhSpacing.sm })
  }

  build() {
    Stack() {
      Column() {
        this.header()
        Scroll() {
          Column({ space: QhSpacing.xs }) {
            QhSettingsSectionTitle({ title: '提供商', dark: this.dark })
            QhSettingsSurface({ dark: this.dark }) {
              Column() {
                this.valueRow('提供商', this.providerInfo().name, () => {
                  this.openDialog(DIALOG_PROVIDER);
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
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }
}

// Provider list for the assistant: only user-added providers become rows, while presets
// are templates offered by the add sheet. A provider can be enabled/disabled without
// deleting its stored configuration. Android mirror: AgentProviderSettingsPage.kt;
// preset catalog: AgentModelCatalog.
import { AgentProviderProfile, AgentProviderProfileLogic } from '../agent/AgentProviderProfiles';
import { AgentApis, AgentProviderDefinition, AgentProviderTable } from '../agent/AgentModelCatalog';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhAssistantPage } from './QhAssistantPage';
import { QhDialogWindow, QhDialogWindowBody } from './QhDialogWindow';
import { QhDialogResult } from './QhDialogLifecycle';
import { QhFormHost } from './QhFormHost';
import { QhIcon } from './QhIcon';
import { QhTopBar } from './QhNavigation';
import { QhButton, QhSwitch, QhTextField, QhTextButton } from './QhPrimitives';

const DIALOG_PRESET: string = 'preset';
const DIALOG_PROTOCOL: string = 'protocol';

/**
 * The provider page lists only providers the user added. Presets are templates in the add
 * sheet; they are never rows by themselves.
 */
@ComponentV2
export struct AgentProviderSettingsPage {
  @Param dark: boolean = false;
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Param profiles: AgentProviderProfile[] = [];
  @Param activeProfileId: string = '';
  @Event onBack: () => void = () => {};
  @Event onSelect: (profile: AgentProviderProfile) => void = (_profile: AgentProviderProfile) => {};
  @Event onAdd: (preset: string, api: string, name: string) => string =
    (_preset: string, _api: string, _name: string) => '';
  @Event onToggle: (profile: AgentProviderProfile, enabled: boolean) => string =
    (_profile: AgentProviderProfile, _enabled: boolean) => '';
  @Local preset: string = 'opencode-go';
  @Local api: string = AgentApis.OPENAI_COMPLETIONS;
  @Local name: string = '';
  @Local error: string = '';
  @Local toggleError: string = '';
  @Local addOpen: boolean = false;
  @Local dialog: string = '';
  private dialogWindow: QhDialogWindow = new QhDialogWindow();

  aboutToDisappear(): void {
    this.dialogWindow.close(this.getUIContext());
  }

  private resetDraft(): void {
    const provider = AgentProviderTable.find('opencode-go');
    this.preset = provider === undefined ? 'opencode-go' : provider.id;
    this.api = provider === undefined || provider.apis.length === 0
      ? AgentApis.OPENAI_COMPLETIONS : provider.apis[0];
    this.name = provider === undefined ? 'OpenCode Go' : provider.name;
    this.error = '';
  }

  private providerDefinition(): AgentProviderDefinition {
    const found = AgentProviderTable.find(this.preset);
    if (found !== undefined) {
      return found;
    }
    return new AgentProviderDefinition(this.preset, this.preset, AgentApis.all(), {});
  }

  private providerApis(): string[] {
    const apis = AgentProviderTable.apis(this.preset);
    return apis.length > 0 ? apis : AgentApis.all();
  }

  private openAddSheet(): void {
    this.resetDraft();
    this.toggleError = '';
    this.addOpen = true;
  }

  private closeAddSheet(): void {
    this.addOpen = false;
  }

  private selectPreset(option: AgentProviderDefinition): void {
    this.preset = option.id;
    this.api = option.apis.length > 0 ? option.apis[0] : AgentApis.OPENAI_COMPLETIONS;
    this.name = option.name;
    this.error = '';
    this.closeDialog();
  }

  private selectProtocol(option: string): void {
    this.api = option;
    this.error = '';
    this.closeDialog();
  }

  private add(): void {
    const trimmed = this.name.trim();
    if (trimmed.length === 0) {
      this.error = '名称不能为空';
      return;
    }
    const message = this.onAdd(this.preset, this.api, trimmed);
    if (message.length > 0) {
      this.error = message;
      return;
    }
    this.error = '';
    this.closeAddSheet();
  }

  private toggle(profile: AgentProviderProfile, enabled: boolean): void {
    const message = this.onToggle(profile, enabled);
    this.toggleError = message;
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

  private providerSubtitle(profile: AgentProviderProfile): string {
    return AgentApis.shortName(profile.api);
  }

  @Builder
  header() {
    Column() {
      QhTopBar({
        title: '提供商',
        dark: this.dark,
        showBack: true,
        showBrand: false,
        showSearch: false,
        showMore: false,
        showAdd: true,
        boldTitle: true,
        showDivider: false,
        onBack: () => { this.onBack(); },
        onAdd: () => { this.openAddSheet(); }
      })
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
  }

  @Builder
  providerRow(profile: AgentProviderProfile) {
    Row({ space: QhSpacing.sm }) {
      Stack({ alignContent: Alignment.Center }) {
        Text(profile.name.substring(0, 1).toUpperCase())
          .fontSize(QhType.titleMediumSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).primary)
      }
      .width(36)
      .height(36)
      .borderRadius(QhRadius.sm)
      .backgroundColor(qhColors(this.dark).primarySoft)
      .onClick(() => { if (profile.enabled) { this.onSelect(profile); } })
      Column({ space: 1 }) {
        Row({ space: QhSpacing.xs }) {
          Text(profile.name)
            .fontSize(QhType.bodyLargeSize)
            .fontColor(qhColors(this.dark).ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (profile.id === this.activeProfileId) {
            Text('当前')
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).primary)
          }
        }
        .width('100%')
        Text(this.providerSubtitle(profile))
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => { if (profile.enabled) { this.onSelect(profile); } })
      QhSwitch({
        checked: profile.enabled,
        dark: this.dark,
        onCheckedChange: (checked: boolean) => { this.toggle(profile, checked); }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 64 })
    .padding({ left: QhSpacing.md, right: QhSpacing.xs, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.md)
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(`${profile.name}，${this.providerSubtitle(profile)}${profile.id === this.activeProfileId ? '，当前' : ''}`)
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
    .constraintSize({ minHeight: 52 })
    .padding({ left: QhSpacing.xs, right: QhSpacing.xs, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .alignItems(VerticalAlign.Center)
    .onClick(onTap)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(`${label}，${value}`)
  }

  /**
   * Add-provider bottom sheet. Kept as its own builder so UI action registries can point at it.
   */
  @Builder
  addProviderSheet() {
    QhFormHost({
      presentation: 'sheet',
      dismissOnBackdrop: true,
      page: 'assistant',
      dark: this.dark,
      title: '添加提供商',
      primaryLabel: '添加',
      secondaryLabel: '取消',
      onDismiss: () => { this.closeAddSheet(); },
      onPrimary: () => { this.add(); },
      body: () => { this.addProviderFields(); }
    })
  }

  @Builder
  addProviderFields() {
    Column({ space: QhSpacing.sm }) {
      this.valueRow('预置提供商', this.providerDefinition().name, () => {
        this.openDialog(DIALOG_PRESET);
      })
      this.valueRow('接口协议', AgentApis.shortName(this.api), () => {
        this.openDialog(DIALOG_PROTOCOL);
      })
      QhTextField({
        value: this.name,
        label: '名称',
        placeholder: '给这个提供商起个名字',
        dark: this.dark,
        labelInside: true,
        filled: true,
        multiline: false,
        maxLength: AgentProviderProfileLogic.NAME_MAX_LENGTH,
        onValueChange: (value: string) => {
          this.name = value;
          this.error = '';
        }
      })
      if (this.error.length > 0) {
        Text(this.error)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).highRed)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  choiceRow(label: string, selected: boolean, onTap: () => void) {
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
    .constraintSize({ minHeight: 48 })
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
  presetPickerBody() {
    Column() {
      ForEach(AgentProviderTable.all(), (option: AgentProviderDefinition) => {
        this.choiceRow(option.name, option.id === this.preset, () => { this.selectPreset(option); })
      }, (option: AgentProviderDefinition) => option.id)
    }
    .width('100%')
  }

  @Builder
  protocolPickerBody() {
    Column() {
      ForEach(this.providerApis(), (option: string) => {
        this.choiceRow(AgentApis.shortName(option), option === this.api, () => {
          this.selectProtocol(option);
        })
      }, (option: string) => option)
    }
    .width('100%')
  }

  @Builder
  dialogPanel() {
    QhDialogWindowBody({ themePage: 'assistant', content: () => { this.dialogContent(); } })
  }

  @Builder
  dialogContent() {
    if (this.dialog === DIALOG_PRESET) {
      Column({ space: QhSpacing.sm }) {
        Text('预置提供商')
          .width('100%')
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        Scroll() {
          this.presetPickerBody()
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
        Text('接口协议')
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
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      QhAssistantPage({ dark: this.dark }) {
      Column() {
        this.header()
        if (this.profiles.length === 0) {
          Column({ space: QhSpacing.sm }) {
            Text('还没有添加提供商')
              .fontSize(QhType.titleMediumSize)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).ink)
            Text('点右上角加号，从预置提供商中选择或创建自定义提供商。')
              .fontSize(QhType.bodyMediumSize)
              .lineHeight(QhType.bodyMediumLine)
              .fontColor(qhColors(this.dark).muted)
              .textAlign(TextAlign.Center)
            QhButton({
              label: '添加提供商',
              dark: this.dark,
              onTap: () => { this.openAddSheet(); }
            })
          }
          .width('100%')
          .layoutWeight(1)
          .padding(QhSpacing.xl)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else {
          List({ space: QhSpacing.xs }) {
            ForEach(this.profiles, (profile: AgentProviderProfile) => {
              ListItem() {
                this.providerRow(profile)
              }
            }, (profile: AgentProviderProfile) =>
              `${profile.id}:${profile.enabled ? '1' : '0'}:${profile.name}:${profile.api}:${profile.selectedModel}:${profile.models.length}`)
            if (this.toggleError.length > 0) {
              ListItem() {
                Text(this.toggleError)
                  .width('100%')
                  .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs,
                    bottom: QhSpacing.xs })
                  .fontSize(QhType.bodySmallSize)
                  .fontColor(qhColors(this.dark).highRed)
              }
            }
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.sm,
            bottom: this.bottomInset + QhSpacing.sm })
          .scrollBar(BarState.Off)
        }
      }
      .width('100%')
      .height('100%')
      }
      if (this.addOpen) {
        this.addProviderSheet()
      }
    }
    .width('100%')
    .height('100%')
  }
}

// Model picker. Presentation follows the appearance setting: anchored popup normally,
// bottom sheet when menus are placed at the bottom; the sheet registers the shared
// system-bar scrim while open. Keyboard/joystick activation opens the menu and restores
// focus to the trigger on close. Android mirror: design/QhAgentModelMenu.kt.
import { qhAppearance } from '../theme/AppearanceTheme';
import { AgentApis } from '../agent/AgentModelCatalog';
import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhIcon } from './QhIcon';
import { QhIconButton, QhTextField } from './QhPrimitives';
import { QhSpinner } from './QhSpinner';
import { requestQhFocus } from './QhFocus';
import { QhSystemBarScrim } from '../theme/QhSystemBarScrim';
import { QhInteractionRules } from '../interaction/QhInteractionRules';

export class AgentModelItemUi {
  id: string;
  name: string;
  api: string;
  profileId: string;
  providerName: string;

  constructor(
    id: string,
    name: string,
    api: string = '',
    profileId: string = '',
    providerName: string = '',
  ) {
    this.id = id;
    this.name = name;
    this.api = api;
    this.profileId = profileId;
    this.providerName = providerName;
  }

  displayName(): string {
    return this.name.length > 0 ? this.name : this.id;
  }
}

class AgentModelGroup {
  name: string;
  items: AgentModelItemUi[];

  constructor(name: string, items: AgentModelItemUi[]) {
    this.name = name;
    this.items = items;
  }
}

/**
 * Model name trigger plus its searchable menu. Wide/anchor layouts open an anchored popup;
 * bottom layouts open a bottom sheet. The menu footer always offers assistant settings.
 */
@ComponentV2
export struct QhAgentModelMenu {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param dark: boolean = false;
  @Param triggerId: string = 'agent-model';
  @Param modelName: string = '未配置模型';
  @Param providerName: string = '';
  @Param models: AgentModelItemUi[] = [];
  @Param selectedModelId: string = '';
  @Param selectedProfileId: string = '';
  @Param configured: boolean = true;
  @Param loading: boolean = false;
  @Param error: string = '';
  @Event onOpen: () => void = () => {};
  @Event onSelect: (item: AgentModelItemUi) => void = (_item: AgentModelItemUi) => {};
  @Event onOpenSettings: () => void = () => {};
  @Local open: boolean = false;
  @Local query: string = '';
  private focusOnOpen: boolean = false;
  private sheetScrimId: number = 0;

  aboutToDisappear(): void {
    this.releaseSheetScrim();
    this.open = false;
  }

  private registerSheetScrim(): void {
    if (this.sheetScrimId === 0) {
      this.sheetScrimId = QhSystemBarScrim.register(
        QhInteractionRules.scrimAlpha('bottomMenu'),
        QhInteractionRules.scrimTintsStatusBar('bottomMenu'),
        QhInteractionRules.scrimTintsNavigationBar('bottomMenu'));
    }
  }

  private releaseSheetScrim(): void {
    if (this.sheetScrimId !== 0) {
      QhSystemBarScrim.release(this.sheetScrimId);
      this.sheetScrimId = 0;
    }
  }

  private usesPopup(): boolean {
    return qhAppearance(this.appearancePage).layout('menupos') !== 'bottom';
  }

  private filtered(): AgentModelItemUi[] {
    const needle = this.query.trim().toLowerCase();
    if (needle.length === 0) {
      return this.models;
    }
    return this.models.filter((item: AgentModelItemUi) =>
      item.id.toLowerCase().indexOf(needle) >= 0 || item.name.toLowerCase().indexOf(needle) >= 0);
  }

  private groups(): AgentModelGroup[] {
    const groups: AgentModelGroup[] = [];
    for (const item of this.filtered()) {
      const name = item.providerName.length > 0 ? item.providerName : this.providerName;
      const existing = groups.find((group: AgentModelGroup) => group.name === name);
      if (existing !== undefined) {
        existing.items.push(item);
      } else {
        groups.push(new AgentModelGroup(name, [item]));
      }
    }
    return groups;
  }

  private isSelected(item: AgentModelItemUi): boolean {
    if (item.id !== this.selectedModelId) {
      return false;
    }
    return this.selectedProfileId.length === 0 || item.profileId === this.selectedProfileId;
  }

  private apiTag(api: string): string {
    if (api.length === 0) {
      return '';
    }
    return api === AgentApis.OPENAI_COMPLETIONS ? '聊天' : AgentApis.shortName(api);
  }

  private openMenu(source: SourceType): void {
    if (!this.configured) {
      this.onOpenSettings();
      return;
    }
    this.query = '';
    this.focusOnOpen = source === SourceType.KEY || source === SourceType.JOYSTICK;
    this.open = true;
    this.onOpen();
  }

  private closeMenu(): void {
    const returnFocus = this.focusOnOpen;
    this.open = false;
    this.focusOnOpen = false;
    if (returnFocus) {
      requestQhFocus(this.getUIContext(), this.triggerId);
    }
  }

  private select(item: AgentModelItemUi): void {
    this.onSelect(item);
    this.closeMenu();
  }

  @Builder
  searchRow() {
    Row({ space: QhSpacing.xxs }) {
      QhTextField({
        value: this.query,
        placeholder: '搜索模型',
        dark: this.dark,
        multiline: false,
        maxLength: 60,
        filled: true,
        onValueChange: (value: string) => { this.query = value; }
      })
        .layoutWeight(1)
      if (this.query.length > 0) {
        QhIconButton({
          icon: 'close',
          label: '清除搜索',
          dark: this.dark,
          iconSize: 18,
          onTap: () => { this.query = ''; }
        })
      }
    }
    .width('100%')
    .padding({ left: QhSpacing.xs, right: QhSpacing.xs, top: QhSpacing.xs })
  }

  @Builder
  modelRow(item: AgentModelItemUi) {
    Row({ space: QhSpacing.xs }) {
      Column({ space: 1 }) {
        Text(item.displayName())
          .width('100%')
          .fontSize(`${QhType.bodyLargeSize}vp`)
          .lineHeight(`${QhType.bodyLargeLine}vp`)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (item.name.length > 0 && item.name !== item.id) {
          Text(item.id)
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (item.api.length > 0) {
        Text(this.apiTag(item.api))
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(1)
      }
      if (this.isSelected(item)) {
        QhIcon({ name: 'check', color: qhColors(this.dark).primary, iconSize: 19 })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xxs, bottom: QhSpacing.xxs })
    .backgroundColor(this.isSelected(item)
      ? qhColors(this.dark).primarySoft : qhColors(this.dark).transparent)
    .onClick(() => { this.select(item); })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.MENU_ITEM)
    .accessibilityText(item.displayName())
    .accessibilitySelected(this.isSelected(item))
  }

  @Builder
  menuBody() {
    Column() {
      this.searchRow()
      Scroll() {
        Column() {
          if (this.loading) {
            Row({ space: QhSpacing.xs }) {
              QhSpinner({ dark: this.dark })
              Text('正在读取模型列表')
                .fontSize(QhType.bodyMediumSize)
                .fontColor(qhColors(this.dark).muted)
            }
            .width('100%')
            .padding(QhSpacing.md)
            .alignItems(VerticalAlign.Center)
          } else if (this.error.length > 0) {
            Text(this.error)
              .width('100%')
              .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.sm, bottom: QhSpacing.xs })
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).highRed)
            if (this.selectedModelId.length > 0) {
              this.modelRow(new AgentModelItemUi(
                this.selectedModelId,
                this.modelName,
                '',
                this.selectedProfileId,
                this.providerName,
              ))
            }
          } else if (this.filtered().length === 0) {
            Text('没有匹配的模型')
              .width('100%')
              .padding(QhSpacing.md)
              .fontSize(QhType.bodyMediumSize)
              .fontColor(qhColors(this.dark).muted)
          } else {
            ForEach(this.groups(), (group: AgentModelGroup) => {
              Column() {
                if (group.name.length > 0) {
                  Text(group.name)
                    .width('100%')
                    .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs,
                      bottom: QhSpacing.xxs })
                    .fontSize(QhType.labelMediumSize)
                    .fontColor(qhColors(this.dark).mutedStrong)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                ForEach(group.items, (item: AgentModelItemUi) => {
                  this.modelRow(item)
                }, (item: AgentModelItemUi) => `${item.profileId}:${item.id}`)
              }
              .width('100%')
            }, (group: AgentModelGroup) => group.name)
          }
        }
        .width('100%')
      }
      .width('100%')
      .constraintSize({ maxHeight: this.usesPopup() ? 340 : 420 })
      .scrollBar(BarState.Auto)
      .align(Alignment.TopStart)
      Row()
        .width('100%')
        .height(1)
        .backgroundColor(qhColors(this.dark).line)
      Row({ space: QhSpacing.xs }) {
        QhIcon({ name: 'settings', color: qhColors(this.dark).mutedStrong, iconSize: 19 })
        Text('助手设置')
          .layoutWeight(1)
          .fontSize(QhType.bodyLargeSize)
          .fontColor(qhColors(this.dark).ink)
      }
      .width('100%')
      .constraintSize({ minHeight: QhControl.minTouch })
      .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs, bottom: QhSpacing.xs })
      .onClick(() => {
        this.closeMenu();
        this.onOpenSettings();
      })
      .accessibilityGroup(true)
      .accessibilityRole(AccessibilityRoleType.MENU_ITEM)
      .accessibilityText('助手设置')
    }
    .width('100%')
  }

  @Builder
  popupContent() {
    Column() {
      this.menuBody()
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.md)
  }

  @Builder
  sheetContent() {
    Column() {
      Row()
        .width(QhControl.sheetHandleWidth)
        .height(QhControl.sheetHandleHeight)
        .borderRadius(QhControl.sheetHandleHeight / 2)
        .backgroundColor(qhColors(this.dark).line)
        .margin({ top: QhSpacing.xs, bottom: QhSpacing.xxs })
      this.menuBody()
    }
    .width('100%')
    .padding({ bottom: QhSpacing.sm })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius({ topLeft: QhRadius.xl, topRight: QhRadius.xl })
  }

  build() {
    Row({ space: QhSpacing.xxs }) {
      QhIcon({ name: 'assistant', color: qhColors(this.dark).primary, iconSize: 20 })
      Text(this.modelName)
        .flexShrink(1)
        .fontSize(`${QhType.titleLargeSize}vp`)
        .lineHeight(`${QhType.titleLargeLine}vp`)
        .fontWeight(QhWeights.medium)
        .fontColor(qhColors(this.dark).ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      QhIcon({ name: 'chevron_down', color: qhColors(this.dark).mutedStrong, iconSize: 18 })
    }
    .id(this.triggerId)
    .width('100%')
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs })
    .alignItems(VerticalAlign.Center)
    .focusable(true)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(this.configured
      ? `当前模型 ${this.modelName}，双击切换模型`
      : '未配置模型，双击打开助手设置')
    .onClick((event: ClickEvent) => { this.openMenu(event.source); })
    .bindPopup(this.open && this.usesPopup(), {
      builder: this.popupContent,
      placement: Placement.BottomLeft,
      width: QhControl.menuWidth,
      enableArrow: false,
      targetSpace: QhSpacing.xxs,
      radius: QhRadius.md,
      popupColor: qhColors(this.dark).surface,
      backgroundBlurStyle: BlurStyle.NONE,
      mask: { color: qhColors(this.dark).transparent },
      focusable: true,
      avoidTarget: AvoidanceMode.AVOID_AROUND_TARGET,
      keyboardAvoidMode: KeyboardAvoidMode.DEFAULT,
      onStateChange: (event) => {
        if (!event.isVisible) {
          this.closeMenu();
        }
      },
      onWillDismiss: (event: DismissPopupAction) => {
        this.closeMenu();
        event.dismiss();
      }
    })
    .bindSheet(this.open && !this.usesPopup(), this.sheetContent, {
      height: SheetSize.FIT_CONTENT,
      preferType: SheetType.BOTTOM,
      dragBar: false,
      showClose: false,
      backgroundColor: qhColors(this.dark).surface,
      maskColor: qhColors(this.dark).scrim,
      onAppear: () => { this.registerSheetScrim(); },
      onDisappear: () => {
        this.releaseSheetScrim();
        this.closeMenu();
      },
      onWillDismiss: (event: DismissSheetAction) => {
        this.closeMenu();
        event.dismiss();
      }
    })
  }
}

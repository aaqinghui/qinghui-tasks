// Trigger plus menu surface, presented three ways: anchored popup, bottom sheet or an
// inline field overlay. Submenu state is internal and Back returns to the parent menu
// instead of dismissing everything. The sheet registers a shared system-bar scrim while
// open; the popup keeps a transparent mask. Android mirrors: design/QhMenu.kt and
// QhAnchoredMenuWindow.kt.
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  QhBorder, QhColors, QhControl, QhOpacity, QhRadius, QhSpacing, QhType, QhWeights,
  qhAccentContent, qhColors
} from '../theme/QinghuiTheme';
import { requestQhFocus } from './QhFocus';
import { QhIcon } from './QhIcon';
import { QhDivider, QhIconButton } from './QhPrimitives';
import { QhSystemBarScrim } from '../theme/QhSystemBarScrim';
import { QhInteractionRules } from '../interaction/QhInteractionRules';

export interface QhMenuItem {
  id: string;
  label: string;
  icon?: string;
  value?: string;
  selected?: boolean;
  enabled?: boolean;
  sectionStart?: boolean;
  sectionTitle?: string;
  opensSubmenu?: boolean;
  keepOpen?: boolean;
  transfersFocus?: boolean;
  action?: () => void;
}

@ComponentV2
struct QhMenuRow {
  @Param itemRadius: number = QhRadius.sm;
  @Param itemGap: number = QhSpacing.xs;
  @Param focusId: string = '';
  @Param item: QhMenuItem = { id: '', label: '' };
  @Param colors: QhColors = qhColors(false);
  @Param accent: string = '';
  @Param largeFont: boolean = false;
  @Param initialFocus: boolean = false;
  @Param goesBack: boolean = false;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  @Builder
  label() {
    Text(this.item.label)
      .fontSize(QhType.bodyLargeSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(this.colors.ink)
  }

  @Builder
  value() {
    Text(this.item.value ?? '')
      .fontSize(QhType.labelLargeSize)
      .fontWeight(QhWeights.medium)
      .fontColor(this.accent)
  }

  build() {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Row({ space: this.itemGap }) {
        if (this.item.icon !== undefined) {
          QhIcon({ name: this.item.icon, color: this.colors.mutedStrong, iconSize: QhControl.iconMd })
        }
        Row({ space: QhSpacing.xxs }) {
          Column({ space: QhSpacing.xxs }) {
            this.label()
            if (this.largeFont && this.item.value !== undefined) {
              this.value()
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          if (!this.largeFont && this.item.value !== undefined) {
            this.value()
          }
        }
        .layoutWeight(1)
        if (this.item.selected === true) {
          QhIcon({ name: 'check', color: this.accent, iconSize: QhControl.iconMd })
        } else if (this.item.opensSubmenu === true || this.item.value !== undefined) {
          QhIcon({ name: 'chevron_right', color: this.accent, iconSize: QhControl.iconSm })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .id(this.focusId)
    .width('100%')
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({ left: QhSpacing.sm, right: QhSpacing.xs, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .borderRadius(this.itemRadius)
    .backgroundColor(this.pressed || this.item.selected === true ? this.colors.primarySoft : this.colors.transparent)
    .opacity(this.item.enabled === false ? QhOpacity.disabled : 1)
    .enabled(this.item.enabled !== false)
    .focusable(this.item.enabled !== false)
    .defaultFocus(this.initialFocus)
    .accessibilityDefaultFocus(this.initialFocus)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down || event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = event.type === TouchType.Down;
      }
    })
    .onClick(() => {
      this.onTap();
    })
    .accessibilityGroup(true)
    .accessibilityRole(this.goesBack ? AccessibilityRoleType.BACK_BUTTON : AccessibilityRoleType.MENU_ITEM)
    .accessibilityText(this.item.value === undefined ? this.item.label : `${this.item.label}，${this.item.value}`)
    .accessibilitySelected(this.item.selected === true)
    .accessibilityDescription(this.item.enabled === false ? '不可用' : '')
  }
}

@ComponentV2
export struct QhMenuTrigger {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param triggerId: string = '';
  @Param triggerLabel: string = '更多操作';
  @Param triggerIcon: string = 'more_vertical';
  @Param triggerColor: string = '';
  @Param triggerText: string = '';
  @Param fieldValue: string | undefined = undefined;
  @Param triggerIconSize: number = QhControl.iconMd;
  @Param statusLabel: string = '';
  @Param dark: boolean = false;
  @Param palette: string | undefined = undefined;
  @Param open: boolean = false;
  @Event onTap: (source: SourceType) => void = (_source: SourceType) => {};

  private colors(): QhColors { return qhRoleColors(this.dark, this.appearancePage, 'menu', this.palette); }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      if (this.fieldValue !== undefined) {
        Row({ space: QhSpacing.sm }) {
          QhIcon({ name: this.triggerIcon, color: this.colors().mutedStrong, iconSize: QhControl.iconMd })
          Text(this.triggerLabel).fontSize(QhType.bodyLargeSize).fontColor(this.colors().ink)
          Text(this.fieldValue).layoutWeight(1).textAlign(TextAlign.End).maxLines(2)
            .fontSize(QhType.bodyMediumSize).fontColor(this.colors().mutedStrong)
          QhIcon({ name: 'chevron_down', color: this.colors().mutedStrong, iconSize: QhControl.iconSm })
        }.width('100%').id(this.triggerId).constraintSize({ minHeight: QhControl.minTouch })
        .focusable(true).accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText(`${this.triggerLabel}，${this.fieldValue}`)
        .onClick((event: ClickEvent) => { this.onTap(event.source); })
      } else if (this.triggerText) {
        Row({ space: QhSpacing.xs }) {
          QhIcon({ name: this.triggerIcon, color: this.colors().mutedStrong, iconSize: QhControl.iconMd })
          Text(this.triggerText).constraintSize({ maxWidth: 138 }).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).fontSize(QhType.titleMediumSize)
            .fontColor(this.colors().ink).fontWeight(QhWeights.medium)
          QhIcon({ name: 'chevron_down', color: this.colors().muted, iconSize: QhControl.iconSm })
        }.id(this.triggerId).height(QhControl.minTouch).padding({ left: QhSpacing.xs, right: QhSpacing.xs })
        .focusable(true).accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText(`${this.triggerLabel}，${this.triggerText}`)
        .onClick((event: ClickEvent) => { this.onTap(event.source); })
      } else {
        QhIconButton({ focusId: this.triggerId, icon: this.triggerIcon, dark: this.dark, palette: this.palette,
          label: this.statusLabel ? `${this.triggerLabel}，${this.statusLabel}` : this.triggerLabel,
          active: this.open, iconSize: this.triggerIconSize,
          iconColor: this.triggerColor || (this.open ? qhAccentContent(this.colors(), this.dark) : this.colors().ink),
          onTap: (source: SourceType) => { this.onTap(source); } })
      }
      if (this.statusLabel.length > 0) {
        Row()
          .width(QhSpacing.xs)
          .height(QhSpacing.xs)
          .borderRadius(QhRadius.sm)
          .backgroundColor(this.colors().primary)
          .margin({ top: QhSpacing.xs, right: QhSpacing.xs })
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
      }
    }
  }
}

@ComponentV2
export struct QhFieldMenuOverlay {
  @Param triggerId: string = '';
  @Param leading: boolean = false;
  @Param beforeHeader: number = 0;
  @Param afterHeader: number = 0;
  @Param items: QhMenuItem[] = [];
  @Param dark: boolean = false;
  @Param initialFocus: boolean = false;
  @Event onDismiss: (item?: QhMenuItem) => void = () => {};

  aboutToAppear(): void { this.focusFirstItem(); }

  @Monitor('triggerId', 'initialFocus')
  focusFirstItem(): void {
    if (!this.initialFocus) { return; }
    const first = this.items.find((item: QhMenuItem) => item.enabled !== false);
    if (first) { requestQhFocus(this.getUIContext(), `${this.triggerId}-${first.id}`); }
  }

  @Computed
  get opensAbove(): boolean {
    return this.afterHeader < QhControl.minTouch && this.beforeHeader > this.afterHeader;
  }

  @Builder
  dismissArea() {
    Column().width('100%').height('100%').onClick(() => { this.onDismiss(); }).accessibilityLevel('no')
  }

  @Builder
  menu() {
    Scroll() {
      Column() {
        ForEach(this.items, (item: QhMenuItem) => {
          QhMenuRow({ focusId: `${this.triggerId}-${item.id}`, item: item, colors: qhRoleColors(this.dark, 'editor', 'menu'),
            itemRadius: qhRole('editor', 'row').radius, itemGap: qhRole('editor', 'menu').gap,
            accent: qhAccentContent(qhRoleColors(this.dark, 'editor', 'menu'), this.dark),
            onTap: () => { this.onDismiss(item); } })
        }, (item: QhMenuItem) => `${this.triggerId}-${item.id}`)
      }.width('100%').padding(QhSpacing.xxs)
    }.id(`${this.triggerId}-menu`).width(QhControl.menuWidth).constraintSize({ maxHeight: '100%', maxWidth: '100%' })
    .align(Alignment.TopStart).scrollBar(BarState.Auto).margin({ left: QhSpacing.md, right: QhSpacing.md })
    .backgroundColor(qhRoleColors(this.dark, 'editor', 'menu').surface).borderRadius(qhRole('editor', 'menu').radius)
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).line }).clip(true)
  }

  build() {
    Column() {
      if (this.beforeHeader > 0) {
        Stack({ alignContent: this.leading ? Alignment.BottomStart : Alignment.BottomEnd }) {
          this.dismissArea()
          if (this.opensAbove) { this.menu() }
        }.width('100%').height(this.beforeHeader)
      }
      // Leave the original header live for toggling or switching menus.
      Blank().layoutWeight(1).hitTestBehavior(HitTestMode.None)
      if (this.afterHeader > 0) {
        Stack({ alignContent: this.leading ? Alignment.TopStart : Alignment.TopEnd }) {
          this.dismissArea()
          if (!this.opensAbove) { this.menu() }
        }.width('100%').height(this.afterHeader)
      }
    }.width('100%').height('100%').hitTestBehavior(HitTestMode.None)
  }
}

@ComponentV2
export struct QhMenu {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param triggerId: string = '';
  @Param triggerLabel: string = '更多操作';
  @Param triggerIcon: string = 'more_vertical';
  @Param triggerColor: string = '';
  @Param triggerText: string = '';
  @Param fieldValue: string | undefined = undefined;
  @Param anchored: boolean = false;
  @Param triggerIconSize: number = QhControl.iconMd;
  @Param statusLabel: string = '';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param palette: string | undefined = undefined;
  @Param items: QhMenuItem[] = [];
  @Param submenuTitle: string = '';
  @Param submenuItems: QhMenuItem[] = [];
  @Param open: boolean = false;
  @Event onVisibilityChange: (visible: boolean) => void = () => {};
  @Local inSubmenu: boolean = false;
  @Local preferredFocus: string = '';
  @Local focusOnOpen: boolean = false;
  private afterDismiss: (() => void) | undefined = undefined;
  private presented: boolean = false;
  private sheetScrimId: number = 0;

  aboutToDisappear(): void {
    this.afterDismiss = undefined;
    if (this.sheetScrimId !== 0) {
      QhSystemBarScrim.release(this.sheetScrimId);
      this.sheetScrimId = 0;
    }
    if (this.open) {
      this.onVisibilityChange(false);
    }
  }

  private colors(): QhColors {
    return qhRoleColors(this.dark, this.appearancePage, 'menu', this.palette);
  }

  private rowId(itemId: string): string {
    return `${this.triggerId}-${itemId}`;
  }

  private openMenu(source: SourceType): void {
    this.inSubmenu = false;
    this.preferredFocus = this.items.find((item: QhMenuItem) => item.enabled !== false)?.id ?? '';
    this.focusOnOpen = source === SourceType.KEY || source === SourceType.JOYSTICK;
    this.onVisibilityChange(true);
  }

  private dismiss(item?: QhMenuItem): void {
    this.afterDismiss = () => {
      item?.action?.();
      if (this.focusOnOpen && item?.transfersFocus !== true) {
        requestQhFocus(this.getUIContext(), this.triggerId);
      }
    };
    this.onVisibilityChange(false);
  }

  private popupStateChanged(visible: boolean): void {
    if (visible) {
      this.presented = true;
      if (this.focusOnOpen && this.preferredFocus.length > 0) {
        requestQhFocus(this.getUIContext(), this.rowId(this.preferredFocus));
      }
      return;
    }
    if (!this.presented && this.afterDismiss === undefined) {
      return;
    }
    this.presented = false;
    const action = this.afterDismiss;
    this.afterDismiss = undefined;
    if (this.open) {
      this.onVisibilityChange(false);
    }
    if (action !== undefined) {
      action();
    } else if (this.focusOnOpen) {
      requestQhFocus(this.getUIContext(), this.triggerId);
    }
  }

  private returnToMainMenu(): void {
    this.inSubmenu = false;
    const opener = this.items.find((item: QhMenuItem) => item.opensSubmenu === true);
    if (opener !== undefined && this.focusOnOpen) {
      this.preferredFocus = opener.id;
      requestQhFocus(this.getUIContext(), this.rowId(opener.id));
    }
  }

  private selectItem(item: QhMenuItem): void {
    if (item.opensSubmenu === true) {
      this.inSubmenu = true;
      this.preferredFocus = 'back';
      requestQhFocus(this.getUIContext(), this.rowId('back'));
    } else if (item.keepOpen === true) {
      item.action?.();
    } else {
      this.dismiss(item);
    }
  }

  @Builder
  menuList(items: QhMenuItem[], submenu: boolean) {
    Scroll() {
      Column() {
        if (submenu) {
          QhMenuRow({
            focusId: this.rowId('back'),
            item: { id: 'back', label: this.submenuTitle, icon: 'arrow_back' },
            colors: this.colors(),
            itemRadius: qhRole(this.appearancePage, 'row').radius,
            itemGap: qhRole(this.appearancePage, 'menu').gap,
            accent: qhAccentContent(this.colors(), this.dark),
            largeFont: this.largeFont,
            initialFocus: true,
            goesBack: true,
            onTap: () => {
              this.returnToMainMenu();
            }
          })
          QhDivider({ dark: this.dark })
        }
        ForEach(items, (item: QhMenuItem) => {
          if (item.sectionStart === true || item.sectionTitle !== undefined) {
            QhDivider({ dark: this.dark })
          }
          if (item.sectionTitle !== undefined) {
            Text(item.sectionTitle)
              .width('100%')
              .fontSize(QhType.labelMediumSize)
              .fontColor(this.colors().mutedStrong)
              .padding({ left: QhSpacing.sm, right: QhSpacing.xs, top: QhSpacing.xs, bottom: QhSpacing.xxs })
          }
          QhMenuRow({
            focusId: this.rowId(item.id),
            item: item,
            colors: this.colors(),
            itemRadius: qhRole(this.appearancePage, 'row').radius,
            itemGap: qhRole(this.appearancePage, 'menu').gap,
            accent: qhAccentContent(this.colors(), this.dark),
            largeFont: this.largeFont,
            initialFocus: item.id === this.preferredFocus,
            onTap: () => {
              this.selectItem(item);
            }
          })
        }, (item: QhMenuItem) => `${item.id}:${item.label}:${item.value}:${item.selected}:${item.enabled}`)
      }
      .width('100%')
      .padding(QhSpacing.xxs)
    }
    .width('100%')
    .constraintSize({ maxHeight: this.largeFont ? 460 : 360 })
    .scrollBar(BarState.Auto)
  }

  @Builder
  popup() {
    Column() {
      if (this.inSubmenu) {
        this.menuList(this.submenuItems, true)
      } else {
        this.menuList(this.items, false)
      }
    }
    .width('100%')
    .backgroundColor(this.colors().surface)
    .border({ width: QhBorder.hairline, color: this.colors().line })
    .borderRadius(qhRole(this.appearancePage, 'menu').radius)
    .clip(true)
  }

  build() {
    QhMenuTrigger({ triggerId: this.triggerId, triggerLabel: this.triggerLabel, triggerIcon: this.triggerIcon,
      triggerText: this.triggerText, fieldValue: this.fieldValue, triggerColor: this.triggerColor, triggerIconSize: this.triggerIconSize,
      statusLabel: this.statusLabel, open: this.open, dark: this.dark, palette: this.palette,
      onTap: (source: SourceType) => { this.openMenu(source); } })
    .bindPopup(this.open && (this.anchored || qhAppearance(this.appearancePage).layout('menupos') === 'anchor'), {
      builder: this.popup,
      placement: this.triggerText || this.fieldValue !== undefined ? Placement.BottomLeft : Placement.BottomRight,
      width: this.largeFont ? QhControl.menuMaxWidth : QhControl.menuWidth,
      enableArrow: false,
      targetSpace: QhSpacing.xxs,
      radius: qhRole(this.appearancePage, 'menu').radius,
      popupColor: this.colors().surface,
      backgroundBlurStyle: BlurStyle.NONE,
      mask: { color: this.colors().transparent },
      focusable: true,
      avoidTarget: AvoidanceMode.AVOID_AROUND_TARGET,
      keyboardAvoidMode: KeyboardAvoidMode.DEFAULT,
      onStateChange: (event) => {
        this.popupStateChanged(event.isVisible);
      },
      onWillDismiss: (event: DismissPopupAction) => {
        if (event.reason === DismissReason.PRESS_BACK && this.inSubmenu) {
          this.returnToMainMenu();
        } else {
          this.dismiss();
          event.dismiss();
        }
      }
    })
    .bindSheet(this.open && !this.anchored && qhAppearance(this.appearancePage).layout('menupos') === 'bottom', this.popup, {
      height: SheetSize.FIT_CONTENT,
      preferType: SheetType.BOTTOM,
      dragBar: true,
      showClose: false,
      backgroundColor: this.colors().surface,
      maskColor: this.colors().scrim,
      onAppear: () => {
        this.popupStateChanged(true);
        if (this.sheetScrimId === 0) {
          this.sheetScrimId = QhSystemBarScrim.register(
            QhInteractionRules.scrimAlpha('bottomMenu'),
            QhInteractionRules.scrimTintsStatusBar('bottomMenu'),
            QhInteractionRules.scrimTintsNavigationBar('bottomMenu'));
        }
      },
      onDisappear: () => {
        this.popupStateChanged(false);
        if (this.sheetScrimId !== 0) {
          QhSystemBarScrim.release(this.sheetScrimId);
          this.sheetScrimId = 0;
        }
      },
      onWillDismiss: (event: DismissSheetAction) => {
        if (event.reason === DismissReason.PRESS_BACK && this.inSubmenu) {
          this.returnToMainMenu();
        } else {
          this.dismiss();
          event.dismiss();
        }
      }
    })
  }
}

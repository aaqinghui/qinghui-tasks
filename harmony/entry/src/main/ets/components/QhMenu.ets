import {
  QhBorder, QhColors, QhControl, QhOpacity, QhRadius, QhSpacing, QhType, QhWeights,
  qhAccentContent, qhColors
} from '../theme/QinghuiTheme';
import { requestQhFocus } from './QhFocus';
import { QhIcon } from './QhIcon';
import { QhDivider, QhIconButton } from './QhPrimitives';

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
  transfersFocus?: boolean;
  action?: () => void;
}

@ComponentV2
struct QhMenuRow {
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
      Row({ space: QhSpacing.xs }) {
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
    .borderRadius(QhRadius.sm)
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
export struct QhMenu {
  @Param triggerId: string = '';
  @Param triggerLabel: string = '更多操作';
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
  private afterDismiss: (() => void) | undefined = undefined;

  aboutToDisappear(): void {
    this.afterDismiss = undefined;
    if (this.open) {
      this.onVisibilityChange(false);
    }
  }

  private colors(): QhColors {
    return qhColors(this.dark, this.palette);
  }

  private rowId(itemId: string): string {
    return `${this.triggerId}-${itemId}`;
  }

  private openMenu(): void {
    this.inSubmenu = false;
    this.preferredFocus = this.items.find((item: QhMenuItem) => item.enabled !== false)?.id ?? '';
    this.onVisibilityChange(true);
  }

  private dismiss(item?: QhMenuItem): void {
    this.afterDismiss = () => {
      item?.action?.();
      if (item?.transfersFocus !== true) {
        requestQhFocus(this.getUIContext(), this.triggerId);
      }
    };
    this.onVisibilityChange(false);
  }

  private popupStateChanged(visible: boolean): void {
    if (visible) {
      if (this.preferredFocus.length > 0) {
        requestQhFocus(this.getUIContext(), this.rowId(this.preferredFocus));
      }
      return;
    }
    const action = this.afterDismiss;
    this.afterDismiss = undefined;
    if (this.open) {
      this.onVisibilityChange(false);
    }
    action?.();
  }

  private returnToMainMenu(): void {
    this.inSubmenu = false;
    const opener = this.items.find((item: QhMenuItem) => item.opensSubmenu === true);
    if (opener !== undefined) {
      this.preferredFocus = opener.id;
      requestQhFocus(this.getUIContext(), this.rowId(opener.id));
    }
  }

  private selectItem(item: QhMenuItem): void {
    if (item.opensSubmenu === true) {
      this.inSubmenu = true;
      this.preferredFocus = 'back';
      requestQhFocus(this.getUIContext(), this.rowId('back'));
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
    .constraintSize({ maxHeight: '76%' })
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
    .borderRadius(QhRadius.lg)
    .clip(true)
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      QhIconButton({
        focusId: this.triggerId,
        icon: 'more_vertical',
        label: this.statusLabel.length > 0 ? `${this.triggerLabel}，${this.statusLabel}` : this.triggerLabel,
        dark: this.dark,
        palette: this.palette,
        active: this.open,
        iconColor: this.open ? qhAccentContent(this.colors(), this.dark) : this.colors().ink,
        iconSize: this.triggerIconSize,
        onTap: () => {
          this.openMenu();
        }
      })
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
    .bindPopup(this.open, {
      builder: this.popup,
      placement: Placement.BottomRight,
      width: this.largeFont ? QhControl.menuMaxWidth : QhControl.menuWidth,
      enableArrow: false,
      targetSpace: QhSpacing.xxs,
      radius: QhRadius.lg,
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
  }
}

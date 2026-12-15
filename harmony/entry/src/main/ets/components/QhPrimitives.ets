// Shared Qh* controls (buttons, chips, checkboxes, fields, progress, spinners). All
// visuals come from theme tokens and qhRole(); platform default widgets are not allowed
// here. Android mirrors: design/QhButtons.kt, QhChip.kt, QhInput.kt, QhSelection.kt.
// New variants must be registered in design/layout-v2.json and ported to both ends.
import { ColorMetrics, LengthMetrics } from '@kit.ArkUI';
import { accessibility } from '@kit.AccessibilityKit';
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhBorder, QhColors, QhControl, QhMotion, QhOpacity, QhRadius, QhSpacing, QhType, QhWeights,
  qhAccentContent, qhActionForeground, qhColors, qhContrast, qhReadableText, qhSwitchTrack } from '../theme/QinghuiTheme';
import { QhIcon } from './QhIcon';
import { QhSpinner } from './QhSpinner';

@ComponentV2
export struct QhButton {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param page: string = '';

  private scope(): string { return this.page || this.appearancePage; }

  @Param label: string = '';
  @Param tone: string = 'primary';
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Param loading: boolean = false;
  @Param stretch: boolean = false;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  private active(): boolean { return this.isEnabled && !this.loading; }

  @Monitor('isEnabled', 'loading')
  resetPressWhenInactive(): void { if (!this.active()) { this.pressed = false; } }

  // Danger buttons keep text legible when the red fill is light in some palettes:
  // pick whichever of surface/ink has the higher contrast instead of a fixed pair.
  private computeForeground(colors: QhColors): string {
    if (this.tone === 'secondary') {
      return qhReadableText(qhAccentContent(colors, this.dark), this.computeBackground(colors), colors.ink);
    }
    if (this.tone === 'dangerOutline') {
      return qhReadableText(colors.highRed, colors.redSoft, colors.ink);
    }
    return qhActionForeground(this.computeBackground(colors));
  }

  private computeBackground(colors: QhColors): string {
    if (this.tone === 'secondary') {
      return this.pressed ? colors.canvas : qhRoleColors(this.dark, this.scope(), 'button').primarySoft;
    }
    if (this.tone === 'danger') {
      return colors.highRed;
    }
    if (this.tone === 'dangerOutline') {
      return colors.redSoft;
    }
    return this.pressed ? colors.actionPressedFill : colors.actionFill;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Text(this.label)
        .fontSize(QhType.labelLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(this.computeForeground(qhRoleColors(this.dark, this.scope(), 'button')))
        .textAlign(TextAlign.Center)
        .opacity(this.loading ? 0 : 1)
      if (this.loading) {
        QhSpinner({ dark: this.dark, diameter: QhControl.iconMd, strokeWidth: QhBorder.focus,
          color: this.computeForeground(qhRoleColors(this.dark, this.scope(), 'button')) })
      }
    }
    .constraintSize({ minWidth: QhControl.minTouch, minHeight: QhControl.minTouch })
    .width(this.stretch ? '100%' : undefined)
    .padding({ left: qhRole(this.scope(), 'button').gap + QhSpacing.xxs, right: qhRole(this.scope(), 'button').gap + QhSpacing.xxs,
      top: QhSpacing.xs, bottom: QhSpacing.xs })
    .backgroundColor(this.computeBackground(qhRoleColors(this.dark, this.scope(), 'button')))
    .focusBox({ strokeWidth: LengthMetrics.vp(QhBorder.focus), strokeColor: ColorMetrics.resourceColor(this.tone === 'primary' ? qhRoleColors(this.dark, this.scope(), 'button').onActionFill : qhRoleColors(this.dark, this.scope(), 'button').primary) })
    .borderRadius(qhRole(this.scope(), 'button').radius)
    .opacity(this.active() ? 1 : QhOpacity.disabled)
    .scale({ x: this.pressed ? QhMotion.pressedScale : 1, y: this.pressed ? QhMotion.pressedScale : 1 })
    .animation({ duration: QhMotion.pressMs })
    .onTouch((event: TouchEvent) => {
      if (!this.active()) {
        return;
      }
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      if (this.active()) {
        this.onTap();
      }
    })
    .enabled(this.active())
    .focusable(this.active())
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(this.label)
    .accessibilityDescription(this.loading ? '正在处理' : '')
  }
}

@ComponentV2
export struct QhTextButton {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param focusId: string = '';
  @Param label: string = '';
  @Param tone: string = 'default';
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Param contrastSafe: boolean = true;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  @Monitor('isEnabled')
  resetPressWhenDisabled(): void { if (!this.isEnabled) { this.pressed = false; } }

  private dangerForeground(colors: QhColors): string {
    const preferred = qhRoleColors(this.dark, this.appearancePage, 'button').highRed;
    return !this.contrastSafe || qhContrast(preferred, colors.surface) >= 4.5 ? preferred : colors.ink;
  }

  build() {
    Row() {
      Text(this.label)
        .fontSize(QhType.labelLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(this.tone === 'danger' ? this.dangerForeground(qhColors(this.dark)) :
          qhAccentContent(qhRoleColors(this.dark, this.appearancePage, 'button'), this.dark))
    }
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({ left: qhRole(this.appearancePage, 'button').gap, right: qhRole(this.appearancePage, 'button').gap })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .borderRadius(qhRole(this.appearancePage, 'button').radius)
    .focusBox({ strokeWidth: LengthMetrics.vp(QhBorder.focus), strokeColor: ColorMetrics.resourceColor(qhRoleColors(this.dark, this.appearancePage, 'button').primary) })
    .backgroundColor(this.pressed ? qhRoleColors(this.dark, this.appearancePage, 'button').primarySoft : qhRoleColors(this.dark, this.appearancePage, 'button').transparent)
    .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
    .onTouch((event: TouchEvent) => {
      if (!this.isEnabled) {
        return;
      }
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
    .id(this.focusId)
    .enabled(this.isEnabled)
    .focusable(this.isEnabled)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(this.label)
  }
}

@ComponentV2
export struct QhIconButton {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param page: string = '';

  private scope(): string { return this.page || this.appearancePage; }

  @Param icon: string = 'plus';
  @Param label: string = '';
  @Param focusId: string = '';
  @Param dark: boolean = false;
  @Param palette: string | undefined = undefined;
  @Param active: boolean = false;
  @Param forcePressed: boolean = false;
  @Param isEnabled: boolean = true;
  @Param iconColor: string = '';
  @Param buttonSize: number = QhControl.minTouch;
  @Param iconSize: number = QhControl.iconMd;
  @Event onTap: (source: SourceType) => void = (_source: SourceType) => {};
  @Local pressed: boolean = false;

  @Monitor('isEnabled')
  resetPressWhenDisabled(): void { if (!this.isEnabled) { this.pressed = false; } }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      QhIcon({
        name: this.icon,
        color: this.iconColor.length > 0
          ? this.iconColor
          : qhRoleColors(this.dark, this.scope(), 'icon', this.palette).mutedStrong,
        iconSize: this.iconSize
      })
    }
    .id(this.focusId)
    .width(Math.max(this.buttonSize, QhControl.minTouch))
    .height(Math.max(this.buttonSize, QhControl.minTouch))
    .borderRadius(qhRole(this.scope(), 'icon').radius)
    .focusBox({ strokeWidth: LengthMetrics.vp(QhBorder.focus), strokeColor: ColorMetrics.resourceColor(qhRoleColors(this.dark, this.scope(), 'icon').primary) })
    .backgroundColor(this.forcePressed
      ? qhRoleColors(this.dark, this.scope(), 'icon', this.palette).primarySoft : qhRoleColors(this.dark, this.scope(), 'icon', this.palette).transparent)
    .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
    .scale({
      x: this.pressed || this.forcePressed ? QhMotion.iconPressedScale : 1,
      y: this.pressed || this.forcePressed ? QhMotion.iconPressedScale : 1
    })
    .animation({ duration: QhMotion.pressMs })
    .onTouch((event: TouchEvent) => {
      if (!this.isEnabled) {
        return;
      }
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick((event: ClickEvent) => {
      if (this.isEnabled) {
        this.onTap(event.source);
      }
    })
    .enabled(this.isEnabled)
    .focusable(this.isEnabled)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(this.label.length > 0 ? this.label : this.icon)
  }
}

@ComponentV2
export struct QhAgentComposerAction {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param dark: boolean = false;
  @Param stopping: boolean = false;
  @Param isEnabled: boolean = false;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  private active(): boolean { return this.stopping || this.isEnabled; }
  private roleName(): string { return this.stopping ? 'button' : 'icon'; }

  @Monitor('isEnabled', 'stopping')
  resetPressWhenChanged(): void { if (!this.active()) { this.pressed = false; } }

  private colors(): QhColors { return qhRoleColors(this.dark, this.appearancePage, this.roleName()); }

  private hasAccent(): boolean {
    return qhRole(this.appearancePage, this.roleName()).accent.length > 0;
  }

  private radius(fallback: number): number {
    const role = qhRole(this.appearancePage, this.roleName());
    return role.customRadius ? role.radius : fallback;
  }

  private fill(): string {
    const colors = this.colors();
    if (this.stopping) { return this.hasAccent() ? colors.primarySoft : colors.controlSurface; }
    if (!this.active()) { return colors.controlSurface; }
    return this.hasAccent() ? colors.actionFill : colors.ink;
  }

  private foreground(): string {
    const colors = this.colors();
    if (this.stopping) {
      return this.hasAccent() ? qhReadableText(colors.primary, this.fill(), colors.ink) : colors.ink;
    }
    if (!this.active()) { return colors.muted; }
    return this.hasAccent() ? colors.onActionFill : colors.surface;
  }

  build() {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      if (this.stopping) {
        Text('停止')
          .fontSize(QhType.labelMediumSize)
          .lineHeight(QhType.labelMediumLine)
          .fontColor(this.foreground())
          .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs, bottom: QhSpacing.xs })
          .backgroundColor(this.fill())
          .borderRadius(this.radius(18))
      } else {
        Stack({ alignContent: Alignment.Center }) {
          QhIcon({ name: 'arrow_up', color: this.foreground(), iconSize: 20 })
        }
        .width(40).height(40)
        .backgroundColor(this.fill())
        .borderRadius(this.radius(20))
      }
    }
    .padding(0)
    .constraintSize({ minWidth: QhControl.minTouch, minHeight: QhControl.minTouch })
    .backgroundColor(qhColors(this.dark).transparent)
    .borderRadius(this.radius(QhControl.minTouch / 2))
    .focusBox({ strokeWidth: LengthMetrics.vp(QhBorder.focus),
      strokeColor: ColorMetrics.resourceColor(this.colors().primary) })
    .enabled(this.active())
    .focusable(this.active())
    .scale({ x: this.pressed ? QhMotion.pressedScale : 1, y: this.pressed ? QhMotion.pressedScale : 1 })
    .animation({ duration: accessibility.isAnimationReduceEnabledSync() ? 0 : QhMotion.pressMs })
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down) { this.pressed = this.active(); }
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressed = false; }
    })
    .onClick((): void => { if (this.active()) { this.onTap(); } })
    .accessibilityGroup(true)
    .accessibilityText(this.stopping ? '停止' : '发送')
  }
}

@ComponentV2
export struct QhFloatingActionButton {
  @Param label: string = '新建任务';
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param page: string = '';

  private scope(): string { return this.page || this.appearancePage; }
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      QhIcon({ name: 'add', color: qhRoleColors(this.dark, this.scope(), 'fab').onPrimary, iconSize: QhControl.iconLg })
    }
    .width(56)
    .height(56)
    .borderRadius(qhRole(this.scope(), 'fab').radius)
    .backgroundColor(this.pressed ? qhRoleColors(this.dark, this.scope(), 'fab').primaryPressed : qhRoleColors(this.dark, this.scope(), 'fab').primary)
    .shadow({ radius: 10, color: qhRoleColors(this.dark, this.scope(), 'fab').shadowMedium, offsetX: 0, offsetY: 4 })
    .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
    .scale({ x: this.pressed ? 0.94 : 1, y: this.pressed ? 0.94 : 1 })
    .animation({ duration: QhMotion.pressMs })
    .onTouch((event: TouchEvent) => {
      if (!this.isEnabled) {
        return;
      }
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
    .accessibilityText(this.label)
  }
}

@ComponentV2
export struct QhChip {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param label: string = '';
  @Param selected: boolean = false;
  @Param leadingColor: string = '';
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Param outlined: boolean = false;
  @Param segment: boolean = false;
  @Param wide: boolean = false;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  private chipBackground(colors: QhColors): string {
    if (this.selected) {
      return colors.primarySoft;
    }
    if (this.segment) {
      return colors.transparent;
    }
    if (this.wide) {
      return colors.controlSurface;
    }
    if (this.outlined) {
      return this.pressed ? colors.line : colors.canvas;
    }
    return colors.canvas;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row({ space: this.outlined || this.segment ? QhSpacing.xxs : 0 }) {
        if (this.leadingColor.length > 0) {
          Row()
            .width(QhSpacing.lg)
            .height(QhSpacing.lg)
            .borderRadius(QhSpacing.lg / 2)
            .backgroundColor(this.leadingColor)
        }
        if (this.segment && this.selected) {
          QhIcon({ name: 'check', color: qhAccentContent(qhRoleColors(this.dark, this.appearancePage, 'chip'), this.dark), iconSize: QhControl.iconSm })
        }
        Text(this.label)
          .layoutWeight(this.outlined || this.segment || this.wide ? 1 : 0)
          .fontSize(QhType.labelLargeSize)
          .fontWeight(QhWeights.medium)
          .fontColor(this.selected ? qhAccentContent(qhRoleColors(this.dark, this.appearancePage, 'chip'), this.dark)
            : (this.outlined || this.wide ? qhRoleColors(this.dark, this.appearancePage, 'chip').ink
              : qhRoleColors(this.dark, this.appearancePage, 'chip').mutedStrong))
          .textAlign(this.wide ? TextAlign.Start
            : (this.outlined || this.segment ? TextAlign.Center : TextAlign.Start))
          .maxLines(this.outlined || this.wide ? 2 : 1)
        if (this.outlined && !this.wide) {
          QhIcon({ name: 'check', color: qhAccentContent(qhRoleColors(this.dark, this.appearancePage, 'chip'), this.dark), iconSize: QhControl.iconSm })
            .visibility(this.selected ? Visibility.Visible : Visibility.Hidden)
        }
      }
      .width(this.outlined || this.segment || this.wide ? '100%' : undefined)
      .justifyContent(this.segment ? FlexAlign.Center : FlexAlign.Start)
      .constraintSize({ minHeight: this.segment ? QhControl.minTouch : 36 })
      .padding({
        left: qhRole(this.appearancePage, 'chip').gap,
        right: qhRole(this.appearancePage, 'chip').gap,
        top: QhSpacing.xxs,
        bottom: QhSpacing.xxs
      })
      .alignItems(VerticalAlign.Center)
      .borderRadius(qhRole(this.appearancePage, 'chip').radius)
      .backgroundColor(this.chipBackground(qhRoleColors(this.dark, this.appearancePage, 'chip')))
      .border({
        width: this.selected && this.outlined ? QhBorder.hairline : 0,
        color: qhAccentContent(qhRoleColors(this.dark, this.appearancePage, 'chip'), this.dark)
      })
    }
    .width(this.outlined || this.segment || this.wide ? '100%' : undefined)
    .constraintSize({ minHeight: QhControl.minTouch })
    .borderRadius(qhRole(this.appearancePage, 'chip').radius)
    .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
    .scale({ x: this.pressed ? 0.96 : 1, y: this.pressed ? 0.96 : 1 })
    .animation({ duration: this.selected ? QhMotion.pressMs : 0 })
    .onTouch((event: TouchEvent) => {
      if (!this.isEnabled) {
        return;
      }
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
    .focusable(this.isEnabled)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(this.label)
    .accessibilitySelected(this.selected)
  }
}

@ComponentV2
export struct QhFilterChip {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param label: string = '';
  @Param selected: boolean = false;
  @Param dark: boolean = false;
  @Param leadingIcon: string = '';
  @Param isEnabled: boolean = true;
  @Param compact: boolean = false;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  build() {
    Row({ space: 6 }) {
      if (this.leadingIcon.length > 0) {
        QhIcon({
          name: this.leadingIcon,
          color: this.selected
            ? qhAccentContent(qhRoleColors(this.dark, this.appearancePage, 'chip'), this.dark)
            : qhRoleColors(this.dark, this.appearancePage, 'chip').mutedStrong,
          iconSize: QhControl.iconSm
        })
      }
      Text(this.label)
        .fontSize(QhType.labelLargeSize)
        .fontWeight(QhWeights.medium)
        .fontColor(this.selected
          ? qhAccentContent(qhRoleColors(this.dark, this.appearancePage, 'chip'), this.dark)
          : qhRoleColors(this.dark, this.appearancePage, 'chip').mutedStrong)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({ left: qhRole(this.appearancePage, 'chip').gap, right: qhRole(this.appearancePage, 'chip').gap })
    .alignItems(VerticalAlign.Center)
    .borderRadius(qhRole(this.appearancePage, 'chip').radius)
    .backgroundColor(this.selected
      ? qhRoleColors(this.dark, this.appearancePage, 'chip').primarySoft
      : qhRoleColors(this.dark, this.appearancePage, 'chip').canvas)
    .focusBox({ strokeWidth: LengthMetrics.vp(QhBorder.focus), strokeColor: ColorMetrics.resourceColor(qhRoleColors(this.dark, this.appearancePage, 'chip').primary) })
    .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
    .scale({
      x: this.pressed ? 0.96 : 1,
      y: this.pressed ? 0.96 : 1
    })
    .animation({ duration: this.selected ? QhMotion.pressMs : 0 })
    .onTouch((event: TouchEvent) => {
      if (!this.isEnabled) {
        return;
      }
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
    .focusable(this.isEnabled)
    .accessibilityText(this.label)
    .accessibilitySelected(this.selected)
  }
}

@ComponentV2
export struct QhTaskCheckbox {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param checked: boolean = false;
  @Param indeterminate: boolean = false;
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Param busy: boolean = false;
  @Param animateCompletion: boolean = false;
  @Param primary: boolean = false;
  @Param accessibilityLabel: string = '';
  @Event onCheckedChange: (checked: boolean) => void = (checked: boolean) => {};
  @Local pressed: boolean = false;
  @Local visualChecked: boolean = false;
  @Local checkScale: number = 0.72;
  @Local checkOpacity: number = 0;

  aboutToAppear(): void {
    this.visualChecked = this.checked;
    this.checkScale = this.checked ? 1 : 0.72;
    this.checkOpacity = this.checked ? 1 : 0;
  }

  // Animate from a private visual state, not directly from `checked`: a list reload or
  // undo can flip `checked` without the user tapping, and completion motion must only
  // play for the row the user actually completed (`animateCompletion`).
  @Monitor('checked')
  onCheckedVisualChanged(): void {
    if (this.checked === this.visualChecked) {
      return;
    }
    if (!this.animateCompletion) {
      this.visualChecked = this.checked;
      this.checkScale = this.checked ? 1 : 0.72;
      this.checkOpacity = this.checked ? 1 : 0;
      return;
    }
    this.getUIContext().animateTo({
      duration: accessibility.isAnimationReduceEnabledSync() ? 0 : QhMotion.standardMs,
      curve: Curve.EaseOut
    }, () => {
      this.visualChecked = this.checked;
      this.checkScale = this.checked ? 1 : 0.72;
      this.checkOpacity = this.checked ? 1 : 0;
    });
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(QhControl.taskCheckInner)
        .height(QhControl.taskCheckInner)
        .borderRadius(qhRole(this.appearancePage, 'check').radius)
        .backgroundColor(this.visualChecked || this.indeterminate
          ? (this.primary || qhRole(this.appearancePage, 'check').accent.length > 0 ? qhRoleColors(this.dark, this.appearancePage, 'check').primary : qhRoleColors(this.dark, this.appearancePage, 'check').green)
          : qhRoleColors(this.dark, this.appearancePage, 'check').transparent)
        .border({
          width: this.visualChecked || this.indeterminate ? 0 : QhBorder.focus,
          color: this.primary || qhRole(this.appearancePage, 'check').accent.length > 0 ? qhRoleColors(this.dark, this.appearancePage, 'check').primary : qhRoleColors(this.dark, this.appearancePage, 'check').mutedStrong
        })
      if (this.indeterminate) {
        Row()
          .width(9)
          .height(2)
          .borderRadius(1)
          .backgroundColor(qhRoleColors(this.dark, this.appearancePage, 'check').onPrimary)
      } else {
        QhIcon({ name: 'check', color: qhRoleColors(this.dark, this.appearancePage, 'check').onPrimary, iconSize: 16 })
          .scale({ x: this.checkScale, y: this.checkScale })
          .opacity(this.checkOpacity)
      }
    }
    .width(QhControl.minTouch)
    .height(QhControl.minTouch)
    .borderRadius(QhControl.minTouch / 2)
    .scale({ x: this.pressed ? QhMotion.iconPressedScale : 1, y: this.pressed ? QhMotion.iconPressedScale : 1 })
    .animation({ duration: QhMotion.pressMs })
    .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
    .onTouch((event: TouchEvent) => {
      if (!this.isEnabled) {
        return;
      }
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      if (this.isEnabled && !this.busy) {
        this.onCheckedChange(!this.checked);
      }
    })
    .accessibilityText(this.accessibilityLabel.length > 0
      ? this.accessibilityLabel
      : (this.checked ? '标记为未完成' : '标记为已完成'))
  }
}

@ComponentV2
export struct QhCheckbox {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param checked: boolean = false;
  @Param indeterminate: boolean = false;
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Param accessibilityLabel: string = '';
  @Event onCheckedChange: (checked: boolean) => void = (checked: boolean) => {};

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(20)
        .height(20)
        .borderRadius(qhRole(this.appearancePage, 'check').radius)
        .backgroundColor(this.checked || this.indeterminate
          ? qhRoleColors(this.dark, this.appearancePage, 'check').primary
          : qhRoleColors(this.dark, this.appearancePage, 'check').transparent)
        .border({
          width: this.checked || this.indeterminate ? 0 : QhBorder.focus,
          color: qhRoleColors(this.dark, this.appearancePage, 'check').mutedStrong
        })
      if (this.checked) {
        QhIcon({ name: 'check', color: qhRoleColors(this.dark, this.appearancePage, 'check').onPrimary, iconSize: 15 })
      } else if (this.indeterminate) {
        Row()
          .width(9)
          .height(2)
          .borderRadius(1)
          .backgroundColor(qhRoleColors(this.dark, this.appearancePage, 'check').onPrimary)
      }
    }
    .width(QhControl.minTouch)
    .height(QhControl.minTouch)
    .borderRadius(QhRadius.sm)
    .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
    .onClick(() => {
      if (this.isEnabled) {
        this.onCheckedChange(!this.checked);
      }
    })
    .accessibilityText(this.accessibilityLabel.length > 0
      ? this.accessibilityLabel : (this.checked ? '取消选择' : '选择'))
  }
}

@ComponentV2
export struct QhSwitch {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param checked: boolean = false;
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Event onCheckedChange: (checked: boolean) => void = (checked: boolean) => {};

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(QhControl.minTouch)
        .height(28)
        .borderRadius(qhRole(this.appearancePage, 'toggle').radius)
        .backgroundColor(this.checked ? qhSwitchTrack(qhRoleColors(this.dark, this.appearancePage, 'toggle').primary) : qhRoleColors(this.dark, this.appearancePage, 'toggle').line)
      Row()
        .width(22)
        .height(22)
        .borderRadius(11)
        .backgroundColor(this.checked ? Color.White : qhRoleColors(this.dark, this.appearancePage, 'toggle').mutedStrong)
        .offset({ x: this.checked ? 10 : -10 })
        .shadow({ radius: 2, color: qhRoleColors(this.dark, this.appearancePage, 'toggle').shadowSoft, offsetX: 0, offsetY: 1 })
        .animation({ duration: QhMotion.quickMs })
    }
    .width(QhControl.minTouch)
    .height(QhControl.minTouch)
    .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
    .animation({ duration: QhMotion.quickMs })
    .onClick(() => {
      if (this.isEnabled) {
        this.onCheckedChange(!this.checked);
      }
    })
    .accessibilityText(this.checked ? '已开启' : '已关闭')
  }
}

@ComponentV2
export struct QhRadioButton {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param selected: boolean = false;
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Event onTap: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(20)
        .height(20)
        .borderRadius(qhRole(this.appearancePage, 'radio').radius)
        .border({
          width: QhBorder.selected,
          color: this.selected ? qhRoleColors(this.dark, this.appearancePage, 'radio').primary : qhRoleColors(this.dark, this.appearancePage, 'radio').mutedStrong
        })
      if (this.selected) {
        Row()
          .width(10)
          .height(10)
          .borderRadius(5)
          .backgroundColor(qhRoleColors(this.dark, this.appearancePage, 'radio').primary)
      }
    }
    .width(QhControl.minTouch)
    .height(QhControl.minTouch)
    .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
    .accessibilityText(this.selected ? '已选中' : '未选中')
  }
}

@ComponentV2
export struct QhTextField {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param focusId: string = '';
  @Param value: string = '';
  @Param label: string = '';
  @Param placeholder: string = '';
  @Param helper: string = '';
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Param multiline: boolean = false;
  @Param labelInside: boolean = false;
  @Param isError: boolean = false;
  @Param inputType: InputType = InputType.Normal;
  @Param maxLength: number = 100000;
  @Param autoGrow: boolean = false;
  @Param submitOnEnter: boolean = false;
  @Param filled: boolean = false;
  @Param stopBackPress: boolean = true;
  @Event onValueChange: (value: string) => void = (value: string) => {};
  @Event onSubmit: () => void = () => {};
  @Event onFocusEntered: () => void = () => {};
  @Event onFocusExited: () => void = () => {};
  @Local focused: boolean = false;

  private labelFloats(): boolean {
    return this.labelInside && this.label.length > 0 &&
      (this.focused || this.value.length > 0);
  }

  private inlinePlaceholder(): string {
    return this.labelInside && this.label.length > 0 && !this.labelFloats()
      ? this.label
      : this.placeholder;
  }

  private computeBorderColor(): string {
    if (this.isError) {
      return qhRoleColors(this.dark, this.appearancePage, 'input').highRed;
    }
    if (this.focused) {
      return qhRoleColors(this.dark, this.appearancePage, 'input').primary;
    }
    return qhRoleColors(this.dark, this.appearancePage, 'input').line;
  }

  private fieldBackground(): string {
    return this.filled
      ? qhRoleColors(this.dark, this.appearancePage, 'input').controlSurface
      : qhRoleColors(this.dark, this.appearancePage, 'input').canvas;
  }

  build() {
    Column({ space: QhSpacing.xs }) {
      if (this.label.length > 0 && !this.labelInside) {
        Text(this.label)
          .width('100%')
          .fontSize(QhType.labelLargeSize)
          .fontWeight(QhWeights.medium)
          .fontColor(this.isError ? qhRoleColors(this.dark, this.appearancePage, 'input').highRed : qhRoleColors(this.dark, this.appearancePage, 'input').mutedStrong)
      }
      Column() {
        if (this.labelFloats()) {
          Text(this.label)
            .width('100%')
            .fontSize(QhType.labelMediumSize)
            .fontWeight(QhWeights.medium)
            .fontColor(this.isError ? qhRoleColors(this.dark, this.appearancePage, 'input').highRed
              : qhRoleColors(this.dark, this.appearancePage, 'input').mutedStrong)
        }
        if (this.multiline && this.autoGrow) {
          TextArea({ text: this.value, placeholder: this.inlinePlaceholder() })
            .id(this.focusId)
            .width('100%')
            .constraintSize({ minHeight: 56 })
            .maxLines(5, { overflowMode: MaxLinesMode.SCROLL })
            .textOverflow(TextOverflow.Clip)
            .fontSize(QhType.bodyLargeSize)
            .fontColor(qhRoleColors(this.dark, this.appearancePage, 'input').ink)
            .placeholderColor(this.isError
              ? qhRoleColors(this.dark, this.appearancePage, 'input').highRed
              : qhRoleColors(this.dark, this.appearancePage, 'input').mutedStrong)
            .caretColor(qhRoleColors(this.dark, this.appearancePage, 'input').primary)
            .selectedBackgroundColor(qhRoleColors(this.dark, this.appearancePage, 'input').primary)
            .backgroundColor(qhRoleColors(this.dark, this.appearancePage, 'input').transparent)
            .border({ width: 0 })
            .padding({ top: QhSpacing.md, bottom: QhSpacing.md })
            .enabled(this.isEnabled)
            .stopBackPress(this.stopBackPress)
            .enterKeyType(this.submitOnEnter ? EnterKeyType.Send : EnterKeyType.NEW_LINE)
            .onSubmit((_enterKey: EnterKeyType) => {
              if (this.submitOnEnter) {
                this.onSubmit();
              }
            })
            .onFocus(() => {
              this.focused = true;
              this.onFocusEntered();
            })
            .onBlur(() => {
              this.focused = false;
              this.onFocusExited();
            })
            .onChange((value: string) => {
              this.onValueChange(value);
            })
        } else if (this.multiline) {
          TextArea({ text: this.value, placeholder: this.inlinePlaceholder() })
            .id(this.focusId)
            .width('100%')
            .height(this.labelInside ? (this.labelFloats() ? 78 : 96) : 96)
            .fontSize(QhType.bodyLargeSize)
            .fontColor(qhRoleColors(this.dark, this.appearancePage, 'input').ink)
            .placeholderColor(this.isError
              ? qhRoleColors(this.dark, this.appearancePage, 'input').highRed
              : qhRoleColors(this.dark, this.appearancePage, 'input').mutedStrong)
            .caretColor(qhRoleColors(this.dark, this.appearancePage, 'input').primary)
            .selectedBackgroundColor(qhRoleColors(this.dark, this.appearancePage, 'input').primary)
            .backgroundColor(qhRoleColors(this.dark, this.appearancePage, 'input').transparent)
            .border({ width: 0 })
            .padding(0)
            .enabled(this.isEnabled)
            .stopBackPress(this.stopBackPress)
            .enterKeyType(this.submitOnEnter ? EnterKeyType.Send : EnterKeyType.NEW_LINE)
            .onSubmit((_enterKey: EnterKeyType) => {
              if (this.submitOnEnter) {
                this.onSubmit();
              }
            })
            .onFocus(() => {
              this.focused = true;
              this.onFocusEntered();
            })
            .onBlur(() => {
              this.focused = false;
              this.onFocusExited();
            })
            .onChange((value: string) => {
              this.onValueChange(value);
            })
        } else {
          TextInput({ text: this.value, placeholder: this.inlinePlaceholder() })
            .id(this.focusId)
            .width('100%')
            .height(this.labelInside ? (this.labelFloats() ? 34 : 52) : 52)
            .type(this.inputType)
            .maxLength(this.maxLength)
            .enableAutoFill(false)
            .fontSize(QhType.bodyLargeSize)
            .fontColor(qhRoleColors(this.dark, this.appearancePage, 'input').ink)
            .placeholderColor(this.isError
              ? qhRoleColors(this.dark, this.appearancePage, 'input').highRed
              : qhRoleColors(this.dark, this.appearancePage, 'input').mutedStrong)
            .caretColor(qhRoleColors(this.dark, this.appearancePage, 'input').primary)
            .selectedBackgroundColor(qhRoleColors(this.dark, this.appearancePage, 'input').primary)
            .showPasswordIcon(this.inputType === InputType.Password)
            .backgroundColor(qhRoleColors(this.dark, this.appearancePage, 'input').transparent)
            .border({ width: 0 })
            .padding(0)
            .enabled(this.isEnabled)
            .stopBackPress(this.stopBackPress)
            .enterKeyType(this.submitOnEnter ? EnterKeyType.Send : EnterKeyType.Done)
            .onSubmit((_enterKey: EnterKeyType) => {
              if (this.submitOnEnter) {
                this.onSubmit();
              }
            })
            .onFocus(() => {
              this.focused = true;
              this.onFocusEntered();
            })
            .onBlur(() => {
              this.focused = false;
              this.onFocusExited();
            })
            .onChange((value: string) => {
              this.onValueChange(value);
            })
        }
      }
      .width('100%')
      .constraintSize({ minHeight: this.labelInside ? 56 : 0 })
      .padding({
        left: qhRole(this.appearancePage, 'input').gap,
        right: qhRole(this.appearancePage, 'input').gap,
        top: this.labelInside ? (this.labelFloats() ? 4 : 2)
          : (this.multiline && !this.autoGrow ? QhSpacing.sm : 0),
        bottom: this.labelInside ? (this.multiline && !this.autoGrow ? QhSpacing.xs : 2)
          : (this.multiline && !this.autoGrow ? QhSpacing.sm : 0)
      })
      .backgroundColor(this.fieldBackground())
      .border({
        width: this.focused || this.isError ? QhBorder.focus
          : (this.filled ? 0 : (qhAppearance(this.appearancePage).layout('divider') === 'inset' ? QhBorder.hairline : 0)),
        color: this.computeBorderColor()
      })
      .borderRadius(qhRole(this.appearancePage, 'input').radius)
      .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
      if (this.isError && this.helper.length > 0) {
        Text(this.helper)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhRoleColors(this.dark, this.appearancePage, 'input').highRed)
      } else if (this.helper.length > 0) {
        Text(this.helper)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhRoleColors(this.dark, this.appearancePage, 'input').muted)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

@ComponentV2
export struct QhDivider {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param dark: boolean = false;
  @Param inset: number = 0;

  build() {
    Row()
      .width('100%')
      .height(1)
      .borderRadius(qhRole(this.appearancePage, 'line').radius)
      .backgroundColor(qhRole(this.appearancePage, 'line').accent === '' ? qhRoleColors(this.dark, this.appearancePage, 'line').line : qhRoleColors(this.dark, this.appearancePage, 'line').primary)
      .margin({ left: this.inset })
  }
}

@ComponentV2
export struct QhProgress {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param value: number = 0;
  @Param dark: boolean = false;
  @Param circular: boolean = false;

  build() {
    if (this.circular) {
      Stack({ alignContent: Alignment.Center }) {
        Progress({ value: this.value, total: 100, type: ProgressType.Ring })
          .width(42)
          .height(42)
          .color(qhRoleColors(this.dark, this.appearancePage, 'progress').primary)
          .backgroundColor(qhRoleColors(this.dark, this.appearancePage, 'progress').primarySoft)
          .style({ strokeWidth: 4, enableSmoothEffect: true })
        Text(`${Math.round(this.value)}`)
          .fontSize(QhType.labelMediumSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhRoleColors(this.dark, this.appearancePage, 'progress').ink)
      }
    } else {
      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(6)
          .borderRadius(qhRole(this.appearancePage, 'progress').radius)
          .backgroundColor(qhRoleColors(this.dark, this.appearancePage, 'progress').line)
        Row()
          .width(`${Math.max(0, Math.min(100, this.value))}%`)
          .height(6)
          .borderRadius(qhRole(this.appearancePage, 'progress').radius)
          .backgroundColor(qhRoleColors(this.dark, this.appearancePage, 'progress').primary)
      }
      .width('100%')
      .height(6)
    }
  }
}

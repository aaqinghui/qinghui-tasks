import { QhBorder, QhColors, QhControl, QhMotion, QhOpacity, QhRadius, QhSpacing, QhType, QhWeights,
  qhAccentContent, qhColors } from '../theme/QinghuiTheme';
import { QhIcon } from './QhIcon';

@ComponentV2
export struct QhButton {
  @Param label: string = '';
  @Param tone: string = 'primary';
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Param loading: boolean = false;
  @Param stretch: boolean = false;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  private computeForeground(colors: QhColors): string {
    if (this.tone === 'secondary') {
      return colors.ink;
    }
    if (this.tone === 'dangerOutline') {
      return colors.highRed;
    }
    return colors.onPrimary;
  }

  private computeBackground(colors: QhColors): string {
    if (this.tone === 'secondary') {
      return this.pressed ? colors.line : colors.canvas;
    }
    if (this.tone === 'danger') {
      return colors.highRed;
    }
    if (this.tone === 'dangerOutline') {
      return colors.redSoft;
    }
    return this.pressed ? colors.primaryPressed : colors.primary;
  }

  build() {
    Row({ space: QhSpacing.xs }) {
      if (this.loading) {
        Row({ space: 3 }) {
          Row().width(4).height(4).borderRadius(2)
            .backgroundColor(this.computeForeground(qhColors(this.dark)))
          Row().width(4).height(4).borderRadius(2)
            .backgroundColor(this.computeForeground(qhColors(this.dark)))
          Row().width(4).height(4).borderRadius(2)
            .backgroundColor(this.computeForeground(qhColors(this.dark)))
        }
      }
      Text(this.label)
        .fontSize(QhType.labelLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(this.computeForeground(qhColors(this.dark)))
        .maxLines(1)
    }
    .height(QhControl.minTouch)
    .width(this.stretch ? '100%' : undefined)
    .padding({ left: QhSpacing.lg, right: QhSpacing.lg })
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.computeBackground(qhColors(this.dark)))
    .border({
      width: this.tone === 'dangerOutline' || this.tone === 'secondary' ? QhBorder.hairline : 0,
      color: this.tone === 'dangerOutline' ? qhColors(this.dark).highRed : qhColors(this.dark).interactiveOutline
    })
    .borderRadius(QhRadius.button)
    .opacity(this.isEnabled && !this.loading ? 1 : QhOpacity.disabled)
    .scale({ x: this.pressed ? QhMotion.pressedScale : 1, y: this.pressed ? QhMotion.pressedScale : 1 })
    .animation({ duration: QhMotion.pressMs })
    .onTouch((event: TouchEvent) => {
      if (!this.isEnabled || this.loading) {
        return;
      }
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      if (this.isEnabled && !this.loading) {
        this.onTap();
      }
    })
    .accessibilityText(this.label)
  }
}

@ComponentV2
export struct QhTextButton {
  @Param label: string = '';
  @Param tone: string = 'default';
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  build() {
    Row() {
      Text(this.label)
        .fontSize(QhType.labelLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(this.tone === 'danger' ? qhColors(this.dark).highRed :
          qhAccentContent(qhColors(this.dark), this.dark))
    }
    .height(QhControl.minTouch)
    .padding({ left: QhSpacing.sm, right: QhSpacing.sm })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .borderRadius(QhRadius.button)
    .backgroundColor(this.pressed ? qhColors(this.dark).primarySoft : qhColors(this.dark).transparent)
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
    .accessibilityText(this.label)
  }
}

@ComponentV2
export struct QhIconButton {
  @Param icon: string = 'plus';
  @Param label: string = '';
  @Param focusId: string = '';
  @Param dark: boolean = false;
  @Param palette: string | undefined = undefined;
  @Param active: boolean = false;
  @Param isEnabled: boolean = true;
  @Param iconColor: string = '';
  @Param buttonSize: number = QhControl.minTouch;
  @Param iconSize: number = QhControl.iconMd;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      QhIcon({
        name: this.icon,
        color: this.iconColor.length > 0
          ? this.iconColor
          : qhColors(this.dark, this.palette).mutedStrong,
        iconSize: this.iconSize
      })
    }
    .id(this.focusId)
    .width(this.buttonSize)
    .height(this.buttonSize)
    .borderRadius(this.buttonSize)
    .backgroundColor(this.pressed || this.active
      ? qhColors(this.dark, this.palette).primarySoft : qhColors(this.dark, this.palette).transparent)
    .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
    .scale({
      x: this.pressed ? QhMotion.iconPressedScale : 1,
      y: this.pressed ? QhMotion.iconPressedScale : 1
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
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
    .focusable(this.isEnabled)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(this.label.length > 0 ? this.label : this.icon)
  }
}

@ComponentV2
export struct QhFloatingActionButton {
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      QhIcon({ name: 'add', color: qhColors(this.dark).onPrimary, iconSize: QhControl.iconLg })
    }
    .width(56)
    .height(56)
    .borderRadius(28)
    .backgroundColor(this.pressed ? qhColors(this.dark).primaryPressed : qhColors(this.dark).primary)
    .shadow({ radius: 10, color: qhColors(this.dark).shadowMedium, offsetX: 0, offsetY: 4 })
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
    .accessibilityText('新建任务')
  }
}

@ComponentV2
export struct QhChip {
  @Param label: string = '';
  @Param selected: boolean = false;
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Param outlined: boolean = false;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  private chipBackground(colors: QhColors): string {
    if (this.selected) {
      return colors.primarySoft;
    }
    if (this.outlined) {
      return this.pressed ? colors.line : colors.surface;
    }
    return colors.canvas;
  }

  build() {
    Row({ space: this.outlined ? QhSpacing.xxs : 0 }) {
      Text(this.label)
        .layoutWeight(this.outlined ? 1 : 0)
        .fontSize(QhType.labelLargeSize)
        .fontWeight(QhWeights.medium)
        .fontColor(this.selected ? qhAccentContent(qhColors(this.dark), this.dark)
          : (this.outlined ? qhColors(this.dark).ink : qhColors(this.dark).mutedStrong))
        .maxLines(this.outlined ? 2 : 1)
      if (this.outlined) {
        QhIcon({ name: 'check', color: qhAccentContent(qhColors(this.dark), this.dark), iconSize: QhControl.iconSm })
          .visibility(this.selected ? Visibility.Visible : Visibility.Hidden)
      }
    }
    .width(this.outlined ? '100%' : undefined)
    .height(this.outlined ? undefined : QhControl.minTouch)
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({
      left: this.outlined ? QhSpacing.sm : 14,
      right: this.outlined ? QhSpacing.sm : 14,
      top: this.outlined ? QhSpacing.xs : 0,
      bottom: this.outlined ? QhSpacing.xs : 0
    })
    .alignItems(VerticalAlign.Center)
    .borderRadius(QhRadius.chip)
    .backgroundColor(this.chipBackground(qhColors(this.dark)))
    .border({
      width: this.selected && !this.outlined ? 0 : QhBorder.hairline,
      color: this.outlined
        ? (this.selected ? qhAccentContent(qhColors(this.dark), this.dark) : qhColors(this.dark).interactiveOutline)
        : qhColors(this.dark).line
    })
    .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
    .scale({ x: this.pressed ? 0.96 : 1, y: this.pressed ? 0.96 : 1 })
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
    .focusable(this.isEnabled)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(this.label)
    .accessibilitySelected(this.selected)
  }
}

@ComponentV2
export struct QhFilterChip {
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
            ? qhAccentContent(qhColors(this.dark), this.dark)
            : qhColors(this.dark).mutedStrong,
          iconSize: QhControl.iconSm
        })
      }
      Text(this.label)
        .fontSize(QhType.labelLargeSize)
        .fontWeight(QhWeights.medium)
        .fontColor(this.selected
          ? qhAccentContent(qhColors(this.dark), this.dark)
          : qhColors(this.dark).mutedStrong)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .height(this.compact ? QhControl.compactChipHeight : QhControl.minTouch)
    .padding({ left: 14, right: 14 })
    .alignItems(VerticalAlign.Center)
    .borderRadius(QhRadius.chip)
    .backgroundColor(this.selected
      ? qhColors(this.dark).primarySoft
      : qhColors(this.dark).canvas)
    .border({
      width: this.selected ? 0 : QhBorder.hairline,
      color: qhColors(this.dark).line
    })
    .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
    .scale({
      x: this.pressed ? 0.96 : 1,
      y: this.pressed ? 0.96 : 1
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
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
    .accessibilityText(this.label)
    .accessibilitySelected(this.selected)
  }
}

@ComponentV2
export struct QhTaskCheckbox {
  @Param checked: boolean = false;
  @Param indeterminate: boolean = false;
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Param primary: boolean = false;
  @Param accessibilityLabel: string = '';
  @Event onCheckedChange: (checked: boolean) => void = (checked: boolean) => {};
  @Local pressed: boolean = false;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(QhControl.taskCheckInner)
        .height(QhControl.taskCheckInner)
        .borderRadius(QhControl.taskCheckInner / 2)
        .backgroundColor(this.checked || this.indeterminate
          ? (this.primary ? qhColors(this.dark).primary : qhColors(this.dark).green)
          : qhColors(this.dark).transparent)
        .border({
          width: this.checked || this.indeterminate ? 0 : QhBorder.focus,
          color: this.primary ? qhColors(this.dark).primary : qhColors(this.dark).muted
        })
      if (this.checked) {
        QhIcon({ name: 'check', color: qhColors(this.dark).onPrimary, iconSize: 16 })
      } else if (this.indeterminate) {
        Row()
          .width(9)
          .height(2)
          .borderRadius(1)
          .backgroundColor(qhColors(this.dark).onPrimary)
      }
    }
    .width(QhControl.taskCheckTouch)
    .height(QhControl.taskCheckTouch)
    .borderRadius(QhControl.taskCheckTouch / 2)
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
      if (this.isEnabled) {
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
  @Param checked: boolean = false;
  @Param indeterminate: boolean = false;
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Event onCheckedChange: (checked: boolean) => void = (checked: boolean) => {};

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(20)
        .height(20)
        .borderRadius(6)
        .backgroundColor(this.checked || this.indeterminate
          ? qhColors(this.dark).primary
          : qhColors(this.dark).transparent)
        .border({
          width: this.checked || this.indeterminate ? 0 : QhBorder.focus,
          color: qhColors(this.dark).line
        })
      if (this.checked) {
        QhIcon({ name: 'check', color: qhColors(this.dark).onPrimary, iconSize: 15 })
      } else if (this.indeterminate) {
        Row()
          .width(9)
          .height(2)
          .borderRadius(1)
          .backgroundColor(qhColors(this.dark).onPrimary)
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
    .accessibilityText(this.checked ? '取消选择' : '选择')
  }
}

@ComponentV2
export struct QhSwitch {
  @Param checked: boolean = false;
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Event onCheckedChange: (checked: boolean) => void = (checked: boolean) => {};

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(QhControl.minTouch)
        .height(28)
        .borderRadius(QhRadius.pill)
        .backgroundColor(this.checked ? qhColors(this.dark).primary : qhColors(this.dark).line)
      Row()
        .width(22)
        .height(22)
        .borderRadius(11)
        .backgroundColor(qhColors(this.dark).surface)
        .offset({ x: this.checked ? 10 : -10 })
        .shadow({ radius: 2, color: qhColors(this.dark).shadowSoft, offsetX: 0, offsetY: 1 })
        .animation({ duration: QhMotion.quickMs })
    }
    .width(QhControl.minTouch)
    .height(28)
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
  @Param selected: boolean = false;
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Event onTap: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(20)
        .height(20)
        .borderRadius(10)
        .border({
          width: QhBorder.selected,
          color: this.selected ? qhColors(this.dark).primary : qhColors(this.dark).line
        })
      if (this.selected) {
        Row()
          .width(10)
          .height(10)
          .borderRadius(5)
          .backgroundColor(qhColors(this.dark).primary)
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
  @Param focusId: string = '';
  @Param value: string = '';
  @Param label: string = '';
  @Param placeholder: string = '';
  @Param helper: string = '';
  @Param dark: boolean = false;
  @Param isEnabled: boolean = true;
  @Param multiline: boolean = false;
  @Param isError: boolean = false;
  @Param inputType: InputType = InputType.Normal;
  @Param maxLength: number = 100000;
  @Event onValueChange: (value: string) => void = (value: string) => {};
  @Local focused: boolean = false;

  private computeBorderColor(): string {
    if (this.isError) {
      return qhColors(this.dark).highRed;
    }
    if (this.focused) {
      return qhColors(this.dark).primary;
    }
    return qhColors(this.dark).line;
  }

  build() {
    Column({ space: QhSpacing.xs }) {
      if (this.label.length > 0) {
        Text(this.label)
          .width('100%')
          .fontSize(QhType.labelLargeSize)
          .fontWeight(QhWeights.medium)
          .fontColor(this.isError ? qhColors(this.dark).highRed : qhColors(this.dark).mutedStrong)
      }
      Column() {
        if (this.multiline) {
          TextArea({ text: this.value, placeholder: this.placeholder })
            .id(this.focusId)
            .width('100%')
            .height(96)
            .fontSize(QhType.bodyLargeSize)
            .fontColor(qhColors(this.dark).ink)
            .placeholderColor(qhColors(this.dark).mutedStrong)
            .caretColor(qhColors(this.dark).primary)
            .selectedBackgroundColor(qhColors(this.dark).primary)
            .backgroundColor(qhColors(this.dark).transparent)
            .border({ width: 0 })
            .padding(0)
            .enabled(this.isEnabled)
            .onFocus(() => {
              this.focused = true;
            })
            .onBlur(() => {
              this.focused = false;
            })
            .onChange((value: string) => {
              this.onValueChange(value);
            })
        } else {
          TextInput({ text: this.value, placeholder: this.placeholder })
            .id(this.focusId)
            .width('100%')
            .height(52)
            .type(this.inputType)
            .maxLength(this.maxLength)
            .enableAutoFill(false)
            .fontSize(QhType.bodyLargeSize)
            .fontColor(qhColors(this.dark).ink)
            .placeholderColor(qhColors(this.dark).mutedStrong)
            .caretColor(qhColors(this.dark).primary)
            .selectedBackgroundColor(qhColors(this.dark).primary)
            .showPasswordIcon(this.inputType === InputType.Password)
            .backgroundColor(qhColors(this.dark).transparent)
            .border({ width: 0 })
            .padding(0)
            .enabled(this.isEnabled)
            .onFocus(() => {
              this.focused = true;
            })
            .onBlur(() => {
              this.focused = false;
            })
            .onChange((value: string) => {
              this.onValueChange(value);
            })
        }
      }
      .width('100%')
      .padding({
        left: QhRadius.input,
        right: QhRadius.input,
        top: this.multiline ? QhSpacing.sm : 0,
        bottom: this.multiline ? QhSpacing.sm : 0
      })
      .backgroundColor(qhColors(this.dark).canvas)
      .border({
        width: this.focused || this.isError ? QhBorder.focus : QhBorder.hairline,
        color: this.computeBorderColor()
      })
      .borderRadius(QhRadius.input)
      .opacity(this.isEnabled ? 1 : QhOpacity.disabled)
      if (this.isError && this.helper.length > 0) {
        Text(this.helper)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).highRed)
      } else if (this.helper.length > 0) {
        Text(this.helper)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

@ComponentV2
export struct QhDivider {
  @Param dark: boolean = false;
  @Param inset: number = 0;

  build() {
    Row()
      .width('100%')
      .height(1)
      .backgroundColor(qhColors(this.dark).line)
      .margin({ left: this.inset })
  }
}

@ComponentV2
export struct QhProgress {
  @Param value: number = 0;
  @Param dark: boolean = false;
  @Param circular: boolean = false;

  build() {
    if (this.circular) {
      Stack({ alignContent: Alignment.Center }) {
        Progress({ value: this.value, total: 100, type: ProgressType.Ring })
          .width(42)
          .height(42)
          .color(qhColors(this.dark).primary)
          .backgroundColor(qhColors(this.dark).primarySoft)
          .style({ strokeWidth: 4, enableSmoothEffect: true })
        Text(`${Math.round(this.value)}`)
          .fontSize(QhType.labelMediumSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
      }
    } else {
      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(6)
          .borderRadius(3)
          .backgroundColor(qhColors(this.dark).line)
        Row()
          .width(`${Math.max(0, Math.min(100, this.value))}%`)
          .height(6)
          .borderRadius(3)
          .backgroundColor(qhColors(this.dark).primary)
      }
      .width('100%')
      .height(6)
    }
  }
}

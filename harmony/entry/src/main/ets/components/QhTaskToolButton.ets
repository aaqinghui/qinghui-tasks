import { QhControl, QhMotion, QhSpacing, QhType, QhWeights } from '../theme/QinghuiTheme';
import { qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhIcon } from './QhIcon';

@ComponentV2
export struct QhTaskToolButton {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param icon: string = '';
  @Param value: string = '';
  @Param selected: boolean = false;
  @Param dark: boolean = false;
  @Param maxWidth: number | undefined = undefined;
  @Param label: string = '';
  @Param focusId: string = '';
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;
  private readonly iconSize: number = 22;
  private readonly iconGap: number = 5;

  private tone(): string {
    const colors = qhRoleColors(this.dark, this.appearancePage, 'icon');
    return this.selected ? colors.primary : colors.mutedStrong;
  }

  private labelChrome(): number {
    return this.iconSize + this.iconGap + QhSpacing.xs + this.trailingInset();
  }

  private trailingInset(): number {
    return this.maxWidth === undefined ? QhSpacing.xs : 0;
  }

  @Computed
  get labelWidth(): Length {
    if (this.maxWidth === undefined) { return 'auto'; }
    const context = this.getUIContext();
    const measured = context.getMeasureUtils().measureText({
      textContent: this.value, fontSize: QhType.labelLargeSize, fontWeight: QhWeights.medium
    });
    return Math.min(Math.ceil(context.px2vp(measured)), Math.max(0, this.maxWidth - this.labelChrome()));
  }

  private buttonWidth(): Length {
    if (this.value.length === 0) { return QhControl.minTouch; }
    return typeof this.labelWidth === 'number' ? Math.max(QhControl.minTouch, this.labelWidth + this.labelChrome()) : 'auto';
  }

  build() {
    Row({ space: this.iconGap }) {
      QhIcon({ name: this.icon, color: this.tone(), iconSize: this.iconSize })
      if (this.value.length > 0) {
        Text(this.value)
          .width(this.labelWidth)
          .fontSize(QhType.labelLargeSize)
          .lineHeight(QhType.labelLargeLine)
          .fontWeight(QhWeights.medium)
          .fontColor(this.tone())
          .maxLines(1)
          .wordBreak(WordBreak.BREAK_ALL)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width(this.buttonWidth())
    .constraintSize({ minWidth: QhControl.minTouch, maxWidth: this.maxWidth, minHeight: QhControl.minTouch })
    .padding({ left: QhSpacing.xs, right: this.trailingInset() })
    .alignItems(VerticalAlign.Center)
    .borderRadius(qhRole(this.appearancePage, 'icon').radius)
    .clip(true)
    .scale({ x: this.pressed ? QhMotion.iconPressedScale : 1, y: this.pressed ? QhMotion.iconPressedScale : 1 })
    .animation({ duration: QhMotion.pressMs })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) { this.pressed = true; }
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.pressed = false; }
    })
    .id(this.focusId)
    .focusable(true)
    .onClick(this.onTap)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(this.label)
  }
}

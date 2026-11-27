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

  private tone(): string {
    const colors = qhRoleColors(this.dark, this.appearancePage, 'icon');
    return this.selected ? colors.primary : colors.mutedStrong;
  }

  build() {
    Row({ space: 5 }) {
      QhIcon({ name: this.icon, color: this.tone(), iconSize: 22 })
      if (this.value.length > 0) {
        Text(this.value)
          .minFontSize(10)
          .maxFontSize(QhType.labelLargeSize)
          .lineHeight(QhType.labelLargeLine)
          .fontWeight(QhWeights.medium)
          .fontColor(this.tone())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .constraintSize({ minWidth: QhControl.minTouch, maxWidth: this.maxWidth, minHeight: QhControl.minTouch })
    .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
    .alignItems(VerticalAlign.Center)
    .borderRadius(qhRole(this.appearancePage, 'icon').radius)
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

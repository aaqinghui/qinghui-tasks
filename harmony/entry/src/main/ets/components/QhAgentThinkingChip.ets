import { QhMotion, QhRadius, qhColors } from '../theme/QinghuiTheme';
import { QhIcon } from './QhIcon';

/**
 * Compact thinking-level control under the composer input.
 *
 * The label keeps a fixed physical size so the auxiliary row stays short at 200% font scale;
 * the input text itself still follows the system font size.
 */
@ComponentV2
export struct QhAgentThinkingChip {
  @Param label: string = '';
  @Param dark: boolean = false;
  @Event onTap: () => void = () => {};
  @Local pressed: boolean = false;

  build() {
    Row() {
      Row({ space: 2 }) {
        Text(this.label)
          .fontSize('14vp')
          .lineHeight('18vp')
          .fontColor(qhColors(this.dark).mutedStrong)
          .maxLines(1)
        QhIcon({ name: 'chevron_down', color: qhColors(this.dark).muted, iconSize: 14 })
      }
      .height(30)
      .padding({ left: 10, right: 10 })
      .backgroundColor(qhColors(this.dark).controlSurface)
      .borderRadius(QhRadius.pill)
    }
    .height(40)
    .alignItems(VerticalAlign.Center)
    .scale({ x: this.pressed ? 0.96 : 1, y: this.pressed ? 0.96 : 1 })
    .animation({ duration: QhMotion.pressMs })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => { this.onTap(); })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(`${this.label}，双击更改思考程度`)
  }
}

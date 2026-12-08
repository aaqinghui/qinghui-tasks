import { QhControl, QhRadius, QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';

/** A prompt-library tag shown in the assistant empty state; matches Android QhAgentPromptChip. */
@ComponentV2
export struct QhAgentPromptChip {
  @Param label: string = '';
  @Param dark: boolean = false;
  @Event onTap: () => void = () => {};

  build() {
    Row() {
      Text(this.label)
        .fontSize(QhType.bodyMediumSize)
        .fontColor(qhColors(this.dark).ink)
        .textAlign(TextAlign.Center)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .justifyContent(FlexAlign.Center)
    .backgroundColor(qhColors(this.dark).surface)
    .border({ width: 0.8, color: qhColors(this.dark).line })
    .borderRadius(QhRadius.pill)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(`提示词 ${this.label}`)
    .onClick(() => { this.onTap(); })
  }
}

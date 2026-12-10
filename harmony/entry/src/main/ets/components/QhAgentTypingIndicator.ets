import { accessibility } from '@kit.AccessibilityKit';
import { QhRadius, QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import { QhInteractionRules } from '../interaction/QhInteractionRules';

/**
 * Assistant placeholder shown while a submitted run has not produced visible output yet.
 * It delays briefly so a fast reply does not flash an extra bubble.
 */
@ComponentV2
export struct QhAgentTypingIndicator {
  @Param dark: boolean = false;
  @Local visible: boolean = false;
  @Local tick: number = 0;
  private timer: number = -1;
  private delayTimer: number = -1;
  private reduceMotion: boolean = false;

  aboutToAppear(): void {
    this.reduceMotion = accessibility.isAnimationReduceEnabledSync();
    this.delayTimer = setTimeout(() => {
      this.visible = true;
      if (!this.reduceMotion) {
        this.timer = setInterval(() => {
          this.tick = (this.tick + 1) % 3;
        }, QhInteractionRules.agentWaitStepMillis);
      }
    }, QhInteractionRules.agentWaitDelayMillis);
  }

  aboutToDisappear(): void {
    if (this.delayTimer >= 0) {
      clearTimeout(this.delayTimer);
      this.delayTimer = -1;
    }
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  build() {
    if (this.visible) {
      Row({ space: 6 }) {
        ForEach([0, 1, 2], (index: number) => {
          Circle()
            .width(6)
            .height(6)
            .fill(qhColors(this.dark).muted)
            .opacity(this.reduceMotion ? 0.55 : (this.tick === index ? 1 : 0.3))
            .animation({ duration: this.reduceMotion ? 0 : QhInteractionRules.standardMillis, curve: Curve.EaseOut })
        }, (index: number) => `agent-typing-dot-${index}`)
        Text('正在回复')
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).mutedStrong)
          .margin({ left: QhSpacing.xs })
      }
      .width('100%')
      .padding(QhSpacing.sm)
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(QhRadius.input)
      .accessibilityGroup(true)
      .accessibilityText('助手正在回复')
    }
  }
}

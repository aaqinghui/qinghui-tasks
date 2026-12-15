import { AnimatorResult, UIContext } from '@kit.ArkUI';
import { accessibility } from '@kit.AccessibilityKit';

// A direct drag writes its fraction immediately. Only travel after release uses an animator.
export class QhProgressMotion {
  private active?: AnimatorResult;

  cancel(): void {
    const previous = this.active;
    this.active = undefined;
    previous?.cancel();
  }

  settle(ui: UIContext, from: number, to: number, duration: number, easing: string,
    frame: (value: number) => void, finish: () => void = () => {}): void {
    this.cancel();
    // Direct manipulation remains continuous. Reduced motion only skips the post-release travel.
    if (from === to || duration <= 0 || accessibility.isAnimationReduceEnabledSync()) {
      frame(to); finish(); return;
    }
    const run = ui.createAnimator({ begin: from, end: to, duration: Math.ceil(duration * Math.abs(to - from)),
      easing: easing, delay: 0, fill: 'forwards', direction: 'normal', iterations: 1 });
    this.active = run;
    run.onFrame = (value: number) => { if (this.active === run) { frame(value); } };
    run.onFinish = () => {
      if (this.active === run) { this.active = undefined; frame(to); finish(); }
    };
    run.play();
  }
}

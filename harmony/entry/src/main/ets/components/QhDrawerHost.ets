import { AnimatorResult } from '@kit.ArkUI';
import { QhControl, QhMotion, qhColors } from '../theme/QinghuiTheme';
import { DRAWER_CATEGORY_ITEMS, DRAWER_CATEGORY_STRIP } from './TaskDrawer';

@ComponentV2
export struct QhDrawerHost {
  @Param open: boolean = false;
  @Param dark: boolean = false;
  @Param canOpen: boolean = true;
  @Param anywhere: boolean = false;
  @Event onOpenChange: (open: boolean) => void = () => {};
  @BuilderParam panel: () => void;
  @BuilderParam destination: () => void;
  @Local viewport: number = 0;
  @Local progress: number = 0;
  private settleAnimator?: AnimatorResult;
  private dragging: boolean = false;
  private dragStart: number = 0;
  private sign: number = 0;

  private widthVp(): number { return Math.min(328, Math.max(1, this.viewport - QhControl.minTouch)); }

  aboutToAppear(): void { this.progress = this.open ? 1 : 0; }
  aboutToDisappear(): void { this.interrupt(); }

  private interrupt(): void {
    const running = this.settleAnimator;
    this.settleAnimator = undefined;
    running?.cancel();
  }

  @Monitor('open')
  private onTargetChanged(): void { this.dragging = false; this.settle(); }

  private settle(): void {
    this.interrupt();
    const end = this.open ? 1 : 0;
    if (this.progress === end) { return; }
    const animation = this.getUIContext().createAnimator({
      duration: Math.ceil(QhMotion.emphasizedMs * Math.abs(end - this.progress)), easing: 'ease-out',
      delay: 0, fill: 'forwards', direction: 'normal', iterations: 1, begin: this.progress, end: end
    });
    this.settleAnimator = animation;
    animation.onFrame = (value: number) => { if (this.settleAnimator === animation) { this.progress = value; } };
    animation.onFinish = () => {
      if (this.settleAnimator === animation) { this.progress = end; this.settleAnimator = undefined; }
    };
    animation.play();
  }

  private stripCanScroll(x: number, y: number): boolean {
    const ui = this.getUIContext();
    const components = ui.getComponentUtils();
    const strip = components.getRectangleById(DRAWER_CATEGORY_STRIP);
    const items = components.getRectangleById(DRAWER_CATEGORY_ITEMS);
    return items.size.width > strip.size.width && x >= ui.px2vp(strip.windowOffset.x) &&
      x <= ui.px2vp(strip.windowOffset.x + strip.size.width) && y >= ui.px2vp(strip.windowOffset.y) &&
      y <= ui.px2vp(strip.windowOffset.y + strip.size.height);
  }

  private judge(info: GestureInfo, event: BaseGestureEvent): GestureJudgeResult {
    if (info.tag !== 'task-drawer-pan') { return GestureJudgeResult.CONTINUE; }
    const offset = (event as PanGestureEvent).offsetX;
    const finger = event.fingerList[0];
    if (!finger) { return GestureJudgeResult.REJECT; }
    const x = finger.globalX - offset;
    if (this.open) {
      return this.stripCanScroll(x, finger.globalY) ? GestureJudgeResult.REJECT : GestureJudgeResult.CONTINUE;
    }
    return this.canOpen && (this.progress > 0 || (offset > 0 && (this.anywhere || x <= QhControl.minTouch)))
      ? GestureJudgeResult.CONTINUE : GestureJudgeResult.REJECT;
  }

  private move(offset: number): void {
    if (!this.dragging) { return; }
    if (this.sign === 0 && offset !== 0) { this.sign = this.open && offset > 0 ? -1 : 1; }
    this.progress = Math.max(0, Math.min(1, this.dragStart + this.sign * offset / this.widthVp()));
  }

  private release(event: GestureEvent): void {
    if (!this.dragging) { return; }
    this.move(event.offsetX);
    this.dragging = false;
    const speed = this.sign * event.velocityX;
    const threshold = Math.min(0.5, 72 / this.widthVp());
    const target = Math.abs(speed) >= 350 ? speed > 0 :
      (this.open ? this.progress > 1 - threshold : this.progress >= threshold);
    if (target === this.open) { this.settle(); } else { this.onOpenChange(target); }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // Place both surfaces on one moving strip. Their common edge stays joined throughout a drag.
      Row() {
        Stack() { this.panel() }.id('drawer-panel').width(this.widthVp()).height('100%').flexShrink(0)
          .hitTestBehavior(this.open ? HitTestMode.Default : HitTestMode.None)
          .accessibilityLevel(this.open ? 'auto' : 'no-hide-descendants')
        Stack() {
          this.destination()
          Column().width('100%').height('100%').backgroundColor(qhColors(this.dark).drawerScrim)
            .opacity(this.progress).hitTestBehavior(this.open ? HitTestMode.Block : HitTestMode.None)
            .onClick(() => { this.onOpenChange(false); }).accessibilityLevel('no')
        }.id('drawer-destination').width(this.viewport).height('100%').flexShrink(0)
          .backgroundColor(qhColors(this.dark).canvas)
          .accessibilityLevel(this.open ? 'no-hide-descendants' : 'auto')
      }.width(this.widthVp() + this.viewport).height('100%')
      .translate({ x: (this.progress - 1) * this.widthVp() })
    }
    .width('100%').height('100%').clip(true).backgroundColor(qhColors(this.dark).canvas)
    .onSizeChange((_old, size) => { this.viewport = Number(size.width); })
    .priorityGesture(PanGesture({ direction: PanDirection.Horizontal, distance: 8 }).tag('task-drawer-pan')
      .onActionStart((event: GestureEvent) => {
        this.interrupt(); this.dragStart = this.progress; this.sign = 0; this.dragging = true; this.move(event.offsetX);
      })
      .onActionUpdate((event: GestureEvent) => { this.move(event.offsetX); })
      .onActionEnd((event: GestureEvent) => { this.release(event); })
      .onActionCancel(() => { if (this.dragging) { this.dragging = false; this.settle(); } }))
    .onGestureJudgeBegin((info: GestureInfo, event: BaseGestureEvent): GestureJudgeResult => this.judge(info, event))
  }
}

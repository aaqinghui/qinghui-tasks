import { QhProgressMotion } from './QhProgressMotion';
import { QhControl, QhMotion, qhColors } from '../theme/QinghuiTheme';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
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
  private motion: QhProgressMotion = new QhProgressMotion();
  private dragging: boolean = false;
  private dragStart: number = 0;
  private sign: number = 0;

  private widthVp(): number { return Math.min(QhControlPolicy.drawerWidth, Math.max(1, this.viewport - QhControl.minTouch)); }

  // Expand only the moving backgrounds. Content and touch targets stay safe;
  // the exposed strip under both system bars follows the same drag fraction.
  aboutToAppear(): void { this.progress = this.open ? 1 : 0; }
  aboutToDisappear(): void { this.motion.cancel(); }

  @Monitor('open')
  private onTargetChanged(): void { this.dragging = false; this.settle(); }

  private settle(): void {
    this.motion.settle(this.getUIContext(), this.progress, this.open ? 1 : 0, QhMotion.emphasizedMs, 'ease-out',
      (value: number) => { this.progress = value; });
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
    const threshold = Math.min(QhControlPolicy.drawerMaxFraction, QhControlPolicy.drawerClose / this.widthVp());
    const target = Math.abs(speed) >= QhControlPolicy.drawerFling ? speed > 0 :
      (this.open ? this.progress > 1 - threshold : this.progress >= threshold);
    if (target === this.open) { this.settle(); } else { this.onOpenChange(target); }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // Place both surfaces on one moving strip. Their common edge stays joined throughout a drag.
      Row() {
        Stack() { this.panel() }.id('drawer-panel').width(this.widthVp()).height('100%').flexShrink(0)
          .background(qhColors(this.dark).surface, {
            ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM]
          })
          .hitTestBehavior(this.open ? HitTestMode.Default : HitTestMode.None)
          .accessibilityLevel(this.open ? 'auto' : 'no-hide-descendants')
        Stack() {
          this.destination()
          Column().width('100%').height('100%')
            .background(qhColors(this.dark).drawerScrim, {
              ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM]
            })
            .opacity(this.progress).hitTestBehavior(this.open ? HitTestMode.Block : HitTestMode.None)
            .onClick(() => { this.onOpenChange(false); }).accessibilityLevel('no')
        }.id('drawer-destination').width(this.viewport).height('100%').flexShrink(0)
          .backgroundColor(qhColors(this.dark).canvas)
          .accessibilityLevel(this.open ? 'no-hide-descendants' : 'auto')
      }.width(this.widthVp() + this.viewport).height('100%')
      .translate({ x: (this.progress - 1) * this.widthVp() })
    }
    .width('100%').height('100%').backgroundColor(qhColors(this.dark).canvas)
    .onSizeChange((_old, size) => { this.viewport = Number(size.width); })
    .priorityGesture(PanGesture({ direction: PanDirection.Horizontal, distance: QhControlPolicy.drawerSlop }).tag('task-drawer-pan')
      .onActionStart((event: GestureEvent) => {
        this.motion.cancel(); this.dragStart = this.progress; this.sign = 0; this.dragging = true; this.move(event.offsetX);
      })
      .onActionUpdate((event: GestureEvent) => { this.move(event.offsetX); })
      .onActionEnd((event: GestureEvent) => { this.release(event); })
      .onActionCancel(() => { if (this.dragging) { this.dragging = false; this.settle(); } }))
    .onGestureJudgeBegin((info: GestureInfo, event: BaseGestureEvent): GestureJudgeResult => this.judge(info, event))
  }
}

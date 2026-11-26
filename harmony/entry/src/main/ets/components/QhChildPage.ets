import { dragFraction } from '../data/DirectManipulation';
import { QhMotion, QhSpacing, qhColors } from '../theme/QinghuiTheme';
import { ChildNavigation } from './QhChildNavigation';

// A full-screen DIALOG destination keeps the parent mounted below the moving page.
@ComponentV2
export struct QhChildPage {
  @Consumer('qhChildNavigation') navigation: ChildNavigation = new ChildNavigation();
  @Param route: string = '';
  @Param dark: boolean = false;
  @Param gestureEnabled: boolean = true;
  @BuilderParam content: () => void;
  @Event onCommitBack: () => void = () => {};
  @Local widthVp: number = 0;
  @Local progress: number = 0;
  private tracking: boolean = false;
  private closing: boolean = false;

  private settle(commit: boolean): void {
    this.tracking = false;
    if (this.navigation.hasLayer(this.route)) {
      this.progress = 0;
      if (commit) { this.navigation.dismissLayer(this.route); }
      return;
    }
    this.closing = commit;
    this.getUIContext().animateTo({ duration: QhMotion.quickMs, curve: Curve.EaseOut, onFinish: () => {
      if (commit && this.closing && this.navigation.route === this.route) { this.onCommitBack(); }
    } }, () => { this.progress = commit ? 1 : 0; });
  }

  aboutToDisappear(): void { this.closing = false; }

  @Builder
  edge(right: boolean) {
    Row().id(right ? 'child-back-edge-right' : 'child-back-edge').width(QhSpacing.lg).height('100%')
      .position({ x: right ? Math.max(0, this.widthVp - QhSpacing.lg) : 0, y: 0 }).accessibilityLevel('no')
      .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 5 })
        .onActionStart(() => { this.tracking = !this.closing; })
        .onActionUpdate((event: GestureEvent) => {
          if (this.tracking && !this.navigation.hasLayer(this.route)) {
            this.progress = dragFraction(0, right ? -event.offsetX : event.offsetX, this.widthVp);
          }
        })
        .onActionEnd((event: GestureEvent) => {
          if (this.tracking) {
            const distance = dragFraction(0, right ? -event.offsetX : event.offsetX, this.widthVp);
            const velocity = right ? -event.velocityX : event.velocityX;
            this.settle(distance >= 0.35 || (distance > 0.04 && velocity > 600));
          }
        }).onActionCancel(() => { if (this.tracking) { this.settle(false); } }))
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Column() { this.content() }.width('100%').height('100%').backgroundColor(qhColors(this.dark).canvas)
        .translate({ x: this.widthVp * this.progress })
      if (this.gestureEnabled && this.navigation.route === this.route && !this.navigation.keyboard) {
        this.edge(false)
        this.edge(true)
      }
    }.width('100%').height('100%').clip(true)
    .accessibilityLevel(this.navigation.route === this.route ? 'auto' : 'no-hide-descendants')
    .onAreaChange((_old: Area, area: Area) => { this.widthVp = Number(area.width); })
  }
}

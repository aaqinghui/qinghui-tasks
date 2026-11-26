import { QhMotion, qhColors } from '../theme/QinghuiTheme';
import { dragFraction } from '../data/DirectManipulation';

// A full-screen DIALOG destination keeps the actual parent mounted below the moving page.
@ComponentV2
export struct QhChildPage {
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
    this.closing = commit;
    this.getUIContext().animateTo({ duration: QhMotion.quickMs, curve: Curve.EaseOut,
      onFinish: () => { if (commit && this.closing) { this.onCommitBack(); } } }, () => { this.progress = commit ? 1 : 0; });
  }

  aboutToDisappear(): void { this.closing = false; }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Column() { this.content() }.width('100%').height('100%').backgroundColor(qhColors(this.dark).canvas)
        .translate({ x: this.widthVp * this.progress })
      if (this.gestureEnabled) {
        Row().id('child-back-edge').width(20).height('100%').accessibilityLevel('no')
          .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 5 })
            .onActionStart(() => { this.tracking = !this.closing; })
            .onActionUpdate((event: GestureEvent) => { if (this.tracking) { this.progress = dragFraction(0, event.offsetX, this.widthVp); } })
            .onActionEnd((event: GestureEvent) => {
              if (this.tracking) { this.settle(this.progress >= 0.35 || (this.progress > 0.04 && event.velocityX > 600)); }
            }).onActionCancel(() => { if (this.tracking) { this.settle(false); } }))
      }
    }.width('100%').height('100%').clip(true).onAreaChange((_old: Area, area: Area) => { this.widthVp = Number(area.width); })
  }
}

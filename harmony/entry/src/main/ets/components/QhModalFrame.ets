import { QhModalBackdrop } from './QhModalBackdrop';
import { ChildNavigation } from './QhChildNavigation';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { FrameCallback } from '@kit.ArkUI';

class ModalRevealFrame extends FrameCallback {
  private enter: () => void;

  constructor(enter: () => void) { super(); this.enter = enter; }
  onFrame(_time: number): void { this.enter(); }
  onIdle(_remaining: number): void {}
}

@ComponentV2
export struct QhModalFrame {
  @Consumer('qhChildNavigation') navigation: ChildNavigation = new ChildNavigation();
  @Param bottom: boolean = false;
  @Param ready: boolean = true;
  @Param dismissOnBackdrop: boolean = true;
  @Param dark: boolean = false;
  @Event onDismiss: () => void = () => {};
  @BuilderParam panel: () => void;
  @Local shown: boolean = false;
  @Local panelHeight: number = 0;
  private mounted: boolean = false;
  private measured: boolean = false;
  private enterQueued: boolean = false;
  private closeLayer: () => void = () => { this.onDismiss(); };

  aboutToAppear(): void {
    this.mounted = true;
    this.navigation.addLayer(this.closeLayer);
  }

  // A date grid can become ready during ArkUI's layout/monitor flush. Only queue
  // the reveal here. Native property animations do not dirty its children on every frame.
  @Monitor('ready')
  scheduleReveal(): void {
    if (!this.mounted || !this.measured || !this.ready ||
      (this.bottom && this.panelHeight <= 0) || this.enterQueued || this.shown) { return; }
    this.enterQueued = true;
    this.getUIContext().postFrameCallback(new ModalRevealFrame(() => {
      this.enterQueued = false;
      if (!this.mounted || !this.ready || !this.measured || (this.bottom && this.panelHeight <= 0)) { return; }
      this.getUIContext().animateTo({
        duration: this.bottom ? QhInteractionRules.sheetMillis : QhInteractionRules.standardMillis,
        curve: Curve.EaseOut
      }, () => { this.shown = true; });
    }));
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.navigation.removeLayer(this.closeLayer);
  }

  build() {
    Stack({ alignContent: this.bottom ? Alignment.Bottom : Alignment.Center }) {
      Stack() {
        QhModalBackdrop({ dark: this.dark, onDismiss: () => {
          if (this.dismissOnBackdrop) { this.onDismiss(); }
        } })
      }.width('100%').height('100%').opacity(!this.bottom || this.shown ? 1 : 0)
      if (this.bottom) {
        Column() { this.panel() }.id('qh-sheet-panel').width('100%')
          .translate({ y: this.shown ? 0 : this.panelHeight })
          .opacity(this.panelHeight > 0 ? 1 : 0)
          .onSizeChange((_before, size) => {
            this.panelHeight = Number(size.height);
            this.scheduleReveal();
          })
      } else { this.panel() }
    }.width('100%').height('100%')
      .clip(this.bottom)
      .renderGroup(!this.bottom)
      .opacity(this.bottom || this.shown ? 1 : 0)
      .onSizeChange((_before, size) => { this.measured = Number(size.height) > 0; this.scheduleReveal(); })
  }
}

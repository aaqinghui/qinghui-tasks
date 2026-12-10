import { QhModalBackdrop } from './QhModalBackdrop';
import { ChildNavigation } from './QhChildNavigation';
import { QhProgressMotion } from './QhProgressMotion';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { QhSystemBarScrim } from '../theme/QhSystemBarScrim';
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
  @Local scrimProgress: number = 0;
  @Local panelHeight: number = 0;
  private mounted: boolean = false;
  private measured: boolean = false;
  private enterQueued: boolean = false;
  private scrimStarted: boolean = false;
  private scrimId: number = 0;
  private scrimMotion: QhProgressMotion = new QhProgressMotion();
  private closeLayer: () => void = () => { this.onDismiss(); };

  private surfaceKey(): string {
    return this.bottom ? 'bottomSheet' : 'dialog';
  }

  aboutToAppear(): void {
    this.mounted = true;
    // The scrim covers the whole page from the first frame; only its opacity
    // animates. The shared table decides which system bar edges stay visible.
    this.scrimId = QhSystemBarScrim.register(0,
      QhInteractionRules.scrimTintsStatusBar(this.surfaceKey()),
      QhInteractionRules.scrimTintsNavigationBar(this.surfaceKey()));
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
        duration: this.bottom ? QhControlPolicy.formEnterMillis : QhInteractionRules.standardMillis,
        curve: Curve.EaseOut
      }, () => { this.shown = true; });
    }));
  }

  // The scrim never shares the panel's travel. It fades in over quickMs as soon
  // as the host has a measured frame, so the whole background is dimmed while a
  // slow sheet is still rising.
  private startScrim(): void {
    if (this.scrimStarted || !this.mounted) { return; }
    this.scrimStarted = true;
    const alpha = QhInteractionRules.scrimAlpha(this.surfaceKey());
    this.scrimMotion.settle(this.getUIContext(), 0, 1, QhInteractionRules.scrimMillis, 'ease-out',
      (value: number) => {
        this.scrimProgress = value;
        QhSystemBarScrim.update(this.scrimId, value * alpha);
      },
      () => {
        this.scrimProgress = 1;
        QhSystemBarScrim.update(this.scrimId, alpha);
      });
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.scrimMotion.cancel();
    QhSystemBarScrim.release(this.scrimId);
    this.navigation.removeLayer(this.closeLayer);
  }

  build() {
    Stack({ alignContent: this.bottom ? Alignment.Bottom : Alignment.Center }) {
      Stack() {
        QhModalBackdrop({ dark: this.dark, onDismiss: () => {
          if (this.dismissOnBackdrop) { this.onDismiss(); }
        } })
      }.width('100%').height('100%')
        .opacity(this.scrimProgress)
      if (this.bottom) {
        Column() { this.panel() }.id('qh-sheet-panel').width('100%')
          .translate({ y: this.shown ? 0 : QhControlPolicy.formEnterOffsetDp })
          .opacity(this.panelHeight > 0 ? 1 : 0)
          .onSizeChange((_before, size) => {
            this.panelHeight = Number(size.height);
            this.scheduleReveal();
          })
      } else {
        Stack() { this.panel() }.width('100%').opacity(this.shown ? 1 : 0)
      }
    }.width('100%').height('100%')
      .clip(this.bottom)
      .renderGroup(!this.bottom)
      .onSizeChange((_before, size) => {
        this.measured = Number(size.height) > 0;
        if (this.measured) { this.startScrim(); }
        this.scheduleReveal();
      })
  }
}

import { QhModalBackdrop } from './QhModalBackdrop';
import { ChildNavigation } from './QhChildNavigation';
import { QhMotion, qhColors } from '../theme/QinghuiTheme';
import { QhProgressMotion } from './QhProgressMotion';

@ComponentV2
export struct QhModalFrame {
  @Consumer('qhChildNavigation') navigation: ChildNavigation = new ChildNavigation();
  @Param bottom: boolean = false;
  @Param ready: boolean = true;
  @Param dismissOnBackdrop: boolean = true;
  @Param dark: boolean = false;
  @Event onDismiss: () => void = () => {};
  @BuilderParam panel: () => void;
  @Local progress: number = 0;
  private motion: QhProgressMotion = new QhProgressMotion();
  private measured: boolean = false;
  private started: boolean = false;
  private closeLayer: () => void = () => { this.onDismiss(); };

  aboutToAppear(): void {
    this.navigation.addLayer(this.closeLayer);
  }

  @Monitor('ready')
  reveal(): void {
    if (!this.ready || !this.measured || this.started) { return; }
    this.started = true;
    this.motion.settle(this.getUIContext(), 0, 1, QhMotion.standardMs, 'ease-out',
      (value: number) => { this.progress = value; });
  }

  aboutToDisappear(): void {
    this.motion.cancel();
    this.navigation.removeLayer(this.closeLayer);
  }

  build() {
    Stack({ alignContent: this.bottom ? Alignment.Bottom : Alignment.Center }) {
      QhModalBackdrop({ dark: this.dark, onDismiss: () => {
        if (this.dismissOnBackdrop) { this.onDismiss(); }
      } })
      if (this.bottom) {
        Column() { this.panel() }.id('qh-sheet-panel').width('100%').translate({ y: (1 - this.progress) * 40 })
      } else { this.panel() }
    }.width('100%').height('100%').renderGroup(true).opacity(this.progress)
      .onSizeChange((_before, size) => { this.measured = Number(size.height) > 0; this.reveal(); })
  }
}

import { QhSpacing, qhColors } from '../theme/QinghuiTheme';
import { QhButton } from './QhPrimitives';

@ComponentV2
export struct QhTaskBatchBar {
  @Param dark: boolean = false;
  @Param isEnabled: boolean = false;
  @Event onReschedule: () => void = () => {};
  @Event onMove: () => void = () => {};

  build() {
    Row({ space: QhSpacing.sm }) {
      QhButton({
        label: '改期',
        dark: this.dark,
        tone: 'secondary',
        stretch: true,
        isEnabled: this.isEnabled,
        onTap: this.onReschedule
      })
        .layoutWeight(1)
      QhButton({
        label: '移动清单',
        dark: this.dark,
        tone: 'secondary',
        stretch: true,
        isEnabled: this.isEnabled,
        onTap: this.onMove
      })
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .backgroundColor(qhColors(this.dark).surface)
  }
}

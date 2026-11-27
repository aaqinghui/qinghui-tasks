import { QhModalFrame } from './QhModalFrame';
import { qhFormColumn } from './QhFormLayout';
import { qhRole } from '../theme/AppearanceTheme';
import { QhControl, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhTextButton } from './QhPrimitives';

// The page host owns presentation and Back. This surface owns one scrim, scrolling and actions.
@ComponentV2
export struct QhContentDialog {
  @Param ready: boolean = true;
  @Param dismissOnBackdrop: boolean = true;
  @Param page: string = '';
  @Param title: string = '';
  @Param subtitle: string = '';
  @Param primaryLabel: string = '关闭';
  @Param secondaryLabel: string = '';
  @Param primaryEnabled: boolean = true;
  @Param dark: boolean = false;
  @Event onPrimary: () => void = () => {};
  @Event onSecondary: () => void = () => {};
  @Event onDismiss: () => void = () => {};
  @BuilderParam body: () => void;

  build() {
    QhModalFrame({ dark: this.dark, ready: this.ready, dismissOnBackdrop: this.dismissOnBackdrop, onDismiss: this.onDismiss, panel: () => { this.card() } })
  }

  @Builder
  card() {
    Flex(qhFormColumn(QhSpacing.sm)) {
      Scroll() {
        Column({ space: QhSpacing.sm }) {
          Text(this.title).copyOption(CopyOptions.LocalDevice).width('100%').fontSize(QhType.headlineSize).fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          if (this.subtitle) {
            Text(this.subtitle).width('100%').fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).primary)
          }
          this.body()
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.width('100%').align(Alignment.TopStart).flexShrink(1).scrollBar(BarState.Auto)
      Row() {
        Blank()
        if (this.secondaryLabel) { QhTextButton({ label: this.secondaryLabel, dark: this.dark, onTap: this.onSecondary }) }
        QhTextButton({ label: this.primaryLabel, dark: this.dark, isEnabled: this.primaryEnabled, onTap: this.onPrimary })
      }.width('100%').constraintSize({ minHeight: QhControl.minTouch }).flexShrink(0)
    }.id('qh-dialog-panel').width('90%').height('auto')
      .constraintSize({ maxWidth: 440, maxHeight: '92%' }).padding(QhSpacing.lg)
      .borderRadius(qhRole(this.page, 'dialog').radius).backgroundColor(qhColors(this.dark).surface)
  }
}

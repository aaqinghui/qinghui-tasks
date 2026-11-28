import { QhModalFrame } from './QhModalFrame';
import { qhFormColumn } from './QhFormLayout';
import { qhRole } from '../theme/AppearanceTheme';
import { QhControl, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhButton, QhIconButton, QhTextButton } from './QhPrimitives';

// The page host owns presentation and Back. This surface owns one scrim, scrolling and actions.
@ComponentV2
export struct QhContentDialog {
  @Param ready: boolean = true;
  @Param dismissOnBackdrop: boolean = true;
  @Param page: string = '';
  @Param title: string = '';
  @Param titleActionIcon: string = '';
  @Param titleActionLabel: string = '';
  @Param subtitle: string = '';
  @Param subtitleColor: string = '';
  @Param primaryLabel: string = '关闭';
  @Param secondaryLabel: string = '';
  @Param primaryEnabled: boolean = true;
  @Param primaryFilled: boolean = false;
  @Param primaryTone: string = 'primary';
  @Param dark: boolean = false;
  @Event onTitleAction: () => void = () => {};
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
      Row({ space: QhSpacing.xs }) {
        Text(this.title).copyOption(CopyOptions.LocalDevice).layoutWeight(1)
          .fontSize(QhType.headlineSize).fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        if (this.titleActionIcon.length > 0) {
          QhIconButton({
            icon: this.titleActionIcon,
            label: this.titleActionLabel,
            dark: this.dark,
            onTap: this.onTitleAction
          })
        }
      }
      .width('100%')
      .flexShrink(0)
      if (this.subtitle) {
        Text(this.subtitle).width('100%').fontSize(QhType.labelMediumSize)
          .fontColor(this.subtitleColor.length > 0 ? this.subtitleColor : qhColors(this.dark).primary)
          .flexShrink(0)
      }
      Scroll() {
        Column({ space: QhSpacing.sm }) {
          this.body()
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.width('100%').align(Alignment.TopStart).flexShrink(1).scrollBar(BarState.Off)
      Row() {
        Blank()
        if (this.secondaryLabel) { QhTextButton({ label: this.secondaryLabel, dark: this.dark, onTap: this.onSecondary }) }
        if (this.primaryFilled) {
          QhButton({
            label: this.primaryLabel,
            tone: this.primaryTone,
            dark: this.dark,
            isEnabled: this.primaryEnabled,
            onTap: this.onPrimary
          })
        } else {
          QhTextButton({
            label: this.primaryLabel,
            tone: this.primaryTone,
            dark: this.dark,
            isEnabled: this.primaryEnabled,
            onTap: this.onPrimary
          })
        }
      }.width('100%').constraintSize({ minHeight: QhControl.minTouch }).flexShrink(0)
    }.id('qh-dialog-panel').width('90%').height('auto')
      .constraintSize({ maxWidth: 440, maxHeight: '92%' }).padding(QhSpacing.lg)
      .borderRadius(qhRole(this.page, 'dialog').radius).backgroundColor(qhColors(this.dark).surface)
  }
}

import { QhBorder, QhRadius, QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';

@ComponentV2
export struct QhPullToRefresh {
  @Param refreshing: boolean = false;
  @Param refreshEnabled: boolean = true;
  @Param dark: boolean = false;
  @Event onRefresh: () => void = () => {};
  @BuilderParam content: () => void;

  @Builder
  indicator() {
    Row({ space: QhSpacing.xs }) {
      LoadingProgress()
        .width(18)
        .height(18)
        .color(qhColors(this.dark).primary)
      Text('同步中…')
        .fontSize(QhType.labelMediumSize)
        .fontColor(qhColors(this.dark).mutedStrong)
    }
    .height(32)
    .padding({ left: QhSpacing.md, right: QhSpacing.md })
    .backgroundColor(qhColors(this.dark).surface)
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
    .borderRadius(QhRadius.pill)
  }

  build() {
    Refresh({
      refreshing: this.refreshing,
      builder: () => {
        this.indicator()
      }
    }) {
      this.content()
    }
    .width('100%')
    .height('100%')
    .refreshOffset(48)
    .maxPullDownDistance(96)
    .pullDownRatio(0.65)
    .pullToRefresh(this.refreshEnabled)
    .onRefreshing(() => {
      this.onRefresh();
    })
  }
}

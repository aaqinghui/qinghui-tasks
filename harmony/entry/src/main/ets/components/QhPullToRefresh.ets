import { QhBorder, QhRadius, QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { QhSpinner } from './QhSpinner';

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
      QhSpinner({ dark: this.dark })
      Text('同步中…')
        .fontSize(QhType.labelMediumSize)
        .fontColor(qhColors(this.dark).mutedStrong)
    }
    .height(QhInteractionRules.pullRefreshIndicatorHeight)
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
    .refreshOffset(QhInteractionRules.pullRefreshTriggerDistance)
    .maxPullDownDistance(QhInteractionRules.pullRefreshMaxDistance)
    .pullDownRatio(QhInteractionRules.pullRefreshResistance)
    .pullToRefresh(this.refreshEnabled)
    .onRefreshing(() => {
      this.onRefresh();
    })
  }
}

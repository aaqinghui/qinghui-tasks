import { QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhEmptyState } from '../components/QhBusiness';

@ComponentV2
export struct SettingsPlaceholderPage {
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};

  build() {
    Column() {
      QhTopBar({
        title: '设置',
        subtitle: '同步、外观和提醒将在后续接入',
        dark: this.dark,
        showBack: true,
        showSearch: false,
        showMore: false,
        onBack: () => {
          this.onClose();
        }
      })
      Column({ space: QhSpacing.sm }) {
        QhEmptyState({
          dark: this.dark,
          title: '设置页准备中',
          body: '当前版本先完成任务本地闭环，后续接入账号、同步和提醒。',
          emptyHeight: 240
        })
        Text('本地任务数据不会因为退出应用而丢失。')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
      }
      .layoutWeight(1)
      .width('100%')
      .padding(QhSpacing.xl)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(qhColors(this.dark).canvas)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }
}

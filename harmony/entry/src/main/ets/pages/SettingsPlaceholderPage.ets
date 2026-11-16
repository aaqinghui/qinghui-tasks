import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhChip } from '../components/QhPrimitives';
import { ThemeMode } from '../data/AppPreferences';

@ComponentV2
export struct SettingsPlaceholderPage {
  @Param dark: boolean = false;
  @Param themeMode: string = ThemeMode.system;
  @Event onClose: () => void = () => {};
  @Event onThemeModeChange: (mode: string) => void = (mode: string) => {};

  build() {
    Column() {
      QhTopBar({
        title: '设置',
        subtitle: '外观偏好保存在本机',
        dark: this.dark,
        showBack: true,
        showSearch: false,
        showMore: false,
        onBack: () => {
          this.onClose();
        }
      })
      Scroll() {
        Column({ space: QhSpacing.md }) {
          Text('外观')
            .width('100%')
            .fontSize(QhType.titleMediumSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          Row({ space: QhSpacing.xs }) {
            QhChip({
              label: '跟随系统',
              selected: this.themeMode === ThemeMode.system,
              dark: this.dark,
              onTap: () => {
                this.onThemeModeChange(ThemeMode.system);
              }
            })
            QhChip({
              label: '浅色',
              selected: this.themeMode === ThemeMode.light,
              dark: this.dark,
              onTap: () => {
                this.onThemeModeChange(ThemeMode.light);
              }
            })
            QhChip({
              label: '深色',
              selected: this.themeMode === ThemeMode.dark,
              dark: this.dark,
              onTap: () => {
                this.onThemeModeChange(ThemeMode.dark);
              }
            })
          }
          .width('100%')
          Column({ space: QhSpacing.xs }) {
            Text('本地优先')
              .width('100%')
              .fontSize(QhType.titleSmallSize)
              .fontWeight(QhWeights.semibold)
              .fontColor(qhColors(this.dark).ink)
            Text('任务、重复规则和日历投影都保存在本机。账号、同步和提醒将在后续里程碑接入。')
              .width('100%')
              .fontSize(QhType.bodyMediumSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .width('100%')
          .padding(QhSpacing.md)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)
        }
        .width('100%')
        .padding(QhSpacing.lg)
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .backgroundColor(qhColors(this.dark).canvas)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }
}

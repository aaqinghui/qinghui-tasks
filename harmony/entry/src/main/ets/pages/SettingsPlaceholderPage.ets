import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhChip, QhTextButton } from '../components/QhPrimitives';
import { QhIcon } from '../components/QhIcon';
import { ThemeMode } from '../data/AppPreferences';
import { CompletedTasksMode } from '../data/TaskModels';

@ComponentV2
export struct SettingsPlaceholderPage {
  @Param dark: boolean = false;
  @Param themeMode: string = ThemeMode.system;
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Event onClose: () => void = () => {};
  @Event onThemeModeChange: (mode: string) => void = (mode: string) => {};
  @Event onCompletedModeChange: (mode: string) => void = (mode: string) => {};
  @Event onOpenCompleted: () => void = () => {};
  @Event onOpenSync: () => void = () => {};
  @Event onOpenExternalCalendar: () => void = () => {};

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
          Column({ space: QhSpacing.sm }) {
            Row({ space: QhSpacing.sm }) {
              Stack({ alignContent: Alignment.Center }) {
                Row()
                  .width(42)
                  .height(42)
                  .borderRadius(14)
                  .backgroundColor(qhColors(this.dark).primarySoft)
                QhIcon({
                  name: 'cloud_sync',
                  color: qhColors(this.dark).primary,
                  iconSize: 23
                })
              }
              Column({ space: 2 }) {
                Text('同步与备份')
                  .width('100%')
                  .fontSize(QhType.titleSmallSize)
                  .fontWeight(QhWeights.semibold)
                  .fontColor(qhColors(this.dark).ink)
                Text('登录清辉服务器，手动同步任务、清单、标签和筛选器')
                  .width('100%')
                  .fontSize(QhType.bodySmallSize)
                  .fontColor(qhColors(this.dark).muted)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              QhIcon({
                name: 'chevron_right',
                color: qhColors(this.dark).muted,
                iconSize: 20
              })
            }
            .width('100%')
            .constraintSize({ minHeight: 58 })
            .onClick(() => {
              this.onOpenSync();
            })
            .accessibilityText('同步与备份')
            Text('清辉服务器负责账号、任务同步和外部日历连接；后台定时同步仍由前台同步补足。')
              .width('100%')
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .width('100%')
          .padding(QhSpacing.md)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)
          Column({ space: QhSpacing.sm }) {
            Row({ space: QhSpacing.sm }) {
              Stack({ alignContent: Alignment.Center }) {
                Row()
                  .width(42)
                  .height(42)
                  .borderRadius(14)
                  .backgroundColor(qhColors(this.dark).greenSoft)
                QhIcon({
                  name: 'calendar',
                  color: qhColors(this.dark).green,
                  iconSize: 23
                })
              }
              Column({ space: 2 }) {
                Text('外部日历')
                  .width('100%')
                  .fontSize(QhType.titleSmallSize)
                  .fontWeight(QhWeights.semibold)
                  .fontColor(qhColors(this.dark).ink)
                Text('订阅 ICS / WebCal 或 CalDAV，只读显示在日历视图')
                  .width('100%')
                  .fontSize(QhType.bodySmallSize)
                  .fontColor(qhColors(this.dark).muted)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              QhIcon({
                name: 'chevron_right',
                color: qhColors(this.dark).muted,
                iconSize: 20
              })
            }
            .width('100%')
            .constraintSize({ minHeight: 58 })
            .onClick(() => {
              this.onOpenExternalCalendar();
            })
            .accessibilityText('外部日历')
            Text('外部日程不会进入任务、矩阵、今天统计或任务备份。')
              .width('100%')
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .width('100%')
          .padding(QhSpacing.md)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)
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
          Column({ space: QhSpacing.sm }) {
            Row({ space: QhSpacing.sm }) {
              QhIcon({
                name: 'completed',
                color: qhColors(this.dark).primary,
                iconSize: 20
              })
              Column({ space: 2 }) {
                Text('已完成任务显示')
                  .width('100%')
                  .fontSize(QhType.titleSmallSize)
                  .fontWeight(QhWeights.semibold)
                  .fontColor(qhColors(this.dark).ink)
                Text(CompletedTasksMode.description(this.completedMode))
                  .width('100%')
                  .fontSize(QhType.bodySmallSize)
                  .fontColor(qhColors(this.dark).muted)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            Row({ space: QhSpacing.xs }) {
              ForEach(CompletedTasksMode.values(), (mode: string) => {
                QhChip({
                  label: CompletedTasksMode.label(mode),
                  selected: this.completedMode === mode,
                  dark: this.dark,
                  onTap: () => {
                    this.onCompletedModeChange(mode);
                  }
                })
              }, (mode: string) => mode)
            }
            .width('100%')
            Row() {
              QhTextButton({
                label: '查看已完成任务',
                dark: this.dark,
                onTap: () => {
                  this.onOpenCompleted();
                }
              })
              Blank()
            }
            .width('100%')
          }
          .width('100%')
          .padding(QhSpacing.md)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(QhRadius.lg)
          Column({ space: QhSpacing.xs }) {
            Text('本地优先')
              .width('100%')
              .fontSize(QhType.titleSmallSize)
              .fontWeight(QhWeights.semibold)
              .fontColor(qhColors(this.dark).ink)
            Text('任务、重复规则和日历投影都先保存在本机。清辉服务器同步失败或会话失效时，本地任务仍会保留。')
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

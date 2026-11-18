import {
  QhBorder,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import {
  calendarPageSubtitle,
  calendarPageTitle,
  calendarViewMenuModes,
  CalendarMonthStyle,
  CalendarViewMode
} from '../data/CalendarViewLogic';
import { QhIcon } from './QhIcon';
import { QhIconButton, QhTextField } from './QhPrimitives';

@ComponentV2
export struct QhCalendarPageHeader {
  @Param selectedDate: string = '';
  @Param viewMode: string = CalendarViewMode.month;
  @Param monthStyle: string = CalendarMonthStyle.schedule;
  @Param weekGrid: boolean = true;
  @Param pendingCount: number = 0;
  @Param searchOpen: boolean = false;
  @Param query: string = '';
  @Param filterActive: boolean = false;
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Event onMenu: () => void = () => {};
  @Event onPrevious: () => void = () => {};
  @Event onNext: () => void = () => {};
  @Event onMore: () => void = () => {};
  @Event onOpenFilter: () => void = () => {};
  @Event onQueryChange: (query: string) => void = (query: string) => {};

  private title(): string {
    return calendarPageTitle(this.selectedDate, this.viewMode, this.largeFont);
  }

  private subtitle(): string {
    return calendarPageSubtitle(this.viewMode, this.pendingCount, this.largeFont);
  }

  @Builder
  titleBlock(centered: boolean) {
    Column({ space: 1 }) {
      Text(this.title())
        .width('100%')
        .fontSize(QhType.headlineSize)
        .lineHeight(QhType.headlineLine)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
        .minFontSize(15)
        .maxFontSize(QhType.headlineSize)
        .heightAdaptivePolicy(TextHeightAdaptivePolicy.MIN_FONT_SIZE_FIRST)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(centered ? TextAlign.Center : TextAlign.Start)
      if (!this.largeFont) {
        Text(this.subtitle())
          .width('100%')
          .fontSize(QhType.labelMediumSize)
          .lineHeight(QhType.labelMediumLine)
          .fontColor(qhColors(this.dark).mutedStrong)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .layoutWeight(1)
    .alignItems(centered ? HorizontalAlign.Center : HorizontalAlign.Start)
  }

  @Builder
  navigationButton(icon: string, label: string, action: () => void) {
    QhIconButton({
      icon: icon,
      label: label,
      dark: this.dark,
      onTap: action
    })
  }

  @Builder
  moreButton() {
    Stack({ alignContent: Alignment.TopEnd }) {
      QhIconButton({
        icon: 'more_vertical',
        label: '日历视图与更多',
        dark: this.dark,
        onTap: () => {
          this.onMore();
        }
      })
      if (this.filterActive) {
        Row()
          .width(7)
          .height(7)
          .borderRadius(4)
          .backgroundColor(qhColors(this.dark).primary)
          .margin({ top: 9, right: 9 })
          .accessibilityText('筛选已启用')
      }
    }
  }

  @Builder
  normalHeader() {
    Row({ space: QhSpacing.xxs }) {
      this.navigationButton('menu', '打开清单导航', () => {
        this.onMenu();
      })
      this.navigationButton('chevron_left', '上一个时间段', () => {
        this.onPrevious();
      })
      this.titleBlock(false)
      this.navigationButton('chevron_right', '下一个时间段', () => {
        this.onNext();
      })
      this.moreButton()
    }
    .width('100%')
    .height(64)
    .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  largeHeader() {
    Column() {
      Row({ space: QhSpacing.xxs }) {
        this.navigationButton('menu', '打开清单导航', () => {
          this.onMenu();
        })
        this.navigationButton('chevron_left', '上一个时间段', () => {
          this.onPrevious();
        })
        this.titleBlock(true)
        this.navigationButton('chevron_right', '下一个时间段', () => {
          this.onNext();
        })
      }
      .width('100%')
      .constraintSize({ minHeight: 56 })
      .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs })
      .alignItems(VerticalAlign.Center)
      Row() {
        Text(this.subtitle())
          .layoutWeight(1)
          .fontSize(QhType.labelMediumSize)
          .lineHeight(QhType.labelMediumLine)
          .fontColor(qhColors(this.dark).mutedStrong)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        this.moreButton()
      }
      .width('100%')
      .constraintSize({ minHeight: 48 })
      .padding({ left: QhSpacing.lg, right: QhSpacing.xxs })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
  }

  @Builder
  searchField() {
    Row() {
      QhTextField({
        value: this.query,
        placeholder: '搜索日程',
        dark: this.dark,
        onValueChange: (value: string) => {
          this.onQueryChange(value);
        }
      })
    }
    .width('100%')
    .padding({
      left: QhSpacing.md,
      right: QhSpacing.md,
      top: QhSpacing.xs,
      bottom: QhSpacing.xs
    })
  }

  build() {
    Column() {
      if (this.largeFont) {
        this.largeHeader()
      } else {
        this.normalHeader()
      }
      if (this.searchOpen) {
        this.searchField()
      }
      Row()
        .width('100%')
        .height(QhBorder.hairline)
        .backgroundColor(qhColors(this.dark).line)
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
  }
}

@ComponentV2
export struct QhCalendarOverflowMenuPanel {
  @Param viewMode: string = CalendarViewMode.month;
  @Param monthStyle: string = CalendarMonthStyle.schedule;
  @Param weekGrid: boolean = true;
  @Param searchOpen: boolean = false;
  @Param filterActive: boolean = false;
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onToday: () => void = () => {};
  @Event onPickDate: () => void = () => {};
  @Event onToggleSearch: () => void = () => {};
  @Event onOpenFilter: () => void = () => {};
  @Event onSelectMode: (mode: string) => void = (mode: string) => {};
  @Event onSelectMonthStyle: (style: string) => void = (style: string) => {};
  @Event onToggleWeekGrid: () => void = () => {};

  private modes(): string[] {
    return calendarViewMenuModes();
  }

  private closeThen(action: () => void): void {
    this.onClose();
    action();
  }

  @Builder
  divider() {
    Row()
      .width('100%')
      .height(QhBorder.hairline)
      .backgroundColor(qhColors(this.dark).line)
      .margin({ top: QhSpacing.xxs, bottom: QhSpacing.xxs })
  }

  @Builder
  sectionLabel(label: string) {
    Text(label)
      .width('100%')
      .fontSize(QhType.labelMediumSize)
      .fontWeight(QhWeights.medium)
      .fontColor(qhColors(this.dark).muted)
      .padding({
        left: QhSpacing.md,
        right: QhSpacing.md,
        top: QhSpacing.xs,
        bottom: QhSpacing.xxs
      })
  }

  @Builder
  menuItem(label: string, selected: boolean, action: () => void) {
    Row({ space: QhSpacing.xs }) {
      Text(label)
        .layoutWeight(1)
        .fontSize(QhType.bodyMediumSize)
        .lineHeight(QhType.bodyMediumLine)
        .fontColor(qhColors(this.dark).ink)
        .maxLines(2)
      if (selected) {
        QhIcon({
          name: 'check',
          color: qhColors(this.dark).primary,
          iconSize: 18
        })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: this.largeFont ? 56 : 48 })
    .padding({
      left: QhSpacing.md,
      right: QhSpacing.md,
      top: QhSpacing.xs,
      bottom: QhSpacing.xs
    })
    .alignItems(VerticalAlign.Center)
    .borderRadius(QhRadius.sm)
    .onClick(() => {
      this.closeThen(action);
    })
    .accessibilityText(selected ? `${label}，已选中` : label)
    .accessibilityDescription(selected ? '已选中' : '')
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          this.menuItem('回到今天', false, () => {
            this.onToday();
          })
          this.menuItem('选择日期', false, () => {
            this.onPickDate();
          })
          this.menuItem(this.searchOpen ? '关闭搜索' : '搜索任务', this.searchOpen, () => {
            this.onToggleSearch();
          })
          if (!this.searchOpen) {
            this.menuItem('筛选', this.filterActive, () => {
              this.onOpenFilter();
            })
          }
          this.divider()
          ForEach(this.modes(), (mode: string) => {
            this.menuItem(`${CalendarViewMode.label(mode)}视图`, this.viewMode === mode, () => {
              this.onSelectMode(mode);
            })
          }, (mode: string) => mode)
          if (this.viewMode === CalendarViewMode.month) {
            this.divider()
            this.sectionLabel('月历显示')
            this.menuItem('简约月历', this.monthStyle === CalendarMonthStyle.simple, () => {
              this.onSelectMonthStyle(CalendarMonthStyle.simple);
            })
            this.menuItem('日程月历', this.monthStyle === CalendarMonthStyle.schedule, () => {
              this.onSelectMonthStyle(CalendarMonthStyle.schedule);
            })
          }
          if (this.viewMode === CalendarViewMode.week) {
            this.divider()
            this.menuItem(this.weekGrid ? '切换到周列表' : '切换到周网格', false, () => {
              this.onToggleWeekGrid();
            })
          }
        }
        .width('100%')
        .padding(QhSpacing.xxs)
      }
      .width('100%')
      .constraintSize({ maxHeight: this.largeFont ? 650 : 590 })
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width(296)
    .padding(QhSpacing.xxs)
    .backgroundColor(qhColors(this.dark).surface)
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
    .borderRadius(QhRadius.md)
    .shadow({ radius: 12, color: qhColors(this.dark).shadowStrong, offsetX: 0, offsetY: 6 })
    .clip(true)
  }
}

export function calendarHeaderHeight(largeFont: boolean, searchOpen: boolean): number {
  return (largeFont ? 104 : 64) + (searchOpen ? 68 : 0);
}

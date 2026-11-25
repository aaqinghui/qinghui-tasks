import {
  QhBorder,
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
import { QhMenu, QhMenuItem } from './QhMenu';
import { QhIconButton, QhTextField } from './QhPrimitives';

export const CALENDAR_MENU_TRIGGER: string = 'qh-calendar-menu';
export const CALENDAR_SEARCH_INPUT: string = 'qh-calendar-search';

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
  @Param palette: string | undefined = undefined;
  @Param menuOpen: boolean = false;
  @Event onMenu: () => void = () => {};
  @Event onPrevious: () => void = () => {};
  @Event onNext: () => void = () => {};
  @Event onMenuVisibilityChange: (visible: boolean) => void = () => {};
  @Event onToday: () => void = () => {};
  @Event onPickDate: () => void = () => {};
  @Event onToggleSearch: () => void = () => {};
  @Event onOpenFilter: () => void = () => {};
  @Event onSelectMode: (mode: string) => void = () => {};
  @Event onSelectMonthStyle: (style: string) => void = () => {};
  @Event onSelectWeekGrid: (grid: boolean) => void = () => {};
  @Event onQueryChange: (query: string) => void = (query: string) => {};

  private title(): string {
    return calendarPageTitle(this.selectedDate, this.viewMode, this.largeFont);
  }

  private subtitle(): string {
    return calendarPageSubtitle(this.viewMode, this.pendingCount, this.largeFont);
  }

  private menuItems(): QhMenuItem[] {
    const items: QhMenuItem[] = [
      { id: 'today', label: '回到今天', icon: 'today', action: () => { this.onToday(); } },
      {
        id: 'date', label: '选择日期', icon: 'calendar', transfersFocus: true,
        action: () => { this.onPickDate(); }
      },
      {
        id: 'search', label: this.searchOpen ? '关闭搜索' : '搜索任务', icon: this.searchOpen ? 'close' : 'search',
        transfersFocus: !this.searchOpen, action: () => { this.onToggleSearch(); }
      }
    ];
    if (!this.searchOpen) {
      items.push({
        id: 'filter', label: '筛选', icon: 'filter', selected: this.filterActive, transfersFocus: true,
        action: () => { this.onOpenFilter(); }
      });
    }
    items.push({
      id: 'display', label: '视图与显示', icon: 'list', value: `${CalendarViewMode.label(this.viewMode)}视图`,
      sectionStart: true, opensSubmenu: true
    });
    return items;
  }

  private displayItems(): QhMenuItem[] {
    const items: QhMenuItem[] = calendarViewMenuModes().map((mode: string): QhMenuItem => ({
      id: mode, label: `${CalendarViewMode.label(mode)}视图`, selected: mode === this.viewMode,
      action: () => { this.onSelectMode(mode); }
    }));
    if (this.viewMode === CalendarViewMode.month) {
      items.push({
        id: 'simple-month', label: '简约月历', selected: this.monthStyle === CalendarMonthStyle.simple,
        sectionTitle: '月历显示', action: () => { this.onSelectMonthStyle(CalendarMonthStyle.simple); }
      }, {
        id: 'schedule-month', label: '日程月历', selected: this.monthStyle === CalendarMonthStyle.schedule,
        action: () => { this.onSelectMonthStyle(CalendarMonthStyle.schedule); }
      });
    } else if (this.viewMode === CalendarViewMode.week) {
      items.push({
        id: 'week-grid', label: '周网格', selected: this.weekGrid,
        sectionTitle: '周显示', action: () => { this.onSelectWeekGrid(true); }
      }, {
        id: 'week-list', label: '周列表', selected: !this.weekGrid,
        action: () => { this.onSelectWeekGrid(false); }
      });
    }
    return items;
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
    QhMenu({
      triggerId: CALENDAR_MENU_TRIGGER,
      triggerLabel: '日历视图与更多',
      statusLabel: this.filterActive ? '筛选已启用' : '',
      dark: this.dark,
      largeFont: this.largeFont,
      palette: this.palette,
      open: this.menuOpen,
      items: this.menuItems(),
      submenuTitle: '视图与显示',
      submenuItems: this.displayItems(),
      onVisibilityChange: this.onMenuVisibilityChange
    })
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
        focusId: CALENDAR_SEARCH_INPUT,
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

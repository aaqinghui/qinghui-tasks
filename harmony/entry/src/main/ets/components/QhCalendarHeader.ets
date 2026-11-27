import { qhAppearance, qhOrder, qhRole } from '../theme/AppearanceTheme';
import {
  QhBorder,
  QhSpacing,
  QhType,
  QhWeights,
  qhAccentContent,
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
import { QhIconButton } from './QhPrimitives';

export const CALENDAR_MENU_TRIGGER: string = 'qh-calendar-menu';

@ComponentV2
export struct QhCalendarPageHeader {
  @Provider('qhAppearancePage') appearancePage: string = 'calendar';
  @Param selectedDate: string = '';
  @Param viewMode: string = CalendarViewMode.month;
  @Param monthStyle: string = CalendarMonthStyle.schedule;
  @Param weekGrid: boolean = true;
  @Param pendingCount: number = 0;
  @Param filterActive: boolean = false;
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param palette: string | undefined = undefined;
  @Param menuOpen: boolean = false;
  @Param externalLoading: boolean = false;
  @Param externalMessage: string = '';
  @Event onRetryExternal: () => void = () => {};
  @Event onMenu: () => void = () => {};
  @Event onPrevious: () => void = () => {};
  @Event onNext: () => void = () => {};
  @Event onMenuVisibilityChange: (visible: boolean) => void = () => {};
  @Event onToday: () => void = () => {};
  @Event onPickDate: () => void = () => {};
  @Event onSearch: () => void = () => {};
  @Event onOpenFilter: () => void = () => {};
  @Event onSelectMode: (mode: string) => void = () => {};
  @Event onSelectMonthStyle: (style: string) => void = () => {};
  @Event onSelectWeekGrid: (grid: boolean) => void = () => {};

  private title(): string {
    return calendarPageTitle(this.selectedDate, this.viewMode, this.largeFont);
  }

  private inlineSummary(): boolean {
    return this.viewMode !== CalendarViewMode.month || qhOrder('calendar')[0] === 'summary';
  }

  private subtitle(): string {
    return calendarPageSubtitle(this.viewMode, this.pendingCount, this.largeFont);
  }

  private showExternalStatus(): boolean {
    return this.viewMode === CalendarViewMode.month && (this.externalLoading || this.externalMessage.length > 0);
  }

  private menuItems(): QhMenuItem[] {
    const items: QhMenuItem[] = [
      { id: 'today', label: '回到今天', icon: 'today', action: () => { this.onToday(); } },
      {
        id: 'date', label: '选择日期', icon: 'calendar', transfersFocus: true,
        action: () => { this.onPickDate(); }
      },
      {
        id: 'search', label: '搜索任务', icon: 'search', transfersFocus: true,
        action: () => { this.onSearch(); }
      },
      {
        id: 'filter', label: '筛选', icon: 'filter', selected: this.filterActive, transfersFocus: true,
        action: () => { this.onOpenFilter(); }
      },
      {
        id: 'display', label: '视图与显示', icon: 'list', value: `${CalendarViewMode.label(this.viewMode)}视图`,
        sectionStart: true, opensSubmenu: true
      }
    ];
    if (this.showExternalStatus() && !this.externalLoading) {
      items.push({
        id: 'retry-external', label: '重试外部日历', icon: 'refresh', sectionTitle: this.externalMessage,
        action: this.onRetryExternal
      });
    }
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
  subtitleLine() {
    if (this.showExternalStatus() && !this.externalLoading) {
      Text('外部日历 · 重试')
        .width('100%')
        .fontSize(QhType.labelMediumSize)
        .lineHeight(QhType.labelMediumLine)
        .fontColor(qhAccentContent(qhColors(this.dark), this.dark))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .focusable(true)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText(`${this.externalMessage}，重试外部日历`)
        .onClick(this.onRetryExternal)
    } else if (this.showExternalStatus() || this.inlineSummary()) {
      Text(this.showExternalStatus() ? '正在更新外部日历…' : this.subtitle())
        .width('100%')
        .fontSize(QhType.labelMediumSize)
        .lineHeight(QhType.labelMediumLine)
        .fontColor(qhColors(this.dark).mutedStrong)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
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
        .maxLines(this.viewMode === CalendarViewMode.week ? 2 : 1)
        .textOverflow({
          overflow: this.viewMode === CalendarViewMode.week
            ? TextOverflow.Clip
            : TextOverflow.Ellipsis
        })
        .textAlign(centered ? TextAlign.Center : TextAlign.Start)
      if (!this.largeFont) {
        this.subtitleLine()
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
      this.titleBlock(qhAppearance('calendar').layout('title') === 'centre')
      this.navigationButton('chevron_right', '下一个时间段', () => {
        this.onNext();
      })
      this.moreButton()
    }
    .width('100%')
    .height(this.viewMode === CalendarViewMode.week ? 80 : 64)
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
        this.titleBlock(qhAppearance('calendar').layout('title') === 'centre')
        this.navigationButton('chevron_right', '下一个时间段', () => {
          this.onNext();
        })
      }
      .width('100%')
      .constraintSize({ minHeight: 56 })
      .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs })
      .alignItems(VerticalAlign.Center)
      Row() {
        Column() {
          this.subtitleLine()
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        this.moreButton()
      }
      .width('100%')
      .constraintSize({ minHeight: 48 })
      .padding({ left: QhSpacing.lg, right: QhSpacing.xxs })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
  }

  build() {
    Column() {
      if (this.largeFont) {
        this.largeHeader()
      } else {
        this.normalHeader()
      }
      Row()
        .width('100%')
        .height(QhBorder.hairline)
        .backgroundColor(qhColors(this.dark).line)
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('calendar', 'top').radius)
  }
}

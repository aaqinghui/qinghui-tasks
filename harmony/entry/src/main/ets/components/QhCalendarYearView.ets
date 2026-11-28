import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import { appearanceYearColumns } from '../theme/AppearanceLayouts';
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  QhBorder,
  QhMotion,
  QhSpacing,
  QhType,
  QhWeights,
  qhAccentContent,
  qhColors
} from '../theme/QinghuiTheme';
import {
  weekdayMondayFirst
} from '../data/CalendarMatrixLogic';
import { addDaysIso, daysInMonth } from '../data/RepeatProjection';
import {
  buildCalendarYear,
  CalendarYearData,
  CalendarYearMonth
} from '../data/CalendarViewLogic';
import { Task, TaskCategory } from '../data/TaskModels';

@ComponentV2
export struct QhCalendarYearView {
  @Param largeFont: boolean = false;
  @Local viewportWidth: number = 390;
  @Local focusedMonth: string = '';

  private tracks(): string {
    return appearanceYearColumns(qhAppearance('calendar').layout('month'), this.viewportWidth, this.largeFont) === 2
      ? '1fr 1fr' : '1fr 1fr 1fr';
  }
  @Param tasks: Task[] = [];
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param categories: TaskCategory[] = [];
  @Param selectedDate: string = '';
  @Param today: string = '';
  @Param categoryId: string = 'all';
  @Param dark: boolean = false;
  @Event onShiftYear: (delta: number) => void = (delta: number) => {};
  @Event onToday: () => void = () => {};
  @Event onOpenMonth: (month: string) => void = (month: string) => {};
  @Local swipeOffset: number = 0;
  @Local swipeActive: boolean = false;

  private yearNumber(): number {
    return Number(this.selectedDate.substring(0, 4));
  }

  @Computed
  get yearData(): CalendarYearData {
    return buildCalendarYear(this.tasks, this.yearNumber(), this.categoryId, true, this.externalEvents);
  }

  private monthCells(month: CalendarYearMonth): string[] {
    const first = `${month.month}-01`;
    const year = Number(month.month.substring(0, 4));
    const monthNumber = Number(month.month.substring(5, 7));
    const offset = weekdayMondayFirst(first);
    const length = daysInMonth(year, monthNumber);
    const cells: string[] = [];
    for (let index = 0; index < 42; index += 1) {
      const day = index - offset + 1;
      cells.push(day >= 1 && day <= length ? addDaysIso(first, day - 1) : '');
    }
    return cells;
  }

  private hasTask(month: CalendarYearMonth, date: string): boolean {
    if (date.length === 0) {
      return false;
    }
    const day = Number(date.substring(8, 10)) - 1;
    return day >= 0 && day < month.taskDays.length && month.taskDays[day];
  }

  private taskColor(month: CalendarYearMonth, date: string): string {
    if (date.length === 0) {
      return qhColors(this.dark).line;
    }
    const day = Number(date.substring(8, 10)) - 1;
    const sourceColor = day >= 0 && day < month.taskColors.length ? month.taskColors[day] : '';
    return sourceColor.length > 0
      ? sourceColor
      : qhRoleColors(this.dark, 'calendar', 'date').primary;
  }

  private finishSwipe(offset: number): void {
    this.swipeActive = false;
    this.swipeOffset = 0;
    if (Math.abs(offset) >= 54) {
      this.onShiftYear(offset < 0 ? 1 : -1);
    }
  }

  @Builder
  monthCell(month: CalendarYearMonth) {
    Column({ space: QhSpacing.xs }) {
      Row() {
        Text(month.title)
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(this.selectedDate.substring(0, 7) === month.month
            ? qhAccentContent(qhRoleColors(this.dark, 'calendar', 'date'), this.dark)
            : qhColors(this.dark).ink)
          .maxFontScale(1.3)
        Blank()
        Text(`${month.taskCount}`)
          .fontSize(QhType.labelMediumSize)
          .fontColor(month.taskCount > 0 ? qhRoleColors(this.dark, 'calendar', 'date').primary : qhColors(this.dark).muted)
          .maxFontScale(1.3)
      }
      .width('100%')
      Grid() {
        ForEach(this.monthCells(month), (date: string, index: number) => {
          GridItem() {
            Stack({ alignContent: Alignment.Center }) {
              Row()
                .width(this.hasTask(month, date) ? 6 : 4)
                .height(this.hasTask(month, date) ? 6 : 4)
                .borderRadius(3)
                .backgroundColor(this.hasTask(month, date)
                  ? this.taskColor(month, date)
                  : qhColors(this.dark).line)
            }
            .width('100%')
            .height(7)
          }
        }, (date: string, index: number) => `${month.month}-dot-${index}`)
      }
      .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
      .rowsGap(2)
      .columnsGap(0)
      .height(54)
      .width('100%')
    }
    .width('100%')
    .constraintSize({ minHeight: 101 })
    .padding({ left: QhSpacing.xs, right: QhSpacing.xs, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .backgroundColor(this.selectedDate.substring(0, 7) === month.month
      ? qhRoleColors(this.dark, 'calendar', 'date').primarySoft : qhColors(this.dark).surface)
    .border({
      width: this.focusedMonth === month.month ? QhBorder.focus : 0,
      color: qhAccentContent(qhRoleColors(this.dark, 'calendar', 'date'), this.dark)
    })
    .borderRadius(qhRole('calendar', 'card').radius)
    .focusable(true)
    .onFocus(() => { this.focusedMonth = month.month; })
    .onBlur(() => {
      if (this.focusedMonth === month.month) { this.focusedMonth = ''; }
    })
    .onClick(() => {
      this.onOpenMonth(month.month);
    })
    .accessibilitySelected(this.selectedDate.substring(0, 7) === month.month)
    .accessibilityText(`${month.title}，${month.taskCount} 项日程，打开月视图`)
  }

  @Builder
  yearGrid() {
    Column() {
      Grid() {
        ForEach(this.yearData.months, (month: CalendarYearMonth) => {
          GridItem() {
            this.monthCell(month)
          }
        }, (month: CalendarYearMonth) => month.month)
      }
      .columnsTemplate(this.tracks())
      .columnsGap(qhRole('calendar', 'card').gap)
      .rowsGap(qhRole('calendar', 'card').gap)
      .layoutWeight(1)
      .width('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({
      left: QhSpacing.xs,
      right: QhSpacing.xs,
      top: QhSpacing.xs,
      bottom: QhSpacing.xs
    })
  }

  build() {
    Column({ space: QhSpacing.xs }) {
      this.yearGrid()
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_old: Area, area: Area) => { this.viewportWidth = Number(area.width); })
    .translate({ x: this.swipeOffset })
    .animation({ duration: this.swipeActive ? 0 : QhMotion.standardMs, curve: Curve.EaseOut })
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 12 })
        .onActionStart(() => {
          this.swipeActive = true;
        })
        .onActionUpdate((event: GestureEvent) => {
          this.swipeOffset = event.offsetX;
        })
        .onActionEnd((event: GestureEvent) => {
          this.finishSwipe(event.offsetX);
        })
        .onActionCancel(() => {
          this.swipeActive = false;
          this.swipeOffset = 0;
        })
    )
  }
}

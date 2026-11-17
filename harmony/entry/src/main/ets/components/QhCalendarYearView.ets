import {
  QhBorder,
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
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
import { QhEmptyState } from './QhBusiness';
import {
  QhIconButton,
  QhTextButton
} from './QhPrimitives';

@ComponentV2
export struct QhCalendarYearView {
  @Param tasks: Task[] = [];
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

  private yearData(): CalendarYearData {
    return buildCalendarYear(this.tasks, this.yearNumber(), this.categoryId);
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

  private finishSwipe(offset: number): void {
    this.swipeActive = false;
    this.swipeOffset = 0;
    if (Math.abs(offset) >= 54) {
      this.onShiftYear(offset < 0 ? 1 : -1);
    }
  }

  @Builder
  header() {
    Row({ space: QhSpacing.xs }) {
      QhIconButton({
        icon: 'chevron_left',
        label: '上一年',
        dark: this.dark,
        onTap: () => {
          this.onShiftYear(-1);
        }
      })
      Column({ space: 1 }) {
        Text(`${this.yearNumber()}年`)
          .fontSize(QhType.titleLargeSize)
          .minFontSize(13)
          .maxFontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
        Text(this.yearData().totalTasks === 0
          ? '本年暂无任务'
          : `本年 ${this.yearData().totalTasks} 项日程`)
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(1)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      QhTextButton({
        label: '今天',
        dark: this.dark,
        onTap: () => {
          this.onToday();
        }
      })
      QhIconButton({
        icon: 'chevron_right',
        label: '下一年',
        dark: this.dark,
        onTap: () => {
          this.onShiftYear(1);
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  monthCard(month: CalendarYearMonth) {
    Column({ space: QhSpacing.xs }) {
      Row() {
        Text(month.title)
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxFontScale(1.3)
        Blank()
        Text(`${month.taskCount}`)
          .fontSize(QhType.labelMediumSize)
          .fontColor(month.taskCount > 0 ? qhColors(this.dark).primary : qhColors(this.dark).muted)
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
                  ? qhColors(this.dark).primary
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
      .height(52)
      .width('100%')
    }
    .width('100%')
    .height(112)
    .padding(QhSpacing.xs)
    .backgroundColor(this.selectedDate.substring(0, 7) === month.month
      ? qhColors(this.dark).primarySoft
      : qhColors(this.dark).surface)
    .border({
      width: this.selectedDate.substring(0, 7) === month.month ? 1.5 : QhBorder.hairline,
      color: this.selectedDate.substring(0, 7) === month.month
        ? qhColors(this.dark).primary
        : qhColors(this.dark).line
    })
    .borderRadius(QhRadius.md)
    .onClick(() => {
      this.onOpenMonth(month.month);
    })
    .accessibilityText(`${month.title}，${month.taskCount} 项日程，打开月视图`)
  }

  @Builder
  yearGrid() {
    Scroll() {
      Column({ space: QhSpacing.xs }) {
        Grid() {
          ForEach(this.yearData().months, (month: CalendarYearMonth) => {
            GridItem() {
              this.monthCard(month)
            }
          }, (month: CalendarYearMonth) => month.month)
        }
        .columnsTemplate('1fr 1fr 1fr')
        .columnsGap(QhSpacing.xs)
        .rowsGap(QhSpacing.xs)
        .height(4 * 112 + 3 * QhSpacing.xs)
        .width('100%')
        Row().height(84)
      }
      .width('100%')
      .padding({ left: QhSpacing.xs, right: QhSpacing.xs, top: QhSpacing.xs })
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  build() {
    Column({ space: QhSpacing.xs }) {
      this.header()
      if (this.yearData().totalTasks === 0) {
        Column() {
          QhEmptyState({
            dark: this.dark,
            title: '这一年没有安排',
            body: '切换年份，或从某个月开始添加日程。',
            iconKind: 'event_note',
            emptyHeight: 260
          })
        }
        .layoutWeight(1)
        .width('100%')
      } else {
        this.yearGrid()
      }
    }
    .width('100%')
    .height('100%')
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

import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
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
  buildCalendarMonth,
  CalendarCellData,
  CalendarMonthData,
  CalendarWeekData
} from '../data/CalendarMatrixLogic';
import { Task, TaskCategory } from '../data/TaskModels';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import { externalEventsForDate } from '../data/ExternalCalendarLogic';

@ComponentV2
export struct QhCalendarSimpleMonthGrid {
  @Param tasks: Task[] = [];
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param categories: TaskCategory[] = [];
  @Param month: string = '';
  @Param selectedDate: string = '';
  @Param today: string = '';
  @Param dark: boolean = false;
  @Event onSelectDate: (date: string) => void = (date: string) => {};
  @Event onShiftMonth: (delta: number) => void = (delta: number) => {};
  @Local swipeOffset: number = 0;
  @Local swipeActive: boolean = false;

  private categoryColor(categoryId: string): string {
    for (let index = 0; index < this.categories.length; index += 1) {
      if (this.categories[index].id === categoryId) {
        return this.categories[index].color;
      }
    }
    return qhColors(this.dark).green;
  }

  private cellColors(cell: CalendarCellData): string[] {
    const colors: string[] = [];
    cell.tasks.forEach((task: Task) => {
      colors.push(this.categoryColor(task.categoryId));
    });
    externalEventsForDate(this.externalEvents, cell.date).forEach(
      (event: ExternalCalendarEvent) => {
        colors.push(event.calendarColor);
      }
    );
    return colors.slice(0, 3);
  }

  private monthData(): CalendarMonthData {
    return buildCalendarMonth(this.tasks, this.month, this.selectedDate, this.today);
  }

  private finishSwipe(offset: number): void {
    this.swipeActive = false;
    this.swipeOffset = 0;
    if (Math.abs(offset) >= 54) {
      this.onShiftMonth(offset < 0 ? 1 : -1);
    }
  }

  @Builder
  categoryDots(cell: CalendarCellData) {
    Row({ space: 2 }) {
      if (this.cellColors(cell).length > 0) {
        Text('●')
          .fontSize(7)
          .fontColor(this.cellColors(cell)[0])
          .height(12)
          .maxLines(1)
      }
      if (this.cellColors(cell).length > 1) {
        Text('●')
          .fontSize(7)
          .fontColor(this.cellColors(cell)[1])
          .height(12)
          .maxLines(1)
      }
      if (this.cellColors(cell).length > 2) {
        Text('●')
          .fontSize(7)
          .fontColor(this.cellColors(cell)[2])
          .height(12)
          .maxLines(1)
      }
    }
    .width('100%')
    .height(8)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  weekdayHeader() {
    Row() {
      ForEach(['一', '二', '三', '四', '五', '六', '日'], (label: string) => {
        Text(label)
          .layoutWeight(1)
          .height(28)
          .fontSize(QhType.labelMediumSize)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).mutedStrong)
          .textAlign(qhAppearance('calendar').layout('month') === 'left' ? TextAlign.Start : TextAlign.Center)
          .padding({ left: qhAppearance('calendar').layout('month') === 'left' ? QhSpacing.xxs : 0 })
      }, (label: string) => label)
    }
    .width('100%')
    .height(28)
  }

  @Builder
  monthCell(cell: CalendarCellData) {
    Column({ space: 2 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (cell.isSelected) {
          Row()
            .width(26)
            .height(26)
            .borderRadius(qhRole('calendar', 'date').radius)
            .backgroundColor(qhRoleColors(this.dark, 'calendar', 'date').primary)
        } else if (cell.isToday) {
          Row()
            .width(26)
            .height(26)
            .borderRadius(qhRole('calendar', 'date').radius)
            .border({ width: QhBorder.focus, color: qhRoleColors(this.dark, 'calendar', 'date').primary })
        }
        Text(`${cell.dayOfMonth}`)
          .fontSize(QhType.labelLargeSize)
          .fontWeight(cell.isSelected || cell.isToday ? QhWeights.semibold : QhWeights.regular)
          .fontColor(cell.isSelected
            ? qhRoleColors(this.dark, 'calendar', 'date').onPrimary
            : (cell.inMonth ? qhColors(this.dark).ink : qhColors(this.dark).muted))
      }
      .width(28)
      .height(26)
      if (cell.inMonth) {
        this.categoryDots(cell)
      } else {
        Row().height(8)
      }
    }
    .alignItems(qhAppearance('calendar').layout('month') === 'left' ? HorizontalAlign.Start : HorizontalAlign.Center)
    .layoutWeight(1)
    .height('100%')
    .padding(2)
    .backgroundColor(cell.isSelected ? qhColors(this.dark).primarySoft : qhColors(this.dark).surface)
    .border({
      width: { bottom: QhBorder.hairline, right: QhBorder.hairline },
      color: qhColors(this.dark).line
    })
    .onClick(() => {
      this.onSelectDate(cell.date);
    })
    .accessibilityText(
      `${cell.date}，${cell.tasks.length +
        externalEventsForDate(this.externalEvents, cell.date).length} 项日程`
    )
  }

  @Builder
  weeks() {
    Column() {
      ForEach(this.monthData().weeks, (week: CalendarWeekData, weekIndex: number) => {
        Row() {
          ForEach(week.cells, (cell: CalendarCellData) => {
            this.monthCell(cell)
          }, (cell: CalendarCellData) => cell.date)
        }
        .width('100%')
        .layoutWeight(1)
      }, (week: CalendarWeekData, index: number) => `simple-${this.monthData().month}-${index}`)
    }
    .width('100%')
    .layoutWeight(1)
  }

  build() {
    Column() {
      this.weekdayHeader()
      this.weeks()
    }
    .width('100%')
    .height('100%')
    .padding(QhSpacing.xs)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('calendar', 'card').radius)
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
    .clip(true)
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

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
  CalendarCellData,
  CalendarMonthData,
  CalendarWeekData
} from '../data/CalendarMatrixLogic';
import { Task, TaskCategory } from '../data/TaskModels';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import { externalEventsForDate } from '../data/ExternalCalendarLogic';

@ComponentV2
export struct QhCalendarSimpleMonthGrid {
  @Param monthData: CalendarMonthData = new CalendarMonthData();
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param categories: TaskCategory[] = [];
  @Param selectedDate: string = '';
  @Param dark: boolean = false;
  @Param showLunar: boolean = false;
  @Param showHolidays: boolean = false;
  @Param largeFont: boolean = false;
  @Event onSelectDate: (date: string) => void = (date: string) => {};

  private annotationsEnabled(): boolean {
    return this.showLunar || this.showHolidays;
  }

  private dateSize(): number {
    if (!this.annotationsEnabled()) {
      return 28;
    }
    return this.largeFont ? 40 : 34;
  }

  private dateCircleSize(): number {
    return this.annotationsEnabled() && this.largeFont ? 32 : 26;
  }

  private secondaryColor(cell: CalendarCellData): string {
    if (!cell.inMonth) {
      return qhColors(this.dark).muted;
    }
    if (cell.statutoryHoliday) {
      return qhColors(this.dark).holidayRed;
    }
    return cell.holidayName.length > 0
      ? qhColors(this.dark).ink
      : qhColors(this.dark).mutedStrong;
  }

  private badgeColor(badge: string): string {
    return badge === '休'
      ? qhColors(this.dark).holidayRed
      : qhColors(this.dark).mutedStrong;
  }

  private cellAccessibilityText(cell: CalendarCellData): string {
    let text = cell.date;
    if (cell.lunarText.length > 0) {
      text += `，${cell.lunarText}`;
    }
    if (cell.dayBadge.length > 0) {
      text += `，${cell.dayBadge}`;
    }
    return text + `，${cell.tasks.length +
      externalEventsForDate(this.externalEvents, cell.date).length} 项日程`;
  }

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
          .textAlign(qhAppearance('calendar').explicitMonthLeft() ? TextAlign.Start : TextAlign.Center)
          .padding({ left: qhAppearance('calendar').explicitMonthLeft() ? QhSpacing.xxs : 0 })
      }, (label: string) => label)
    }
    .width('100%')
    .height(28)
  }

  @Builder
  monthCell(cell: CalendarCellData) {
    Column({ space: this.annotationsEnabled() ? 1 : 2 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (cell.date === this.selectedDate) {
          Row()
            .width(this.dateCircleSize())
            .height(this.dateCircleSize())
            .borderRadius(qhRole('calendar', 'date').customRadius ? qhRole('calendar', 'date').radius : 13)
            .backgroundColor(qhRoleColors(this.dark, 'calendar', 'date').primary)
        } else if (cell.isToday) {
          Row()
            .width(this.dateCircleSize())
            .height(this.dateCircleSize())
            .borderRadius(qhRole('calendar', 'date').customRadius ? qhRole('calendar', 'date').radius : 13)
            .border({ width: QhBorder.focus, color: qhRoleColors(this.dark, 'calendar', 'date').primary })
        }
        Text(`${cell.dayOfMonth}`)
          .fontSize(QhType.labelLargeSize)
          .maxFontScale(this.annotationsEnabled() ? 1.6 : 2.0)
          .fontWeight(cell.date === this.selectedDate || cell.isToday ? QhWeights.semibold : QhWeights.regular)
          .fontColor(cell.date === this.selectedDate
            ? qhRoleColors(this.dark, 'calendar', 'date').onPrimary
            : (cell.inMonth ? qhColors(this.dark).ink : qhColors(this.dark).muted))
        if (cell.dayBadge.length > 0) {
          Text(cell.dayBadge)
            .width(9)
            .position({ x: this.dateSize() - 9, y: 0 })
            .fontSize(9)
            .maxFontScale(1.0)
            .fontWeight(QhWeights.bold)
            .textAlign(TextAlign.Center)
            .fontColor(this.badgeColor(cell.dayBadge))
        }
      }
      .width(this.dateSize())
      .height(this.dateSize())
      if (cell.lunarText.length > 0) {
        Text(cell.lunarText)
          .width('100%')
          .fontSize(10)
          .maxFontScale(1.25)
          .fontColor(this.secondaryColor(cell))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(qhAppearance('calendar').explicitMonthLeft() ? TextAlign.Start : TextAlign.Center)
      }
      if (cell.inMonth) {
        this.categoryDots(cell)
      } else {
        Row().height(8)
      }
    }
    .alignItems(qhAppearance('calendar').explicitMonthLeft() ? HorizontalAlign.Start : HorizontalAlign.Center)
    .layoutWeight(1)
    .height('100%')
    .padding(2)
    .backgroundColor(cell.date === this.selectedDate ? qhColors(this.dark).primarySoft : qhColors(this.dark).surface)
    .border({
      width: { bottom: QhBorder.hairline },
      color: qhColors(this.dark).line
    })
    .onClick(() => {
      this.onSelectDate(cell.date);
    })
    .accessibilityText(this.cellAccessibilityText(cell))
  }

  @Builder
  weeks() {
    Column() {
      ForEach(this.monthData.weeks, (week: CalendarWeekData, weekIndex: number) => {
        Row() {
          ForEach(week.cells, (cell: CalendarCellData) => {
            this.monthCell(cell)
          }, (cell: CalendarCellData) => cell.date)
        }
        .width('100%')
        .layoutWeight(1)
      }, (week: CalendarWeekData, index: number) => `simple-${this.monthData.month}-${index}`)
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

  }
}

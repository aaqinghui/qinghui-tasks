import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { todayIso } from '../data/TaskLogic';
import { QhButton, QhIconButton, QhTextButton } from './QhPrimitives';

@ComponentV2
export struct QhDatePickerDialog {
  @Param dark: boolean = false;
  @Param initialDate: string = '2026-11-17';
  @Param today: string = todayIso();
  @Event onDismiss: () => void = () => {};
  @Event onSelect: (date: string) => void = (date: string) => {};
  @Local year: number = 2026;
  @Local month: number = 11;
  @Local selectedDay: number = 17;
  private weekLabels: string[] = ['一', '二', '三', '四', '五', '六', '日'];

  aboutToAppear(): void {
    const parts = this.initialDate.split('-');
    if (parts.length === 3) {
      const year = Number(parts[0]);
      const month = Number(parts[1]);
      const day = Number(parts[2]);
      if (year > 2000 && month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        this.year = year;
        this.month = month;
        this.selectedDay = day;
      }
    }
  }

  private calendarCells(): string[] {
    const firstWeekday = new Date(this.year, this.month - 1, 1).getDay();
    const offset = (firstWeekday + 6) % 7;
    const daysInMonth = new Date(this.year, this.month, 0).getDate();
    const cells: string[] = [];
    for (let index = 0; index < 42; index += 1) {
      const day = index - offset + 1;
      if (day >= 1 && day <= daysInMonth) {
        cells.push(`${day}`);
      } else {
        cells.push('');
      }
    }
    return cells;
  }

  private previousMonth(): void {
    if (this.month === 1) {
      this.month = 12;
      this.year -= 1;
    } else {
      this.month -= 1;
    }
    this.selectedDay = 1;
  }

  private nextMonth(): void {
    if (this.month === 12) {
      this.month = 1;
      this.year += 1;
    } else {
      this.month += 1;
    }
    this.selectedDay = 1;
  }

  private formattedDate(): string {
    const month = this.month < 10 ? `0${this.month}` : `${this.month}`;
    const day = this.selectedDay < 10 ? `0${this.selectedDay}` : `${this.selectedDay}`;
    return `${this.year}-${month}-${day}`;
  }

  private isToday(day: number): boolean {
    const parts = this.today.split('-');
    return parts.length === 3 &&
      Number(parts[0]) === this.year &&
      Number(parts[1]) === this.month &&
      Number(parts[2]) === day;
  }

  build() {
    Column({ space: QhSpacing.md }) {
      Row() {
        Text('选择日期')
          .layoutWeight(1)
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        QhIconButton({
          icon: 'close',
          dark: this.dark,
          onTap: () => {
            this.onDismiss();
          }
        })
      }
      .width('100%')
      Row({ space: QhSpacing.xs }) {
        QhIconButton({
          icon: 'chevron_left',
          dark: this.dark,
          onTap: () => {
            this.previousMonth();
          }
        })
        Text(`${this.year}年${this.month}月`)
          .layoutWeight(1)
          .fontSize(QhType.titleMediumSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .textAlign(TextAlign.Center)
        QhIconButton({
          icon: 'chevron_right',
          dark: this.dark,
          onTap: () => {
            this.nextMonth();
          }
        })
      }
      .width('100%')
      Row() {
        ForEach(this.weekLabels, (label: string) => {
          Text(label)
            .layoutWeight(1)
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).muted)
            .textAlign(TextAlign.Center)
        }, (label: string) => label)
      }
      .width('100%')
      Grid() {
        ForEach(this.calendarCells(), (day: string, index: number) => {
          GridItem() {
            Stack({ alignContent: Alignment.Center }) {
              if (day.length > 0) {
                Row()
                  .width(38)
                  .height(38)
                  .borderRadius(19)
                  .backgroundColor(Number(day) === this.selectedDay
                    ? qhColors(this.dark).primary
                    : qhColors(this.dark).transparent)
                  .border({
                    width: this.isToday(Number(day)) && Number(day) !== this.selectedDay ? 1 : 0,
                    color: qhColors(this.dark).primary
                  })
                Text(day)
                  .fontSize(QhType.bodyMediumSize)
                  .fontWeight(Number(day) === this.selectedDay ? QhWeights.semibold : QhWeights.regular)
                  .fontColor(Number(day) === this.selectedDay
                    ? qhColors(this.dark).onPrimary
                    : qhColors(this.dark).ink)
              }
            }
            .width('100%')
            .height(38)
            .onClick(() => {
              if (day.length > 0) {
                this.selectedDay = Number(day);
              }
            })
            .accessibilityText(day.length > 0 ? `${this.year}年${this.month}月${day}日` : '')
          }
        }, (day: string, index: number) => `${index}-${day}`)
      }
      .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
      .rowsGap(4)
      .columnsGap(2)
      .height(248)
      .width('100%')
      Text(this.formattedDate())
        .width('100%')
        .fontSize(QhType.bodySmallSize)
        .fontColor(qhColors(this.dark).primary)
        .textAlign(TextAlign.Center)
      Row({ space: QhSpacing.xs }) {
        QhTextButton({
          label: '不设日期',
          dark: this.dark,
          onTap: () => {
            this.onSelect('');
          }
        })
        Blank()
        QhTextButton({
          label: '取消',
          dark: this.dark,
          onTap: () => {
            this.onDismiss();
          }
        })
        QhButton({
          label: '完成',
          tone: 'primary',
          dark: this.dark,
          onTap: () => {
            this.onSelect(this.formattedDate());
          }
        })
      }
      .width('100%')
    }
    .width('86%')
    .constraintSize({ maxWidth: 360 })
    .padding(QhSpacing.lg)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.xl)
    .shadow({ radius: 12, color: qhColors(this.dark).shadowStrong, offsetX: 0, offsetY: 6 })
  }
}

@ComponentV2
export struct QhTimePickerDialog {
  @Param dark: boolean = false;
  @Param initialTime: string = '18:30';
  @Event onDismiss: () => void = () => {};
  @Event onSelect: (time: string) => void = (time: string) => {};
  @Local hourIndex: number = 18;
  @Local minuteIndex: number = 30;

  private hourValues(): string[] {
    const values: string[] = [];
    for (let index = 0; index < 24; index += 1) {
      values.push(index < 10 ? `0${index}` : `${index}`);
    }
    return values;
  }

  private minuteValues(): string[] {
    const values: string[] = [];
    for (let index = 0; index < 60; index += 1) {
      values.push(index < 10 ? `0${index}` : `${index}`);
    }
    return values;
  }

  private formattedTime(): string {
    const hour = this.hourIndex < 10 ? `0${this.hourIndex}` : `${this.hourIndex}`;
    const minute = this.minuteIndex < 10 ? `0${this.minuteIndex}` : `${this.minuteIndex}`;
    return `${hour}:${minute}`;
  }

  aboutToAppear(): void {
    const parts = this.initialTime.split(':');
    if (parts.length === 2) {
      const hour = Number(parts[0]);
      const minute = Number(parts[1]);
      if (hour >= 0 && hour <= 23) {
        this.hourIndex = hour;
      }
      if (minute >= 0 && minute <= 59) {
        this.minuteIndex = minute;
      }
    }
  }

  private updateHour(index: number | number[]): void {
    if (typeof index === 'number') {
      this.hourIndex = index;
    }
  }

  private updateMinute(index: number | number[]): void {
    if (typeof index === 'number') {
      this.minuteIndex = index;
    }
  }

  build() {
    Column({ space: QhSpacing.md }) {
      Row() {
        Text('选择时间')
          .layoutWeight(1)
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        QhIconButton({
          icon: 'close',
          dark: this.dark,
          onTap: () => {
            this.onDismiss();
          }
        })
      }
      .width('100%')
      Row({ space: QhSpacing.sm }) {
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width('100%')
            .height(44)
            .borderRadius(QhRadius.md)
            .backgroundColor(qhColors(this.dark).primarySoft)
          TextPicker({ range: this.hourValues(), selected: this.hourIndex })
            .width('100%')
            .height(160)
            .backgroundColor(qhColors(this.dark).transparent)
            .textStyle({ color: qhColors(this.dark).muted, font: { size: 15, weight: QhWeights.regular } })
            .selectedTextStyle({ color: qhColors(this.dark).ink, font: { size: 19, weight: QhWeights.bold } })
            .divider(null)
            .onChange((value: string | string[], index: number | number[]) => {
              this.updateHour(index);
            })
        }
        .width(86)
        Text(':')
          .fontSize(QhType.headlineSize)
          .fontWeight(QhWeights.bold)
          .fontColor(qhColors(this.dark).ink)
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width('100%')
            .height(44)
            .borderRadius(QhRadius.md)
            .backgroundColor(qhColors(this.dark).primarySoft)
          TextPicker({ range: this.minuteValues(), selected: this.minuteIndex })
            .width('100%')
            .height(160)
            .backgroundColor(qhColors(this.dark).transparent)
            .textStyle({ color: qhColors(this.dark).muted, font: { size: 15, weight: QhWeights.regular } })
            .selectedTextStyle({ color: qhColors(this.dark).ink, font: { size: 19, weight: QhWeights.bold } })
            .divider(null)
            .onChange((value: string | string[], index: number | number[]) => {
              this.updateMinute(index);
            })
        }
        .width(86)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      Text(this.formattedTime())
        .fontSize(QhType.titleLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).primary)
      Row({ space: QhSpacing.xs }) {
        Blank()
        QhTextButton({
          label: '取消',
          dark: this.dark,
          onTap: () => {
            this.onDismiss();
          }
        })
        QhButton({
          label: '完成',
          tone: 'primary',
          dark: this.dark,
          onTap: () => {
            this.onSelect(this.formattedTime());
          }
        })
      }
      .width('100%')
    }
    .width('78%')
    .constraintSize({ maxWidth: 340 })
    .padding(QhSpacing.lg)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.xl)
    .shadow({ radius: 12, color: qhColors(this.dark).shadowStrong, offsetX: 0, offsetY: 6 })
  }
}

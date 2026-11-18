import {
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { todayIso } from '../data/TaskLogic';
import { QhButton, QhIconButton, QhTextButton } from './QhPrimitives';

@ComponentV2
export struct QhDatePickerDialog {
  @Param dark: boolean = false;
  @Param initialDate: string = '2026-11-17';
  @Param today: string = todayIso();
  @Param showQuickDates: boolean = false;
  @Event onDismiss: () => void = () => {};
  @Event onSelect: (date: string) => void = (date: string) => {};
  @Local year: number = 2026;
  @Local month: number = 11;
  @Local selectedDay: number = 17;
  @Local swipeOffset: number = 0;
  @Local swipeActive: boolean = false;
  @Local calendarWidth: number = 0;
  @Local yearMonthOpen: boolean = false;
  @Local quickYear: number = 2026;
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
        this.selectedDay = Math.min(day, this.daysInMonth(year, month));
        this.quickYear = year;
      }
    }
  }

  private daysInMonth(year: number, month: number): number {
    return new Date(year, month, 0).getDate();
  }

  private calendarCells(year: number, month: number): string[] {
    const firstWeekday = new Date(year, month - 1, 1).getDay();
    const offset = (firstWeekday + 6) % 7;
    const days = this.daysInMonth(year, month);
    const cells: string[] = [];
    for (let index = 0; index < 42; index += 1) {
      const day = index - offset + 1;
      cells.push(day >= 1 && day <= days ? `${day}` : '');
    }
    return cells;
  }

  private setMonth(year: number, month: number): void {
    const normalized = year * 12 + month - 1;
    const nextYear = Math.floor(normalized / 12);
    const nextMonth = normalized - nextYear * 12 + 1;
    this.year = nextYear;
    this.month = nextMonth;
    this.selectedDay = Math.min(this.selectedDay, this.daysInMonth(nextYear, nextMonth));
  }

  private previousMonth(): void {
    this.setMonth(this.year, this.month - 1);
  }

  private nextMonth(): void {
    this.setMonth(this.year, this.month + 1);
  }

  private finishSwipe(offset: number, velocity: number): void {
    this.swipeActive = false;
    const width = Math.max(1, this.calendarWidth);
    const next = offset < -width * 0.22 || velocity < -300;
    const previous = offset > width * 0.22 || velocity > 300;
    const direction = next ? -1 : (previous ? 1 : 0);
    animateTo({
      duration: direction === 0 ? QhMotion.standardMs : QhMotion.emphasizedMs,
      curve: Curve.FastOutSlowIn,
      onFinish: () => {
        if (direction < 0) {
          this.nextMonth();
        } else if (direction > 0) {
          this.previousMonth();
        }
        this.swipeOffset = 0;
      }
    }, () => {
      this.swipeOffset = direction * width;
    });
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

  private isTodayInMonth(year: number, month: number, day: number): boolean {
    const parts = this.today.split('-');
    return parts.length === 3 &&
      Number(parts[0]) === year &&
      Number(parts[1]) === month &&
      Number(parts[2]) === day;
  }

  private adjacentMonth(delta: number): number[] {
    const index = this.year * 12 + this.month - 1 + delta;
    const year = Math.floor(index / 12);
    const month = index - year * 12 + 1;
    return [year, month];
  }

  private monthValues(): number[] {
    return [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12];
  }

  private yearChoices(): number[] {
    const values: number[] = [];
    for (let year = this.quickYear - 6; year <= this.quickYear + 6; year += 1) {
      values.push(year);
    }
    return values;
  }

  private openYearMonth(): void {
    this.quickYear = this.year;
    this.yearMonthOpen = true;
  }

  private chooseMonth(month: number): void {
    this.year = this.quickYear;
    this.month = month;
    this.selectedDay = Math.min(this.selectedDay, this.daysInMonth(this.year, this.month));
    this.yearMonthOpen = false;
  }

  private selectQuickDate(offset: number): void {
    const value = new Date(`${this.today}T12:00:00Z`);
    value.setUTCDate(value.getUTCDate() + offset);
    this.year = value.getUTCFullYear();
    this.month = value.getUTCMonth() + 1;
    this.selectedDay = value.getUTCDate();
  }

  private selectNextMonday(): void {
    const value = new Date(`${this.today}T12:00:00Z`);
    const weekday = value.getUTCDay();
    const offset = weekday === 1 ? 7 : (8 - weekday) % 7;
    this.selectQuickDate(offset);
  }

  @Builder
  quickDates() {
    Row({ space: QhSpacing.xs }) {
      QhTextButton({
        label: '今天',
        dark: this.dark,
        onTap: () => {
          this.selectQuickDate(0);
        }
      })
      QhTextButton({
        label: '明天',
        dark: this.dark,
        onTap: () => {
          this.selectQuickDate(1);
        }
      })
      QhTextButton({
        label: '下周一',
        dark: this.dark,
        onTap: () => {
          this.selectNextMonday();
        }
      })
    }
    .width('100%')
  }

  @Builder
  monthPage(year: number, month: number) {
    Grid() {
      ForEach(this.calendarCells(year, month), (day: string, index: number) => {
        GridItem() {
          Stack({ alignContent: Alignment.Center }) {
            if (day.length > 0) {
              Row()
                .width(38)
                .height(38)
                .borderRadius(19)
                .backgroundColor(year === this.year &&
                  month === this.month &&
                  Number(day) === this.selectedDay
                  ? qhColors(this.dark).primary
                  : qhColors(this.dark).transparent)
                .border({
                  width: this.isTodayInMonth(year, month, Number(day)) &&
                    !(year === this.year && month === this.month &&
                      Number(day) === this.selectedDay) ? 1 : 0,
                  color: qhColors(this.dark).primary
                })
              Text(day)
                .fontSize(QhType.bodyMediumSize)
                .fontWeight(year === this.year &&
                  month === this.month &&
                  Number(day) === this.selectedDay
                  ? QhWeights.semibold
                  : QhWeights.regular)
                .fontColor(year === this.year &&
                  month === this.month &&
                  Number(day) === this.selectedDay
                  ? qhColors(this.dark).onPrimary
                  : qhColors(this.dark).ink)
            }
          }
          .width('100%')
          .height(38)
          .onClick(() => {
            if (day.length > 0) {
              this.year = year;
              this.month = month;
              this.selectedDay = Number(day);
            }
          })
          .accessibilityText(day.length > 0 ? `${year}年${month}月${day}日` : '')
        }
      }, (day: string, index: number) => `${year}-${month}-${index}-${day}`)
    }
    .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
    .rowsGap(4)
    .columnsGap(2)
    .height(248)
    .width(this.calendarWidth > 0 ? this.calendarWidth : 320)
  }

  @Builder
  calendarMonth() {
    Column() {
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
      Column() {
        Row() {
          this.monthPage(this.adjacentMonth(-1)[0], this.adjacentMonth(-1)[1])
          this.monthPage(this.year, this.month)
          this.monthPage(this.adjacentMonth(1)[0], this.adjacentMonth(1)[1])
        }
        .width(this.calendarWidth > 0 ? this.calendarWidth * 3 : 960)
        .height(248)
        .translate({
          x: -(this.calendarWidth > 0 ? this.calendarWidth : 320) + this.swipeOffset
        })
      }
      .width('100%')
      .height(248)
      .clip(true)
      .onAreaChange((oldValue: Area, newValue: Area) => {
        const width = Number(newValue.width);
        if (width > 0 && Math.abs(width - this.calendarWidth) > 0.5) {
          this.calendarWidth = width;
        }
      })
      .gesture(
        PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 12 })
          .onActionStart(() => {
            this.swipeActive = true;
          })
          .onActionUpdate((event: GestureEvent) => {
            const width = Math.max(1, this.calendarWidth);
            this.swipeOffset = Math.max(-width, Math.min(width, event.offsetX));
          })
          .onActionEnd((event: GestureEvent) => {
            this.finishSwipe(event.offsetX, event.velocityX);
          })
          .onActionCancel(() => {
            this.swipeActive = false;
            animateTo({
              duration: QhMotion.standardMs,
              curve: Curve.FastOutSlowIn
            }, () => {
              this.swipeOffset = 0;
            });
          })
      )
    }
    .width('100%')
  }

  @Builder
  yearMonthPicker() {
    Column({ space: QhSpacing.sm }) {
      Row() {
        QhTextButton({
          label: '返回日历',
          dark: this.dark,
          onTap: () => {
            this.yearMonthOpen = false;
          }
        })
        Blank()
        Text('选择年月')
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      Scroll() {
        Row({ space: QhSpacing.xs }) {
          ForEach(this.yearChoices(), (year: number) => {
            Text(`${year}`)
              .height(40)
              .padding({ left: QhSpacing.sm, right: QhSpacing.sm })
              .borderRadius(QhRadius.chip)
              .backgroundColor(this.quickYear === year
                ? qhColors(this.dark).primarySoft
                : qhColors(this.dark).transparent)
              .fontSize(QhType.labelLargeSize)
              .fontColor(this.quickYear === year
                ? qhColors(this.dark).primary
                : qhColors(this.dark).mutedStrong)
              .textAlign(TextAlign.Center)
              .onClick(() => {
                this.quickYear = year;
              })
          }, (year: number) => `${year}`)
        }
      }
      .width('100%')
      .height(48)
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      Grid() {
        ForEach(this.monthValues(), (month: number) => {
          GridItem() {
            Text(`${month}月`)
              .width('100%')
              .height(44)
              .borderRadius(QhRadius.md)
              .backgroundColor(this.quickYear === this.year && month === this.month
                ? qhColors(this.dark).primary
                : qhColors(this.dark).primarySoft)
              .fontSize(QhType.bodyMediumSize)
              .fontColor(this.quickYear === this.year && month === this.month
                ? qhColors(this.dark).onPrimary
                : qhColors(this.dark).ink)
              .textAlign(TextAlign.Center)
              .onClick(() => {
                this.chooseMonth(month);
              })
          }
        }, (month: number) => `${month}`)
      }
      .columnsTemplate('1fr 1fr 1fr 1fr')
      .rowsGap(8)
      .columnsGap(8)
      .height(220)
      .width('100%')
    }
    .width('100%')
  }

  build() {
    Column({ space: QhSpacing.md }) {
      Row() {
        Text(this.yearMonthOpen ? '选择年月' : '选择日期')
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
      if (!this.yearMonthOpen) {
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
            .onClick(() => {
              this.openYearMonth();
            })
            .accessibilityText('选择年月')
          QhIconButton({
            icon: 'chevron_right',
            dark: this.dark,
            onTap: () => {
              this.nextMonth();
            }
          })
        }
        .width('100%')
        if (this.showQuickDates) {
          this.quickDates()
        }
        this.calendarMonth()
        Text(this.formattedDate())
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).primary)
          .textAlign(TextAlign.Center)
      } else {
        this.yearMonthPicker()
      }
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
struct QhTimeWheel {
  @Param values: string[] = [];
  @Param selected: number = 0;
  @Param dark: boolean = false;
  @Event onSelect: (index: number) => void = (index: number) => {};
  @Local currentIndex: number = 0;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.currentIndex = Math.max(0, Math.min(this.values.length - 1, this.selected));
    setTimeout(() => {
      this.scroller.scrollToIndex(this.currentIndex, false, ScrollAlign.CENTER);
    }, 0);
  }

  @Monitor('selected')
  onSelectedChanged(): void {
    const next = Math.max(0, Math.min(this.values.length - 1, this.selected));
    if (next !== this.currentIndex) {
      this.currentIndex = next;
      this.scroller.scrollToIndex(next, false, ScrollAlign.CENTER);
    }
  }

  build() {
    List({ space: 0, initialIndex: this.currentIndex }) {
      ForEach(this.values, (value: string, index: number) => {
        ListItem() {
          Text(value)
            .width('100%')
            .height(40)
            .fontSize(index === this.currentIndex ? 19 : 15)
            .fontWeight(index === this.currentIndex ? QhWeights.bold : QhWeights.regular)
            .fontColor(index === this.currentIndex
              ? qhColors(this.dark).ink
              : qhColors(this.dark).muted)
            .textAlign(TextAlign.Center)
        }
        .height(40)
      }, (value: string) => value)
    }
    .width('100%')
    .height(160)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .friction(0.02)
    .scrollSnapAlign(ScrollSnapAlign.CENTER)
    .onScrollIndex((start: number, end: number, center: number) => {
      if (center >= 0 && center !== this.currentIndex) {
        this.currentIndex = center;
        this.onSelect(center);
      }
    })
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
          QhTimeWheel({
            values: this.hourValues(),
            selected: this.hourIndex,
            dark: this.dark,
            onSelect: (index: number) => {
              this.hourIndex = index;
            }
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
          QhTimeWheel({
            values: this.minuteValues(),
            selected: this.minuteIndex,
            dark: this.dark,
            onSelect: (index: number) => {
              this.minuteIndex = index;
            }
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

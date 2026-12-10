// Date, time and wheel pickers. Month pages are fixed previous/current/next Swiper slots
// so one swipe advances at most one month and the grids stay mounted; wheel values are
// repeated into virtual cycles to scroll forever without infinite rows. Android mirror:
// design/QhPickers.kt; swipe behavior: design/parity/control-policy.json.
import { LengthMetrics } from '@kit.ArkUI';
import { QhModalFrame } from './QhModalFrame';
import { monthPageDelta } from '../data/DirectManipulation';
import { qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { addDaysIso, isValidIsoDate } from '../data/RepeatProjection';
import { clockFromMinutes, parseClockMinutes } from '../data/CalendarViewLogic';
import { todayIso } from '../data/TaskLogic';
import {
  datePickerCellDate, datePickerMonth, datePickerNextMonday, datePickerSelectedDay, scheduleRangeValid
} from '../data/TaskScheduleDraft';
import {
  normalizeWheelIndex,
  repeatWheelValues,
  wheelVirtualIndex
} from '../data/TimeWheelLogic';
import { QhButton, QhChip, QhIconButton, QhTextButton } from './QhPrimitives';

@ComponentV2
export struct QhDatePickerDialog {

  @Provider('qhAppearancePage') appearancePage: string = 'editor';
  @Param dark: boolean = false;
  @Param titleFocusId: string = '';
  @Param title: string = '选择日期';
  @Param initialDate: string = '';
  @Param today: string = todayIso();
  @Param showQuickDates: boolean = false;
  @Param allowClear: boolean = true;
  @Event onDismiss: () => void = () => {};
  @Event onSelect: (date: string) => void = (date: string) => {};
  @Local year: number = 2026;
  @Local month: number = 11;
  @Local draftDate: string = '';
  @Local calendarReady: boolean = false;
  aboutToAppear(): void {
    this.selectDraftDate(isValidIsoDate(this.initialDate) ? this.initialDate :
      (isValidIsoDate(this.today) ? this.today : todayIso()));
  }

  private selectDraftDate(date: string): void {
    this.draftDate = date;
    this.year = Number(date.substring(0, 4));
    this.month = Number(date.substring(5, 7));
  }

  private shortcutBaseDate(): string {
    return isValidIsoDate(this.today) ? this.today : todayIso();
  }

  @Computed
  get shortcutDates(): string[] {
    const today = this.shortcutBaseDate();
    return [today, addDaysIso(today, 1), datePickerNextMonday(today)];
  }

  @Builder
  quickDates() {
    Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(QhSpacing.xs),
      cross: LengthMetrics.vp(QhSpacing.xxs) } }) {
      ForEach(['今天', '明天', '下周一'], (label: string, index: number) => {
        QhChip({
          label: label,
          dark: this.dark,
          selected: this.draftDate === this.shortcutDates[index],
          onTap: () => { this.selectDraftDate(this.shortcutDates[index]); }
        })
      }, (label: string) => label)
    }
    .width('100%')
  }

  build() {
    QhModalFrame({ dark: this.dark, onDismiss: this.onDismiss, panel: () => { this.card() }, ready: this.calendarReady })
  }

  @Builder
  dateActions() {
    Row({ space: QhSpacing.xs }) {
      if (this.allowClear) {
        QhTextButton({
          label: '不设日期',
          dark: this.dark,
          onTap: () => { this.onSelect(''); }
        })
      }
      Blank()
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End, alignItems: ItemAlign.Center,
        space: { main: LengthMetrics.vp(QhSpacing.xs), cross: LengthMetrics.vp(QhSpacing.xxs) } }) {
        QhTextButton({ label: '取消', dark: this.dark, onTap: this.onDismiss })
        QhButton({
          label: '完成',
          tone: 'primary',
          dark: this.dark,
          onTap: () => { this.onSelect(this.draftDate); }
        })
      }
      .flexShrink(1)
    }
    .width('100%')
    .flexShrink(0)
  }

  @Builder
  card() {
    Column({ space: qhRole('editor', 'date').gap }) {
      Row() {
        Text(this.title)
          .id(this.titleFocusId)
          .focusable(this.titleFocusId.length > 0)
          .layoutWeight(1)
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        QhIconButton({ icon: 'close', label: '关闭', dark: this.dark, onTap: this.onDismiss })
      }
      .width('100%')
      .flexShrink(0)
      Scroll() {
        Column({ space: qhRole('editor', 'date').gap }) {
          if (this.showQuickDates) {
            this.quickDates()
          }
          QhDateCalendarView({
            year: this.year,
            month: this.month,
            selectedDay: datePickerSelectedDay(this.draftDate, datePickerMonth(this.year, this.month)),
            today: this.today,
            dark: this.dark,
            onReady: () => { this.calendarReady = true; },
            onMonthChange: (year: number, month: number) => {
              this.year = year;
              this.month = month;
            },
            onDaySelect: (day: number) => {
              this.selectDraftDate(datePickerCellDate(datePickerMonth(this.year, this.month), day));
            }
          })
        }
        .width('100%')
      }
      .width('100%')
      .flexShrink(1)
      .scrollBar(BarState.Off)
      this.dateActions()
    }
    .width('94%')
    .height('auto')
    .constraintSize({ maxHeight: '92%' })
    .padding(QhSpacing.lg)
    .backgroundColor(qhRole('editor', 'date').accent ? qhRoleColors(this.dark, 'editor', 'date').primarySoft :
      qhColors(this.dark).surface)
    .borderRadius(qhRole('editor', 'date').radius)
  }

}

// The slots are permanent; the Swiper advances the active month for each slot.
// LazyForEach lets ArkUI prepare adjacent grids after the visible month is laid out.
class DateMonthSlots implements IDataSource {
  totalCount(): number { return 3; }
  getData(index: number): number { return index; }
  registerDataChangeListener(_listener: DataChangeListener): void {}
  unregisterDataChangeListener(_listener: DataChangeListener): void {}
}

@ComponentV2
struct QhDateMonthPage {
  @Param year: number = 2026;
  @Param month: number = 11;
  @Param selectedDay: number = 1;
  @Param today: string = todayIso();
  @Param dark: boolean = false;
  @Event onReady: () => void = () => {};
  @Event onSelectDay: (day: number) => void = (day: number) => {};

  private reportedReady: boolean = false;

  private daysInMonth(): number {
    return new Date(this.year, this.month, 0).getDate();
  }

  @Computed
  get cells(): string[] {
    const firstWeekday = new Date(this.year, this.month - 1, 1).getDay();
    const offset = (firstWeekday + 6) % 7;
    const days = this.daysInMonth();
    const values: string[] = [];
    for (let index = 0; index < 42; index += 1) {
      const day = index - offset + 1;
      values.push(day >= 1 && day <= days ? `${day}` : '');
    }
    return values;
  }

  private isToday(day: number): boolean {
    const parts = this.today.split('-');
    return parts.length === 3 &&
      Number(parts[0]) === this.year &&
      Number(parts[1]) === this.month &&
      Number(parts[2]) === day;
  }

  @Builder
  cell(day: string) {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        if (day.length > 0) {
          Text(day)
            .fontSize(QhType.bodyMediumSize)
            .fontWeight(Number(day) === this.selectedDay
              ? QhWeights.semibold
              : QhWeights.regular)
            .fontColor(Number(day) === this.selectedDay
              ? qhRoleColors(this.dark, 'editor', 'date').onPrimary
              : qhRoleColors(this.dark, 'editor', 'date').ink)
        }
      }
      .width(38)
      .height(38)
      .borderRadius(QhRadius.pill)
      .backgroundColor(Number(day) === this.selectedDay && day.length > 0
        ? qhRoleColors(this.dark, 'editor', 'date').primary
        : qhRoleColors(this.dark, 'editor', 'date').transparent)
      .border({
        width: this.isToday(Number(day)) &&
          day.length > 0 &&
          Number(day) !== this.selectedDay ? 1 : 0,
        color: qhRoleColors(this.dark, 'editor', 'date').primary
      })
      .onClick(() => {
        if (day.length > 0) {
          this.onSelectDay(Number(day));
        }
      })
      .id(day.length > 0 ? 'date-picker-day-' + datePickerCellDate(datePickerMonth(this.year, this.month), Number(day)) : '')
      .accessibilityText(day.length > 0 ? `${this.year}年${this.month}月${day}日` : '')
      .accessibilitySelected(day.length > 0 && Number(day) === this.selectedDay)
    }
    .layoutWeight(1)
    .height(44)
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Column() {
      ForEach([0, 1, 2, 3, 4, 5], (week: number) => {
        Row() {
          ForEach(this.cells.slice(week * 7, week * 7 + 7), (day: string) => {
            this.cell(day)
          }, (day: string, column: number) => `${column}:${day}`)
        }.width('100%')
      }, (week: number) => `${week}`)
    }.height(264).width('100%').onSizeChange((_before, size) => {
      if (!this.reportedReady && Number(size.height) > 0) {
        this.reportedReady = true;
        this.onReady();
      }
    })
  }
}

@ComponentV2
export struct QhDateCalendarView {
  @Event onReady: () => void = () => {};
  @Provider('qhAppearancePage') appearancePage: string = 'editor';
  @Param year: number = 2026;
  @Param month: number = 11;
  @Param selectedDay: number = 1;
  @Param today: string = todayIso();
  @Param dark: boolean = false;
  @Event onMonthChange: (year: number, month: number) => void =
    (year: number, month: number) => {};
  @Event onDaySelect: (day: number) => void = (day: number) => {};
  private monthSlots: DateMonthSlots = new DateMonthSlots();
  @Local slot: number = 1;
  @Local yearMonthOpen: boolean = false;
  @Local quickYear: number = 2026;
  private weekLabels: string[] = ['一', '二', '三', '四', '五', '六', '日'];

  aboutToAppear(): void {
    this.quickYear = this.year;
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
                ? qhRoleColors(this.dark, 'editor', 'date').primarySoft
                : qhColors(this.dark).transparent)
              .fontSize(QhType.labelLargeSize)
              .fontColor(this.quickYear === year
                ? qhRoleColors(this.dark, 'editor', 'date').primary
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
                ? qhRoleColors(this.dark, 'editor', 'date').primary
                : qhColors(this.dark).canvas)
              .fontSize(QhType.bodyMediumSize)
              .fontColor(this.quickYear === this.year && month === this.month
                ? qhRoleColors(this.dark, 'editor', 'date').onPrimary
                : qhColors(this.dark).ink)
              .textAlign(TextAlign.Center)
              .onClick(() => {
                this.onMonthChange(this.quickYear, month);
                this.yearMonthOpen = false;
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

  @Builder
  calendarPager() {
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
      .height(24)
      Swiper() {
        LazyForEach(this.monthSlots, (page: number) => {
          QhDateMonthPage({
            onReady: () => { if (page === this.slot) { this.onReady(); } },
            year: this.adjacentMonth(monthPageDelta(page, this.slot))[0],
            month: this.adjacentMonth(monthPageDelta(page, this.slot))[1],
            selectedDay: page === this.slot ? this.selectedDay : 0,
            today: this.today,
            dark: this.dark,
            onSelectDay: (day: number) => { if (page === this.slot) { this.onDaySelect(day); } }
          })
        }, (page: number) => `${page}`)
      }.id('schedule-month-pager').width('100%').height(264).index(this.slot).loop(true).indicator(false)
      .displayCount(1).cachedCount(1).onChange((page: number) => {
        const delta = monthPageDelta(page, this.slot);
        if (delta !== 0) {
          const month = this.adjacentMonth(delta);
          this.slot = page;
          this.onMonthChange(month[0], month[1]);
        }
      })
    }
    .width('100%')
  }

  build() {
    Column({ space: QhSpacing.sm }) {
      if (!this.yearMonthOpen) {
        Row({ space: QhSpacing.xs }) {
          QhIconButton({
            icon: 'chevron_left',
            dark: this.dark,
            onTap: () => {
              const target = this.adjacentMonth(-1);
              this.onMonthChange(target[0], target[1]);
            }
          })
          Text(`${this.year}年${this.month}月`)
            .layoutWeight(1)
            .fontSize(QhType.titleMediumSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
            .textAlign(TextAlign.Center)
            .onClick(() => {
              this.quickYear = this.year;
              this.yearMonthOpen = true;
            })
            .accessibilityText('选择年月')
          QhIconButton({
            icon: 'chevron_right',
            dark: this.dark,
            onTap: () => {
              const target = this.adjacentMonth(1);
              this.onMonthChange(target[0], target[1]);
            }
          })
        }
        .width('100%')
        this.calendarPager()
      } else {
        this.yearMonthPicker()
      }
    }
    .width('100%')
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
  private lastReportedIndex: number = -1;

  private displayValues(): string[] {
    return repeatWheelValues(this.values);
  }

  private cycleIndex(): number {
    return normalizeWheelIndex(this.currentIndex, this.values.length);
  }

  private centeredIndex(selected: number): number {
    return wheelVirtualIndex(selected, this.values.length);
  }

  // The List holds several repeated cycles. Recentering silently jumps to the same
  // logical value in the middle cycle without emitting onSelect, which is what allows
  // endless scrolling in both directions while values still wrap.
  private recenterCycle(): void {
    const centered = this.centeredIndex(this.cycleIndex());
    if (centered !== this.currentIndex) {
      this.currentIndex = centered;
      setTimeout(() => {
        this.scroller.scrollToIndex(centered, false, ScrollAlign.CENTER);
      }, 0);
    }
  }

  private selectVirtualIndex(index: number): void {
    if (index < 0 || index >= this.displayValues().length) {
      return;
    }
    const normalized = normalizeWheelIndex(index, this.values.length);
    this.currentIndex = index;
    this.lastReportedIndex = normalized;
    this.onSelect(normalized);
    this.scroller.scrollToIndex(index, true, ScrollAlign.CENTER);
  }

  aboutToAppear(): void {
    this.currentIndex = this.centeredIndex(this.selected);
    this.lastReportedIndex = normalizeWheelIndex(this.selected, this.values.length);
    setTimeout(() => {
      this.scroller.scrollToIndex(this.currentIndex, false, ScrollAlign.CENTER);
    }, 0);
  }

  @Monitor('selected')
  onSelectedChanged(): void {
    const normalized = normalizeWheelIndex(this.selected, this.values.length);
    if (normalized !== this.cycleIndex()) {
      const next = this.centeredIndex(normalized);
      this.currentIndex = next;
      this.lastReportedIndex = normalized;
      this.scroller.scrollToIndex(next, false, ScrollAlign.CENTER);
    }
  }

  build() {
    List({ space: 0, initialIndex: this.currentIndex, scroller: this.scroller }) {
      ForEach(this.displayValues(), (value: string, index: number) => {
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
            .onClick(() => {
              this.selectVirtualIndex(index);
            })
        }
        .height(40)
      }, (value: string, index: number) => `${index}-${value}`)
    }
    .width('100%')
    .height(160)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .friction(0.02)
    .scrollSnapAlign(ScrollSnapAlign.CENTER)
    .onScrollIndex((start: number, end: number, center: number) => {
      if (center < 0) {
        return;
      }
      this.currentIndex = center;
      const normalized = normalizeWheelIndex(center, this.values.length);
      if (normalized !== this.lastReportedIndex) {
        this.lastReportedIndex = normalized;
        this.onSelect(normalized);
      }
    })
    .onScrollStop(() => {
      this.recenterCycle();
    })
    .onReachStart(() => {
      this.recenterCycle();
    })
    .onReachEnd(() => {
      this.recenterCycle();
    })
  }
}

@ComponentV2
export struct QhTimePickerDialog {
  @Provider('qhAppearancePage') appearancePage: string = 'editor';
  @Param dark: boolean = false;
  @Param title: string = '选择时间';
  @Param initialTime: string = '18:30';
  @Param range: boolean = false;
  @Param initialEndTime: string = '10:00';
  @Param startDate: string = '';
  @Param endDate: string = '';
  @Event onDismiss: () => void = () => {};
  @Event onSelect: (time: string) => void = (time: string) => {};
  @Event onSelectRange: (start: string, end: string) => void = (_start: string, _end: string) => {};
  @Local startMinutes: number = 18 * 60 + 30;
  @Local endMinutes: number = 10 * 60;

  private timeValues(count: number): string[] {
    const values: string[] = [];
    for (let index = 0; index < count; index += 1) {
      values.push(index.toString().padStart(2, '0'));
    }
    return values;
  }

  aboutToAppear(): void {
    const start = parseClockMinutes(this.initialTime);
    const end = parseClockMinutes(this.initialEndTime);
    if (start >= 0) { this.startMinutes = start; }
    if (end >= 0) { this.endMinutes = end; }
  }

  private rangeAllowed(): boolean {
    return scheduleRangeValid(this.startDate, clockFromMinutes(this.startMinutes), this.endDate,
      clockFromMinutes(this.endMinutes), false);
  }

  private setTime(end: boolean, hour: boolean, value: number): void {
    const minutes = end ? this.endMinutes : this.startMinutes;
    const next = hour ? value * 60 + minutes % 60 : Math.floor(minutes / 60) * 60 + value;
    if (end) { this.endMinutes = next; } else { this.startMinutes = next; }
  }

  @Builder
  wheel(end: boolean, hour: boolean) {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width('100%')
        .height(44)
        .borderRadius(qhRole('editor', 'time').radius)
        .backgroundColor(qhRoleColors(this.dark, 'editor', 'time').primarySoft)
      QhTimeWheel({
        values: this.timeValues(hour ? 24 : 60),
        selected: hour ? Math.floor((end ? this.endMinutes : this.startMinutes) / 60)
          : (end ? this.endMinutes : this.startMinutes) % 60,
        dark: this.dark,
        onSelect: (index: number) => { this.setTime(end, hour, index); }
      })
    }
    .layoutWeight(1)
    .constraintSize({ maxWidth: 86 })
  }

  @Builder
  clock(end: boolean) {
    Column({ space: QhSpacing.xxs }) {
      if (this.range) {
        Text(end ? '结束时间' : '开始时间')
          .fontSize(QhType.labelLargeSize)
          .fontColor(qhColors(this.dark).mutedStrong)
      }
      Row({ space: QhSpacing.xs }) {
        this.wheel(end, true)
        Text(':')
          .fontSize(QhType.headlineSize)
          .fontWeight(QhWeights.bold)
          .fontColor(qhColors(this.dark).ink)
        this.wheel(end, false)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
  }

  build() {
    QhModalFrame({ dark: this.dark, onDismiss: this.onDismiss, panel: () => { this.card() } })
  }

  @Builder
  card() {
    Column({ space: QhSpacing.md }) {
      Row() {
        Text(this.range ? '选择时间段' : this.title)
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
      if (this.range) {
        Row({ space: QhSpacing.sm }) {
          Column() { this.clock(false) }.layoutWeight(1)
          Column() { this.clock(true) }.layoutWeight(1)
        }
        .width('100%')
        if (!this.rangeAllowed()) {
          Text('结束须晚于开始')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).highRed)
        }
      } else {
        this.clock(false)
        Text(clockFromMinutes(this.startMinutes))
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhRoleColors(this.dark, 'editor', 'time').primary)
      }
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
          isEnabled: !this.range || this.rangeAllowed(),
          onTap: () => {
            if (this.range) {
              this.onSelectRange(clockFromMinutes(this.startMinutes), clockFromMinutes(this.endMinutes));
            } else {
              this.onSelect(clockFromMinutes(this.startMinutes));
            }
          }
        })
      }
      .width('100%')
    }
    .width(this.range ? '94%' : '78%')
    .constraintSize({ maxWidth: this.range ? 490 : 340 })
    .padding(QhSpacing.lg)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('editor', 'dialog').radius)
    .shadow({ radius: 12, color: qhColors(this.dark).shadowStrong, offsetX: 0, offsetY: 6 })
  }
}

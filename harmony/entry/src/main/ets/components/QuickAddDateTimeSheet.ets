// Date/time/range/reminder sheet for quick add and editor schedule buttons. One local
// mode selects date vs range; moving the start date pushes the end date through the
// shared scheduleEndAfterStart rule, so an inverted range cannot be produced. Back closes
// one nested picker/sheet per press. Android mirror: QuickDateTimeSheet.kt.
import { uiAppearance } from '@kit.ArkUI';
import { QhFormHost } from './QhFormHost';
import {
  datePickerCellDate, datePickerMonth, datePickerNextMonday, datePickerSelectedDay, scheduleRangeValid
} from '../data/TaskScheduleDraft';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import {
  QhBorder,
  QhControl,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors,
  qhWithAlpha
} from '../theme/QinghuiTheme';
import { calendarAgendaDateLabel } from '../data/CalendarViewLogic';
import { todayIso } from '../data/TaskLogic';
import { addDaysIso, decodeRepeatRule, isValidIsoDate, repeatRuleLabel, syncRepeatDateAnchor } from '../data/RepeatProjection';
import { QhDateCalendarView, QhDatePickerDialog, QhTimePickerDialog } from './QhPickers';
import { RepeatSettingsSheet } from './RepeatSettingsSheet';
import { QhIcon } from './QhIcon';
import { QhChip, QhDivider, QhIconButton, QhSwitch, QhTextButton } from './QhPrimitives';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

@ComponentV2
export struct QuickAddDateTimeSheet {
  @Provider('qhAppearancePage') appearancePage: string = 'editor';
  @Param dark: boolean = false;
  @Param initialDate: string = '';
  @Param initialTime: string = '';
  @Param initialEndDate: string = '';
  @Param initialEndTime: string = '';
  @Param initialReminder: string = '';
  @Param initialRepeatJson: string = '';
  @Param allowRepeat: boolean = true;
  @Local datePickerTarget: string = '';
  @Param initialAllDay: boolean = false;
  @Event onBindBack: (handler: () => void) => void = () => {};
  @Event onClose: () => void = () => {};
  @Event onClear: () => void = () => { this.onApply('', '', '', '', '', '', false); };
  @Event onApply: (
    date: string,
    time: string,
    endDate: string,
    endTime: string,
    reminder: string,
    repeatJson: string,
    allDay: boolean
  ) => void = (
    date: string,
    time: string,
    endDate: string,
    endTime: string,
    reminder: string,
    repeatJson: string,
    allDay: boolean
  ) => {};
  @Local mode: string = 'date';
  @Local readyToShow: boolean = false;
  @Local largeFont: boolean = false;
  @Local date: string = '';
  @Local visibleYear: number = 2026;
  @Local visibleMonth: number = 11;
  @Local time: string = '';
  @Local endDate: string = '';
  @Local endTime: string = '';
  @Local reminder: string = '';
  @Local repeatJson: string = '';
  @Local allDay: boolean = false;
  @Local showStartTimePicker: boolean = false;
  @Local showRangeTimePicker: boolean = false;
  @Local showReminderPicker: boolean = false;
  @Local showRepeatSheet: boolean = false;

  private back(): void {
    if (this.showStartTimePicker) { this.showStartTimePicker = false; }
    else if (this.showRangeTimePicker) { this.showRangeTimePicker = false; }
    else if (this.showReminderPicker) { this.showReminderPicker = false; }
    else if (this.showRepeatSheet) { this.showRepeatSheet = false; }
    else if (this.datePickerTarget) { this.datePickerTarget = ''; }
    else { this.onClose(); }
  }

  aboutToAppear(): void {
    try {
      this.largeFont = uiAppearance.getFontScale() >= QhControlPolicy.largeFontScale;
    } catch (_error) {
      this.largeFont = false;
    }
    this.onBindBack(() => { this.back(); });
    this.date = isValidIsoDate(this.initialDate) ? this.initialDate : todayIso();
    this.visibleYear = Number(this.date.substring(0, 4));
    this.visibleMonth = Number(this.date.substring(5, 7));
    this.time = this.initialTime;
    this.endDate = this.initialEndDate.length > 0 ? this.initialEndDate : this.date;
    this.endTime = this.initialEndTime;
    this.reminder = this.initialReminder;
    this.repeatJson = this.initialRepeatJson;
    this.allDay = this.initialAllDay;
    this.mode = this.initialEndDate || this.initialEndTime || this.initialAllDay ? 'range' : 'date';
  }

  private updateDate(year: number, month: number, day: number): void {
    this.selectStartDate(datePickerCellDate(datePickerMonth(year, month), day));
  }

  // Keep the range valid on every start-date change: the end is pushed forward rather
  // than silently rejected, so a user editing a long range forward never loses the end.
  private selectStartDate(date: string): void {
    this.endDate = QhInteractionRules.scheduleEndAfterStart(this.date, this.endDate, date);
    this.date = date;
    this.visibleYear = Number(date.substring(0, 4));
    this.visibleMonth = Number(date.substring(5, 7));
  }

  private durationMinutes(): number {
    if (!scheduleRangeValid(this.date, this.time, this.endDate, this.endTime, this.allDay) || this.allDay) { return 0; }
    return (Date.parse(`${this.endDate}T${this.endTime}:00Z`) - Date.parse(`${this.date}T${this.time}:00Z`)) / 60000;
  }

  private durationLabel(): string {
    const minutes = this.durationMinutes();
    if (this.allDay) { return '不设具体时间'; }
    if (minutes <= 0) { return '未设置时长'; }
    return `持续 ${Math.floor(minutes / 60)}小时${minutes % 60}分钟`;
  }

  private timeRangeLabel(): string {
    if (this.allDay) { return '全天'; }
    if (!this.time || !this.endTime) { return '开始–结束'; }
    return `${this.time} - ${this.endTime}`;
  }

  private cardBackground(): string {
    // Android's ControlSurface blends the panel surface with the outline.
    return qhWithAlpha(qhColors(this.dark).line, '52');
  }

  private shortDateLabel(): string {
    if (this.date.length !== 10) {
      return '选择日期';
    }
    const weekdays = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    const value = new Date(`${this.date}T12:00:00Z`);
    return `${Number(this.date.substring(5, 7))}月${Number(this.date.substring(8, 10))}日, ` +
      weekdays[value.getUTCDay()];
  }

  private apply(): void {
    const range = this.mode === 'range';
    if (range && !this.valid()) { return; }
    const end = range ? this.endDate : '';
    this.onApply(
      this.date,
      range && this.allDay ? '' : this.time,
      end,
      range && !this.allDay ? this.endTime : '',
      this.reminder,
      syncRepeatDateAnchor(this.repeatJson, this.date),
      range && this.allDay
    );
  }

  private valid(): boolean {
    return this.mode !== 'range' || scheduleRangeValid(this.date, this.time, this.endDate, this.endTime, this.allDay);
  }

  private pickStartTime(): void {
    this.showStartTimePicker = true;
  }

  @Computed
  get repeatLabel(): string {
    const rule = decodeRepeatRule(this.repeatJson);
    if (!rule.enabled) { return ''; }
    const units = new Map<string, string>([
      ['daily', '天'], ['weekly', '周'], ['monthly', '月'], ['yearly', '年'], ['yearly_lunar', '年']
    ]);
    const unit = units.get(rule.type);
    if (!unit) { return '重复'; }
    if (rule.type === 'yearly_lunar') { return repeatRuleLabel(this.repeatJson); }
    return rule.interval === 1 ? `每${unit}` : `每${rule.interval}${unit}`;
  }

  @Builder
  tab(label: string, value: string) {
    Column() {
      Text(label)
        .fontSize(QhType.titleMediumSize)
        .lineHeight(QhType.titleMediumLine)
        .fontWeight(this.mode === value ? QhWeights.semibold : QhWeights.regular)
        .fontColor(this.mode === value ? qhColors(this.dark).primary : qhColors(this.dark).mutedStrong)
        .padding({ bottom: QhSpacing.xs - 1 })
      Row()
        .width(52)
        .height(3)
        .borderRadius(2)
        .backgroundColor(this.mode === value ? qhColors(this.dark).primary : qhColors(this.dark).transparent)
    }
    .height(52)
    .justifyContent(FlexAlign.End)
    .onClick(() => {
      this.mode = value;
      if (value === 'range') {
        this.date = this.date || todayIso();
        this.endDate = this.endDate || this.date;
        if (!this.allDay) { this.time = this.time || '09:00'; this.endTime = this.endTime || '10:00'; }
      }
    })
    .accessibilityText(label)
    .accessibilitySelected(this.mode === value)
  }

  @Builder
  header() {
    Row() {
      QhIconButton({
        icon: 'close',
        label: '关闭日期时间设置',
        dark: this.dark,
        iconColor: qhColors(this.dark).ink,
        onTap: () => { this.onClose(); }
      })
      Row({ space: QhSpacing.xl }) {
        this.tab('日期', 'date')
        this.tab('时间段', 'range')
      }
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      QhIconButton({
        icon: 'check',
        label: '完成日期时间设置',
        dark: this.dark,
        iconColor: qhColors(this.dark).primary,
        isEnabled: this.valid(),
        onTap: () => { this.apply(); }
      })
    }
    .width('100%')
    .height(58)
    .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  settingRow(
    icon: string,
    label: string,
    fallback: string,
    value: () => string,
    onTap: () => void,
    onClear?: () => void
  ) {
    Row({ space: QhSpacing.sm }) {
      QhIcon({ name: icon, color: qhColors(this.dark).primary, iconSize: QhType.headlineSize })
      Text(label)
        .layoutWeight(1)
        .fontSize(QhType.bodyLargeSize)
        .lineHeight(QhType.bodyLargeLine)
        .fontColor(qhColors(this.dark).ink)
      Text(value() || fallback)
        .fontSize(QhType.bodyLargeSize)
        .lineHeight(QhType.bodyLargeLine)
        .fontColor(value() ? qhColors(this.dark).primary : qhColors(this.dark).muted)
        .constraintSize({ maxWidth: '55%' })
        .maxLines(2)
        .textAlign(TextAlign.End)
      if (value() && onClear !== undefined) {
        QhIconButton({
          icon: 'close', label: `清除${label}`, dark: this.dark, iconSize: 16, onTap: onClear
        })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 54 })
    .padding({ left: QhSpacing.md, right: QhSpacing.md })
    .alignItems(VerticalAlign.Center)
    .onClick(onTap)
    .accessibilityText(`${label}，${value() || fallback}`)
  }

  @Builder
  optionDivider() {
    Row()
      .width('100%')
      .height(QhBorder.hairline)
      .backgroundColor(qhWithAlpha(qhColors(this.dark).line, 'B3'))
  }

  @Builder
  optionCard(includeTime: boolean) {
    Column() {
      if (includeTime) {
        this.settingRow('time', '时间', '未设置', () => this.time, () => {
          this.pickStartTime();
        }, () => {
          this.time = '';
        })
        this.optionDivider()
      }
      this.settingRow('reminder', '提醒', '无', () => this.reminder, () => {
        this.showReminderPicker = true;
      }, () => {
        this.reminder = '';
      })
      if (this.allowRepeat) {
        this.optionDivider()
        this.settingRow('repeat', '重复', '无', () => this.repeatLabel, () => {
          this.showRepeatSheet = true;
        }, () => {
          this.repeatJson = '';
        })
      }
    }
    .width('100%')
    .backgroundColor(this.cardBackground())
    .borderRadius(QhRadius.card)
    .clip(true)
  }

  @Builder
  dateTab() {
    Column({ space: QhSpacing.sm }) {
      Flex({ wrap: FlexWrap.Wrap }) {
        QhChip({
          label: '今天', selected: this.date === todayIso(), dark: this.dark,
          onTap: () => { this.selectStartDate(todayIso()); }
        }).margin({ right: QhSpacing.xs })
        QhChip({
          label: '明天', selected: this.date === addDaysIso(todayIso(), 1), dark: this.dark,
          onTap: () => { this.selectStartDate(addDaysIso(todayIso(), 1)); }
        }).margin({ right: QhSpacing.xs })
        QhChip({
          label: '下周一', selected: this.date === datePickerNextMonday(todayIso()), dark: this.dark,
          onTap: () => { this.selectStartDate(datePickerNextMonday(todayIso())); }
        })
      }
      .width('100%')
      QhDateCalendarView({
        onReady: () => { this.readyToShow = true; },
        year: this.visibleYear,
        month: this.visibleMonth,
        selectedDay: datePickerSelectedDay(this.date, datePickerMonth(this.visibleYear, this.visibleMonth)),
        today: todayIso(),
        dark: this.dark,
        onMonthChange: (year: number, month: number) => {
          this.visibleYear = year;
          this.visibleMonth = month;
        },
        onDaySelect: (day: number) => {
          this.updateDate(this.visibleYear, this.visibleMonth, day);
        }
      })
      this.optionCard(true)
    }
    .width('100%')
  }

  @Builder
  dateCard() {
    Column() {
      Text('日期')
        .width('100%')
        .fontSize(QhType.labelLargeSize)
        .lineHeight(QhType.labelLargeLine)
        .fontColor(qhColors(this.dark).mutedStrong)
      Blank().height(QhSpacing.xs)
      Text(this.shortDateLabel())
        .width('100%')
        .fontSize(QhType.titleMediumSize)
        .lineHeight(QhType.titleMediumLine)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).primary)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Blank().height(QhSpacing.xxs + 1)
      Text(calendarAgendaDateLabel(this.date, todayIso()))
        .width('100%')
        .fontSize(QhType.bodySmallSize)
        .lineHeight(QhType.bodySmallLine)
        .fontColor(qhColors(this.dark).muted)
    }
    .width('100%')
    .constraintSize({ minHeight: 126 })
    .padding(QhSpacing.sm + 2)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.cardBackground())
    .borderRadius(QhRadius.card)
    .onClick(() => { this.datePickerTarget = 'start'; })
    .accessibilityText(`日期，${this.date}`)
  }

  @Builder
  timeRangeCard() {
    Column() {
      Text('时间')
        .width('100%')
        .fontSize(QhType.labelLargeSize)
        .lineHeight(QhType.labelLargeLine)
        .fontColor(this.allDay ? qhColors(this.dark).muted : qhColors(this.dark).mutedStrong)
      Blank().height(QhSpacing.xs)
      Text(this.timeRangeLabel())
        .width('100%')
        .fontSize(QhType.titleMediumSize)
        .lineHeight(QhType.titleMediumLine)
        .fontWeight(QhWeights.semibold)
        .fontColor(this.allDay ? qhColors(this.dark).muted : qhColors(this.dark).primary)
        .maxLines(2)
      Blank().height(QhSpacing.xxs + 1)
      Text(this.durationLabel())
        .width('100%')
        .fontSize(QhType.bodySmallSize)
        .lineHeight(QhType.bodySmallLine)
        .fontColor(qhColors(this.dark).muted)
        .maxLines(2)
    }
    .width('100%')
    .constraintSize({ minHeight: 126 })
    .padding(QhSpacing.sm + 2)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.cardBackground())
    .borderRadius(QhRadius.card)
    .enabled(!this.allDay)
    .onClick(() => { this.showRangeTimePicker = true; })
    .accessibilityText(`时间，${this.timeRangeLabel()}，${this.durationLabel()}`)
  }

  @Builder
  rangeTab() {
    Column({ space: QhSpacing.sm }) {
      if (this.largeFont) {
        Column({ space: QhSpacing.xs + 2 }) {
          this.dateCard()
          this.timeRangeCard()
        }
        .width('100%')
      } else {
        Row({ space: QhSpacing.xs + 2 }) {
          Column() { this.dateCard() }.layoutWeight(1)
          Column() { this.timeRangeCard() }.layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }
      this.settingRow('calendar', '结束日期', '未设置', () => this.endDate, () => {
        this.datePickerTarget = 'end';
      })
      if (!this.valid()) {
        Text('结束须晚于开始')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).highRed)
      }
      Row() {
        Text('全天')
          .layoutWeight(1)
          .fontSize(QhType.bodyLargeSize)
          .lineHeight(QhType.bodyLargeLine)
          .fontColor(this.allDay ? qhColors(this.dark).primary : qhColors(this.dark).ink)
        QhSwitch({
          checked: this.allDay,
          dark: this.dark,
          onCheckedChange: (checked: boolean) => {
            this.allDay = checked;
            if (!checked) {
              this.time = this.time || '09:00';
              this.endTime = this.endTime || '10:00';
            }
          }
        })
      }
      .width('100%')
      .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs, bottom: QhSpacing.xs })
      .backgroundColor(this.cardBackground())
      .borderRadius(QhRadius.card)
      .alignItems(VerticalAlign.Center)
      this.optionCard(false)
    }
    .width('100%')
  }

  @Builder
  sheetPanel() {
    Column() {
      this.header()
      Scroll() {
        Column() {
          if (this.mode === 'date') {
            this.dateTab()
          } else {
            this.rangeTab()
          }
        }
        .width('100%')
        .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.sm, bottom: QhSpacing.sm })
        .justifyContent(FlexAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      QhDivider({ dark: this.dark })
      Row() {
        QhTextButton({
          label: '清除',
          tone: 'danger',
          dark: this.dark,
          onTap: () => {
            this.onClear();
          }
        })
      }
      .width('100%')
      .constraintSize({ minHeight: QhControl.minTouch })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height('93%')
    .background(qhColors(this.dark).surface, {
      ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM]
    })
    .borderRadius({ topLeft: QhRadius.pill, topRight: QhRadius.pill })
    .onSizeChange((_before, size) => {
      if (!this.readyToShow && this.mode === 'range' && Number(size.height) > 0) { this.readyToShow = true; }
    })

  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      QhFormHost({ presentation: 'sheet', dismissOnBackdrop: false, page: this.appearancePage, dark: this.dark, customPanel: true,
        onDismiss: this.onClose, ready: this.readyToShow, body: () => { this.sheetPanel() } })
      if (this.datePickerTarget) {
        Stack({ alignContent: Alignment.Center }) {
          QhDatePickerDialog({ dark: this.dark, allowClear: false, showQuickDates: true,
            title: this.datePickerTarget === 'end' ? '结束日期' : '开始日期',
            initialDate: this.datePickerTarget === 'end' ? this.endDate : this.date,
            onDismiss: () => { this.datePickerTarget = ''; }, onSelect: (date: string) => {
              if (this.datePickerTarget === 'end') { this.endDate = date; }
              else { this.selectStartDate(date); }
              this.datePickerTarget = ''; } })
        }.width('100%').height('100%')
      }
      if (this.showStartTimePicker) {
        Stack({ alignContent: Alignment.Center }) {
          QhTimePickerDialog({
            dark: this.dark,
            initialTime: this.time.length > 0 ? this.time : '09:00',
            onDismiss: () => {
              this.showStartTimePicker = false;
            },
            onSelect: (value: string) => {
              this.time = value;
              this.showStartTimePicker = false;
            }
          })
        }
        .width('100%')
        .height('100%')
      }
      if (this.showRangeTimePicker) {
        Stack({ alignContent: Alignment.Center }) {
          QhTimePickerDialog({
            dark: this.dark,
            range: true,
            initialTime: this.time || '09:00',
            initialEndTime: this.endTime || '10:00',
            startDate: this.date,
            endDate: this.endDate,
            onDismiss: () => { this.showRangeTimePicker = false; },
            onSelectRange: (start: string, end: string) => {
              this.time = start;
              this.endTime = end;
              this.showRangeTimePicker = false;
            }
          })
        }
        .width('100%')
        .height('100%')
      }
      if (this.showReminderPicker) {
        Stack({ alignContent: Alignment.Center }) {
          QhTimePickerDialog({
            dark: this.dark,
            title: '提醒时间',
            initialTime: this.reminder.length > 0 ? this.reminder : '09:00',
            onDismiss: () => {
              this.showReminderPicker = false;
            },
            onSelect: (value: string) => {
              this.reminder = value;
              this.showReminderPicker = false;
            }
          })
        }
        .width('100%')
        .height('100%')
      }
      if (this.showRepeatSheet) {
        RepeatSettingsSheet({
          baseDate: this.date.length > 0 ? this.date : todayIso(),
          initialJson: this.repeatJson,
          dark: this.dark,
          onClose: () => {
            this.showRepeatSheet = false;
          },
          onSave: (value: string) => {
            this.repeatJson = value;
            this.showRepeatSheet = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

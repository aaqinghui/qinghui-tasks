import { scheduleRangeValid } from '../data/TaskScheduleDraft';
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  QhBorder, QhControl,
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { todayIso } from '../data/TaskLogic';
import { repeatRuleLabel } from '../data/RepeatProjection';
import { QhDateCalendarView, QhDatePickerDialog, QhTimePickerDialog } from './QhPickers';
import { RepeatSettingsSheet } from './RepeatSettingsSheet';
import { QhIcon } from './QhIcon';
import { QhButton, QhIconButton, QhSwitch, QhTextButton } from './QhPrimitives';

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
  @Local entrance: number = 0;

  private reveal(): void {
    if (this.entrance === 0) {
      this.getUIContext().animateTo({ duration: QhMotion.sheetMs, curve: Curve.FastOutSlowIn }, () => { this.entrance = 1; });
    }
  }
  @Local date: string = '';
  @Local time: string = '';
  @Local endDate: string = '';
  @Local endTime: string = '';
  @Local reminder: string = '';
  @Local repeatJson: string = '';
  @Local allDay: boolean = false;
  @Local showStartTimePicker: boolean = false;
  @Local showEndTimePicker: boolean = false;
  @Local showReminderPicker: boolean = false;
  @Local showRepeatSheet: boolean = false;

  private back(): void {
    if (this.showStartTimePicker) { this.showStartTimePicker = false; }
    else if (this.showEndTimePicker) { this.showEndTimePicker = false; }
    else if (this.showReminderPicker) { this.showReminderPicker = false; }
    else if (this.showRepeatSheet) { this.showRepeatSheet = false; }
    else if (this.datePickerTarget) { this.datePickerTarget = ''; }
    else { this.onClose(); }
  }

  aboutToAppear(): void {
    this.onBindBack(() => { this.back(); });
    this.date = this.initialDate.length > 0 ? this.initialDate : todayIso();
    this.time = this.initialTime;
    this.endDate = this.initialEndDate.length > 0 ? this.initialEndDate : this.date;
    this.endTime = this.initialEndTime;
    this.reminder = this.initialReminder;
    this.repeatJson = this.initialRepeatJson;
    this.allDay = this.initialAllDay;
    this.mode = this.initialEndDate || this.initialEndTime || this.initialAllDay ? 'range' : 'date';
  }

  private dateParts(): string[] {
    return this.date.length > 0 ? this.date.split('-') : todayIso().split('-');
  }

  private selectedYear(): number {
    const parts = this.dateParts();
    return parts.length === 3 ? Number(parts[0]) : 2026;
  }

  private selectedMonth(): number {
    const parts = this.dateParts();
    return parts.length === 3 ? Number(parts[1]) : 11;
  }

  private selectedDay(): number {
    const parts = this.dateParts();
    return parts.length === 3 ? Number(parts[2]) : 1;
  }

  private updateDate(year: number, month: number, day: number): void {
    const monthText = month < 10 ? `0${month}` : `${month}`;
    const dayText = day < 10 ? `0${day}` : `${day}`;
    this.date = `${year}-${monthText}-${dayText}`;
    if (this.endDate.length === 0 || this.endDate < this.date) {
      this.endDate = this.date;
    }
  }

  private durationMinutes(): number {
    if (!scheduleRangeValid(this.date, this.time, this.endDate, this.endTime, this.allDay) || this.allDay) { return 0; }
    return (Date.parse(`${this.endDate}T${this.endTime}:00Z`) - Date.parse(`${this.date}T${this.time}:00Z`)) / 60000;
  }

  private durationLabel(): string {
    const minutes = this.durationMinutes();
    if (this.allDay) {
      return '全天';
    }
    if (minutes <= 0) {
      return '未设置时间范围';
    }
    const hours = Math.floor(minutes / 60);
    const rest = minutes % 60;
    if (hours === 0) {
      return `持续 ${rest} 分钟`;
    }
    if (rest === 0) {
      return `持续 ${hours} 小时`;
    }
    return `持续 ${hours} 小时 ${rest} 分钟`;
  }

  private timeRangeLabel(): string {
    if (this.allDay) {
      return '全天';
    }
    if (this.time.length === 0 && this.endTime.length === 0) {
      return '选择时间';
    }
    return `${this.time.length > 0 ? this.time : '--:--'} - ` +
      `${this.endTime.length > 0 ? this.endTime : '--:--'}`;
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
      this.repeatJson,
      range && this.allDay
    );
  }

  private valid(): boolean {
    return this.mode !== 'range' || scheduleRangeValid(this.date, this.time, this.endDate, this.endTime, this.allDay);
  }

  private clearAll(): void {
    this.mode = 'date';
    this.date = '';
    this.time = '';
    this.endDate = '';
    this.endTime = '';
    this.reminder = '';
    this.repeatJson = '';
    this.allDay = false;
  }

  private pickStartTime(): void {
    this.showStartTimePicker = true;
  }

  private pickEndTime(): void {
    this.showEndTimePicker = this.mode === 'range';
  }

  private applyStartTime(value: string): void {
    this.time = value;
    if (this.endTime.length === 0 || (this.endDate === this.date && this.endTime <= this.time)) {
      const start = Number(value.substring(0, 2)) * 60 + Number(value.substring(3, 5));
      const end = Math.min(23 * 60 + 59, start + 60);
      const hour = Math.floor(end / 60);
      const minute = end % 60;
      this.endTime = `${hour < 10 ? `0${hour}` : `${hour}`}:` +
        `${minute < 10 ? `0${minute}` : `${minute}`}`;
    }
    this.showStartTimePicker = false;
    this.showEndTimePicker = this.mode === 'range';
  }

  @Builder
  tab(label: string, value: string) {
    Column({ space: 5 }) {
      Text(label)
        .fontSize(QhType.titleSmallSize)
        .lineHeight(QhType.titleSmallLine)
        .fontWeight(this.mode === value ? QhWeights.semibold : QhWeights.medium)
        .fontColor(this.mode === value
          ? qhColors(this.dark).primary
          : qhColors(this.dark).mutedStrong)
      Row()
        .width(this.mode === value ? 34 : 0)
        .height(2)
        .borderRadius(1)
        .backgroundColor(qhColors(this.dark).primary)
    }
    .height(48)
    .padding({ left: QhSpacing.sm, right: QhSpacing.sm })
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.mode = value;
      if (value === 'range') {
        this.date = this.date || todayIso(); this.endDate = this.endDate || this.date;
        if (!this.allDay) { this.time = this.time || '09:00'; this.endTime = this.endTime || '10:00'; }
      }
    })
    .accessibilityText(label)
  }

  @Builder
  header() {
    Row({ space: QhSpacing.xs }) {
      QhIconButton({
        icon: 'close',
        label: '关闭日期时间设置',
        dark: this.dark,
        onTap: () => {
          this.onClose();
        }
      })
      Row({ space: QhSpacing.xs }) {
        this.tab('日期', 'date')
        this.tab('时间段', 'range')
      }
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      if (qhAppearance('editor').layout('actions') === 'top') {
        QhIconButton({ icon: 'check', label: '完成日期时间设置', dark: this.dark, isEnabled: this.valid(),
          onTap: () => { this.apply(); } })
      }

    }
    .width('100%')
    .height(56)
    .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  settingRow(
    icon: string,
    label: string,
    value: string,
    onTap: () => void,
    onClear?: () => void
  ) {
    Row({ space: QhSpacing.sm }) {
      QhIcon({
        name: icon,
        color: qhColors(this.dark).primary,
        iconSize: 20
      })
      Text(label)
        .width(64)
        .fontSize(QhType.bodyMediumSize)
        .fontColor(qhColors(this.dark).ink)
      Text(value.length > 0 ? value : '未设置')
        .layoutWeight(1)
        .fontSize(QhType.bodyMediumSize)
        .fontColor(value.length > 0
          ? qhColors(this.dark).primary
          : qhColors(this.dark).muted)
        .maxLines(2)
        .textAlign(TextAlign.End)
      if (value.length > 0 && onClear !== undefined) {
        QhIconButton({
          icon: 'close',
          label: `清除${label}`,
          dark: this.dark,
          buttonSize: 36,
          iconSize: 16,
          onTap: onClear
        })
      } else {
        QhIcon({
          name: 'chevron_right',
          color: qhColors(this.dark).muted,
          iconSize: 16
        })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 52 })
    .padding({ left: QhSpacing.md, right: QhSpacing.sm })
    .alignItems(VerticalAlign.Center)
    .onClick(onTap)
    .accessibilityText(`${label}，${value.length > 0 ? value : '未设置'}`)
  }

  @Builder
  dateTab() {
    Column({ space: QhSpacing.sm }) {
      QhDateCalendarView({
        onReady: () => { this.reveal(); },
        year: this.selectedYear(),
        month: this.selectedMonth(),
        selectedDay: this.selectedDay(),
        today: todayIso(),
        dark: this.dark,
        onMonthChange: (year: number, month: number) => {
          this.updateDate(year, month, Math.min(this.selectedDay(), new Date(year, month, 0).getDate()));
        },
        onDaySelect: (day: number) => {
          this.updateDate(this.selectedYear(), this.selectedMonth(), day);
        }
      })
      Column() {
        this.settingRow('time', '时间', this.time, () => {
          this.pickStartTime();
        }, () => {
          this.time = '';
        })
        Row()
          .width('100%')
          .height(QhBorder.hairline)
          .backgroundColor(qhColors(this.dark).line)
        this.settingRow('reminder', '提醒', this.reminder, () => {
          this.showReminderPicker = true;
        }, () => {
          this.reminder = '';
        })
        Row()
          .width('100%')
          .height(QhBorder.hairline)
          .backgroundColor(qhColors(this.dark).line)
        if (this.allowRepeat) {
          this.settingRow('repeat', '重复',
          this.repeatJson.length > 0 ? repeatRuleLabel(this.repeatJson) : '', () => {
          this.showRepeatSheet = true;
        }, () => {
          this.repeatJson = '';
          })
        }
      }
      .width('100%')
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(qhRole(this.appearancePage, 'card').radius)
      .clip(true)
    }
    .width('100%')
  }

  @Builder
  dateCard() {
    Column({ space: QhSpacing.xxs }) {
      Text('日期')
        .width('100%')
        .fontSize(QhType.labelLargeSize)
        .fontColor(qhColors(this.dark).mutedStrong)
      Text(this.date.length > 0 ? this.shortDateLabel() : '选择日期')
        .width('100%')
        .fontSize(QhType.titleSmallSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(this.date.length > 0
          ? qhColors(this.dark).primary
          : qhColors(this.dark).muted)
        .maxLines(2)
      Text(this.date === todayIso() ? '今天' : '')
        .width('100%')
        .fontSize(QhType.labelMediumSize)
        .fontColor(qhColors(this.dark).muted)
    }
    .layoutWeight(1)
    .constraintSize({ minHeight: 104 })
    .padding(QhSpacing.md)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole(this.appearancePage, 'card').radius)
    .onClick(() => {
      this.datePickerTarget = 'start';
    })
    .accessibilityText(`日期，${this.date}`)
  }

  @Builder
  timeRangeCard() {
    Column({ space: QhSpacing.xxs }) {
      Text('时间')
        .width('100%')
        .fontSize(QhType.labelLargeSize)
        .fontColor(qhColors(this.dark).mutedStrong)
      Text(this.timeRangeLabel())
        .width('100%')
        .fontSize(QhType.titleSmallSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(this.time.length > 0 || this.allDay
          ? qhColors(this.dark).primary
          : qhColors(this.dark).muted)
        .maxLines(2)
      Text(this.durationLabel())
        .width('100%')
        .fontSize(QhType.labelMediumSize)
        .fontColor(qhColors(this.dark).muted)
        .maxLines(2)
    }
    .layoutWeight(1)
    .constraintSize({ minHeight: 104 })
    .padding(QhSpacing.md)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole(this.appearancePage, 'card').radius)
    .onClick(() => {
      this.pickStartTime();
    })
    .accessibilityText(`时间，${this.timeRangeLabel()}，${this.durationLabel()}`)
  }

  @Builder
  rangeTab() {
    Column({ space: QhSpacing.sm }) {
      this.settingRow('calendar', '结束日期', this.endDate, () => { this.datePickerTarget = 'end'; })
      Row({ space: QhSpacing.sm }) {
        this.dateCard()
        this.timeRangeCard()
      }
      .width('100%')
      Row() {
        Text('全天')
          .layoutWeight(1)
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).ink)
        QhSwitch({
          checked: this.allDay,
          dark: this.dark,
          onCheckedChange: (checked: boolean) => {
            this.allDay = checked;
            if (checked) {
              this.time = '';
              this.endTime = '';
            } else if (this.time.length === 0) {
              this.time = '09:00';
              this.endTime = '10:00';
            }
          }
        })
      }
      .width('100%')
      .constraintSize({ minHeight: 52 })
      .padding({ left: QhSpacing.md, right: QhSpacing.sm })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(qhRole(this.appearancePage, 'card').radius)
      .alignItems(VerticalAlign.Center)
      Column() {
        this.settingRow('reminder', '提醒', this.reminder, () => {
          this.showReminderPicker = true;
        }, () => {
          this.reminder = '';
        })
        Row()
          .width('100%')
          .height(QhBorder.hairline)
          .backgroundColor(qhColors(this.dark).line)
        if (this.allowRepeat) {
          this.settingRow('repeat', '重复',
          this.repeatJson.length > 0 ? repeatRuleLabel(this.repeatJson) : '', () => {
          this.showRepeatSheet = true;
        }, () => {
          this.repeatJson = '';
          })
        }
      }
      .width('100%')
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(qhRole(this.appearancePage, 'card').radius)
      .clip(true)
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
        .height('100%')
        .padding({ left: QhSpacing.md, right: QhSpacing.md, bottom: QhSpacing.md })
        .justifyContent(FlexAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      Row() {
        QhTextButton({
          label: '清除',
          dark: this.dark,
          onTap: () => {
            this.clearAll();
          }
        })
        if (qhAppearance('editor').layout('actions') === 'bottom') {
          QhButton({ label: '完成日期时间设置', dark: this.dark, isEnabled: this.valid(), onTap: () => { this.apply(); } })
        }
      }
      .width('100%')
      .constraintSize({ minHeight: QhControl.minTouch })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height('92%')
    .padding({ top: QhSpacing.xs })
    .backgroundColor(qhColors(this.dark).canvas)
    .borderRadius({ topLeft: qhRole(this.appearancePage, 'sheet').radius,
      topRight: qhRole(this.appearancePage, 'sheet').radius })
    .renderGroup(true).opacity(this.entrance).translate({ y: 48 * (1 - this.entrance) })
    .onAreaChange((_old: Area, area: Area) => { if (this.mode === 'range' && Number(area.height) > 0) { this.reveal(); } })

  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim).opacity(this.entrance)
        .onClick(() => {
          this.onClose();
        })
      this.sheetPanel()
      if (this.datePickerTarget) {
        Stack({ alignContent: Alignment.Center }) {
          Column().width('100%').height('100%').backgroundColor(qhColors(this.dark).scrim).onClick(() => { this.datePickerTarget = ''; })
          QhDatePickerDialog({ dark: this.dark, title: this.datePickerTarget === 'end' ? '结束日期' : '开始日期',
            initialDate: this.datePickerTarget === 'end' ? this.endDate : this.date,
            onDismiss: () => { this.datePickerTarget = ''; }, onSelect: (date: string) => {
              if (this.datePickerTarget === 'end') { this.endDate = date; }
              else { this.date = date; if (this.endDate < date) { this.endDate = date; } }
              this.datePickerTarget = ''; } })
        }.width('100%').height('100%')
      }
      if (this.showStartTimePicker) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(qhColors(this.dark).scrim)
            .onClick(() => {
              this.showStartTimePicker = false;
            })
          QhTimePickerDialog({
            dark: this.dark,
            initialTime: this.time.length > 0 ? this.time : '09:00',
            onDismiss: () => {
              this.showStartTimePicker = false;
            },
            onSelect: (value: string) => {
              this.applyStartTime(value);
            }
          })
        }
        .width('100%')
        .height('100%')
      }
      if (this.showEndTimePicker) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(qhColors(this.dark).scrim)
            .onClick(() => {
              this.showEndTimePicker = false;
            })
          QhTimePickerDialog({
            dark: this.dark,
            initialTime: this.endTime.length > 0 ? this.endTime : '10:00',
            onDismiss: () => {
              this.showEndTimePicker = false;
            },
            onSelect: (value: string) => {
              this.endTime = value;
              this.showEndTimePicker = false;
            }
          })
        }
        .width('100%')
        .height('100%')
      }
      if (this.showReminderPicker) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(qhColors(this.dark).scrim)
            .onClick(() => {
              this.showReminderPicker = false;
            })
          QhTimePickerDialog({
            dark: this.dark,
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

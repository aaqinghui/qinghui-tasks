// Repeat-rule editor. The base date anchors weekly weekdays, the monthly day and the
// lunar yearly label; removing the last weekday is refused so a weekly rule never has an
// empty set. buildRepeatConfig() emits the shared JSON read by both platforms.
// Android mirror: RepeatSettingsSheet.kt; rule semantics: docs/DATA_MODEL.md.
import { QhFormHost, QhSheetHandle } from './QhFormHost';
import { qhFormColumn } from './QhFormLayout';
import { qhRole } from '../theme/AppearanceTheme';
import {
  QhControl,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { todayIso } from '../data/TaskLogic';
import { LunarCalendar } from '../data/LunarCalendar';
import { repeatEndAllowed } from '../data/TaskScheduleDraft';
import {
  buildRepeatConfig,
  decodeRepeatRule,
  isValidIsoDate,
  repeatRuleLabel
} from '../data/RepeatProjection';
import { QhDatePickerDialog } from './QhPickers';
import {
  QhButton,
  QhChip,
  QhIconButton,
  QhTextButton,
  QhTextField
} from './QhPrimitives';

@ComponentV2
export struct RepeatSettingsSheet {
  @Provider('qhAppearancePage') appearancePage: string = 'editor';
  @Param baseDate: string = '';
  @Param initialJson: string = '';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onSave: (repeatJson: string) => void = (repeatJson: string) => {};
  @Local ruleType: string = '';
  @Local interval: number = 1;
  @Local weekDays: number[] = [];
  @Local monthDay: number = 1;
  @Local endType: string = 'never';
  @Local endDate: string = '';
  @Local endCountText: string = '1';
  @Local showEndDatePicker: boolean = false;

  aboutToAppear(): void {
    const rule = decodeRepeatRule(this.initialJson);
    this.ruleType = rule.enabled ? rule.type : '';
    this.interval = Math.max(1, rule.interval);
    this.weekDays = rule.weekDays.length > 0 ? rule.weekDays.slice() : [this.baseWeekday()];
    this.monthDay = rule.monthDays.length > 0 ? rule.monthDays[0] : this.baseDay();
    this.endType = rule.endType;
    this.endDate = rule.endDate.length > 0 ? rule.endDate : this.baseDate;
    this.endCountText = Math.max(1, rule.endCount).toString();
  }

  private baseDay(): number {
    if (isValidIsoDate(this.baseDate)) {
      return Number(this.baseDate.substring(8, 10));
    }
    return 1;
  }

  private yearlyLunarLabel(): string {
    const lunar = LunarCalendar.fromSolar(this.baseDate);
    if (lunar === null) {
      return '每年按农历月日重复；修改任务日期可同步调整。';
    }
    return `每年${LunarCalendar.repeatLabel(lunar.month, lunar.day, lunar.isLeapMonth)}；修改任务日期可同步调整。`;
  }

  private baseWeekday(): number {
    if (!isValidIsoDate(this.baseDate)) {
      return 1;
    }
    return new Date(`${this.baseDate}T12:00:00Z`).getUTCDay();
  }

  private weekdayLabel(index: number): string {
    return ['一', '二', '三', '四', '五', '六', '日'][index];
  }

  private weekdayValue(index: number): number {
    return index === 6 ? 0 : index + 1;
  }

  private weekdayIndex(value: number): number {
    return value === 0 ? 6 : value - 1;
  }

  private toggleWeekday(index: number): void {
    const value = this.weekdayValue(index);
    const next = this.weekDays.slice();
    const position = next.indexOf(value);
    if (position >= 0) {
      if (next.length === 1) {
        return;
      }
      next.splice(position, 1);
    } else {
      next.push(value);
    }
    this.weekDays = next;
  }

  private selectType(type: string): void {
    this.ruleType = type;
    if (type === 'weekly' && this.weekDays.length === 0) {
      this.weekDays = [this.baseWeekday()];
    }
    if (type === 'monthly') {
      this.monthDay = this.baseDay();
    }
  }

  private canSave(): boolean {
    return this.ruleType.length === 0 || repeatEndAllowed(this.endType, this.baseDate, this.endDate, this.endCountText);
  }

  private save(): void {
    if (!this.canSave()) { return; }
    if (this.ruleType.length === 0) {
      this.onSave('');
      return;
    }
    const json = buildRepeatConfig(
      this.ruleType,
      this.baseDate,
      this.interval,
      this.weekDays,
      this.monthDay,
      this.endType,
      this.endDate,
      Number(this.endCountText),
      true,
      this.initialJson
    );
    this.onSave(json);
  }

  @Builder
  sectionLabel(label: string) {
    Text(label)
      .width('100%')
      .fontSize(QhType.labelLargeSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).mutedStrong)
  }

  @Builder
  stepper(
    value: number,
    minimum: number,
    maximum: number,
    decreaseLabel: string,
    increaseLabel: string,
    suffix: string,
    onChange: (value: number) => void
  ) {
    Row({ space: QhSpacing.sm }) {
      QhTextButton({
        label: '−',
        dark: this.dark,
        isEnabled: value > minimum,
        onTap: () => {
          onChange(Math.max(minimum, value - 1));
        }
      })
      .accessibilityText(decreaseLabel)
      Text(`${value}${suffix}`)
        .fontSize(QhType.titleMediumSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
        .textAlign(TextAlign.Center)
      QhTextButton({
        label: '+',
        dark: this.dark,
        isEnabled: value < maximum,
        onTap: () => {
          onChange(Math.min(maximum, value + 1));
        }
      })
      .accessibilityText(increaseLabel)
    }
    .height(QhControl.minTouch)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  repeatActions() {
    Row({ space: QhSpacing.xs }) {
      QhTextButton({
        label: '取消',
        dark: this.dark,
        onTap: () => {
          this.onClose();
        }
      })
      Blank()
      QhButton({
        label: '保存重复',
        dark: this.dark,
        isEnabled: this.canSave(),
        onTap: () => {
          this.save();
        }
      })
    }
    .width('100%')
    .height(64)
  }

  @Builder
  sheetPanel() {
    Flex(qhFormColumn()) {
      QhSheetHandle({ dark: this.dark })
      Row() {
        Column({ space: 2 }) {
          Text('重复')
            .width('100%')
            .fontSize(QhType.headlineSize)
            .fontWeight(QhWeights.bold)
            .fontColor(qhColors(this.dark).ink)
          Text(repeatRuleLabel(this.initialJson))
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        QhIconButton({
          icon: 'close',
          label: '关闭重复设置',
          dark: this.dark,
          onTap: () => {
            this.onClose();
          }
        })
      }
      .width('100%')
      .height(48)
      .flexShrink(0)
      .alignItems(VerticalAlign.Center)
      Scroll() {
        Column({ space: QhSpacing.md }) {
          this.sectionLabel('频率')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach([
              ['', '不重复'],
              ['daily', '每天'],
              ['weekly', '每周'],
              ['monthly', '每月'],
              ['yearly', '每年'],
              ['yearly_lunar', '每年农历']
            ], (option: string[]) => {
              QhChip({
                label: option[1],
                selected: this.ruleType === option[0],
                dark: this.dark,
                onTap: () => {
                  this.selectType(option[0]);
                }
              })
                .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
            }, (option: string[]) => option[0])
          }
          .width('100%')
          if (this.ruleType.length > 0) {
            this.sectionLabel('重复间隔')
            this.stepper(
              this.interval,
              1,
              99,
              '减少重复间隔',
              '增加重复间隔',
              this.ruleType === 'daily'
                ? ' 天'
                : (this.ruleType === 'weekly'
                  ? ' 周'
                  : (this.ruleType === 'monthly' ? ' 月' : ' 年')),
              (value: number) => {
                this.interval = value;
              }
            )
            if (this.ruleType === 'weekly') {
              this.sectionLabel('重复日期')
              Row({ space: QhSpacing.xxs }) {
                ForEach([0, 1, 2, 3, 4, 5, 6], (index: number) => {
                  Column() {
                    Text(this.weekdayLabel(index))
                      .fontSize(QhType.labelLargeSize)
                      .fontWeight(QhWeights.semibold)
                      .fontColor(this.weekDays.indexOf(this.weekdayValue(index)) >= 0
                        ? qhColors(this.dark).primary
                        : qhColors(this.dark).mutedStrong)
                  }
                  .layoutWeight(1)
                  .height(QhControl.minTouch)
                  .justifyContent(FlexAlign.Center)
                  .backgroundColor(this.weekDays.indexOf(this.weekdayValue(index)) >= 0
                    ? qhColors(this.dark).primarySoft
                    : qhColors(this.dark).canvas)
                  .borderRadius(QhRadius.sm)
                  .onClick(() => {
                    this.toggleWeekday(index);
                  })
                  .accessibilityText(`周${this.weekdayLabel(index)}`)
                }, (index: number) => `${index}`)
              }
              .width('100%')
            }
            if (this.ruleType === 'monthly') {
              this.sectionLabel('每月日期')
              this.stepper(
                this.monthDay,
                1,
                31,
                '减少每月日期',
                '增加每月日期',
                ' 日',
                (value: number) => {
                  this.monthDay = value;
                }
              )
              QhTextButton({
                label: '月末', dark: this.dark, onTap: () => { this.monthDay = 31; }
              })
              Text('遇到短月份时按当月最后一天计算。')
                .width('100%')
                .fontSize(QhType.bodySmallSize)
                .fontColor(qhColors(this.dark).muted)
            }
            if (this.ruleType === 'yearly') {
              Text(`每年 ${Number(this.baseDate.substring(5, 7))}月${Number(this.baseDate.substring(8, 10))}日`)
                .width('100%')
                .fontSize(QhType.bodyMediumSize)
                .fontColor(qhColors(this.dark).ink)
            }
            if (this.ruleType === 'yearly_lunar') {
              Text(this.yearlyLunarLabel())
                .width('100%')
                .fontSize(QhType.bodyMediumSize)
                .fontColor(qhColors(this.dark).ink)
            }
            this.sectionLabel('结束方式')
            Row({ space: QhSpacing.xs }) {
              QhChip({
                label: '永不结束',
                selected: this.endType === 'never',
                dark: this.dark,
                onTap: () => {
                  this.endType = 'never';
                }
              })
              QhChip({
                label: '按日期',
                selected: this.endType === 'date',
                dark: this.dark,
                onTap: () => {
                  this.endType = 'date';
                  if (this.endDate.length === 0) {
                    this.endDate = this.baseDate;
                  }
                }
              })
              QhChip({
                label: '按次数',
                selected: this.endType === 'count',
                dark: this.dark,
                onTap: () => {
                  this.endType = 'count';
                }
              })
            }
            .width('100%')
            if (this.endType === 'date') {
              Row() {
                QhTextButton({
                  label: this.endDate,
                  dark: this.dark,
                  onTap: () => {
                    this.showEndDatePicker = true;
                  }
                })
                if (!this.canSave()) {
                  Text('结束日期不能早于任务日期')
                    .layoutWeight(1)
                    .fontSize(QhType.bodySmallSize)
                    .fontColor(qhColors(this.dark).highRed)
                } else {
                  Blank()
                }
              }
              .width('100%')
            }
            if (this.endType === 'count') {
              Row({ space: QhSpacing.xs }) {
                Column() {
                  QhTextField({
                    value: this.endCountText,
                    label: '重复次数',
                    dark: this.dark,
                    inputType: InputType.Number,
                    maxLength: 4,
                    isError: !this.canSave(),
                    onValueChange: (value: string) => {
                      this.endCountText = value.replace(/[^0-9]/g, '').substring(0, 4);
                    }
                  })
                }
                .width(98)
                Text('次后结束')
                  .fontSize(QhType.bodySmallSize)
                  .fontColor(qhColors(this.dark).muted)
              }
              .width('100%')
            }
          }
          Row().height(QhSpacing.lg)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(this.ruleType ? 1 : 0)
      .flexShrink(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      Column() { this.repeatActions() }.width('100%').flexShrink(0)
    }
    .width('100%')
    .height(this.ruleType ? '90%' : 'auto')
    .constraintSize({ maxHeight: this.ruleType ? '90%' : 360 })
    .padding({
      left: QhSpacing.lg,
      right: QhSpacing.lg,
      top: QhSpacing.xs,
      bottom: QhSpacing.xs
    })
    .background(qhColors(this.dark).surface, {
      ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM]
    })
    .borderRadius({ topLeft: qhRole(this.appearancePage, 'sheet').radius,
      topRight: qhRole(this.appearancePage, 'sheet').radius })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      QhFormHost({ presentation: 'sheet', dismissOnBackdrop: true, page: this.appearancePage, dark: this.dark, customPanel: true,
        onDismiss: this.onClose, body: () => { this.sheetPanel() } })
      if (this.showEndDatePicker) {
        Stack({ alignContent: Alignment.Center }) {
          QhDatePickerDialog({
            dark: this.dark,
            allowClear: false,
            initialDate: this.endDate.length > 0 ? this.endDate : todayIso(),
            onDismiss: () => {
              this.showEndDatePicker = false;
            },
            onSelect: (date: string) => {
              this.endDate = date;
              this.showEndDatePicker = false;
            }
          })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}

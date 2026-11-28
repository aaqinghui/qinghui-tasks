import { ScheduleSlot, SCHEDULE_MAX_MINUTES } from '../data/CalendarScheduleLogic';
import { Task } from '../data/TaskModels';
import { QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import { QhFormHost } from './QhFormHost';
import { QhDatePickerDialog, QhTimePickerDialog } from './QhPickers';
import { QhTextButton, QhTextField } from './QhPrimitives';

@ComponentV2
export struct CalendarPlanningSheet {
  @Param dark: boolean = false;
  @Param task: Task = new Task('', '');
  @Param initial: ScheduleSlot = new ScheduleSlot('', '09:00', 30);
  @Param busy: boolean = false;
  @Event onSave: (slot: ScheduleSlot) => void = (slot: ScheduleSlot) => {};
  @Event onClose: () => void = () => {};
  @Local date: string = '';
  @Local time: string = '';
  @Local duration: string = '';
  @Local picker: string = '';

  aboutToAppear(): void {
    this.date = this.initial.date;
    this.time = this.initial.time;
    this.duration = String(this.initial.duration);
  }

  private validDuration(): boolean {
    const minutes = Number(this.duration);
    return Number.isSafeInteger(minutes) && minutes > 0 && minutes <= SCHEDULE_MAX_MINUTES;
  }

  @Builder
  fields() {
    Column({ space: QhSpacing.sm }) {
      Text(this.task.title).width('100%').fontSize(QhType.bodyLargeSize).fontColor(qhColors(this.dark).ink)
      if (this.task.repeatInstanceDate.length > 0) {
        Text('仅安排本次重复任务').width('100%').fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
      }
      QhTextButton({ label: `日期 ${this.date}`, dark: this.dark, onTap: () => { this.picker = 'date'; } })
      QhTextButton({ label: `开始 ${this.time}`, dark: this.dark, onTap: () => { this.picker = 'time'; } })
      QhTextField({ label: '时长（分钟）', value: this.duration, dark: this.dark, inputType: InputType.Number,
        maxLength: 7, isError: !this.validDuration(), onValueChange: (value: string) => { this.duration = value; } })
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      QhFormHost({ presentation: 'dialog', page: 'timeline', dark: this.dark, title: '选择排期时段', primaryLabel: '保存排期',
        primaryEnabled: !this.busy && this.validDuration(), onDismiss: this.onClose,
        onPrimary: () => { this.onSave(new ScheduleSlot(this.date, this.time, Number(this.duration))); },
        body: () => { this.fields() } })
      if (this.picker === 'date') {
        QhDatePickerDialog({ dark: this.dark, initialDate: this.date, allowClear: false, title: '选择排期日期',
          onDismiss: () => { this.picker = ''; }, onSelect: (value: string) => { this.date = value; this.picker = ''; } })
      } else if (this.picker === 'time') {
        QhTimePickerDialog({ dark: this.dark, initialTime: this.time,
          onDismiss: () => { this.picker = ''; }, onSelect: (value: string) => { this.time = value; this.picker = ''; } })
      }
    }.width('100%').height('100%')
  }
}

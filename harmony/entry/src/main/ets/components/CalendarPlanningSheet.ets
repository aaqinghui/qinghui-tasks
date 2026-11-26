import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { calendarScheduleConflicts, ScheduleSlot, SCHEDULE_MAX_MINUTES } from '../data/CalendarScheduleLogic';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import { Task } from '../data/TaskModels';
import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhDatePickerDialog, QhTimePickerDialog } from './QhPickers';
import { QhButton, QhChip, QhIconButton, QhTextButton, QhTextField } from './QhPrimitives';

@ComponentV2
export struct CalendarPlanningPicker {
  @Provider('qhAppearancePage') appearancePage: string = 'calendar';
  @Param dark: boolean = false;
  @Param waiting: Task[] = [];
  @Param scheduled: Task[] = [];
  @Event onChoose: (task: Task) => void = (task: Task) => {};
  @Event onClose: () => void = () => {};
  @Local showScheduled: boolean = false;
  @Local query: string = '';
  @Local pageSize: number = 40;

  private matchingTasks(): Task[] {
    const query = this.query.trim().toLowerCase();
    return (this.showScheduled ? this.scheduled : this.waiting).filter((task: Task) =>
      `${task.title} ${task.note}`.toLowerCase().includes(query));
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column().width('100%').height('100%').backgroundColor(qhColors(this.dark).scrim)
        .onClick(this.onClose)
      Column({ space: QhSpacing.sm }) {
        Row() {
          Text('选择要排期的任务')
            .layoutWeight(1).fontSize(QhType.titleLargeSize).fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          QhIconButton({ icon: 'close', label: '关闭任务选择', dark: this.dark, onTap: this.onClose })
        }
        .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          QhChip({
            label: '待安排', selected: !this.showScheduled, dark: this.dark,
            onTap: () => { this.showScheduled = false; this.pageSize = 40; }
          }).margin({ right: QhSpacing.xs })
          QhChip({
            label: '已排期', selected: this.showScheduled, dark: this.dark,
            onTap: () => { this.showScheduled = true; this.pageSize = 40; }
          })
        }
        .width('100%')
        QhTextField({
          value: this.query, placeholder: '搜索任务', dark: this.dark,
          onValueChange: (value: string) => { this.query = value; this.pageSize = 40; }
        })
        Scroll() {
          Column() {
            if (this.matchingTasks().length === 0) {
              Text(this.showScheduled ? '当前日期范围没有已排期任务。' : '没有可安排的任务。')
                .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
            }
            ForEach(this.matchingTasks().slice(0, this.pageSize), (task: Task) => {
              Column({ space: QhSpacing.xxs }) {
                Text(task.title).fontSize(QhType.bodyLargeSize).fontColor(qhColors(this.dark).ink)
                if (task.repeatInstanceDate.length > 0 || task.scheduleDate.length > 0) {
                  Text(task.repeatInstanceDate.length > 0 ? `实例 ${task.repeatInstanceDate}` :
                    `${task.scheduleDate} ${task.scheduleTime}`)
                    .fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
                }
              }
              .width('100%')
              .constraintSize({ minHeight: QhControl.minTouch })
              .padding(QhSpacing.xs)
              .alignItems(HorizontalAlign.Start)
              .onClick(() => { this.onChoose(task); })
            }, (task: Task) => task.id)
            if (this.matchingTasks().length > this.pageSize) {
              QhTextButton({
                label: '显示更多任务', dark: this.dark, onTap: () => { this.pageSize += 40; }
              })
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .constraintSize({ maxHeight: '45%' })
      }
      .width('100%')
      .padding(QhSpacing.lg)
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: qhRole(this.appearancePage, 'sheet').radius,
      topRight: qhRole(this.appearancePage, 'sheet').radius })
    }
    .width('100%')
    .height('100%')
  }
}

@ComponentV2
export struct CalendarPlanningSheet {
  @Provider('qhAppearancePage') appearancePage: string = 'calendar';
  @Param dark: boolean = false;
  @Param task: Task = new Task('', '');
  @Param initial: ScheduleSlot = new ScheduleSlot('', '09:00', 30);
  @Param tasks: Task[] = [];
  @Param events: ExternalCalendarEvent[] = [];
  @Param busy: boolean = false;
  @Event onSave: (slot: ScheduleSlot) => void = (slot: ScheduleSlot) => {};
  @Event onDrag: (duration: number) => void = (duration: number) => {};
  @Event onClose: () => void = () => {};
  @Local date: string = '';
  @Local time: string = '';
  @Local duration: string = '';
  @Local picker: string = '';
  @Local conflicts: string[] = [];

  aboutToAppear(): void {
    this.date = this.initial.date;
    this.time = this.initial.time;
    this.duration = String(this.initial.duration);
    this.updateConflicts();
  }

  @Monitor('tasks', 'events')
  onCalendarChanged(): void {
    this.updateConflicts();
  }

  private validDuration(): boolean {
    const minutes = Number(this.duration);
    return Number.isSafeInteger(minutes) && minutes > 0 && minutes <= SCHEDULE_MAX_MINUTES;
  }

  private slot(): ScheduleSlot {
    return new ScheduleSlot(this.date, this.time, Number(this.duration));
  }

  private updateConflicts(): void {
    try {
      this.conflicts = this.validDuration()
        ? calendarScheduleConflicts(this.task, this.slot(), this.tasks, this.events) : [];
    } catch (error) {
      this.conflicts = [];
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column().width('100%').height('100%').backgroundColor(qhColors(this.dark).scrim)
        .onClick(this.onClose)
      Column({ space: QhSpacing.sm }) {
        Row() {
          Text('选择时段')
            .layoutWeight(1).fontSize(QhType.titleLargeSize).fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          QhIconButton({ icon: 'close', label: '关闭排期', dark: this.dark, onTap: this.onClose })
        }
        .width('100%')
        Scroll() {
          Column({ space: QhSpacing.sm }) {
            Text(this.task.title)
              .width('100%').fontSize(QhType.bodyLargeSize).fontColor(qhColors(this.dark).ink)
            if (this.task.repeatInstanceDate.length > 0) {
              Text(`仅本次 · ${this.task.repeatInstanceDate}`)
                .width('100%').fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
            }
            Flex({ wrap: FlexWrap.Wrap }) {
              QhChip({
                label: this.date, dark: this.dark,
                onTap: () => { this.picker = 'date'; }
              }).margin({ right: QhSpacing.xs })
              QhChip({
                label: this.time, dark: this.dark,
                onTap: () => { this.picker = 'time'; }
              })
            }
            .width('100%')
            QhTextField({
              label: '时长（分钟）', value: this.duration, dark: this.dark, inputType: InputType.Number,
              maxLength: 7, isError: !this.validDuration(),
              onValueChange: (value: string) => { this.duration = value; this.updateConflicts(); }
            })
            if (this.conflicts.length > 0) {
              Text('此时段已有安排')
                .width('100%').fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).highRed)
              ForEach(this.conflicts, (text: string) => {
                Text(text).width('100%').fontSize(QhType.bodySmallSize).fontColor(qhColors(this.dark).ink)
              }, (text: string, index: number) => `${index}:${text}`)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .constraintSize({ maxHeight: '48%' })
        QhButton({
          label: this.conflicts.length > 0 ? '仍然安排' : '保存排期', dark: this.dark,
          stretch: true, loading: this.busy, isEnabled: !this.busy && this.validDuration(),
          onTap: () => { this.onSave(this.slot()); }
        })
        QhTextButton({
          label: '在时间轴拖动或点选', dark: this.dark, isEnabled: !this.busy && this.validDuration(), onTap: () => { this.onDrag(Number(this.duration)); }
        })
      }
      .width('100%')
      .padding(QhSpacing.lg)
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: qhRole(this.appearancePage, 'sheet').radius,
      topRight: qhRole(this.appearancePage, 'sheet').radius })
      if (this.picker.length > 0) {
        Stack({ alignContent: Alignment.Center }) {
          Column().width('100%').height('100%').backgroundColor(qhColors(this.dark).scrim)
            .onClick(() => { this.picker = ''; })
          if (this.picker === 'date') {
            QhDatePickerDialog({
              dark: this.dark, initialDate: this.date, allowClear: false, title: '选择排期日期',
              onDismiss: () => { this.picker = ''; },
              onSelect: (value: string) => { this.date = value; this.picker = ''; this.updateConflicts(); }
            })
          } else {
            QhTimePickerDialog({
              dark: this.dark, initialTime: this.time,
              onDismiss: () => { this.picker = ''; },
              onSelect: (value: string) => { this.time = value; this.picker = ''; this.updateConflicts(); }
            })
          }
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}

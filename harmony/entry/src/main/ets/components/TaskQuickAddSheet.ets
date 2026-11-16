import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { GalleryFields } from '../data/GalleryData';
import { Task, TaskCategory, TaskPriority, TaskProject } from '../data/TaskModels';
import { makeNewTask } from '../data/TaskLogic';
import { QhDatePickerDialog, QhTimePickerDialog } from './QhPickers';
import { QhButton, QhChip, QhIconButton, QhTextField, QhTextButton } from './QhPrimitives';

@ComponentV2
export struct TaskQuickAddSheet {
  @Param projects: TaskProject[] = [];
  @Param categories: TaskCategory[] = [];
  @Param initialDate: string = '';
  @Param defaultProjectId: string = 'inbox';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onSave: (task: Task) => void = (task: Task) => {};
  @Local title: string = '';
  @Local note: string = '';
  @Local projectId: string = 'inbox';
  @Local categoryId: string = 'life';
  @Local scheduleDate: string = '';
  @Local scheduleTime: string = '';
  @Local priority: string = TaskPriority.none;
  @Local showDatePicker: boolean = false;
  @Local showTimePicker: boolean = false;

  aboutToAppear(): void {
    this.scheduleDate = this.initialDate;
    this.projectId = this.defaultProjectId;
  }

  private save(): void {
    if (this.title.trim().length === 0) {
      return;
    }
    this.onSave(makeNewTask(
      this.title,
      this.note,
      this.projectId,
      this.categoryId,
      this.scheduleDate,
      this.scheduleTime,
      this.priority
    ));
  }

  @Builder
  optionLabel(label: string) {
    Text(label)
      .width('100%')
      .fontSize(QhType.labelLargeSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).mutedStrong)
  }

  @Builder
  sheetPanel() {
    Column() {
      Row() {
        Row()
          .width(38)
          .height(4)
          .borderRadius(2)
          .backgroundColor(qhColors(this.dark).line)
        Blank()
        QhIconButton({
          icon: 'close',
          dark: this.dark,
          onTap: () => {
            this.onClose();
          }
        })
      }
      .width('100%')
      .height(48)
      .alignItems(VerticalAlign.Center)
      Scroll() {
        Column({ space: QhSpacing.md }) {
          Column({ space: QhSpacing.xxs }) {
            Text('快速录入')
              .width('100%')
              .fontSize(QhType.headlineSize)
              .fontWeight(QhWeights.bold)
              .fontColor(qhColors(this.dark).ink)
            Text('记下一件事，日期和分类可以稍后调整。')
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).muted)
          }
          QhTextField({
            value: this.title,
            placeholder: GalleryFields.placeholder,
            dark: this.dark,
            onValueChange: (value: string) => {
              this.title = value;
            }
          })
          QhTextField({
            value: this.note,
            placeholder: GalleryFields.note,
            dark: this.dark,
            multiline: true,
            onValueChange: (value: string) => {
              this.note = value;
            }
          })
          this.optionLabel('清单')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.projects, (project: TaskProject) => {
              QhChip({
                label: project.name,
                selected: this.projectId === project.id,
                dark: this.dark,
                onTap: () => {
                  this.projectId = project.id;
                }
              })
                .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
            }, (project: TaskProject) => project.id)
          }
          .width('100%')
          this.optionLabel('分类')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.categories, (category: TaskCategory) => {
              QhChip({
                label: category.name,
                selected: this.categoryId === category.id,
                dark: this.dark,
                onTap: () => {
                  this.categoryId = category.id;
                }
              })
                .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
            }, (category: TaskCategory) => category.id)
          }
          .width('100%')
          Row({ space: QhSpacing.xs }) {
            QhTextButton({
              label: this.scheduleDate.length > 0 ? this.scheduleDate : '选择日期',
              dark: this.dark,
              onTap: () => {
                this.showDatePicker = true;
              }
            })
            QhTextButton({
              label: this.scheduleTime.length > 0 ? this.scheduleTime : '添加时间',
              dark: this.dark,
              onTap: () => {
                this.showTimePicker = true;
              }
            })
            if (this.scheduleDate.length > 0 || this.scheduleTime.length > 0) {
              QhTextButton({
                label: '清除',
                tone: 'danger',
                dark: this.dark,
                onTap: () => {
                  this.scheduleDate = '';
                  this.scheduleTime = '';
                }
              })
            }
            Blank()
          }
          .width('100%')
          this.optionLabel('优先级')
          Row({ space: QhSpacing.xs }) {
            QhChip({
              label: '无',
              selected: this.priority === TaskPriority.none,
              dark: this.dark,
              onTap: () => {
                this.priority = TaskPriority.none;
              }
            })
            QhChip({
              label: '低',
              selected: this.priority === TaskPriority.low,
              dark: this.dark,
              onTap: () => {
                this.priority = TaskPriority.low;
              }
            })
            QhChip({
              label: '中',
              selected: this.priority === TaskPriority.medium,
              dark: this.dark,
              onTap: () => {
                this.priority = TaskPriority.medium;
              }
            })
            QhChip({
              label: '高',
              selected: this.priority === TaskPriority.high,
              dark: this.dark,
              onTap: () => {
                this.priority = TaskPriority.high;
              }
            })
          }
          .width('100%')
          Row().height(QhSpacing.sm)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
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
          label: '保存任务',
          tone: 'primary',
          dark: this.dark,
          isEnabled: this.title.trim().length > 0,
          onTap: () => {
            this.save();
          }
        })
      }
      .width('100%')
      .height(64)
      .padding({ left: QhSpacing.lg, right: QhSpacing.lg })
    }
    .width('100%')
    .height('86%')
    .padding({
      left: QhSpacing.lg,
      right: QhSpacing.lg,
      top: QhSpacing.xs,
      bottom: QhSpacing.xs
    })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius({ topLeft: QhRadius.xl, topRight: QhRadius.xl })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.onClose();
        })
      this.sheetPanel()
      if (this.showDatePicker) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(qhColors(this.dark).scrim)
            .onClick(() => {
              this.showDatePicker = false;
            })
          QhDatePickerDialog({
            dark: this.dark,
            initialDate: this.scheduleDate.length > 0 ? this.scheduleDate : this.initialDate,
            onDismiss: () => {
              this.showDatePicker = false;
            },
            onSelect: (date: string) => {
              this.scheduleDate = date;
              this.showDatePicker = false;
            }
          })
        }
        .width('100%')
        .height('100%')
      }
      if (this.showTimePicker) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(qhColors(this.dark).scrim)
            .onClick(() => {
              this.showTimePicker = false;
            })
          QhTimePickerDialog({
            dark: this.dark,
            initialTime: this.scheduleTime.length > 0 ? this.scheduleTime : '18:00',
            onDismiss: () => {
              this.showTimePicker = false;
            },
            onSelect: (time: string) => {
              this.scheduleTime = time;
              this.showTimePicker = false;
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

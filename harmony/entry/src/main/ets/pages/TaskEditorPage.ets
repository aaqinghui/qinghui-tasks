import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { canSaveTask, cloneTask, todayIso } from '../data/TaskLogic';
import { Task, TaskCategory, TaskPriority, TaskProject } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import {
  repeatOccurrence,
  repeatRuleLabel,
  withRepeatInstanceEdits,
  withRepeatInstanceSkipped
} from '../data/RepeatProjection';
import { ChoiceSheet } from '../components/ChoiceSheet';
import { QhDialog } from '../components/QhFeedback';
import { QhDatePickerDialog, QhTimePickerDialog } from '../components/QhPickers';
import { RepeatSettingsSheet } from '../components/RepeatSettingsSheet';
import {
  QhButton,
  QhChip,
  QhIconButton,
  QhSwitch,
  QhTextButton,
  QhTextField
} from '../components/QhPrimitives';

@ComponentV2
export struct TaskEditorPage {
  @Param taskId: string = '';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onSaved: (task: Task) => void = (task: Task) => {};
  @Event onDeleted: () => void = () => {};
  @Local loaded: boolean = false;
  @Local loadFailed: boolean = false;
  @Local task: Task = new Task('', '');
  @Local title: string = '';
  @Local note: string = '';
  @Local projectId: string = 'inbox';
  @Local categoryId: string = 'life';
  @Local scheduleDate: string = '';
  @Local scheduleTime: string = '';
  @Local priority: string = TaskPriority.none;
  @Local completed: boolean = false;
  @Local repeatJson: string = '';
  @Local repeatSeries: Task = new Task('', '');
  @Local isRepeatOccurrence: boolean = false;
  @Local repeatInstanceDate: string = '';
  @Local projects: TaskProject[] = [];
  @Local categories: TaskCategory[] = [];
  @Local showDatePicker: boolean = false;
  @Local showTimePicker: boolean = false;
  @Local showDeleteDialog: boolean = false;
  @Local showMoreSheet: boolean = false;
  @Local showProjectPicker: boolean = false;
  @Local showPriorityPicker: boolean = false;
  @Local showRepeatSheet: boolean = false;
  @Local saveError: string = '';

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    try {
      const repository = TaskRepository.shared();
      const separator = this.taskId.indexOf('::');
      let task: Task | undefined = undefined;
      if (separator > 0) {
        this.isRepeatOccurrence = true;
        const seriesId = this.taskId.substring(0, separator);
        this.repeatInstanceDate = this.taskId.substring(separator + 2);
        const series = await repository.getTask(seriesId);
        if (series === undefined) {
          this.loadFailed = true;
          return;
        }
        this.repeatSeries = series;
        task = repeatOccurrence(this.repeatSeries, this.repeatInstanceDate);
      } else {
        task = await repository.getTask(this.taskId);
      }
      this.projects = await repository.getProjects();
      this.categories = await repository.getCategories();
      if (task === undefined) {
        this.loadFailed = true;
        return;
      }
      this.task = task;
      this.title = task.title;
      this.note = task.note;
      this.projectId = task.projectId;
      this.categoryId = task.categoryId;
      this.scheduleDate = task.scheduleDate;
      this.scheduleTime = task.scheduleTime;
      this.priority = task.priority;
      this.completed = task.completed;
      this.repeatJson = this.isRepeatOccurrence ? this.repeatSeries.repeatJson : task.repeatJson;
      this.loaded = true;
    } catch (error) {
      this.loadFailed = true;
    }
  }

  private async save(): Promise<void> {
    if (!canSaveTask(this.title)) {
      return;
    }
    this.saveError = '';
    try {
      const updated = cloneTask(this.task);
      updated.title = this.title.trim();
      updated.note = this.note.trim();
      updated.projectId = this.projectId;
      updated.categoryId = this.categoryId;
      updated.scheduleDate = this.scheduleDate;
      updated.scheduleTime = this.scheduleTime;
      updated.priority = this.priority;
      updated.completed = this.completed;
      let saved: Task;
      if (this.isRepeatOccurrence) {
        updated.repeatJson = this.repeatSeries.repeatJson;
        const series = withRepeatInstanceEdits(
          this.repeatSeries,
          this.repeatInstanceDate,
          updated
        );
        saved = await TaskRepository.shared().saveTask(series, false);
      } else {
        updated.repeatJson = this.repeatJson;
        saved = await TaskRepository.shared().saveTask(updated, false);
      }
      this.onSaved(saved);
    } catch (error) {
      this.saveError = '保存失败，请重试。';
    }
  }

  private async deleteTask(): Promise<void> {
    if (this.isRepeatOccurrence) {
      const series = withRepeatInstanceSkipped(this.repeatSeries, this.repeatInstanceDate);
      await TaskRepository.shared().saveTask(series, false);
    } else {
      await TaskRepository.shared().softDeleteTask(this.taskId);
    }
    this.onDeleted();
  }

  private projectName(): string {
    for (let index = 0; index < this.projects.length; index += 1) {
      if (this.projects[index].id === this.projectId) {
        return this.projects[index].name;
      }
    }
    return '收集箱';
  }

  private projectOptions(): string[] {
    return this.projects.map((project: TaskProject) => project.name);
  }

  private projectIndex(): number {
    for (let index = 0; index < this.projects.length; index += 1) {
      if (this.projects[index].id === this.projectId) {
        return index;
      }
    }
    return 0;
  }

  private prioritySubtitle(): string {
    return this.priority === TaskPriority.none ? '优先级' : `◆ ${TaskPriority.label(this.priority)}`;
  }

  private priorityIndex(): number {
    if (this.priority === TaskPriority.low) {
      return 1;
    }
    if (this.priority === TaskPriority.medium) {
      return 2;
    }
    if (this.priority === TaskPriority.high) {
      return 3;
    }
    return 0;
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
  editorTopBar() {
    Column() {
      Row({ space: 2 }) {
        QhIconButton({
          icon: 'back',
          dark: this.dark,
          onTap: () => {
            this.onClose();
          }
        })
        QhTextButton({
          label: this.projectName(),
          dark: this.dark,
          onTap: () => {
            this.showProjectPicker = true;
          }
        })
        QhTextButton({
          label: this.prioritySubtitle(),
          dark: this.dark,
          onTap: () => {
            this.showPriorityPicker = true;
          }
        })
        Blank()
        QhTextButton({
          label: '保存',
          dark: this.dark,
          isEnabled: canSaveTask(this.title),
          onTap: () => {
            this.save();
          }
        })
        QhIconButton({
          icon: 'more',
          dark: this.dark,
          onTap: () => {
            this.showMoreSheet = true;
          }
        })
      }
      .width('100%')
      .height(QhControl.topBarHeight)
      .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs })
      .alignItems(VerticalAlign.Center)
      Row()
        .width('100%')
        .height(1)
        .backgroundColor(qhColors(this.dark).line)
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
  }

  @Builder
  editorBody() {
    Scroll() {
      Column({ space: QhSpacing.md }) {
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
          Blank()
          Text('完成')
            .fontSize(QhType.bodyMediumSize)
            .fontColor(qhColors(this.dark).mutedStrong)
          QhSwitch({
            checked: this.completed,
            dark: this.dark,
            onCheckedChange: (checked: boolean) => {
              this.completed = checked;
            }
          })
        }
        .width('100%')
        .height(QhControl.minTouch)
        .alignItems(VerticalAlign.Center)
        if (this.isRepeatOccurrence) {
          Row() {
            Text('重复任务 · 本次修改不会改变整个系列')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).mutedStrong)
          }
          .width('100%')
          .padding({
            left: QhSpacing.sm,
            right: QhSpacing.sm,
            top: QhSpacing.xs,
            bottom: QhSpacing.xs
          })
          .backgroundColor(qhColors(this.dark).primarySoft)
          .borderRadius(QhRadius.sm)
        }
        QhTextField({
          value: this.title,
          placeholder: '任务标题',
          dark: this.dark,
          onValueChange: (value: string) => {
            this.title = value;
          }
        })
        QhTextField({
          value: this.note,
          placeholder: '补充描述',
          dark: this.dark,
          multiline: true,
          onValueChange: (value: string) => {
            this.note = value;
          }
        })
        if (this.saveError.length > 0) {
          Text(this.saveError)
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).highRed)
        }
        this.optionLabel('清单')
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.projects, (project: TaskProject) => {
            QhChip({
              label: project.name,
              selected: this.projectId === project.id,
              dark: this.dark,
              onTap: () => {
                this.projectId = project.id;
                this.showProjectPicker = false;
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
        this.optionLabel('重复')
        Row({ space: QhSpacing.xs }) {
          QhTextButton({
            label: this.isRepeatOccurrence
              ? `${repeatRuleLabel(this.repeatJson)} · 系列规则`
              : repeatRuleLabel(this.repeatJson),
            dark: this.dark,
            isEnabled: !this.isRepeatOccurrence,
            onTap: () => {
              this.showRepeatSheet = true;
            }
          })
          Blank()
        }
        .width('100%')
        Row() {
          QhTextButton({
            label: this.isRepeatOccurrence ? '跳过本次' : '删除任务',
            tone: 'danger',
            dark: this.dark,
            onTap: () => {
              this.showDeleteDialog = true;
            }
          })
          Blank()
        }
        .width('100%')
        Row().height(QhSpacing.xl)
      }
      .width('100%')
      .padding({
        left: QhSpacing.md,
        right: QhSpacing.md,
        top: QhSpacing.sm,
        bottom: QhSpacing.md
      })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  moreSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.showMoreSheet = false;
        })
      Column({ space: QhSpacing.xs }) {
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
              this.showMoreSheet = false;
            }
          })
        }
        .width('100%')
        .height(48)
        .alignItems(VerticalAlign.Center)
        Text('任务操作')
          .width('100%')
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        Row() {
          QhTextButton({
            label: this.isRepeatOccurrence ? '跳过本次' : '删除任务',
            tone: 'danger',
            dark: this.dark,
            onTap: () => {
              this.showMoreSheet = false;
              this.showDeleteDialog = true;
            }
          })
          Blank()
        }
        .width('100%')
        .height(56)
        Row().height(QhSpacing.sm)
      }
      .width('100%')
      .padding({
        left: QhSpacing.lg,
        right: QhSpacing.lg,
        top: QhSpacing.xs,
        bottom: QhSpacing.sm
      })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: QhRadius.xl, topRight: QhRadius.xl })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        this.editorTopBar()
        if (!this.loaded && !this.loadFailed) {
          Column({ space: QhSpacing.sm }) {
            Text('正在读取任务…')
              .fontSize(QhType.bodyMediumSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.loadFailed) {
          Column({ space: QhSpacing.sm }) {
            Text('任务不存在或读取失败')
              .fontSize(QhType.titleMediumSize)
              .fontColor(qhColors(this.dark).ink)
            QhTextButton({
              label: '返回',
              dark: this.dark,
              onTap: () => {
                this.onClose();
              }
            })
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          Column() {
            this.editorBody()
          }
          .layoutWeight(1)
          .width('100%')
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
      if (this.showProjectPicker) {
        ChoiceSheet({
          title: '选择清单',
          options: this.projectOptions(),
          selectedIndex: this.projectIndex(),
          dark: this.dark,
          onClose: () => {
            this.showProjectPicker = false;
          },
          onSelect: (index: number) => {
            if (index >= 0 && index < this.projects.length) {
              this.projectId = this.projects[index].id;
            }
            this.showProjectPicker = false;
          }
        })
      }
      if (this.showPriorityPicker) {
        ChoiceSheet({
          title: '优先级',
          options: ['无', '低', '中', '高'],
          selectedIndex: this.priorityIndex(),
          dark: this.dark,
          onClose: () => {
            this.showPriorityPicker = false;
          },
          onSelect: (index: number) => {
            this.priority = index === 1
              ? TaskPriority.low
              : (index === 2
                ? TaskPriority.medium
                : (index === 3 ? TaskPriority.high : TaskPriority.none));
            this.showPriorityPicker = false;
          }
        })
      }
      if (this.showMoreSheet) {
        this.moreSheet()
      }
      if (this.showDeleteDialog) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(qhColors(this.dark).scrim)
            .onClick(() => {
              this.showDeleteDialog = false;
            })
          QhDialog({
            dark: this.dark,
            title: this.isRepeatOccurrence ? '跳过这一次？' : '删除这个任务？',
            body: this.isRepeatOccurrence
              ? '只会跳过当前日期，其他日期的重复任务保持不变。'
              : '删除后会立即从任务页移除，并保留软删除标记。',
            confirmLabel: this.isRepeatOccurrence ? '跳过' : '删除',
            cancelLabel: '取消',
            onCancel: () => {
              this.showDeleteDialog = false;
            },
            onConfirm: () => {
              this.showDeleteDialog = false;
              this.deleteTask();
            }
          })
        }
        .width('100%')
        .height('100%')
      }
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
            initialDate: this.scheduleDate.length > 0 ? this.scheduleDate : todayIso(),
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
      if (this.showRepeatSheet) {
        RepeatSettingsSheet({
          baseDate: this.scheduleDate.length > 0 ? this.scheduleDate : todayIso(),
          initialJson: this.repeatJson,
          dark: this.dark,
          onClose: () => {
            this.showRepeatSheet = false;
          },
          onSave: (repeatJson: string) => {
            this.repeatJson = repeatJson;
            this.showRepeatSheet = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }
}

import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { GalleryFields } from '../data/GalleryData';
import { Task, TaskCategory, TaskPriority, TaskProject, TaskTag } from '../data/TaskModels';
import { makeNewTask, todayIso } from '../data/TaskLogic';
import { encodeReminderTimes } from '../data/TaskJson';
import {
  ParsedQuickAdd,
  parseQuickAdd,
  quickAddDateLabel
} from '../data/QuickAddParser';
import { ChoiceSheet } from './ChoiceSheet';
import { QhDatePickerDialog, QhTimePickerDialog } from './QhPickers';
import {
  QhButton,
  QhChip,
  QhIconButton,
  QhTextField,
  QhTextButton
} from './QhPrimitives';

@ComponentV2
export struct TaskQuickAddSheet {
  @Param projects: TaskProject[] = [];
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param initialDate: string = '';
  @Param initialTime: string = '';
  @Param initialTitle: string = '';
  @Param initialNote: string = '';
  @Param defaultProjectId: string = 'inbox';
  @Param defaultCategoryId: string = 'life';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onSave: (task: Task) => void = (task: Task) => {};
  @Local title: string = '';
  @Local parsed: ParsedQuickAdd = new ParsedQuickAdd();
  @Local note: string = '';
  @Local projectId: string = 'inbox';
  @Local categoryId: string = 'life';
  @Local scheduleDate: string = '';
  @Local scheduleTime: string = '';
  @Local reminderTime: string = '';
  @Local priority: string = TaskPriority.none;
  @Local tagIds: string[] = [];
  @Local dateSuppressed: boolean = false;
  @Local timeSuppressed: boolean = false;
  @Local reminderSuppressed: boolean = false;
  @Local prioritySuppressed: boolean = false;
  @Local projectSuppressed: boolean = false;
  @Local clearedTagNames: string[] = [];
  @Local showDatePicker: boolean = false;
  @Local showTimePicker: boolean = false;
  @Local showReminderPicker: boolean = false;
  @Local showProjectPicker: boolean = false;
  @Local showCategoryPicker: boolean = false;
  @Local showPriorityPicker: boolean = false;

  aboutToAppear(): void {
    this.scheduleDate = this.initialDate;
    this.scheduleTime = this.initialTime;
    this.projectId = this.defaultProjectId;
    this.categoryId = this.defaultCategoryId;
    this.note = this.initialNote;
    this.reparse(this.initialTitle);
  }

  private reparse(value: string): void {
    this.title = value;
    this.parsed = parseQuickAdd(value, todayIso());
  }

  private effectiveDate(): string {
    if (!this.dateSuppressed && this.parsed.dueDate.length > 0) {
      return this.parsed.dueDate;
    }
    return this.scheduleDate;
  }

  private effectiveTime(): string {
    if (!this.timeSuppressed && this.parsed.time.length > 0) {
      return this.parsed.time;
    }
    return this.scheduleTime;
  }

  private effectiveReminder(): string {
    if (!this.reminderSuppressed && this.parsed.reminderTime.length > 0) {
      return this.parsed.reminderTime;
    }
    return this.reminderTime;
  }

  private effectivePriority(): string {
    if (!this.prioritySuppressed && this.parsed.priority !== TaskPriority.none) {
      return this.parsed.priority;
    }
    return this.priority;
  }

  private effectiveProjectId(): string {
    if (!this.projectSuppressed && this.parsed.projectName.length > 0) {
      for (let index = 0; index < this.projects.length; index += 1) {
        const project = this.projects[index];
        if (project.name.toLowerCase() === this.parsed.projectName.toLowerCase() ||
          project.id.toLowerCase() === this.parsed.projectName.toLowerCase()) {
          return project.id;
        }
      }
    }
    return this.projectId;
  }

  private effectiveTagIds(): string[] {
    const result = this.tagIds.slice();
    const parsedNames = this.parsed.tagNames;
    for (let index = 0; index < parsedNames.length; index += 1) {
      const name = parsedNames[index];
      if (this.clearedTagNames.indexOf(name.toLowerCase()) >= 0) {
        continue;
      }
      for (let tagIndex = 0; tagIndex < this.tags.length; tagIndex += 1) {
        const tag = this.tags[tagIndex];
        if (tag.name.toLowerCase() === name.toLowerCase() && result.indexOf(tag.id) < 0) {
          result.push(tag.id);
        }
      }
    }
    return result;
  }

  private selectedProjectName(): string {
    const id = this.effectiveProjectId();
    for (let index = 0; index < this.projects.length; index += 1) {
      if (this.projects[index].id === id) {
        return this.projects[index].name;
      }
    }
    return '收集箱';
  }

  private selectedCategoryName(): string {
    for (let index = 0; index < this.categories.length; index += 1) {
      if (this.categories[index].id === this.categoryId) {
        return this.categories[index].name;
      }
    }
    return '生活';
  }

  private projectIndex(): number {
    const id = this.effectiveProjectId();
    for (let index = 0; index < this.projects.length; index += 1) {
      if (this.projects[index].id === id) {
        return index;
      }
    }
    return 0;
  }

  private categoryIndex(): number {
    for (let index = 0; index < this.categories.length; index += 1) {
      if (this.categories[index].id === this.categoryId) {
        return index;
      }
    }
    return 0;
  }

  private priorityIndex(): number {
    const value = this.effectivePriority();
    if (value === TaskPriority.low) {
      return 1;
    }
    if (value === TaskPriority.medium) {
      return 2;
    }
    if (value === TaskPriority.high) {
      return 3;
    }
    return 0;
  }

  private hasParsedMetadata(): boolean {
    return this.parsed.dueDate.length > 0 ||
      this.parsed.time.length > 0 ||
      this.parsed.reminderTime.length > 0 ||
      this.parsed.priority !== TaskPriority.none ||
      this.parsed.projectName.length > 0 ||
      this.parsed.tagNames.length > 0;
  }

  private canSave(): boolean {
    return this.parsed.title.trim().length > 0;
  }

  private clearParsedDate(): void {
    this.dateSuppressed = true;
    this.scheduleDate = '';
  }

  private clearParsedTime(): void {
    this.timeSuppressed = true;
    this.scheduleTime = '';
  }

  private clearParsedReminder(): void {
    this.reminderSuppressed = true;
    this.reminderTime = '';
  }

  private clearParsedPriority(): void {
    this.prioritySuppressed = true;
    this.priority = TaskPriority.none;
  }

  private clearParsedProject(): void {
    this.projectSuppressed = true;
    this.projectId = this.defaultProjectId;
  }

  private clearParsedTag(name: string): void {
    if (this.clearedTagNames.indexOf(name.toLowerCase()) < 0) {
      this.clearedTagNames.push(name.toLowerCase());
    }
    for (let index = 0; index < this.tags.length; index += 1) {
      if (this.tags[index].name.toLowerCase() === name.toLowerCase()) {
        this.tagIds = this.tagIds.filter((id: string) => id !== this.tags[index].id);
      }
    }
  }

  private toggleTag(tag: TaskTag): void {
    const effective = this.effectiveTagIds();
    if (effective.indexOf(tag.id) >= 0) {
      this.tagIds = this.tagIds.filter((id: string) => id !== tag.id);
      if (this.parsed.tagNames.some((name: string) =>
        name.toLowerCase() === tag.name.toLowerCase()) &&
        this.clearedTagNames.indexOf(tag.name.toLowerCase()) < 0) {
        this.clearedTagNames.push(tag.name.toLowerCase());
      }
    } else {
      this.tagIds = this.tagIds.concat([tag.id]);
      this.clearedTagNames = this.clearedTagNames.filter((name: string) =>
        name !== tag.name.toLowerCase());
    }
  }

  private save(): void {
    if (!this.canSave()) {
      return;
    }
    const projectId = this.effectiveProjectId();
    const categoryId = this.categoryId;
    const date = this.effectiveDate();
    const time = this.effectiveTime();
    const reminder = this.effectiveReminder();
    const task = makeNewTask(
      this.parsed.title,
      this.note,
      projectId,
      categoryId,
      date,
      time,
      this.effectivePriority()
    );
    task.remindersJson = reminder.length > 0 ? encodeReminderTimes([reminder]) : '';
    task.tagIds = this.effectiveTagIds();
    this.onSave(task);
  }

  @Builder
  chipGroup(label: string, onEdit: () => void, onClear: () => void) {
    Row({ space: 2 }) {
      QhChip({
        label: label,
        selected: true,
        dark: this.dark,
        onTap: onEdit
      })
      QhIconButton({
        icon: 'close',
        label: `清除${label}`,
        dark: this.dark,
        onTap: onClear
      })
        .width(48)
        .height(48)
    }
    .height(QhControl.minTouch)
  }

  @Builder
  parsedChips() {
    if (this.hasParsedMetadata()) {
      Flex({ wrap: FlexWrap.Wrap }) {
        if (this.effectiveDate().length > 0) {
          this.chipGroup(
            quickAddDateLabel(this.effectiveDate(), todayIso()),
            () => {
              this.showDatePicker = true;
            },
            () => {
              this.clearParsedDate();
            }
          )
        }
        if (this.effectiveTime().length > 0) {
          this.chipGroup(
            this.effectiveTime(),
            () => {
              this.showTimePicker = true;
            },
            () => {
              this.clearParsedTime();
            }
          )
        }
        if (this.effectiveReminder().length > 0 &&
          this.effectiveReminder() !== this.effectiveTime()) {
          this.chipGroup(
            `${this.effectiveReminder()} 提醒`,
            () => {
              this.showReminderPicker = true;
            },
            () => {
              this.clearParsedReminder();
            }
          )
        }
        if (this.effectivePriority() !== TaskPriority.none) {
          this.chipGroup(
            `${TaskPriority.label(this.effectivePriority())}优先级`,
            () => {
              this.showPriorityPicker = true;
            },
            () => {
              this.clearParsedPriority();
            }
          )
        }
        if (this.parsed.projectName.length > 0 && !this.projectSuppressed) {
          this.chipGroup(
            `@${this.selectedProjectName()}`,
            () => {
              this.showProjectPicker = true;
            },
            () => {
              this.clearParsedProject();
            }
          )
        }
        ForEach(this.parsed.tagNames, (name: string) => {
          if (this.clearedTagNames.indexOf(name.toLowerCase()) < 0) {
            this.chipGroup(
              `#${name}`,
              () => {},
              () => {
                this.clearParsedTag(name);
              }
            )
          }
        }, (name: string) => name)
      }
      .width('100%')
    }
  }

  @Builder
  actionChip(label: string, selected: boolean, onTap: () => void) {
    QhChip({
      label: label,
      selected: selected,
      dark: this.dark,
      onTap: onTap
    })
      .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
  }

  @Builder
  manualActions() {
    Flex({ wrap: FlexWrap.Wrap }) {
      this.actionChip(
        this.effectiveDate().length > 0
          ? quickAddDateLabel(this.effectiveDate(), todayIso())
          : '日期',
        this.effectiveDate().length > 0,
        () => {
          this.showDatePicker = true;
        }
      )
      this.actionChip(
        this.effectiveTime().length > 0 ? this.effectiveTime() : '时间',
        this.effectiveTime().length > 0,
        () => {
          this.showTimePicker = true;
        }
      )
      this.actionChip(
        this.effectiveReminder().length > 0 ? `${this.effectiveReminder()} 提醒` : '提醒',
        this.effectiveReminder().length > 0,
        () => {
          this.showReminderPicker = true;
        }
      )
      this.actionChip(
        this.effectivePriority() === TaskPriority.none
          ? '优先级'
          : `${TaskPriority.label(this.effectivePriority())}优先级`,
        this.effectivePriority() !== TaskPriority.none,
        () => {
          this.showPriorityPicker = true;
        }
      )
      this.actionChip(this.selectedProjectName(), true, () => {
        this.showProjectPicker = true;
      })
      this.actionChip(this.selectedCategoryName(), true, () => {
        this.showCategoryPicker = true;
      })
      this.actionChip(
        this.effectiveTagIds().length > 0 ? `标签 ${this.effectiveTagIds().length}` : '标签',
        this.effectiveTagIds().length > 0,
        () => {}
      )
    }
    .width('100%')
  }

  @Builder
  tagStrip() {
    this.optionLabel('标签')
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.tags, (tag: TaskTag) => {
        QhChip({
          label: `#${tag.name}`,
          selected: this.effectiveTagIds().indexOf(tag.id) >= 0,
          dark: this.dark,
          onTap: () => {
            this.toggleTag(tag);
          }
        })
          .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
      }, (tag: TaskTag) => tag.id)
    }
    .width('100%')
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
          label: '关闭快速录入',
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
        Column({ space: QhSpacing.sm }) {
          Column({ space: QhSpacing.xxs }) {
            Text('快速录入')
              .width('100%')
              .fontSize(QhType.headlineSize)
              .fontWeight(QhWeights.bold)
              .fontColor(qhColors(this.dark).ink)
            Text('日期、时间、标签、清单和优先级可直接写在标题里。')
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).muted)
          }
          QhTextField({
            value: this.title,
            placeholder: GalleryFields.placeholder,
            dark: this.dark,
            onValueChange: (value: string) => {
              this.reparse(value);
            }
          })
          this.parsedChips()
          QhTextField({
            value: this.note,
            placeholder: GalleryFields.note,
            dark: this.dark,
            multiline: true,
            onValueChange: (value: string) => {
              this.note = value;
            }
          })
          this.manualActions()
          this.tagStrip()
          if (this.title.trim().length > 0) {
            Text(`净标题：${this.parsed.title}`)
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).primary)
              .maxLines(2)
          }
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
          isEnabled: this.canSave(),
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
    .height('90%')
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
      if (this.showProjectPicker) {
        ChoiceSheet({
          title: '选择清单',
          options: this.projects.map((project: TaskProject) => project.name),
          selectedIndex: this.projectIndex(),
          dark: this.dark,
          onClose: () => {
            this.showProjectPicker = false;
          },
          onSelect: (index: number) => {
            if (index >= 0 && index < this.projects.length) {
              this.projectId = this.projects[index].id;
              this.projectSuppressed = true;
            }
            this.showProjectPicker = false;
          }
        })
      }
      if (this.showCategoryPicker) {
        ChoiceSheet({
          title: '选择分类',
          options: this.categories.map((category: TaskCategory) => category.name),
          selectedIndex: this.categoryIndex(),
          dark: this.dark,
          onClose: () => {
            this.showCategoryPicker = false;
          },
          onSelect: (index: number) => {
            if (index >= 0 && index < this.categories.length) {
              this.categoryId = this.categories[index].id;
            }
            this.showCategoryPicker = false;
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
            this.prioritySuppressed = true;
            this.showPriorityPicker = false;
          }
        })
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
            initialDate: this.effectiveDate().length > 0 ? this.effectiveDate() : todayIso(),
            onDismiss: () => {
              this.showDatePicker = false;
            },
            onSelect: (date: string) => {
              this.scheduleDate = date;
              this.dateSuppressed = true;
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
            initialTime: this.effectiveTime().length > 0 ? this.effectiveTime() : '18:00',
            onDismiss: () => {
              this.showTimePicker = false;
            },
            onSelect: (time: string) => {
              this.scheduleTime = time;
              this.timeSuppressed = true;
              this.showTimePicker = false;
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
            initialTime: this.effectiveReminder().length > 0
              ? this.effectiveReminder()
              : (this.effectiveTime().length > 0 ? this.effectiveTime() : '09:00'),
            onDismiss: () => {
              this.showReminderPicker = false;
            },
            onSelect: (time: string) => {
              this.reminderTime = time;
              this.reminderSuppressed = true;
              this.showReminderPicker = false;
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

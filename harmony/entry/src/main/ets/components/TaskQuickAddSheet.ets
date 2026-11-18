import { uiAppearance } from '@kit.ArkUI';
import {
  QhControl,
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { GalleryFields } from '../data/GalleryData';
import { Task, TaskCategory, TaskPriority, TaskProject, TaskTag } from '../data/TaskModels';
import { formatLongDate, makeNewTask, todayIso } from '../data/TaskLogic';
import { encodeReminderTimes } from '../data/TaskJson';
import {
  ParsedQuickAdd,
  parseQuickAdd
} from '../data/QuickAddParser';
import { ChoiceSheet } from './ChoiceSheet';
import { QhIcon } from './QhIcon';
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
  @Event onMore: (task: Task) => void = (task: Task) => {};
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
  @Local showTags: boolean = false;
  @Local largeFont: boolean = false;

  aboutToAppear(): void {
    try {
      this.largeFont = uiAppearance.getFontScale() >= 1.4;
    } catch (error) {
      this.largeFont = false;
    }
    this.scheduleDate = this.initialDate;
    this.scheduleTime = this.initialTime;
    this.projectId = this.defaultProjectId;
    this.categoryId = this.defaultCategoryId;
    this.note = this.initialNote;
    this.reparse(this.initialTitle);
    setTimeout(() => {
      try {
        this.getUIContext().getFocusController().requestFocus('quick-add-title');
      } catch (error) {
        console.error('QH quick add focus failed');
      }
    }, 120);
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

  private recognitionLabels(): string[] {
    const labels: string[] = [];
    if (this.parsed.dueDate.length > 0 && !this.dateSuppressed) {
      labels.push(formatLongDate(this.parsed.dueDate));
    }
    if (this.parsed.reminderTime.length > 0 && !this.reminderSuppressed) {
      labels.push(`${this.parsed.reminderTime} 提醒`);
    }
    if (this.parsed.priority !== TaskPriority.none && !this.prioritySuppressed) {
      labels.push(`${TaskPriority.label(this.parsed.priority)}优先级`);
    }
    if (this.parsed.projectName.length > 0 && !this.projectSuppressed) {
      const found = this.projects.some((project: TaskProject) =>
        project.name.toLowerCase() === this.parsed.projectName.toLowerCase() ||
        project.id.toLowerCase() === this.parsed.projectName.toLowerCase());
      labels.push(found ? `@${this.parsed.projectName}` : `@${this.parsed.projectName} 未找到`);
    }
    this.parsed.tagNames.forEach((name: string) => {
      if (this.clearedTagNames.indexOf(name.toLowerCase()) >= 0) {
        return;
      }
      const found = this.tags.some((tag: TaskTag) =>
        tag.name.toLowerCase() === name.toLowerCase());
      labels.push(found ? `#${name}` : `#${name} 新标签`);
    });
    return labels;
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

  private draftTask(): Task {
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
    return task;
  }

  private save(): void {
    if (!this.canSave()) {
      return;
    }
    const task = this.draftTask();
    this.onSave(task);
  }

  private openAdvanced(): void {
    if (!this.canSave()) {
      return;
    }
    this.onMore(this.draftTask());
  }

  @Computed
  get dateChipLabel(): string {
    return this.effectiveDate().length > 0
      ? formatLongDate(this.effectiveDate())
      : '日期';
  }

  @Computed
  get priorityChipLabel(): string {
    const value = this.effectivePriority();
    return value === TaskPriority.none
      ? '优先级'
      : `${TaskPriority.label(value)}优先级`;
  }

  @Computed
  get tagChipLabel(): string {
    const count = this.effectiveTagIds().length;
    return count > 0 ? `标签 ${count}` : '标签';
  }

  @Computed
  get reminderChipLabel(): string {
    return this.effectiveReminder().length > 0
      ? this.effectiveReminder()
      : '提醒';
  }

  @Computed
  get projectChipLabel(): string {
    return this.selectedProjectName();
  }

  @Computed
  get categoryChipLabel(): string {
    return this.selectedCategoryName();
  }

  @Computed
  get recognitionText(): string {
    const labels = this.recognitionLabels();
    return labels.length > 0 ? `识别为 ${labels.join(' · ')}` : '';
  }

  @Builder
  recognitionLine() {
    if (this.recognitionText.length > 0) {
      Text(this.recognitionText)
        .width('100%')
        .fontSize(QhType.labelMediumSize)
        .lineHeight(QhType.labelMediumLine)
        .fontColor(qhColors(this.dark).primary)
        .maxLines(3)
    }
  }

  @Builder
  propertyChips() {
    if (this.largeFont) {
      Flex({ wrap: FlexWrap.Wrap }) {
        QuickAddPropertyChip({
          icon: 'calendar',
          label: this.dateChipLabel,
          selected: this.effectiveDate().length > 0,
          dark: this.dark,
          onTap: () => {
            this.showDatePicker = true;
          }
        })
          .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
        QuickAddPropertyChip({
          icon: 'flag',
          label: this.priorityChipLabel,
          selected: this.effectivePriority() !== TaskPriority.none,
          dark: this.dark,
          onTap: () => {
            this.showPriorityPicker = true;
          }
        })
          .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
        QuickAddPropertyChip({
          icon: 'tag',
          label: this.tagChipLabel,
          selected: this.effectiveTagIds().length > 0,
          dark: this.dark,
          onTap: () => {
            this.showTags = true;
          }
        })
          .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
        QuickAddPropertyChip({
          icon: 'tune',
          label: this.categoryChipLabel,
          selected: true,
          dark: this.dark,
          onTap: () => {
            this.showCategoryPicker = true;
          }
        })
          .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
        QuickAddPropertyChip({
          icon: 'folder_open',
          label: this.projectChipLabel,
          selected: this.effectiveProjectId() !== 'inbox',
          dark: this.dark,
          onTap: () => {
            this.showProjectPicker = true;
          }
        })
          .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
        QuickAddPropertyChip({
          icon: 'reminder',
          label: this.reminderChipLabel,
          selected: this.effectiveReminder().length > 0,
          dark: this.dark,
          onTap: () => {
            this.showReminderPicker = true;
          }
        })
          .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
      }
      .width('100%')
    } else {
      Column({ space: QhSpacing.xs }) {
        Row({ space: QhSpacing.xs }) {
          QuickAddPropertyChip({
            icon: 'calendar',
            label: this.dateChipLabel,
            selected: this.effectiveDate().length > 0,
            dark: this.dark,
            onTap: () => {
              this.showDatePicker = true;
            }
          })
          QuickAddPropertyChip({
            icon: 'flag',
            label: this.priorityChipLabel,
            selected: this.effectivePriority() !== TaskPriority.none,
            dark: this.dark,
            onTap: () => {
              this.showPriorityPicker = true;
            }
          })
          QuickAddPropertyChip({
            icon: 'tag',
            label: this.tagChipLabel,
            selected: this.effectiveTagIds().length > 0,
            dark: this.dark,
            onTap: () => {
              this.showTags = true;
            }
          })
        }
        .width('100%')
        Row({ space: QhSpacing.xs }) {
          QuickAddPropertyChip({
            icon: 'tune',
            label: this.categoryChipLabel,
            selected: true,
            dark: this.dark,
            onTap: () => {
              this.showCategoryPicker = true;
            }
          })
          QuickAddPropertyChip({
            icon: 'folder_open',
            label: this.projectChipLabel,
            selected: this.effectiveProjectId() !== 'inbox',
            dark: this.dark,
            onTap: () => {
              this.showProjectPicker = true;
            }
          })
          QuickAddPropertyChip({
            icon: 'reminder',
            label: this.reminderChipLabel,
            selected: this.effectiveReminder().length > 0,
            dark: this.dark,
            onTap: () => {
              this.showReminderPicker = true;
            }
          })
        }
        .width('100%')
      }
      .width('100%')
    }
  }

  @Builder
  reminderLine() {
    if (this.effectiveReminder().length > 0) {
      Row() {
        Text(`提醒于 ${this.effectiveDate().length > 0 ? this.effectiveDate() : todayIso()} ${this.effectiveReminder()}`)
          .layoutWeight(1)
          .fontSize(QhType.labelLargeSize)
          .lineHeight(QhType.labelLargeLine)
          .fontColor(qhColors(this.dark).primary)
          .maxLines(2)
        QhTextButton({
          label: '清除提醒',
          dark: this.dark,
          onTap: () => {
            this.clearParsedReminder();
          }
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
  }

  @Builder
  titleInput() {
    TextArea({
      text: this.title,
      placeholder: GalleryFields.placeholder
    })
      .width('100%')
      .key('quick-add-title')
      .constraintSize({ minHeight: 42, maxHeight: 118 })
      .fontSize(this.largeFont ? QhType.titleLargeSize : 17)
      .lineHeight(this.largeFont ? QhType.titleLargeLine : 23)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).ink)
      .placeholderColor(qhColors(this.dark).muted)
      .caretColor(qhColors(this.dark).primary)
      .backgroundColor(qhColors(this.dark).transparent)
      .border({ width: 0 })
      .padding(0)
      .margin({ top: 7, bottom: 7 })
      .maxLength(200)
      .minLines(1)
      .maxLines(this.largeFont ? 4 : 1)
      .defaultFocus(true)
      .onChange((value: string) => {
        this.reparse(value);
      })
  }

  @Builder
  noteInput() {
    TextArea({
      text: this.note,
      placeholder: '描述'
    })
      .width('100%')
      .constraintSize({ minHeight: 42, maxHeight: 98 })
      .fontSize(QhType.bodyMediumSize)
      .lineHeight(QhType.bodyMediumLine)
      .fontColor(qhColors(this.dark).ink)
      .placeholderColor(qhColors(this.dark).muted)
      .caretColor(qhColors(this.dark).primary)
      .backgroundColor(qhColors(this.dark).transparent)
      .border({ width: 0 })
      .padding(0)
      .margin({ top: 5, bottom: 5 })
      .maxLength(1000)
      .minLines(2)
      .maxLines(3)
      .onChange((value: string) => {
        this.note = value;
      })
  }

  @Builder
  sheetPanel() {
    Column() {
      Row()
        .width(38)
        .height(4)
        .borderRadius(2)
        .backgroundColor(qhColors(this.dark).line)
        .margin({ top: 10, bottom: 2 })
      Scroll() {
        Column({ space: QhSpacing.xs }) {
          this.titleInput()
          this.recognitionLine()
          this.noteInput()
          this.propertyChips()
          this.reminderLine()
          Row() {
            Blank()
            QhTextButton({
              label: '详细设置',
              dark: this.dark,
              isEnabled: this.canSave(),
              onTap: () => {
                this.openAdvanced();
              }
            })
            QhButton({
              label: '添加任务',
              tone: 'primary',
              dark: this.dark,
              isEnabled: this.canSave(),
              onTap: () => {
                this.save();
              }
            })
          }
          .width('100%')
          .margin({ top: 2 })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 10, bottom: 10 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .constraintSize({
        minHeight: this.largeFont ? 520 : 345,
        maxHeight: this.largeFont ? 720 : 540
      })
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius({ topLeft: QhRadius.pill, topRight: QhRadius.pill })
    .onClick(() => {
    })
    .shadow({
      radius: 2,
      color: qhColors(this.dark).shadowSoft,
      offsetX: 0,
      offsetY: -1
    })
    .clip(true)
  }

  @Builder
  tagPicker() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.showTags = false;
        })
      Column() {
        Row() {
          Text('选择标签')
            .layoutWeight(1)
            .fontSize(QhType.titleMediumSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          QhTextButton({
            label: '完成',
            dark: this.dark,
            onTap: () => {
              this.showTags = false;
            }
          })
        }
        .width('100%')
        .height(52)
        Scroll() {
          Column({ space: QhSpacing.xs }) {
            if (this.tags.length === 0) {
              Text('此清单还没有标签')
                .width('100%')
                .fontSize(QhType.bodySmallSize)
                .fontColor(qhColors(this.dark).muted)
            } else {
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
          }
          .width('100%')
          .padding(16)
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('52%')
      .padding({ top: 8 })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: QhRadius.xl, topRight: QhRadius.xl })
    }
    .width('100%')
    .height('100%')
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
      if (this.showTags) {
        this.tagPicker()
      }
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
            showQuickDates: true,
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
    .transition(
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ y: 40 }))
        .animation({ duration: QhMotion.sheetMs, curve: Curve.FastOutSlowIn })
    )
  }
}

@ComponentV2
struct QuickAddPropertyChip {
  @Param icon: string = '';
  @Param label: string = '';
  @Param selected: boolean = false;
  @Param dark: boolean = false;
  @Event onTap: () => void = () => {};

  build() {
    Row({ space: 5 }) {
      QhIcon({
        name: this.icon,
        color: this.selected
          ? qhColors(this.dark).primary
          : qhColors(this.dark).mutedStrong,
        iconSize: 16
      })
      Text(this.label)
        .fontSize(QhType.labelLargeSize)
        .lineHeight(QhType.labelLargeLine)
        .fontWeight(QhWeights.medium)
        .fontColor(this.selected
          ? qhColors(this.dark).primary
          : qhColors(this.dark).mutedStrong)
        .maxLines(1)
    }
    .height(QhControl.minTouch)
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.selected
      ? qhColors(this.dark).primarySoft
      : qhColors(this.dark).surface)
    .borderRadius(QhRadius.chip)
    .onClick(() => {
      this.onTap();
    })
    .accessibilityText(this.label)
  }
}

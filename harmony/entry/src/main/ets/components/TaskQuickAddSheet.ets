import { appearanceInlineField } from '../theme/AppearanceLayouts';
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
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
import {
  ChecklistItem,
  encodeChecklistItems,
  encodeReminderTimes,
  newChecklistId
} from '../data/TaskJson';
import {
  ParsedQuickAdd,
  parseQuickAdd
} from '../data/QuickAddParser';
import { ChoiceSheet } from './ChoiceSheet';
import { QuickAddDateTimeSheet } from './QuickAddDateTimeSheet';
import { QhIcon } from './QhIcon';
import { QhDatePickerDialog, QhTimePickerDialog } from './QhPickers';
import {
  QhButton,
  QhChip,
  QhIconButton,
  QhTaskCheckbox,
  QhTextField,
  QhTextButton
} from './QhPrimitives';

@ComponentV2
export struct TaskQuickAddSheet {
  @Provider('qhAppearancePage') appearancePage: string = 'today';
  @Local panelWidth: number = 390;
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
  @Local endDate: string = '';
  @Local endTime: string = '';
  @Local repeatJson: string = '';
  @Local allDay: boolean = false;
  @Local reminderTime: string = '';
  @Local priority: string = TaskPriority.none;
  @Local tagIds: string[] = [];
  @Local checklistItems: ChecklistItem[] = [];
  @Local dateSuppressed: boolean = false;
  @Local timeSuppressed: boolean = false;
  @Local reminderSuppressed: boolean = false;
  @Local prioritySuppressed: boolean = false;
  @Local projectSuppressed: boolean = false;
  @Local clearedTagNames: string[] = [];
  @Local showDatePicker: boolean = false;
  @Local showTimePicker: boolean = false;
  @Local showDateTimeSheet: boolean = false;
  @Local showReminderPicker: boolean = false;
  @Local showProjectPicker: boolean = false;
  @Local showCategoryPicker: boolean = false;
  @Local showPriorityPicker: boolean = false;
  @Local showTags: boolean = false;
  @Local showChecklistEditor: boolean = false;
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
    }, 0);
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

  private checklistCount(): number {
    return this.checklistItems.filter((item: ChecklistItem) =>
      item.title.trim().length > 0).length;
  }

  private addChecklistItem(): void {
    this.checklistItems = this.checklistItems.concat([
      new ChecklistItem(newChecklistId(), '', false)
    ]);
  }

  private updateChecklistTitle(id: string, title: string): void {
    this.checklistItems = this.checklistItems.map((item: ChecklistItem) =>
      item.id === id ? new ChecklistItem(item.id, title, item.completed) : item);
  }

  private toggleChecklist(id: string, completed: boolean): void {
    this.checklistItems = this.checklistItems.map((item: ChecklistItem) =>
      item.id === id ? new ChecklistItem(item.id, item.title, completed) : item);
  }

  private removeChecklist(id: string): void {
    this.checklistItems = this.checklistItems.filter((item: ChecklistItem) => item.id !== id);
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
    task.endDate = this.allDay
      ? date
      : (this.endDate.length > 0 ? this.endDate : date);
    task.endTime = this.allDay ? '' : this.endTime;
    task.repeatJson = this.repeatJson;
    task.checklistJson = encodeChecklistItems(this.checklistItems);
    if (this.allDay) {
      task.scheduleTime = '';
    }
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

  private dismissKeyboard(): void {
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (error) {
      console.error('QH quick add keyboard dismiss failed');
    }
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

  @Computed
  get dateTimeToolLabel(): string {
    const date = this.effectiveDate();
    const time = this.effectiveTime();
    if (date.length === 0 && time.length === 0) {
      return '';
    }
    let dateLabel = '';
    if (date.length > 0) {
      const today = todayIso();
      const tomorrowValue = new Date(`${today}T12:00:00Z`);
      tomorrowValue.setUTCDate(tomorrowValue.getUTCDate() + 1);
      const tomorrow = tomorrowValue.toISOString().substring(0, 10);
      if (date === today) {
        dateLabel = '今天';
      } else if (date === tomorrow) {
        dateLabel = '明天';
      } else {
        dateLabel = `${Number(date.substring(5, 7))}月${Number(date.substring(8, 10))}日`;
      }
    }
    if (this.allDay) {
      return dateLabel.length > 0 ? `${dateLabel}, 全天` : '全天';
    }
    if (time.length > 0) {
      const value = this.endTime.length > 0 && this.endTime !== time
        ? `${time}-${this.endTime}`
        : time;
      return dateLabel.length > 0 ? `${dateLabel}, ${value}` : value;
    }
    return dateLabel;
  }

  @Computed
  get priorityToolLabel(): string {
    const value = this.effectivePriority();
    return value === TaskPriority.none ? '' : TaskPriority.label(value);
  }

  @Computed
  get tagToolLabel(): string {
    const ids = this.effectiveTagIds();
    if (ids.length === 0) {
      return '';
    }
    for (let index = 0; index < this.tags.length; index += 1) {
      if (this.tags[index].id === ids[0]) {
        return ids.length === 1 ? `#${this.tags[index].name}` : `${ids.length} 个标签`;
      }
    }
    return `${ids.length} 个标签`;
  }

  @Computed
  get projectToolLabel(): string {
    const id = this.effectiveProjectId();
    return id === 'inbox' ? '' : this.selectedProjectName();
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
  toolRow() {
    Row({ space: QhSpacing.xxs }) {
      QuickAddToolButton({
        icon: 'calendar',
        value: this.dateTimeToolLabel,
        selected: this.dateTimeToolLabel.length > 0,
        dark: this.dark,
        wide: true,
        label: this.dateTimeToolLabel.length > 0
          ? `日期时间，${this.dateTimeToolLabel}`
          : '设置日期和时间',
        onTap: () => {
          this.dismissKeyboard();
          this.showDateTimeSheet = true;
        }
      })
      QuickAddToolButton({
        icon: 'flag',
        value: this.priorityToolLabel,
        selected: this.effectivePriority() !== TaskPriority.none,
        dark: this.dark,
        label: this.effectivePriority() === TaskPriority.none
          ? '设置优先级'
          : `优先级，${this.priorityToolLabel}`,
        onTap: () => {
          this.dismissKeyboard();
          this.showPriorityPicker = true;
        }
      })
      QuickAddToolButton({
        icon: 'tag',
        value: this.tagToolLabel,
        selected: this.effectiveTagIds().length > 0,
        dark: this.dark,
        label: this.effectiveTagIds().length > 0
          ? `标签，${this.tagToolLabel}`
          : '设置标签',
        onTap: () => {
          this.dismissKeyboard();
          this.showTags = true;
        }
      })
      QuickAddToolButton({
        icon: 'checklist',
        value: this.checklistCount() > 0 ? `${this.checklistCount()}` : '',
        selected: this.checklistCount() > 0,
        dark: this.dark,
        label: this.checklistCount() > 0
          ? `待办，${this.checklistCount()} 项`
          : '设置待办',
        onTap: () => {
          this.dismissKeyboard();
          this.showChecklistEditor = true;
        }
      })
      QuickAddToolButton({
        icon: 'folder_open',
        value: this.projectToolLabel,
        selected: this.effectiveProjectId() !== 'inbox',
        dark: this.dark,
        label: this.effectiveProjectId() === 'inbox'
          ? '选择清单'
          : `清单，${this.selectedProjectName()}`,
        onTap: () => {
          this.dismissKeyboard();
          this.showProjectPicker = true;
        }
      })
      QuickAddToolButton({
        icon: 'more_horiz',
        value: '',
        selected: false,
        dark: this.dark,
        label: '更多设置',
        onTap: () => {
          this.dismissKeyboard();
          this.openAdvanced();
        }
      })
    }
    .width('100%')
    .height(QhControl.minTouch)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  checklistEditor() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.showChecklistEditor = false;
        })
      Column() {
        Row() {
          Text('待办事项')
            .layoutWeight(1)
            .fontSize(QhType.titleMediumSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          QhIconButton({
            icon: 'close',
            label: '关闭待办编辑',
            dark: this.dark,
            onTap: () => {
              this.showChecklistEditor = false;
            }
          })
        }
        .width('100%')
        .height(52)
        .padding({ left: 16, right: 8 })
        Scroll() {
          Column({ space: QhSpacing.xs }) {
            if (this.checklistItems.length === 0) {
              Text('暂无待办')
                .width('100%')
                .fontSize(QhType.bodyMediumSize)
                .fontColor(qhColors(this.dark).muted)
                .padding({ top: QhSpacing.lg, bottom: QhSpacing.lg })
                .textAlign(TextAlign.Center)
            } else {
              ForEach(this.checklistItems, (item: ChecklistItem) => {
                Row({ space: 2 }) {
                  QhTaskCheckbox({
                    checked: item.completed,
                    dark: this.dark,
                    primary: true,
                    onCheckedChange: (checked: boolean) => {
                      this.toggleChecklist(item.id, checked);
                    }
                  })
                  TextInput({ text: item.title, placeholder: '待办事项' })
                    .layoutWeight(1)
                    .height(44)
                    .fontSize(QhType.bodyMediumSize)
                    .fontColor(item.completed
                      ? qhColors(this.dark).muted
                      : qhColors(this.dark).ink)
                    .placeholderColor(qhColors(this.dark).mutedStrong)
                    .caretColor(qhRoleColors(this.dark, 'today', 'input').primary)
                    .selectedBackgroundColor(qhRoleColors(this.dark, 'today', 'input').primarySoft)
                    .backgroundColor(qhColors(this.dark).transparent)
                    .border({ width: 0 })
                    .padding(0)
                    .maxLength(300)
                    .onChange((value: string) => {
                      this.updateChecklistTitle(item.id, value);
                    })
                  QhIconButton({
                    icon: 'close',
                    label: '删除待办',
                    dark: this.dark,
                    buttonSize: 36,
                    iconSize: 17,
                    onTap: () => {
                      this.removeChecklist(item.id);
                    }
                  })
                }
                .width('100%')
                .constraintSize({ minHeight: 44 })
                .alignItems(VerticalAlign.Center)
              }, (item: ChecklistItem) => `${item.id}-${item.completed ? '1' : '0'}`)
            }
            Row() {
              QhTextButton({
                label: '添加待办',
                dark: this.dark,
                onTap: () => {
                  this.addChecklistItem();
                }
              })
              Blank()
            }
            .width('100%')
            .margin({ top: QhSpacing.xs })
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 12 })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        Row() {
          Blank()
          QhButton({
            label: '完成',
            tone: 'primary',
            dark: this.dark,
            onTap: () => {
              this.showChecklistEditor = false;
            }
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 12 })
      }
      .width('100%')
      .height('62%')
      .padding({ top: 8 })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: QhRadius.xl, topRight: QhRadius.xl })
      .onClick(() => {
      })
    }
    .width('100%')
    .height('100%')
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
      .placeholderColor(qhColors(this.dark).mutedStrong)
      .caretColor(qhRoleColors(this.dark, 'today', 'input').primary)
      .selectedBackgroundColor(qhRoleColors(this.dark, 'today', 'input').primarySoft)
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
      .placeholderColor(qhColors(this.dark).mutedStrong)
      .caretColor(qhRoleColors(this.dark, 'today', 'input').primary)
      .selectedBackgroundColor(qhRoleColors(this.dark, 'today', 'input').primarySoft)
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

  private inlineAdd(): boolean {
    return appearanceInlineField(qhAppearance('today').layout('quick'), this.panelWidth, this.largeFont);
  }

  @Builder
  addAction(wide: boolean) {
    QhButton({ label: '添加任务', tone: 'primary', dark: this.dark, stretch: wide,
      isEnabled: this.canSave(), onTap: () => { this.save(); } })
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
        Column({ space: QhSpacing.xxs }) {
          this.titleInput()
          this.recognitionLine()
          this.noteInput()
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 4 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .constraintSize({ maxHeight: this.largeFont ? 250 : 180 })
      Column({ space: qhRole('today', 'sheet').gap }) {
        if (this.inlineAdd()) {
          Row({ space: QhSpacing.xs }) {
            Scroll() { this.toolRow() }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .layoutWeight(1)
            this.addAction(false)
          }
          .width('100%')
        } else {
          Scroll() { this.toolRow() }
            .width('100%')
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
          this.addAction(true)
        }
      }
      .width('100%')
      .padding({ left: 14, right: 16, top: 4, bottom: 10 })
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius({ topLeft: qhRole('today', 'sheet').radius, topRight: qhRole('today', 'sheet').radius })
    .onAreaChange((_old: Area, area: Area) => { this.panelWidth = Number(area.width); })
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
      if (this.showChecklistEditor) {
        this.checklistEditor()
      }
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
      if (this.showDateTimeSheet) {
        QuickAddDateTimeSheet({
          dark: this.dark,
          initialDate: this.effectiveDate(),
          initialTime: this.effectiveTime(),
          initialEndDate: this.endDate,
          initialEndTime: this.endTime,
          initialReminder: this.effectiveReminder(),
          initialRepeatJson: this.repeatJson,
          initialAllDay: this.allDay,
          onClose: () => {
            this.showDateTimeSheet = false;
          },
          onApply: (
            date: string,
            time: string,
            endDate: string,
            endTime: string,
            reminder: string,
            repeatJson: string,
            allDay: boolean
          ) => {
            this.scheduleDate = date;
            this.scheduleTime = time;
            this.endDate = endDate;
            this.endTime = endTime;
            this.reminderTime = reminder;
            this.repeatJson = repeatJson;
            this.allDay = allDay;
            this.dateSuppressed = true;
            this.timeSuppressed = true;
            this.reminderSuppressed = true;
            this.showDateTimeSheet = false;
          }
        })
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
      : qhColors(this.dark).canvas)
    .borderRadius(QhRadius.chip)
    .onClick(() => {
      this.onTap();
    })
    .accessibilityText(this.label)
  }
}

@ComponentV2
struct QuickAddToolButton {
  @Param icon: string = '';
  @Param value: string = '';
  @Param selected: boolean = false;
  @Param dark: boolean = false;
  @Param wide: boolean = false;
  @Param label: string = '';
  @Event onTap: () => void = () => {};

  build() {
    Row({ space: 5 }) {
      QhIcon({
        name: this.icon,
        color: this.selected
          ? qhColors(this.dark).primary
          : qhColors(this.dark).mutedStrong,
        iconSize: 21
      })
      if (this.value.length > 0) {
        Text(this.value)
          .minFontSize(10)
          .maxFontSize(QhType.labelLargeSize)
          .lineHeight(QhType.labelLargeLine)
          .fontWeight(QhWeights.medium)
          .fontColor(this.selected
            ? qhColors(this.dark).primary
            : qhColors(this.dark).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .layoutWeight(this.wide ? 1 : 0)
    .height(QhControl.minTouch)
    .padding({ left: 8, right: 8 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(qhColors(this.dark).transparent)
    .onClick(() => {
      this.onTap();
    })
    .accessibilityText(this.label)
  }
}

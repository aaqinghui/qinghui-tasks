import { QhCaretDocument } from './QhCaretDocument';
import { QhChecklistSheet } from './QhChecklistSheet';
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
} from '../data/TaskJson';
import {
  ParsedQuickAdd,
  parseQuickAdd
} from '../data/QuickAddParser';
import { QhMenu, QhMenuItem } from './QhMenu';
import { QhProjectTagsDialog } from './QhProjectTagsDialog';
import { TaskRepository } from '../data/TaskRepository';
import { QuickAddDateTimeSheet } from './QuickAddDateTimeSheet';
import { QhIcon } from './QhIcon';
import { QhDatePickerDialog, QhTimePickerDialog } from './QhPickers';
import {
  QhButton,
  QhIconButton,
} from './QhPrimitives';

@ComponentV2
export struct TaskQuickAddSheet {
  private scheduleBack: (() => void) | undefined = undefined;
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
  @Local tagMenuOpen: boolean = false;
  @Local creatingTag: boolean = false;
  @Local createdTags: TaskTag[] = [];
  @Local saveError: string = '';
  @Local submitting: boolean = false;
  @Event onBindBack: (handler: () => void) => void = () => {};
  @Local showChecklistEditor: boolean = false;
  @Local largeFont: boolean = false;

  private back(): void {
    if (this.creatingTag) { this.creatingTag = false; return; }
    if (this.showChecklistEditor) { this.showChecklistEditor = false; return; }
    if (this.showDateTimeSheet && this.scheduleBack) { this.scheduleBack(); return; }
    if (this.showDatePicker || this.showTimePicker || this.showReminderPicker || this.showDateTimeSheet) {
      this.showDatePicker = false; this.showTimePicker = false; this.showReminderPicker = false; this.showDateTimeSheet = false; return;
    }
    this.onClose();
  }

  aboutToAppear(): void {
    this.onBindBack(() => { this.back(); });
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

  private projectTags(): TaskTag[] {
    const project = this.effectiveProjectId();
    return this.tags.concat(this.createdTags.filter((tag: TaskTag) => !this.tags.some((t: TaskTag) => t.id === tag.id)))
      .filter((tag: TaskTag) => tag.projectId === project);
  }

  private effectiveTagIds(): string[] {
    const names = this.parsed.tagNames.map((name: string) => name.toLowerCase()).filter((n: string) => !this.clearedTagNames.includes(n));
    return this.projectTags().filter((tag: TaskTag) => this.tagIds.includes(tag.id) || names.includes(tag.name.toLowerCase())).map((tag: TaskTag) => tag.id);
  }

  private tagItems(): QhMenuItem[] {
    const selected = this.effectiveTagIds();
    const items = this.projectTags().map((tag: TaskTag): QhMenuItem => ({ id: tag.id, label: `#${tag.name}`, selected: selected.includes(tag.id),
      keepOpen: true, action: () => { this.toggleTag(tag); } }));
    items.push({ id: 'create', icon: 'add', label: '新建标签', transfersFocus: true, action: () => { this.creatingTag = true; } });
    return items;
  }

  private projectItems(): QhMenuItem[] {
    return this.projects.filter((p: TaskProject) => !p.archived).map((p: TaskProject): QhMenuItem => ({ id: p.id, label: p.name,
      selected: p.id === this.effectiveProjectId(), action: () => { this.projectId = p.id; this.projectSuppressed = true;
        this.tagIds = this.tagIds.filter((id: string) => this.projectTags().some((t: TaskTag) => t.id === id)); } }));
  }

  private priorityItems(): QhMenuItem[] {
    return [TaskPriority.high, TaskPriority.medium, TaskPriority.low, TaskPriority.none].map((value: string): QhMenuItem => ({
      id: value, label: value === TaskPriority.none ? '无优先级' : `${TaskPriority.label(value)}优先级`, selected: value === this.effectivePriority(),
      action: () => { this.priority = value; this.prioritySuppressed = true; } }));
  }

  private moreItems(): QhMenuItem[] {
    const items = this.categories.map((c: TaskCategory): QhMenuItem => ({ id: c.id, label: `分类：${c.name}`, selected: c.id === this.categoryId,
      action: () => { this.categoryId = c.id; } }));
    items.push({ id: 'details', label: '详细设置', transfersFocus: true, action: () => { this.submit(true); } });
    return items;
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
      const found = this.projectTags().some((tag: TaskTag) =>
        tag.name.toLowerCase() === name.toLowerCase());
      labels.push(found ? `#${name}` : `#${name} 新标签`);
    });
    return labels;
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
    task.endDate = this.endDate;
    task.endTime = this.allDay ? '' : this.endTime;
    task.repeatJson = this.repeatJson;
    task.checklistJson = encodeChecklistItems(this.checklistItems);
    if (this.allDay) {
      task.scheduleTime = '';
    }
    return task;
  }

  private async submit(details: boolean): Promise<void> {
    if (this.submitting || (!details && !this.canSave())) { return; }
    this.submitting = true;
    this.saveError = '';
    try {
      const task = this.draftTask();
      const pending = this.parsed.tagNames.filter((n: string) => !this.clearedTagNames.includes(n.toLowerCase()));
      const repository = TaskRepository.shared();
      const generation = repository.accountGeneration;
      for (const name of pending) {
        const tag = await repository.findOrCreateTag(task.projectId, name, generation);
        if (!task.tagIds.includes(tag.id)) { task.tagIds.push(tag.id); }
      }
      if (details) { this.onMore(task); } else { this.onSave(task); }
    } catch (_) { this.saveError = '无法保存标签，请重试'; }
    finally { this.submitting = false; }
  }

  private dismissKeyboard(): void {
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (error) {
      console.error('QH quick add keyboard dismiss failed');
    }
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
      QhMenu({ triggerId: 'quick-add-priority', triggerIcon: 'flag', triggerLabel: `设置优先级，${TaskPriority.label(this.effectivePriority())}`, triggerColor: this.effectivePriority() === TaskPriority.none ? undefined : qhColors(this.dark).primary, dark: this.dark, anchored: true,
        open: this.showPriorityPicker, items: this.priorityItems(), onVisibilityChange: (open: boolean) => { this.showPriorityPicker = open; } })
      QhMenu({ triggerId: 'quick-add-tags', triggerIcon: 'tag', triggerLabel: this.effectiveTagIds().length ? `标签，已选 ${this.effectiveTagIds().length} 项` : '标签', triggerColor: this.effectiveTagIds().length ? qhColors(this.dark).primary : undefined, dark: this.dark, anchored: true,
        open: this.tagMenuOpen, items: this.tagItems(), onVisibilityChange: (open: boolean) => { this.tagMenuOpen = open; } })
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
      QhMenu({ triggerId: 'quick-add-project', triggerIcon: 'folder_open', triggerLabel: `选择清单，${this.selectedProjectName()}`, dark: this.dark, anchored: true,
        open: this.showProjectPicker, items: this.projectItems(), onVisibilityChange: (open: boolean) => { this.showProjectPicker = open; } })
      QhMenu({ triggerId: 'quick-add-more', triggerIcon: 'more_horiz', triggerLabel: '更多属性', dark: this.dark, anchored: true,
        open: this.showCategoryPicker, items: this.moreItems(), onVisibilityChange: (open: boolean) => { this.showCategoryPicker = open; } })
    }
    .width('100%')
    .height(QhControl.minTouch)
    .alignItems(VerticalAlign.Center)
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
    QhCaretDocument({ value: this.note, hint: '描述', dark: this.dark, onValue: (value: string) => { this.note = value; } })
  }

  private inlineAdd(): boolean {
    return appearanceInlineField(qhAppearance('today').layout('quick'), this.panelWidth, this.largeFont);
  }

  @Builder
  addAction(wide: boolean) {
    QhButton({ label: '添加任务', tone: 'primary', dark: this.dark, stretch: wide,
      isEnabled: this.canSave() && !this.submitting, onTap: () => { this.submit(false); } })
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
          if (this.saveError) { Text(this.saveError).fontColor(qhColors(this.dark).highRed) }
          this.noteInput()
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 4 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .constraintSize({ maxHeight: '65%' })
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
        QhChecklistSheet({ items: this.checklistItems, dark: this.dark, onClose: () => { this.showChecklistEditor = false; },
          onApply: (items: ChecklistItem[]) => { this.checklistItems = items; this.showChecklistEditor = false; } })
      }
      if (this.creatingTag) {
        QhProjectTagsDialog({ projectId: this.effectiveProjectId(), createOnly: true, dark: this.dark,
          onClose: () => { this.creatingTag = false; }, onCreated: (tag: TaskTag) => {
            if (!this.projectTags().some((t: TaskTag) => t.id === tag.id)) { this.createdTags = this.createdTags.concat([tag]); }
            if (!this.tagIds.includes(tag.id)) { this.tagIds = this.tagIds.concat([tag.id]); }
          } })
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
          onBindBack: (handler: () => void) => { this.scheduleBack = handler; },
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

// Quick-add sheet: parses natural language (date/time/reminder/priority/project/tag) from
// the title, while explicit chip edits suppress the parsed value for that field so later
// typing cannot overwrite a user's pick. IME focus moves to the title after mounting.
// Android mirror: QuickAddDialog.kt + QuickAddTextParser.kt.
import { QhFormHost } from './QhFormHost';
import { QhDialog } from './QhFeedback';
import { qhFormColumn } from './QhFormLayout';
import { QhCaretDocument } from './QhCaretDocument';
import { QhChecklistSheet } from './QhChecklistSheet';
import { appearanceInlineField } from '../theme/AppearanceLayouts';
import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { LengthMetrics, uiAppearance } from '@kit.ArkUI';
import {
  QhControl,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { GalleryFields } from '../data/GalleryData';
import { Task, TaskCategory, TaskPriority, TaskProject, TaskTag } from '../data/TaskModels';
import { formatLongDate, makeNewTask, todayIso } from '../data/TaskLogic';
import { scheduleToolLabel } from '../data/TaskScheduleDraft';
import {
  ChecklistItem,
  encodeChecklistItems,
  encodeReminderTimes
} from '../data/TaskJson';
import {
  ParsedQuickAdd,
  parseQuickAdd
} from '../data/QuickAddParser';
import { QhMenu, QhMenuItem } from './QhMenu';
import { QhProjectTagsDialog } from './QhProjectTagsDialog';
import { QuickAddDateTimeSheet } from './QuickAddDateTimeSheet';
import { QhTaskToolButton } from './QhTaskToolButton';
import { QhDatePickerDialog, QhTimePickerDialog } from './QhPickers';
import {
  QhButton
} from './QhPrimitives';
import { QhControlPolicy } from '../interaction/QhControlPolicy';

// Kept by the parent only while quick capture hands off to the detail editor.
export class QuickCaptureDraft {
  title: string = '';
  parsed: ParsedQuickAdd = new ParsedQuickAdd();
  note: string = '';
  projectId: string = 'inbox';
  categoryId: string = 'life';
  scheduleDate: string = '';
  scheduleTime: string = '';
  endDate: string = '';
  endTime: string = '';
  repeatJson: string = '';
  allDay: boolean = false;
  reminderTime: string = '';
  priority: string = TaskPriority.none;
  tagIds: string[] = [];
  checklistItems: ChecklistItem[] = [];
  dateSuppressed: boolean = false;
  timeSuppressed: boolean = false;
  reminderSuppressed: boolean = false;
  prioritySuppressed: boolean = false;
  projectSuppressed: boolean = false;
  clearedTagNames: string[] = [];
  createdTags: TaskTag[] = [];
}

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
  @Param restoredDraft: QuickCaptureDraft | undefined = undefined;
  @Param defaultProjectId: string = 'inbox';
  @Param defaultCategoryId: string = 'life';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onSave: (task: Task, draftTags: TaskTag[]) => Promise<void> =
    async (_task: Task, _draftTags: TaskTag[]): Promise<void> => {};
  @Event onMore: (task: Task, draftTags: TaskTag[], capture: QuickCaptureDraft) => void =
    (_task: Task, _draftTags: TaskTag[], _capture: QuickCaptureDraft) => {};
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
  @Local discardOpen: boolean = false;
  @Event onBindBack: (handler: () => void) => void = () => {};
  @Local showChecklistEditor: boolean = false;
  @Local largeFont: boolean = false;

  private dismiss(): void {
    if (this.submitting) { return; }
    if (this.title.trim().length > 0 || this.note.trim().length > 0 || this.checklistItems.length > 0 ||
      this.dateSuppressed || this.timeSuppressed || this.reminderSuppressed || this.tagIds.length > 0 ||
      this.projectId !== this.defaultProjectId || this.categoryId !== this.defaultCategoryId ||
      this.priority !== TaskPriority.none) {
      this.discardOpen = true;
    } else {
      this.onClose();
    }
  }

  private back(): void {
    if (this.submitting) { return; }
    if (this.discardOpen) { this.discardOpen = false; return; }
    if (this.creatingTag) { this.creatingTag = false; return; }
    if (this.showChecklistEditor) { this.showChecklistEditor = false; return; }
    if (this.showDateTimeSheet && this.scheduleBack) { this.scheduleBack(); return; }
    if (this.showDatePicker || this.showTimePicker || this.showReminderPicker || this.showDateTimeSheet) {
      this.showDatePicker = false; this.showTimePicker = false; this.showReminderPicker = false; this.showDateTimeSheet = false; return;
    }
    this.dismiss();
  }

  aboutToAppear(): void {
    this.onBindBack(() => { this.back(); });
    try {
      this.largeFont = uiAppearance.getFontScale() >= QhControlPolicy.largeFontScale;
    } catch (error) {
      this.largeFont = false;
    }
    const restored = this.restoredDraft;
    if (restored !== undefined) {
      this.restoreCapture(restored);
    } else {
      this.scheduleDate = this.initialDate;
      this.scheduleTime = this.initialTime;
      this.projectId = this.defaultProjectId;
      this.categoryId = this.defaultCategoryId;
      this.note = this.initialNote;
      this.reparse(this.initialTitle);
    }
    setTimeout(() => {
      try {
        this.getUIContext().getFocusController().requestFocus('quick-add-title');
      } catch (error) {
        console.error('QH quick add focus failed');
      }
    }, 0);
  }

  private captureDraft(): QuickCaptureDraft {
    const draft = new QuickCaptureDraft();
    draft.title = this.title;
    draft.parsed = this.parsed;
    draft.note = this.note;
    draft.projectId = this.projectId;
    draft.categoryId = this.categoryId;
    draft.scheduleDate = this.scheduleDate;
    draft.scheduleTime = this.scheduleTime;
    draft.endDate = this.endDate;
    draft.endTime = this.endTime;
    draft.repeatJson = this.repeatJson;
    draft.allDay = this.allDay;
    draft.reminderTime = this.reminderTime;
    draft.priority = this.priority;
    draft.tagIds = this.tagIds.slice();
    draft.checklistItems = this.checklistItems.slice();
    draft.dateSuppressed = this.dateSuppressed;
    draft.timeSuppressed = this.timeSuppressed;
    draft.reminderSuppressed = this.reminderSuppressed;
    draft.prioritySuppressed = this.prioritySuppressed;
    draft.projectSuppressed = this.projectSuppressed;
    draft.clearedTagNames = this.clearedTagNames.slice();
    draft.createdTags = this.createdTags.slice();
    return draft;
  }

  private restoreCapture(draft: QuickCaptureDraft): void {
    this.title = draft.title;
    this.parsed = draft.parsed;
    this.note = draft.note;
    this.projectId = draft.projectId;
    this.categoryId = draft.categoryId;
    this.scheduleDate = draft.scheduleDate;
    this.scheduleTime = draft.scheduleTime;
    this.endDate = draft.endDate;
    this.endTime = draft.endTime;
    this.repeatJson = draft.repeatJson;
    this.allDay = draft.allDay;
    this.reminderTime = draft.reminderTime;
    this.priority = draft.priority;
    this.tagIds = draft.tagIds.slice();
    this.checklistItems = draft.checklistItems.slice();
    this.dateSuppressed = draft.dateSuppressed;
    this.timeSuppressed = draft.timeSuppressed;
    this.reminderSuppressed = draft.reminderSuppressed;
    this.prioritySuppressed = draft.prioritySuppressed;
    this.projectSuppressed = draft.projectSuppressed;
    this.clearedTagNames = draft.clearedTagNames.slice();
    this.createdTags = draft.createdTags.slice();
  }

  private reparse(value: string): void {
    this.title = value;
    this.parsed = parseQuickAdd(value, todayIso());
  }

  // Chips win over parsing. Each suppression flag is set when the user edits that field,
  // so retyping the title cannot silently replace an explicitly chosen date/time/priority.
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
    const hasParsedTime = this.parsed.time.length > 0 && !this.dateSuppressed;
    if (hasParsedTime) { labels.push(`${this.effectiveTime()} 日程`); }
    if (hasParsedTime || (this.parsed.reminderTime.length > 0 && !this.reminderSuppressed)) {
      // A clocked schedule is itself an alarm; explicit reminders add distinct times.
      const times = new Set<string>([this.effectiveReminder(), this.effectiveTime()]);
      times.delete('');
      if (times.size > 0) { labels.push(`提醒 ${Array.from(times).join('、')}`); }
    }
    if (this.parsed.advanceIgnored) {
      labels.push('跨天提前提醒未启用');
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
    task.allDay = task.scheduleTime.length === 0 && task.endTime.length === 0;
    return task;
  }

  private async submit(details: boolean): Promise<void> {
    if (this.submitting || (!details && !this.canSave())) { return; }
    this.submitting = true;
    this.saveError = '';
    try {
      const task = this.draftTask();
      const pending = this.parsed.tagNames.filter((n: string) => !this.clearedTagNames.includes(n.toLowerCase()));
      const draftTags: TaskTag[] = [];
      for (const name of pending) {
        if (this.projectTags().some((tag: TaskTag) => tag.name.toLowerCase() === name.toLowerCase()) ||
          draftTags.some((tag: TaskTag) => tag.name.toLowerCase() === name.toLowerCase())) { continue; }
        const tag = new TaskTag(`draft:${task.id}:${draftTags.length}`, task.projectId, name);
        draftTags.push(tag);
        task.tagIds.push(tag.id);
      }
      if (details) { this.onMore(task, draftTags, this.captureDraft()); } else { await this.onSave(task, draftTags); }
    } catch (_) { this.saveError = '任务保存失败，请重试。'; }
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
    return scheduleToolLabel(this.effectiveDate(), this.effectiveTime(), this.endDate, this.endTime, this.allDay, todayIso());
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
  toolRow(wrapping: boolean) {
    Flex({ wrap: wrapping ? FlexWrap.Wrap : FlexWrap.NoWrap, alignItems: ItemAlign.Center,
      space: { main: LengthMetrics.vp(QhSpacing.xxs / 2) } }) {
      QhTaskToolButton({
        icon: 'calendar',
        focusId: 'quick-schedule-trigger',
        value: this.dateTimeToolLabel,
        selected: this.dateTimeToolLabel.length > 0,
        dark: this.dark,
        maxWidth: QhControl.taskScheduleToolMaxWidth,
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
      QhMenu({ triggerId: 'quick-add-project', triggerIcon: 'folder_open', triggerLabel: `选择清单，${this.selectedProjectName()}`, dark: this.dark, anchored: true,
        open: this.showProjectPicker, items: this.projectItems(), onVisibilityChange: (open: boolean) => { this.showProjectPicker = open; } })
      QhTaskToolButton({
        icon: 'checklist',
        focusId: 'quick-tool-checklist',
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
      QhMenu({ triggerId: 'quick-add-more', triggerLabel: '更多属性', dark: this.dark, anchored: true,
        open: this.showCategoryPicker, items: this.moreItems(), onVisibilityChange: (open: boolean) => { this.showCategoryPicker = open; } })
    }
    .width(wrapping ? '100%' : 'auto')
    .constraintSize({ minHeight: QhControl.minTouch })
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
    Flex(qhFormColumn()) {
      Row()
        .width(38)
        .height(4)
        .borderRadius(2)
        .backgroundColor(qhColors(this.dark).line)
        .margin({ top: 10, bottom: 2 })
        .flexShrink(0)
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
      .flexShrink(1)
      Column({ space: qhRole('today', 'sheet').gap }) {
        if (this.inlineAdd()) {
          Row({ space: QhSpacing.xs }) {
            Scroll() { this.toolRow(false) }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .layoutWeight(1)
            this.addAction(false)
          }
          .width('100%')
        } else {
          this.toolRow(true)
          this.addAction(true)
        }
      }
      .width('100%')
      .padding({ left: 14, right: 16, top: 4, bottom: 10 })
      .flexShrink(0)
    }
    .width('100%')
    .height('auto')
    .constraintSize({ maxHeight: this.largeFont ? 740 : 560 })
    .background(qhColors(this.dark).surface, {
      ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM]
    })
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
      QhFormHost({ presentation: 'sheet', dismissOnBackdrop: true, page: 'today', dark: this.dark, customPanel: true,
        onDismiss: () => { this.dismiss(); }, body: () => { this.sheetPanel() } })
      if (this.discardOpen) {
        QhDialog({
          dark: this.dark, title: '放弃未保存的修改？',
          body: '当前编辑内容还没有保存，关闭后会丢失。',
          confirmLabel: '放弃修改', cancelLabel: '继续编辑',
          onCancel: () => { this.discardOpen = false; },
          onConfirm: () => { this.discardOpen = false; this.onClose(); }
        })
      }
      if (this.showChecklistEditor) {
        QhChecklistSheet({ items: this.checklistItems, dark: this.dark, returnFocusId: 'quick-tool-checklist', onClose: () => { this.showChecklistEditor = false; },
          onApply: (items: ChecklistItem[]) => { this.checklistItems = items; this.showChecklistEditor = false; } })
      }
      if (this.creatingTag) {
        QhProjectTagsDialog({ projectId: this.effectiveProjectId(), createOnly: true, dark: this.dark,
          returnFocusId: 'quick-add-tags',
          onClose: () => { this.creatingTag = false; }, onCreated: (tag: TaskTag) => {
            if (!this.projectTags().some((t: TaskTag) => t.id === tag.id)) { this.createdTags = this.createdTags.concat([tag]); }
            if (!this.tagIds.includes(tag.id)) { this.tagIds = this.tagIds.concat([tag.id]); }
          } })
      }
      if (this.showDatePicker) {
        Stack({ alignContent: Alignment.Center }) {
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
  }
}

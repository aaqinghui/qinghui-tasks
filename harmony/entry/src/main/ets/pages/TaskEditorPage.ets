// Full-screen task editor. Fields are copied out of the Task into draft locals so
// closing without save discards them; baselineSignature decides whether Back must ask
// first. Editor forms register Back within this page so the source destination keeps
// its own layers. QhTaskDetailSheet owns keyboard reveal and sheet travel. Android
// mirror: QhTaskEditor.kt; shared interaction contract: docs/UI_FOUNDATION.md.
import { ChildNavigation } from '../components/QhChildNavigation';
import { QhFormHost } from '../components/QhFormHost';
import { QhProjectTagsDialog } from '../components/QhProjectTagsDialog';
import { replacingFirstReminder, scheduleToolLabel } from '../data/TaskScheduleDraft';
import { QhCaretDocument } from '../components/QhCaretDocument';
import { QhChecklistSheet } from '../components/QhChecklistSheet';
import { QhTaskDetailSheet } from '../components/QhTaskDetailSheet';
import { QhTaskToolButton } from '../components/QhTaskToolButton';
import { QuickAddDateTimeSheet } from '../components/QuickAddDateTimeSheet';
import { requestQhFocus } from '../components/QhFocus';
import { QhMenu, QhFieldMenuOverlay, QhMenuTrigger, QhMenuItem } from '../components/QhMenu';
import { QhProgress } from '../components/QhPrimitives';
import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { BoardColumn, BoardColumnsData, OrganizerEntity, OrganizerKind } from '../data/OrganizerModels';
import { BOARD_COMPLETED, canonicalBoardColumn, visibleBoardColumns } from '../data/TaskBoardLogic';
import {
  QhBorder,
  QhControl,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhAccentContent,
  qhColors
} from '../theme/QinghuiTheme';
import { canSaveTask, cloneTask, todayIso } from '../data/TaskLogic';
import {
  buildEditorSignature,
  normalizeIdList,
  projectTagIds,
  withTaskProject
} from '../data/TaskEditorLogic';
import { Task, TaskCategory, TaskPriority, TaskProject, TaskTag } from '../data/TaskModels';
import { TASK_EDITOR_CONFLICT, TaskRepository } from '../data/TaskRepository';
import {
  ChecklistItem,
  decodeChecklistItems,
  decodeReminderTimes,
  encodeChecklistItems,
  encodeReminderTimes,
  withoutReminderTime,
  withReminderTime
} from '../data/TaskJson';
import {
  decodeRepeatRule,
  isValidIsoDate,
  repeatOccurrence,
  repeatRuleLabel,
  withRepeatInstanceEdits,
  withRepeatInstanceSkipped
} from '../data/RepeatProjection';
import { QhIcon } from '../components/QhIcon';
import { QhDialog } from '../components/QhFeedback';
import { QhDatePickerDialog, QhTimePickerDialog } from '../components/QhPickers';
import { RepeatSettingsSheet } from '../components/RepeatSettingsSheet';
import {
  QhButton,
  QhChip,
  QhIconButton,
  QhTaskCheckbox,
  QhTextField,
  QhTextButton
} from '../components/QhPrimitives';

const REMINDER_DATE_REQUIRED = '请先选择日程日期，再保存提醒。';

@ComponentV2
export struct TaskEditorPage {
  private scheduleBack: (() => void) | undefined = undefined;
  @Provider('qhChildNavigation') editorNavigation: ChildNavigation = new ChildNavigation();
  @Provider('qhAppearancePage') appearancePage: string = 'editor';
  @Param taskId: string = '';
  @Param draftTask: Task | undefined = undefined;
  @Param draftTags: TaskTag[] = [];
  @Param draftRequiresDiscard: boolean = true;
  @Param canReturnToQuickCapture: boolean = false;
  @Param advancedOpen: boolean = false;
  @Param closing: boolean = false;
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onReturnToQuickCapture: () => void = () => {};
  @Event onClosed: () => void = () => {};
  @Event onSaved: (task: Task) => void = (task: Task) => {};
  @Event onDeleted: () => void = () => {};
  @Event onDirtyChange: (dirty: boolean) => void = (dirty: boolean) => {};
  @Event onAdvancedChange: (open: boolean) => void = (open: boolean) => {};
  @Local loaded: boolean = false;
  @Local loadFailed: boolean = false;
  @Local loading: boolean = false;
  @Local task: Task = new Task('', '');
  @Local title: string = '';
  @Local note: string = '';
  @Local projectId: string = 'inbox';
  @Local categoryId: string = 'life';
  @Local scheduleDate: string = '';
  @Local scheduleTime: string = '';
  @Local endDate: string = '';
  @Local endTime: string = '';
  @Local deadlineDate: string = '';
  @Local priority: string = TaskPriority.none;
  @Local completed: boolean = false;
  @Local repeatJson: string = '';
  @Local repeatSeries: Task = new Task('', '');
  @Local isRepeatOccurrence: boolean = false;
  @Local repeatInstanceDate: string = '';
  @Local editWholeSeries: boolean = false;
  @Local parentId: string = '';
  @Local kanbanStatus: string = '';
  @Local url: string = '';
  @Local checklistItems: ChecklistItem[] = [];
  @Local reminderTimes: string[] = [];
  @Local tagIds: string[] = [];
  @Local projects: TaskProject[] = [];
  @Local categories: TaskCategory[] = [];
  @Local tags: TaskTag[] = [];
  @Local boardLayouts: OrganizerEntity[] = [];
  @Local taskOptions: Task[] = [];
  @Local showDeadlinePicker: boolean = false;
  @Local showReminderPicker: boolean = false;
  @Local showReminderDatePicker: boolean = false;
  @Local headerMenu: string = '';
  @Local headerMenuFocus: boolean = false;
  @Local showCategoryPicker: boolean = false;
  @Local showParentPicker: boolean = false;
  @Local showKanbanPicker: boolean = false;
  @Local showTagPicker: boolean = false;
  @Local showDeleteDialog: boolean = false;
  @Local showDiscardDialog: boolean = false;
  @Local pendingScope: boolean | undefined = undefined;
  @Local saveError: string = '';
  @Local saving: boolean = false;
  @Local baselineSignature: string = '';
  @Event onBindBack: (handler: () => void) => void = (handler: () => void) => {};
  @Local editing: boolean = false;
  @Local hardwareEditing: boolean = false;
  @Local fullRead: boolean = false;
  @Local bodyHeight: number = 128;
  @Local headHeight: number = QhControl.topBarHeight;
  @Local headTop: number = 0;
  @Local detailViewportTop: number = 0;
  @Local detailViewportHeight: number = 0;
  @Local toolsHeight: number = QhControl.minTouch;
  @Local saveHeight: number = 0;
  @Local showSchedule: boolean = false;
  @Local showChecklist: boolean = false;
  @Local checklistTrigger: string = '';
  @Local showReminders: boolean = false;
  @Local showLink: boolean = false;
  @Local linkDraft: string = '';
  private docScroller: Scroller = new Scroller();
  @Local lastDirty: boolean = false;
  @Local newDraft: boolean = false;

  aboutToAppear(): void {
    this.onBindBack(() => {
      if (this.saving || this.closing) { return; }
      // Mounted forms handle their own save guards and nested pickers before the draft.
      if (!this.editorNavigation.dismissLayer(this.editorNavigation.route)) { this.back(); }
    });
    this.newDraft = this.draftTask !== undefined;
    this.loadCurrent();
  }

  private async loadCurrent(): Promise<void> {
    if (this.loading || this.closing) { return; }
    this.loading = true;
    try {
      const draft = this.draftTask;
      if (draft !== undefined) { await this.loadDraft(draft); } else { await this.load(); }
      if (this.loaded) { this.loadFailed = false; }
    } finally {
      this.loading = false;
    }
  }

  private requireReminderDate(): boolean {
    if ((this.reminderTimes.length === 0 && this.scheduleTime.length === 0) ||
      isValidIsoDate(this.scheduleDate)) {
      return false;
    }
    this.saveError = REMINDER_DATE_REQUIRED;
    this.showReminderDatePicker = true;
    return true;
  }

  private signature(): string {
    return buildEditorSignature([
      this.title,
      this.note,
      this.projectId,
      this.categoryId,
      this.scheduleDate,
      this.scheduleTime,
      this.endDate,
      this.endTime,
      this.deadlineDate,
      this.priority,
      this.completed ? '1' : '0',
      this.repeatJson,
      this.parentId,
      this.kanbanStatus,
      this.url,
      this.checklistItems.map((item: ChecklistItem) =>
        `${item.id}:${item.title}:${item.completed ? '1' : '0'}`).join('|'),
      this.reminderTimes.join('|'),
      this.tagIds.join('|')
    ]);
  }

  private hasUnsavedChanges(): boolean {
    return (this.newDraft && this.draftRequiresDiscard) ||
      (this.loaded && this.signature() !== this.baselineSignature);
  }

  private notifyDirty(): void {
    if (!this.loaded || this.baselineSignature.length === 0) {
      return;
    }
    const dirty = this.hasUnsavedChanges();
    if (dirty !== this.lastDirty) {
      this.lastDirty = dirty;
      this.onDirtyChange(dirty);
    }
  }

  private setFieldsFromTask(task: Task): void {
    this.task = task;
    this.title = task.title;
    this.note = task.note;
    this.projectId = task.projectId;
    this.categoryId = task.categoryId;
    this.scheduleDate = task.scheduleDate;
    this.scheduleTime = task.scheduleTime;
    this.endDate = task.endDate;
    this.endTime = task.endTime;
    this.deadlineDate = task.deadlineDate;
    this.priority = task.priority;
    this.completed = task.completed;
    this.parentId = task.parentId;
    this.kanbanStatus = task.kanbanStatus;
    this.url = task.url;
    this.checklistItems = decodeChecklistItems(task.checklistJson);
    this.reminderTimes = decodeReminderTimes(task.remindersJson);
    this.tagIds = normalizeIdList(task.tagIds);
    this.repeatJson = task.repeatJson;
    this.baselineSignature = this.signature();
    this.lastDirty = false;
    this.onDirtyChange(false);
  }

  // Repeat occurrences are addressed as "<seriesId>::<occurrenceDate>". Splitting the id
  // loads a projected instance from its series so edits can be stored as an exception
  // instead of forking a detached copy.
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
        task = repeatOccurrence(series, this.repeatInstanceDate);
      } else {
        task = await repository.getTask(this.taskId);
      }
      this.projects = await repository.getProjects();
      this.categories = await repository.getCategories();
      this.tags = await repository.getTags();
      this.boardLayouts = await repository.organizerEntities(OrganizerKind.boardColumns);
      this.taskOptions = await repository.getAllTasks();
      if (this.closing) { return; }
      if (task === undefined) {
        this.loadFailed = true;
        return;
      }
      this.loaded = true;
      this.setFieldsFromTask(task);
    } catch (error) {
      this.loadFailed = true;
    }
  }

  private async loadDraft(draft: Task): Promise<void> {
    try {
      const repository = TaskRepository.shared();
      this.projects = await repository.getProjects();
      this.categories = await repository.getCategories();
      this.tags = (await repository.getTags()).concat(this.draftTags);
      this.boardLayouts = await repository.organizerEntities(OrganizerKind.boardColumns);
      this.taskOptions = await repository.getAllTasks();
      if (this.closing) { return; }
      this.editing = true;
      this.loaded = true;
      this.setFieldsFromTask(draft);
      this.notifyDirty();
    } catch (error) {
      this.loadFailed = true;
    }
  }

  // Editing one occurrence writes withRepeatInstanceEdits() onto the series; choosing the
  // whole series writes the repeat rule itself. Keeping the series id here is what makes
  // the next projection show the edited instance in place.
  private async save(): Promise<void> {
    if (!canSaveTask(this.title) || this.saving || this.requireReminderDate()) {
      return;
    }
    this.saving = true;
    this.saveError = '';
    try {
      let updated = cloneTask(this.task);
      updated.title = this.title.trim();
      updated.note = this.note.trim();
      updated.categoryId = this.categoryId;
      updated.scheduleDate = this.scheduleDate;
      updated.scheduleTime = this.scheduleTime;
      updated.endDate = this.endDate;
      updated.endTime = this.endTime;
      updated.allDay = this.scheduleTime.length === 0 && this.endTime.length === 0;
      updated.deadlineDate = this.deadlineDate;
      updated.priority = this.priority;
      updated.completed = this.completed;
      updated.completedAt = this.completed ? (this.task.completed ? this.task.completedAt : Date.now()) : 0;
      updated.parentId = this.parentId;
      updated.kanbanStatus = this.kanbanStatus;
      updated.url = this.url.trim();
      updated.checklistJson = encodeChecklistItems(this.checklistItems);
      updated.remindersJson = encodeReminderTimes(this.reminderTimes);
      updated.tagIds = this.tagIds.slice();
      const editOccurrence = this.isRepeatOccurrence && !this.editWholeSeries;
      updated.repeatJson = editOccurrence ? this.repeatSeries.repeatJson : this.repeatJson;
      updated = withTaskProject(updated, this.projectId, projectTagIds(this.tags, this.projectId));
      let saved: Task;
      if (editOccurrence) {
        const series = withRepeatInstanceEdits(
          this.repeatSeries,
          this.repeatInstanceDate,
          updated
        );
        saved = await TaskRepository.shared().saveTask(series, false);
      } else {
        saved = await TaskRepository.shared().saveTask(updated, this.newDraft, this.draftTags);
      }
      this.lastDirty = false;
      this.onDirtyChange(false);
      this.onSaved(saved);
    } catch (error) {
      this.saveError = (error as Error).message === TASK_EDITOR_CONFLICT
        ? TASK_EDITOR_CONFLICT : '保存失败，请重试。';
    } finally {
      this.saving = false;
    }
  }

  private async deleteTask(): Promise<void> {
    if (this.saving || this.closing) { return; }
    this.saving = true;
    this.saveError = '';
    try {
      const repository = TaskRepository.shared();
      if (this.isRepeatOccurrence && !this.editWholeSeries) {
        const current = await repository.getTask(this.repeatSeries.id);
        if (current === undefined) { throw new Error('Missing series'); }
        await repository.saveTask(withRepeatInstanceSkipped(current, this.repeatInstanceDate), false);
      } else if (!await repository.softDeleteTask(this.task.id)) {
        throw new Error('Missing task');
      }
      this.lastDirty = false;
      this.onDirtyChange(false);
      this.onDeleted();
    } catch (_) {
      this.saveError = '删除失败，请重试。';
    } finally {
      this.saving = false;
    }
  }

  // Back peels exactly one local layer per press (dialog, picker, menu, advanced panel,
  // schedule sheet) before the dirty check. The repeat-scope switch reuses the discard
  // dialog, so pendingScope remembers what to do if the user confirms.
  private back(): void {
    if (this.saving || this.closing) { return; }
    if (this.showDiscardDialog) { this.cancelDiscard(); return; }
    if (this.showDeleteDialog) { this.showDeleteDialog = false; return; }
    if (this.showDeadlinePicker) { this.showDeadlinePicker = false; return; }
    if (this.showReminderDatePicker) { this.showReminderDatePicker = false; return; }
    if (this.showReminderPicker) { this.showReminderPicker = false; return; }
    if (this.headerMenu) { this.closeHeaderMenu(); return; }
    if (this.showParentPicker) { this.showParentPicker = false; return; }
    if (this.showKanbanPicker) { this.showKanbanPicker = false; return; }
    if (this.showCategoryPicker) { this.showCategoryPicker = false; return; }
    if (this.showTagPicker) { this.showTagPicker = false; return; }
    if (this.showChecklist) { this.showChecklist = false; return; }
    if (this.showSchedule) { if (this.scheduleBack) { this.scheduleBack(); } else { this.showSchedule = false; } return; }
    if (this.showLink) { this.showLink = false; return; }
    if (this.showReminders) { this.showReminders = false; return; }
    if (this.advancedOpen) { this.toggleAdvanced(false); return; }
    this.requestDismiss();
  }

  private requestDismiss(): void {
    if (this.saving || this.closing) { return; }
    if (this.hasUnsavedChanges()) {
      this.showDiscardDialog = true;
    } else {
      this.onClose();
    }
  }

  private cancelDiscard(): void {
    this.showDiscardDialog = false;
    this.pendingScope = undefined;
  }

  private discardChanges(): void {
    const pendingScope = this.pendingScope;
    this.cancelDiscard();
    if (pendingScope !== undefined) {
      this.switchScope(pendingScope);
      return;
    }
    this.lastDirty = false;
    this.onDirtyChange(false);
    this.onClose();
  }

  private requestScope(wholeSeries: boolean): void {
    if (this.saving || this.closing || wholeSeries === this.editWholeSeries) { return; }
    if (this.lastDirty) {
      this.pendingScope = wholeSeries;
      this.showDiscardDialog = true;
    } else {
      this.switchScope(wholeSeries);
    }
  }

  private switchScope(wholeSeries: boolean): void {
    if (!this.isRepeatOccurrence) {
      return;
    }
    this.editWholeSeries = wholeSeries;
    if (wholeSeries) {
      this.setFieldsFromTask(this.repeatSeries);
    } else {
      const occurrence = repeatOccurrence(this.repeatSeries, this.repeatInstanceDate);
      if (occurrence !== undefined) {
        this.setFieldsFromTask(occurrence);
      }
    }
  }

  private projectName(): string {
    for (let index = 0; index < this.projects.length; index += 1) {
      if (this.projects[index].id === this.projectId) {
        return this.projects[index].name;
      }
    }
    return '收集箱';
  }

  private categoryName(): string {
    for (let index = 0; index < this.categories.length; index += 1) {
      if (this.categories[index].id === this.categoryId) {
        return this.categories[index].name;
      }
    }
    return '生活';
  }


  private categoryOptions(): string[] {
    return this.categories.map((category: TaskCategory) => category.name);
  }


  private categoryIndex(): number {
    for (let index = 0; index < this.categories.length; index += 1) {
      if (this.categories[index].id === this.categoryId) {
        return index;
      }
    }
    return 0;
  }


  private parentChoices(): Task[] {
    return this.taskOptions.filter((task: Task) =>
      !task.deleted &&
      task.parentId.length === 0 &&
      task.id !== this.task.id &&
      task.repeatInstanceDate.length === 0);
  }

  private parentOptions(): string[] {
    return ['无'].concat(this.parentChoices().map((task: Task) => task.title));
  }

  private parentIndex(): number {
    const choices = this.parentChoices();
    for (let index = 0; index < choices.length; index += 1) {
      if (choices[index].id === this.parentId) {
        return index + 1;
      }
    }
    return 0;
  }

  private parentLabel(): string {
    const choices = this.parentChoices();
    for (let index = 0; index < choices.length; index += 1) {
      if (choices[index].id === this.parentId) {
        return choices[index].title;
      }
    }
    return this.parentId.length === 0 ? '无父任务' : '上级任务不可用';
  }

  private kanbanColumns(): BoardColumn[] {
    const stored = this.boardLayouts.find((entry: OrganizerEntity) => entry.id === this.projectId);
    return visibleBoardColumns(stored === undefined ? [] : (stored.data as BoardColumnsData).columns);
  }

  private kanbanOptions(): string[] {
    return this.kanbanColumns().map((column: BoardColumn) => column.name);
  }

  private kanbanIndex(): number {
    const id = this.completed ? BOARD_COMPLETED : this.kanbanStatus;
    const columns = this.kanbanColumns();
    const exact = columns.findIndex((column: BoardColumn) => column.id === id);
    return exact >= 0 ? exact : columns.findIndex((column: BoardColumn) =>
      column.id === canonicalBoardColumn(id, this.projectId));
  }

  private kanbanLabel(): string {
    const index = this.kanbanIndex();
    return index >= 0 ? this.kanbanOptions()[index] : `来源列 · ${this.kanbanStatus}`;
  }

  @Computed
  get scheduleToolValue(): string {
    const allDay = this.endDate.length > 0 && !this.scheduleTime && !this.endTime;
    return scheduleToolLabel(this.scheduleDate, this.scheduleTime, this.endDate, this.endTime, allDay, todayIso());
  }

  private toggleChecklist(id: string, completed: boolean): void {
    this.checklistItems = this.checklistItems.map((item: ChecklistItem) =>
      item.id === id ? new ChecklistItem(item.id, item.title, completed) : item);
    this.notifyDirty();
  }

  private toggleTag(tagId: string): void {
    this.tagIds = this.tagIds.indexOf(tagId) >= 0
      ? this.tagIds.filter((id: string) => id !== tagId)
      : this.tagIds.concat([tagId]);
    this.notifyDirty();
  }

  private tagName(tagId: string): string {
    for (let index = 0; index < this.tags.length; index += 1) {
      if (this.tags[index].id === tagId) {
        return this.tags[index].name;
      }
    }
    return tagId;
  }

  private priorityColor(): string {
    if (this.priority === TaskPriority.high) {
      return qhColors(this.dark).highRed;
    }
    if (this.priority === TaskPriority.medium) {
      return qhColors(this.dark).amber;
    }
    if (this.priority === TaskPriority.low) {
      return qhColors(this.dark).primary;
    }
    return qhColors(this.dark).muted;
  }

  private toggleAdvanced(open: boolean): void {
    if (open && !this.editing && !this.newDraft) { this.fullRead = true; }
    this.onAdvancedChange(open);
  }

  private projectItems(): QhMenuItem[] {
    return this.projects.filter((project: TaskProject) => !project.archived || project.id === this.projectId)
      .map((project: TaskProject): QhMenuItem => ({
      id: project.id, label: project.name, selected: this.projectId === project.id,
      action: () => {
        this.projectId = project.id;
        const available = projectTagIds(this.tags, project.id);
        this.tagIds = this.tagIds.filter((id: string) => available.has(id));
        this.notifyDirty();
      }
    }));
  }

  private priorityItems(): QhMenuItem[] {
    return [TaskPriority.high, TaskPriority.medium, TaskPriority.low, TaskPriority.none].map((value: string): QhMenuItem => ({
      id: value, label: TaskPriority.label(value), selected: this.priority === value,
      action: () => { this.priority = value; this.notifyDirty(); }
    }));
  }

  private moreItems(): QhMenuItem[] {
    const items: QhMenuItem[] = [{ id: 'attributes', label: '更多属性', icon: 'tune', transfersFocus: true,
      action: () => { this.toggleAdvanced(true); } }];
    if (!this.newDraft) { items.push({ id: 'delete', label: this.isRepeatOccurrence && !this.editWholeSeries ? '跳过本次' : '删除任务', icon: 'delete',
      transfersFocus: true, action: () => { this.showDeleteDialog = true; } }); }
    return items;
  }

  private closeHeaderMenu(item?: QhMenuItem): void {
    const trigger = `task-detail-${this.headerMenu}`;
    this.headerMenu = '';
    item?.action?.();
    if (this.headerMenuFocus && item?.transfersFocus !== true) {
      requestQhFocus(this.getUIContext(), trigger);
    }
    this.headerMenuFocus = false;
  }

  private toggleHeaderMenu(menu: string, source: SourceType): void {
    if (this.headerMenu === menu) {
      this.closeHeaderMenu();
    } else {
      this.headerMenuFocus = source === SourceType.KEY || source === SourceType.JOYSTICK;
      this.headerMenu = menu;
    }
  }

  @Builder
  editorHeader() {
    Column() {
      if (this.advancedOpen) {
        Row({ space: 2 }) {
          QhIconButton({
            icon: 'arrow_back',
            label: '返回编辑',
            dark: this.dark,
            iconColor: qhColors(this.dark).ink,
            onTap: () => {
              this.toggleAdvanced(false);
            }
          })
          Text(this.isRepeatOccurrence && !this.editWholeSeries ? '更多属性 · 本次' : '更多属性')
            .layoutWeight(1)
            .fontSize(QhType.titleMediumSize)
            .lineHeight(QhType.titleMediumLine)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
        }
        .width('100%')
        .height(QhControl.topBarHeight)
        .padding({ left: 2, right: 6 })
        .alignItems(VerticalAlign.Center)
      } else {
        Row({ space: 0 }) {
          QhIconButton({
            icon: 'arrow_back',
            label: this.editing ? '返回编辑' : '关闭任务详情',
            dark: this.dark,
            iconColor: qhColors(this.dark).mutedStrong,
            onTap: () => {
              this.back();
            }
          })
          QhMenuTrigger({ dark: this.dark, triggerId: 'task-detail-project', triggerLabel: '选择清单',
            triggerText: this.projectName(), triggerIcon: 'folder_open', open: this.headerMenu === 'project',
            onTap: (source: SourceType) => { this.toggleHeaderMenu('project', source); } })
          Blank()
          QhMenuTrigger({ dark: this.dark, triggerId: 'task-detail-priority', triggerLabel: `优先级 ${TaskPriority.label(this.priority)}`,
            triggerIcon: 'flag', triggerColor: this.priorityColor(), open: this.headerMenu === 'priority',
            onTap: (source: SourceType) => { this.toggleHeaderMenu('priority', source); } })
          QhMenuTrigger({ dark: this.dark, triggerId: 'task-detail-more', triggerLabel: '更多操作',
            open: this.headerMenu === 'more', onTap: (source: SourceType) => { this.toggleHeaderMenu('more', source); } })
        }
        .width('100%')
        .constraintSize({ minHeight: QhControl.minTouch })
        .padding({ left: 2, right: 2 })
        .alignItems(VerticalAlign.Center)
      }
      Row()
        .width('100%')
        .height(QhBorder.hairline)
        .backgroundColor(qhColors(this.dark).line)
    }
    .width('100%')
  }

  @Builder
  scopeBanner() {
    if (this.isRepeatOccurrence) {
      Row({ space: QhSpacing.xs }) {
        QhChip({
          label: '仅本次',
          selected: !this.editWholeSeries,
          dark: this.dark,
          onTap: () => {
            this.requestScope(false);
          }
        })
        QhChip({
          label: '整个系列',
          selected: this.editWholeSeries,
          dark: this.dark,
          onTap: () => {
            this.requestScope(true);
          }
        })
        Text('选择修改范围')
          .layoutWeight(1)
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .textAlign(TextAlign.End)
      }
      .width('100%')
      .padding({ bottom: 4 })
    }
  }

  @Builder
  checklistRows() {
    ForEach(this.checklistItems, (item: ChecklistItem) => {
      Row({ space: QhSpacing.xs }) {
        QhTaskCheckbox({ checked: item.completed, dark: this.dark,
          onCheckedChange: (checked: boolean) => { this.toggleChecklist(item.id, checked); } })
        Text(item.title).id('editor-checklist-' + item.id).focusable(true).layoutWeight(1).fontSize(QhType.bodyMediumSize)
          .decoration({ type: item.completed ? TextDecorationType.LineThrough : TextDecorationType.None })
          .fontColor(item.completed ? qhColors(this.dark).mutedStrong : qhColors(this.dark).ink)
          .onClick(() => { this.openChecklist('editor-checklist-' + item.id); })
      }.width('100%')
    }, (item: ChecklistItem) => JSON.stringify(item))
  }

  @Builder
  selectedTags() {
    if (this.tagIds.length > 0) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.tagIds, (tagId: string) => {
          Row() {
            Text(`#${this.tagName(tagId)}`)
              .fontSize(QhType.labelLargeSize)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).ink)
              .maxLines(1)
          }
          .constraintSize({ minHeight: QhControl.minTouch })
          .padding({ left: 14, right: 14 })
          .backgroundColor(qhColors(this.dark).primarySoft)
          .borderRadius(qhRole('editor', 'chip').radius)
          .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
          .onClick(() => {
            if (this.editing) { this.toggleTag(tagId); } else { this.showTagPicker = true; }
          })
          .accessibilityText(`#${this.tagName(tagId)}`)
        }, (tagId: string) => tagId)
      }
      .width('100%')
      .padding({ top: 4 })
    }
  }

  @Builder
  editorBody() {
    Scroll(this.docScroller) {
      Column() {
        this.scopeBanner()
        Row() {
          QhCaretDocument({ value: this.title, hint: '准备做什么？', titleField: true, editing: this.editing,
            dark: this.dark, limit: 300, onEdit: () => { this.editing = true; },
            onKeyInput: () => { this.hardwareEditing = true; },
          onValue: (value: string) => { this.title = value; this.notifyDirty(); } }).layoutWeight(1)
          if (!this.newDraft) {
            QhTaskCheckbox({ checked: this.completed, dark: this.dark, accessibilityLabel: '标记完成',
              onCheckedChange: (value: boolean) => { this.completed = value; this.notifyDirty(); } })
          }
        }.width('100%').alignItems(VerticalAlign.Top)
        QhCaretDocument({ value: this.note, hint: this.editing ? '描述' : '添加描述', editing: this.editing,
          dark: this.dark, onEdit: () => { this.editing = true; },
          onKeyInput: () => { this.hardwareEditing = true; },
          onValue: (value: string) => { this.note = value; this.notifyDirty(); } })
        ForEach(qhOrder('editor'), (slot: string) => {
          if (slot === 'checklist') { this.checklistRows() }
          if (slot === 'tags') { this.selectedTags() }
        }, (slot: string) => slot)
        if (this.saveError) { Text(this.saveError).fontColor(qhColors(this.dark).highRed) }
        Blank().height(QhSpacing.xs)
      }.width('100%').padding({ left: QhSpacing.editorDocument, right: QhSpacing.editorDocument,
        top: QhSpacing.xxs, bottom: QhSpacing.xxs })
      .alignItems(HorizontalAlign.Start).onAreaChange((_old: Area, area: Area) => { this.bodyHeight = Number(area.height); })
    }.width('100%').layoutWeight(1).align(Alignment.TopStart).scrollBar(BarState.Off)
    .enableScrollInteraction(this.editing || this.fullRead)
  }

  @Builder
  advancedSelectRow(label: string, value: () => string, onTap: () => void) {
    Row({ space: QhSpacing.sm }) {
      Text(label)
        .width(72)
        .fontSize(QhType.bodyMediumSize)
        .lineHeight(QhType.bodyMediumLine)
        .fontColor(qhColors(this.dark).mutedStrong)
      Text(value())
        .layoutWeight(1)
        .fontSize(QhType.bodyMediumSize)
        .lineHeight(QhType.bodyMediumLine)
        .fontColor(qhColors(this.dark).primary)
        .maxLines(2)
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .alignItems(VerticalAlign.Center)
    .onClick(onTap)
    .accessibilityText(`${label}，${value()}`)
  }

  private choiceItems(labels: string[], selected: number, select: (index: number) => void): QhMenuItem[] {
    return labels.map((label: string, index: number): QhMenuItem => ({
      id: index.toString(), label: label, selected: selected === index,
      action: () => { select(index); this.notifyDirty(); }
    }));
  }

  @Builder
  advancedBody() {
    Scroll() {
      Column({ space: QhSpacing.sm }) {
        QhMenu({ triggerId: 'task-detail-category', triggerLabel: '分类', fieldValue: this.categoryName(), triggerIcon: 'tag',
          anchored: true, dark: this.dark, open: this.showCategoryPicker,
          items: this.choiceItems(this.categoryOptions(), this.categoryIndex(), (index: number) => { this.categoryId = this.categories[index].id; }),
          onVisibilityChange: (open: boolean) => { this.showCategoryPicker = open; } })
        this.advancedSelectRow('截止日', () => this.deadlineDate || '未设置', () => { this.showDeadlinePicker = true; })
        if (this.deadlineDate) { QhTextButton({ label: '清除截止日', dark: this.dark,
          onTap: () => { this.deadlineDate = ''; this.notifyDirty(); } }) }
        this.advancedSelectRow('提醒', () => this.reminderTimes.length > 1 ? `${this.reminderTimes.length} 个提醒` : (this.reminderTimes[0] || '无'),
          () => { this.showReminders = true; })
        if (this.task.parentId || this.task.kanbanStatus || this.task.url) {
          Text('关联信息').fontColor(qhColors(this.dark).mutedStrong)
          if (this.task.parentId && (!this.isRepeatOccurrence || this.editWholeSeries)) {
            QhMenu({ triggerId: 'task-detail-parent', triggerLabel: '上级任务', fieldValue: this.parentLabel(), triggerIcon: 'checklist',
              anchored: true, dark: this.dark, open: this.showParentPicker,
              items: this.choiceItems(this.parentOptions(), this.parentIndex(), (index: number) => {
                this.parentId = index > 0 ? this.parentChoices()[index - 1].id : '';
              }), onVisibilityChange: (open: boolean) => { this.showParentPicker = open; } })
          }
          if (this.task.kanbanStatus) {
            QhMenu({ triggerId: 'task-detail-board-column', triggerLabel: '看板列', fieldValue: this.kanbanLabel(), triggerIcon: 'folder_open',
              anchored: true, dark: this.dark, open: this.showKanbanPicker,
              items: this.choiceItems(this.kanbanOptions(), this.kanbanIndex(), (index: number) => {
                this.kanbanStatus = this.kanbanColumns()[index].id;
                this.completed = this.kanbanStatus === BOARD_COMPLETED;
              }), onVisibilityChange: (open: boolean) => { this.showKanbanPicker = open; } })
          }
          if (this.task.url) { this.advancedSelectRow('网页链接', () => this.url ? '编辑链接' : '未设置',
            () => { this.linkDraft = this.url; this.showLink = true; }) }
        }
        if (!this.newDraft) {
          Row() {
            QhTextButton({
              label: this.isRepeatOccurrence && !this.editWholeSeries
                ? '跳过本次'
                : (this.editWholeSeries ? '删除整个系列' : '删除任务'),
              tone: 'danger',
              dark: this.dark,
              onTap: () => {
                this.showDeleteDialog = true;
              }
            })
            Blank()
          }
          .width('100%')
          .margin({ top: 12 })
        }
        if (this.saveError.length > 0) {
          Text(this.saveError)
            .width('100%')
            .margin({ top: 8 })
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).highRed)
        }
        Row().height(QhSpacing.xl)
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 10, bottom: 12 })
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  private openChecklist(trigger: string): void {
    this.checklistTrigger = trigger;
    this.showChecklist = true;
  }

  @Builder
  editorToolbar() {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
      ForEach(qhOrder('editor'), (slot: string) => {
        if (slot === 'schedule') {
          QhTaskToolButton({ icon: 'calendar', focusId: 'editor-schedule-trigger', dark: this.dark,
            selected: this.scheduleDate.length > 0, value: this.scheduleToolValue || '日期与时间',
            label: this.scheduleToolValue ? `日期与时间，${this.scheduleToolValue}` : '日期与时间',
            onTap: () => { this.showSchedule = true; } })
        }
        if (slot === 'tags') {
          QhTaskToolButton({ icon: 'tag', focusId: 'editor-tool-tag', dark: this.dark,
            selected: this.tagIds.length > 0, label: this.tagIds.length ? `选择标签，已选 ${this.tagIds.length} 项` : '选择标签',
            onTap: () => { this.showTagPicker = true; } })
        }
        if (slot === 'checklist') {
          QhTaskToolButton({ icon: 'checklist', focusId: 'editor-tool-checklist', dark: this.dark,
            label: this.checklistItems.length ? `添加待办，已有 ${this.checklistItems.length} 项` : '添加待办',
            value: this.checklistItems.length ? this.checklistItems.length.toString() : '',
            onTap: () => { this.openChecklist('editor-tool-checklist'); } })
        }
      }, (slot: string) => slot)
    }.width('100%').padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xxs, bottom: QhSpacing.xxs })
    .onAreaChange((_old: Area, area: Area) => { this.toolsHeight = Number(area.height); })
  }

  @Builder
  editorSaveBar() {
    Row() {
      QhButton({
        label: '保存任务',
        stretch: qhAppearance('editor').layout('actions') === 'bottom',
        tone: 'primary',
        dark: this.dark,
        isEnabled: canSaveTask(this.title) && !this.saving,
        loading: this.saving,
        onTap: () => {
          this.save();
        }
      })
    }
    .width('100%')
    .justifyContent(FlexAlign.End)
    .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs, bottom: QhSpacing.sm })
    .onAreaChange((_old: Area, area: Area) => { this.saveHeight = Number(area.height); })
    .backgroundColor(qhColors(this.dark).surface)
  }

  private headerLocalTop(): number {
    return Math.min(this.detailViewportHeight, Math.max(0, this.headTop - this.detailViewportTop));
  }

  private footerMenuSpace(): number {
    return Math.max(0, this.detailViewportHeight - this.headerLocalTop() - this.headHeight);
  }

  @Builder
  editorHeaderMenu() {
    QhFieldMenuOverlay({ dark: this.dark, triggerId: `task-detail-${this.headerMenu}`,
      leading: this.headerMenu === 'project', beforeHeader: this.headerLocalTop(), afterHeader: this.footerMenuSpace(),
      initialFocus: this.headerMenuFocus,
      items: this.headerMenu === 'priority' ? this.priorityItems() :
        (this.headerMenu === 'project' ? this.projectItems() : this.moreItems()),
      onDismiss: (item?: QhMenuItem) => { this.closeHeaderMenu(item); } })
  }

  @Builder
  editorPanel() {
    Column() {
      Column() { this.editorHeader() }.width('100%').onAreaChange((_old: Area, area: Area) => {
        this.headTop = Number(area.globalPosition.y);
        this.headHeight = Number(area.height);
      })
      Stack({ alignContent: Alignment.TopStart }) {
        Column() {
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
              Text(this.newDraft ? '详细设置加载失败，草稿仍保留' : '任务不存在或读取失败')
                .fontSize(QhType.titleMediumSize)
                .fontColor(qhColors(this.dark).ink)
              QhTextButton({
                label: this.loading ? '正在重试…' : '重试',
                isEnabled: !this.loading,
                dark: this.dark,
                onTap: () => { this.loadCurrent(); }
              })
              if (this.canReturnToQuickCapture) {
                QhTextButton({
                  label: '返回快速新建',
                  dark: this.dark,
                  onTap: () => { this.onReturnToQuickCapture(); }
                })
              } else {
                QhTextButton({
                  label: '返回',
                  dark: this.dark,
                  onTap: () => { this.requestDismiss(); }
                })
              }
            }
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else {
            if ((this.editing || this.advancedOpen || this.lastDirty) && qhAppearance('editor').layout('actions') === 'top') {
              this.editorSaveBar()
            }
            if (this.advancedOpen) {
              this.advancedBody()
            } else {
              this.editorBody()
              this.editorToolbar()
            }
            if ((this.editing || this.advancedOpen || this.lastDirty) && qhAppearance('editor').layout('actions') === 'bottom') {
              this.editorSaveBar()
            }
          }
        }.width('100%').height('100%').accessibilityLevel(this.headerMenu ? 'no-hide-descendants' : 'auto')
      }.width('100%').layoutWeight(1)
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius({ topLeft: qhRole('editor', 'sheet').radius, topRight: qhRole('editor', 'sheet').radius })
    .clip(true)
  }

  @Builder
  dateTimeOverlays() {
    if (this.showReminderDatePicker) {
      Stack({ alignContent: Alignment.Center }) {
        QhDatePickerDialog({
          dark: this.dark,
          title: '选择提醒的日程日期',
          initialDate: todayIso(),
          onDismiss: () => { this.showReminderDatePicker = false; },
          onSelect: (date: string) => {
            this.scheduleDate = date;
            if (this.saveError === REMINDER_DATE_REQUIRED) { this.saveError = ''; }
            this.notifyDirty();
            this.showReminderDatePicker = false;
          }
        })
      }.width('100%').height('100%')
    }
    if (this.showDeadlinePicker) {
      Stack({ alignContent: Alignment.Center }) {
        QhDatePickerDialog({
          dark: this.dark,
          title: '选择截止日',
          initialDate: this.deadlineDate || this.scheduleDate || todayIso(),
          onDismiss: () => { this.showDeadlinePicker = false; },
          onSelect: (date: string) => {
            this.deadlineDate = date;
            this.notifyDirty();
            this.showDeadlinePicker = false;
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
          initialTime: this.scheduleTime.length > 0 ? this.scheduleTime : '09:00',
          onDismiss: () => {
            this.showReminderPicker = false;
          },
          onSelect: (time: string) => {
            this.reminderTimes = decodeReminderTimes(
              withReminderTime(encodeReminderTimes(this.reminderTimes), time)
            );
            this.notifyDirty();
            this.showReminderPicker = false;
            this.requireReminderDate();
          }
        })
      }
      .width('100%')
      .height('100%')
    }
  }

  @Builder
  dialogs() {
    if (this.showDiscardDialog) {
      Stack({ alignContent: Alignment.Center }) {
        QhDialog({
          dark: this.dark,
          title: '放弃未保存的修改？',
          body: this.pendingScope !== undefined ? '切换编辑范围会丢失当前未保存的修改。' :
            '当前编辑内容还没有保存，关闭后会丢失。',
          confirmLabel: '放弃修改',
          cancelLabel: '继续编辑',
          onCancel: () => { this.cancelDiscard(); },
          onConfirm: () => {
            this.discardChanges();
          }
        })
      }
      .width('100%')
      .height('100%')
    }
    if (this.showDeleteDialog) {
      Stack({ alignContent: Alignment.Center }) {
        QhDialog({
          dark: this.dark,
          title: this.isRepeatOccurrence && !this.editWholeSeries
            ? '跳过本次？'
            : (this.editWholeSeries ? '删除重复系列？' : '删除任务？'),
          body: this.isRepeatOccurrence && !this.editWholeSeries
            ? '这只会跳过当前日期的一次重复任务，其他日期不受影响。'
            : (this.editWholeSeries
              ? '这会删除整个重复系列，其他日期也不会再出现。'
              : '删除后会从本机列表移除；已同步的任务会在下次同步时从云端清单移除。'),
          confirmLabel: this.isRepeatOccurrence && !this.editWholeSeries ? '跳过本次' : '删除',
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
  }

  @Builder
  reminderOrLinkField() {
    if (this.showReminders) {
      ForEach(this.reminderTimes, (time: string) => {
        Row() {
          Text(time).layoutWeight(1).fontColor(qhColors(this.dark).ink)
          QhIconButton({ icon: 'close', label: `移除提醒 ${time}`, dark: this.dark, onTap: () => {
            this.reminderTimes = this.reminderTimes.filter((item: string) => item !== time);
            if (this.reminderTimes.length === 0 && this.scheduleTime.length === 0 &&
              this.saveError === REMINDER_DATE_REQUIRED) { this.saveError = ''; }
            this.notifyDirty();
          } })
        }.width('100%')
      }, (time: string) => time)
      if (this.reminderTimes.length > 0 && !isValidIsoDate(this.scheduleDate)) {
        QhTextButton({ label: '选择提醒的日程日期', dark: this.dark,
          onTap: () => { this.showReminderDatePicker = true; } })
      }
      QhTextButton({ label: '添加提醒', dark: this.dark, onTap: () => { this.showReminderPicker = true; } })
    } else {
      QhTextField({ value: this.linkDraft, placeholder: '网页链接', dark: this.dark,
        onValueChange: (value: string) => { this.linkDraft = value; } })
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      QhTaskDetailSheet({ dark: this.dark, ready: this.loaded || this.loadFailed,
        closing: this.closing, onClosed: this.onClosed,
        editing: this.editing || this.advancedOpen, expanded: this.fullRead,
        expandImmediately: this.advancedOpen || (this.newDraft && this.draftRequiresDiscard) ||
          (this.hardwareEditing && !this.newDraft),
        compactDraft: this.newDraft && !this.draftRequiresDiscard && !this.advancedOpen,
        documentHeight: this.headHeight + this.bodyHeight + this.toolsHeight +
          (this.editing || this.advancedOpen || this.lastDirty ? this.saveHeight : 0),
        allowExpansion: !this.newDraft, dragEnabled: this.headerMenu.length === 0,
        onBack: () => { this.back(); }, onScrollable: (full: boolean) => { this.fullRead = full; },
        content: () => { this.editorPanel() } })
      if (this.headerMenu) {
        this.editorHeaderMenu()
      }
      if (this.showReminders || this.showLink) {
        QhFormHost({ presentation: 'dialog', page: 'editor', title: this.showReminders ? '提醒' : '网页链接', dark: this.dark,
          primaryLabel: this.showLink ? '确定' : '完成', secondaryLabel: this.showLink ? '取消' : '',
          body: () => { this.reminderOrLinkField() }, onDismiss: () => { this.back(); },
          onPrimary: () => {
            if (this.showLink) { this.url = this.linkDraft; this.notifyDirty(); }
            this.showLink = false;
            this.showReminders = false;
          } })
      }
      if (this.showSchedule) {
        QuickAddDateTimeSheet({
          onBindBack: (handler: () => void) => { this.scheduleBack = handler; }, dark: this.dark, initialDate: this.scheduleDate, initialTime: this.scheduleTime,
          initialEndDate: this.endDate, initialEndTime: this.endTime, initialReminder: this.reminderTimes[0] || '', initialRepeatJson: this.repeatJson,
          allowRepeat: !this.isRepeatOccurrence || this.editWholeSeries, initialAllDay: this.endDate.length > 0 && !this.scheduleTime && !this.endTime,
          onClose: () => { this.showSchedule = false; },
          onClear: () => {
            this.scheduleDate = this.isRepeatOccurrence && !this.editWholeSeries ? this.repeatInstanceDate : '';
            this.scheduleTime = ''; this.endDate = ''; this.endTime = ''; this.reminderTimes = [];
            if (this.saveError === REMINDER_DATE_REQUIRED) { this.saveError = ''; }
            if (!this.isRepeatOccurrence || this.editWholeSeries) { this.repeatJson = ''; }
            this.showSchedule = false; this.notifyDirty();
          },
          onApply: (date: string, time: string, end: string, endTime: string, reminder: string, repeat: string, allDay: boolean) => {
            this.scheduleDate = date; this.scheduleTime = time; this.endDate = end; this.endTime = endTime;
            if (this.saveError === REMINDER_DATE_REQUIRED && isValidIsoDate(date)) { this.saveError = ''; }
            this.reminderTimes = replacingFirstReminder(this.reminderTimes, reminder);
            if (!this.isRepeatOccurrence || this.editWholeSeries) { this.repeatJson = repeat; }
            this.showSchedule = false; this.notifyDirty(); } })
      }
      if (this.showChecklist) {
        QhChecklistSheet({ items: this.checklistItems, dark: this.dark, returnFocusId: this.checklistTrigger, onClose: () => { this.showChecklist = false; },
          onApply: (items: ChecklistItem[]) => { this.checklistItems = items; this.showChecklist = false; this.notifyDirty(); } })
      }
      this.dateTimeOverlays()
      if (this.showTagPicker) {
        QhProjectTagsDialog({ projectId: this.projectId, tags: this.tags, selected: this.tagIds, dark: this.dark,
          returnFocusId: 'editor-tool-tag',
          onClose: () => { this.showTagPicker = false; }, onToggle: (tag: TaskTag) => { this.toggleTag(tag.id); },
          onCreated: (tag: TaskTag) => {
            if (!this.tags.some((existing: TaskTag) => existing.id === tag.id)) { this.tags = this.tags.concat([tag]); }
            if (!this.tagIds.includes(tag.id)) { this.toggleTag(tag.id); }
          } })
      }
      this.dialogs()
      if (this.closing) {
        Column().width('100%').height('100%').hitTestBehavior(HitTestMode.Block).accessibilityLevel('no')
      }
    }
    .id('task-detail-viewport')
    .width('100%')
    .height('100%')
    .onAreaChange((_old: Area, area: Area) => {
      this.detailViewportTop = Number(area.globalPosition.y);
      this.detailViewportHeight = Number(area.height);
    })
  }
}

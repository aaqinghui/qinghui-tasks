import { QhProgress } from '../components/QhPrimitives';
import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { BoardColumn, BoardColumnsData, OrganizerEntity, OrganizerKind } from '../data/OrganizerModels';
import { BOARD_COMPLETED, canonicalBoardColumn, visibleBoardColumns } from '../data/TaskBoardLogic';
import {
  QhBorder,
  QhControl,
  QhMotion,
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
  editorDateLabel,
  endDateAfterReschedule,
  normalizeIdList,
  projectTagIds,
  withTaskProject
} from '../data/TaskEditorLogic';
import { Task, TaskCategory, TaskPriority, TaskProject, TaskTag } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import {
  ChecklistItem,
  decodeChecklistItems,
  decodeReminderTimes,
  encodeChecklistItems,
  encodeReminderTimes,
  newChecklistId,
  withoutReminderTime,
  withReminderTime
} from '../data/TaskJson';
import {
  decodeRepeatRule,
  repeatOccurrence,
  repeatRuleLabel,
  withRepeatInstanceEdits,
  withRepeatInstanceSkipped
} from '../data/RepeatProjection';
import { ChoiceSheet } from '../components/ChoiceSheet';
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
import { groupTagsByProject, ProjectTagGroup } from '../data/TaskManagementLogic';

@ComponentV2
export struct TaskEditorPage {
  @Provider('qhAppearancePage') appearancePage: string = 'editor';
  @Param taskId: string = '';
  @Param draftTask: Task | undefined = undefined;
  @Param advancedOpen: boolean = false;
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onSaved: (task: Task) => void = (task: Task) => {};
  @Event onDeleted: () => void = () => {};
  @Event onDirtyChange: (dirty: boolean) => void = (dirty: boolean) => {};
  @Event onAdvancedChange: (open: boolean) => void = (open: boolean) => {};
  @Local loaded: boolean = false;
  @Local loadFailed: boolean = false;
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
  @Local showDatePicker: boolean = false;
  @Local showDeadlinePicker: boolean = false;
  @Local showTimePicker: boolean = false;
  @Local showEndDatePicker: boolean = false;
  @Local showEndTimePicker: boolean = false;
  @Local showReminderPicker: boolean = false;
  @Local showProjectPicker: boolean = false;
  @Local showCategoryPicker: boolean = false;
  @Local showPriorityPicker: boolean = false;
  @Local showParentPicker: boolean = false;
  @Local showKanbanPicker: boolean = false;
  @Local showTagPicker: boolean = false;
  @Local showRepeatSheet: boolean = false;
  @Local showDeleteDialog: boolean = false;
  @Local showDiscardDialog: boolean = false;
  @Local saveError: string = '';
  @Local saving: boolean = false;
  @Local baselineSignature: string = '';
  private lastDirty: boolean = false;
  private newDraft: boolean = false;

  aboutToAppear(): void {
    if (this.draftTask !== undefined) {
      this.loadDraft(this.draftTask);
    } else {
      this.load();
    }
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

  private notifyDirty(): void {
    if (!this.loaded || this.baselineSignature.length === 0) {
      return;
    }
    const dirty = this.signature() !== this.baselineSignature;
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
      this.tags = await repository.getTags();
      this.boardLayouts = await repository.organizerEntities(OrganizerKind.boardColumns);
      this.taskOptions = await repository.getAllTasks();
      this.newDraft = true;
      this.loaded = true;
      this.setFieldsFromTask(draft);
      this.baselineSignature = '';
      this.lastDirty = true;
      this.onDirtyChange(true);
    } catch (error) {
      this.loadFailed = true;
    }
  }

  private async save(): Promise<void> {
    if (!canSaveTask(this.title) || this.saving) {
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
        saved = await TaskRepository.shared().saveTask(updated, this.newDraft);
      }
      this.lastDirty = false;
      this.onDirtyChange(false);
      this.onSaved(saved);
    } catch (error) {
      this.saveError = '保存失败，请重试。';
    } finally {
      this.saving = false;
    }
  }

  private async deleteTask(): Promise<void> {
    if (this.isRepeatOccurrence && !this.editWholeSeries) {
      const series = withRepeatInstanceSkipped(this.repeatSeries, this.repeatInstanceDate);
      await TaskRepository.shared().saveTask(series, false);
    } else {
      await TaskRepository.shared().softDeleteTask(this.task.id);
    }
    this.lastDirty = false;
    this.onDirtyChange(false);
    this.onDeleted();
  }

  private requestDismiss(): void {
    if (this.signature() !== this.baselineSignature) {
      this.showDiscardDialog = true;
    } else {
      this.onClose();
    }
  }

  private discardChanges(): void {
    this.showDiscardDialog = false;
    this.lastDirty = false;
    this.onDirtyChange(false);
    this.onClose();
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

  private projectOptions(): string[] {
    return this.projects.map((project: TaskProject) => project.name);
  }

  private categoryOptions(): string[] {
    return this.categories.map((category: TaskCategory) => category.name);
  }

  private projectIndex(): number {
    for (let index = 0; index < this.projects.length; index += 1) {
      if (this.projects[index].id === this.projectId) {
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

  private dateLabel(): string {
    return editorDateLabel(this.scheduleDate, todayIso());
  }

  private addChecklistItem(): void {
    this.checklistItems = this.checklistItems.concat([
      new ChecklistItem(newChecklistId(), '', false)
    ]);
    this.notifyDirty();
  }

  private updateChecklistTitle(id: string, title: string): void {
    this.checklistItems = this.checklistItems.map((item: ChecklistItem) =>
      item.id === id ? new ChecklistItem(item.id, title, item.completed) : item);
    this.notifyDirty();
  }

  private toggleChecklist(id: string, completed: boolean): void {
    this.checklistItems = this.checklistItems.map((item: ChecklistItem) =>
      item.id === id ? new ChecklistItem(item.id, item.title, completed) : item);
    this.notifyDirty();
  }

  private removeChecklist(id: string): void {
    this.checklistItems = this.checklistItems.filter((item: ChecklistItem) => item.id !== id);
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
    this.onAdvancedChange(open);
  }

  @Builder
  projectTool() {
    Row({ space: 6 }) {
      QhIcon({
        name: 'folder_open',
        color: qhColors(this.dark).mutedStrong,
        iconSize: 19
      })
      Text(this.projectName())
        .constraintSize({ maxWidth: 138 })
        .fontSize(QhType.titleMediumSize)
        .lineHeight(QhType.titleMediumLine)
        .fontWeight(QhWeights.medium)
        .fontColor(qhColors(this.dark).ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      QhIcon({
        name: 'chevron_down',
        color: qhColors(this.dark).muted,
        iconSize: 18
      })
    }
    .layoutWeight(1)
    .height(QhControl.minTouch)
    .padding({ left: 16, right: 4 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.showProjectPicker = true;
    })
    .accessibilityText(this.projectName())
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
          Text(this.isRepeatOccurrence ? '更多设置 · 本次' : '更多设置')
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
            label: '返回编辑',
            dark: this.dark,
            iconColor: qhColors(this.dark).mutedStrong,
            onTap: () => {
              this.requestDismiss();
            }
          })
          this.projectTool()
          QhIconButton({
            icon: 'flag',
            label: `优先级 ${TaskPriority.label(this.priority)}`,
            dark: this.dark,
            iconColor: this.priorityColor(),
            onTap: () => {
              this.showPriorityPicker = true;
            }
          })
          QhIconButton({
            icon: 'more_vertical',
            label: '更多设置',
            dark: this.dark,
            iconColor: qhColors(this.dark).ink,
            onTap: () => {
              this.toggleAdvanced(true);
            }
          })
        }
        .width('100%')
        .height(QhControl.topBarHeight)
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
            this.switchScope(false);
          }
        })
        QhChip({
          label: '整个系列',
          selected: this.editWholeSeries,
          dark: this.dark,
          onTap: () => {
            this.switchScope(true);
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
  dateAndCompletion() {
    Row({ space: QhSpacing.xs }) {
      QhTaskCheckbox({
        checked: this.completed,
        dark: this.dark,
        primary: true,
        isEnabled: !this.newDraft,
        onCheckedChange: (checked: boolean) => {
          this.completed = checked;
          this.notifyDirty();
        }
      })
      Row() {
        TaskEditorDatePill({
          icon: 'calendar',
          label: this.dateLabel(),
          selected: this.scheduleDate.length > 0,
          dark: this.dark,
          stretch: true,
          onTap: () => {
            this.showDatePicker = true;
          }
        })
      }
      .layoutWeight(1)
      Row() {
        TaskEditorDatePill({
          icon: 'time',
          label: this.scheduleTime.length > 0 ? this.scheduleTime : '设时间',
          selected: this.scheduleTime.length > 0,
          dark: this.dark,
          stretch: true,
          onTap: () => {
            if (this.scheduleDate.length === 0) {
              this.scheduleDate = todayIso();
              this.notifyDirty();
            }
            this.showTimePicker = true;
          }
        })
      }
      .width(108)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  repeatEntry() {
    if (!this.isRepeatOccurrence) {
      TaskEditorDatePill({
        icon: 'repeat',
        label: repeatRuleLabel(this.repeatJson),
        selected: decodeRepeatRule(this.repeatJson).enabled,
        dark: this.dark,
        onTap: () => { this.showRepeatSheet = true; }
      })
    }
  }

  @Builder
  titleInput() {
    TextArea({
      text: this.title,
      placeholder: '准备做什么？'
    })
      .width('100%')
      .constraintSize({ minHeight: QhControl.minTouch, maxHeight: 118 })
      .fontSize(QhType.titleLargeSize)
      .lineHeight(QhType.titleLargeLine)
      .fontWeight(QhWeights.bold)
      .fontColor(qhColors(this.dark).ink)
      .placeholderColor(qhColors(this.dark).mutedStrong)
      .caretColor(qhRoleColors(this.dark, 'editor', 'input').primary)
      .selectedBackgroundColor(qhRoleColors(this.dark, 'editor', 'input').primarySoft)
      .backgroundColor(qhColors(this.dark).transparent)
      .border({ width: 0 })
      .padding(0)
      .margin({ top: 6, bottom: 4 })
      .maxLength(200)
      .minLines(1)
      .maxLines(4)
      .defaultFocus(this.newDraft)
      .onChange((value: string) => {
        this.title = value;
        this.notifyDirty();
      })
  }

  @Builder
  noteInput() {
    TextArea({
      text: this.note,
      placeholder: '描述（可选）'
    })
      .width('100%')
      .constraintSize({ minHeight: 48, maxHeight: 132 })
      .fontSize(QhType.bodyMediumSize)
      .lineHeight(QhType.bodyMediumLine)
      .fontColor(qhColors(this.dark).ink)
      .placeholderColor(qhColors(this.dark).mutedStrong)
      .caretColor(qhRoleColors(this.dark, 'editor', 'input').primary)
      .selectedBackgroundColor(qhRoleColors(this.dark, 'editor', 'input').primarySoft)
      .backgroundColor(qhColors(this.dark).transparent)
      .border({ width: 0 })
      .padding(0)
      .margin({ top: 2, bottom: 4 })
      .maxLength(1000)
      .minLines(2)
      .maxLines(5)
      .onChange((value: string) => {
        this.note = value;
        this.notifyDirty();
      })
  }

  @Builder
  checklistRows() {
    if (this.checklistItems.length > 0) {
      Column() {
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
              .height(42)
              .fontSize(QhType.bodyMediumSize)
              .fontColor(item.completed
                ? qhColors(this.dark).muted
                : qhColors(this.dark).ink)
              .placeholderColor(qhColors(this.dark).mutedStrong)
              .caretColor(qhRoleColors(this.dark, 'editor', 'input').primary)
              .selectedBackgroundColor(qhRoleColors(this.dark, 'editor', 'input').primarySoft)
              .backgroundColor(qhColors(this.dark).transparent)
              .border({ width: 0 })
              .padding(0)
              .maxLength(300)
              .onChange((value: string) => {
                this.updateChecklistTitle(item.id, value);
              })
            QhIconButton({
              icon: 'close',
              label: '删除检查项',
              dark: this.dark,
              buttonSize: 36,
              iconSize: 17,
              onTap: () => {
                this.removeChecklist(item.id);
              }
            })
          }
          .width('100%')
          .constraintSize({ minHeight: 42 })
          .alignItems(VerticalAlign.Center)
        }, (item: ChecklistItem) => item.id)
      }
      .width('100%')
      .padding({ top: 2 })
    }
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
            this.toggleTag(tagId);
          })
          .accessibilityText(`#${this.tagName(tagId)}`)
        }, (tagId: string) => tagId)
      }
      .width('100%')
      .padding({ top: 4 })
    }
  }

  @Builder
  editorSectionHeading(label: string) {
    Text(label)
      .fontSize(QhType.titleSmallSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhRole('editor', 'heading').accent === '' ? qhColors(this.dark).ink
        : qhRoleColors(this.dark, 'editor', 'heading').primary)
  }

  @Builder
  scheduleBlock() {
    this.dateAndCompletion()
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
      this.repeatEntry()
      TaskEditorDatePill({
        icon: 'flag',
        label: this.deadlineDate.length > 0 ? `截止 ${this.deadlineDate}` : '截止日',
        selected: this.deadlineDate.length > 0,
        dark: this.dark,
        onTap: () => { this.showDeadlinePicker = true; }
      })
        .margin({ left: QhSpacing.xs })
      if (this.deadlineDate.length > 0) {
        QhTextButton({
          label: '清除截止日',
          dark: this.dark,
          onTap: () => {
            this.deadlineDate = '';
            this.notifyDirty();
          }
        })
      }
    }
    .width('100%')
    .margin({ top: QhSpacing.xs })
  }

  @Builder
  editorBody() {
    Scroll() {
      Column({ space: qhRole('editor', 'card').gap }) {
        this.scopeBanner()
        this.titleInput()
        this.noteInput()
        ForEach(qhOrder('editor'), (slot: string) => {
          Column({ space: qhRole('editor', 'card').gap }) {
            if (slot === 'checklist') {
              this.editorSectionHeading('待办')
              if (this.checklistItems.length > 0) {
                QhProgress({ value: this.checklistItems.filter((item: ChecklistItem) => item.completed).length /
                  this.checklistItems.length * 100, dark: this.dark })
              }
              this.checklistRows()
            } else if (slot === 'schedule') {
              this.editorSectionHeading('安排与提醒')
              this.scheduleBlock()
            } else {
              this.editorSectionHeading('标签与更多属性')
              this.selectedTags()
            }
          }
          .width('100%')
          .padding(qhRole('editor', 'card').gap)
          .backgroundColor(qhColors(this.dark).canvas)
          .borderRadius(qhRole('editor', 'card').radius)
          .alignItems(HorizontalAlign.Start)
        }, (slot: string) => slot)
        if (this.saveError.length > 0) {
          Text(this.saveError)
            .width('100%')
            .margin({ top: 8 })
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).highRed)
        }
        Row().height(QhSpacing.sm)
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 4, bottom: 4 })
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  advancedSelectRow(label: string, value: string, onTap: () => void) {
    Row({ space: QhSpacing.sm }) {
      Text(label)
        .width(72)
        .fontSize(QhType.bodyMediumSize)
        .lineHeight(QhType.bodyMediumLine)
        .fontColor(qhColors(this.dark).mutedStrong)
      Text(value)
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
    .accessibilityText(`${label}，${value}`)
  }

  @Builder
  advancedBody() {
    Scroll() {
      Column({ space: QhSpacing.sm }) {
        this.advancedSelectRow('分类', this.categoryName(), () => {
          this.showCategoryPicker = true;
        })
        this.advancedSelectRow('上级任务', this.parentLabel(), () => {
          this.showParentPicker = true;
        })
        Row({ space: QhSpacing.xs }) {
          TaskEditorDatePill({
            icon: 'calendar',
            label: this.endDate.length > 0 ? `至 ${this.endDate}` : '结束日期',
            selected: this.endDate.length > 0,
            dark: this.dark,
            onTap: () => {
              this.showEndDatePicker = true;
            }
          })
          TaskEditorDatePill({
            icon: 'reminder',
            label: this.endTime.length > 0 ? this.endTime : '结束时间',
            selected: this.endTime.length > 0,
            dark: this.dark,
            onTap: () => {
              this.showEndTimePicker = true;
            }
          })
          if (this.endDate.length > 0 || this.endTime.length > 0) {
            QhTextButton({
              label: '清除',
              dark: this.dark,
              onTap: () => {
                this.endDate = '';
                this.endTime = '';
                this.notifyDirty();
              }
            })
          }
        }
        .width('100%')
        .padding({ top: 4, bottom: 4 })
        Row() {
          Text('提醒')
            .fontSize(QhType.bodyMediumSize)
            .fontColor(qhColors(this.dark).mutedStrong)
          Blank()
          QhTextButton({
            label: '添加',
            dark: this.dark,
            onTap: () => {
              this.showReminderPicker = true;
            }
          })
        }
        .width('100%')
        .constraintSize({ minHeight: 44 })
        .alignItems(VerticalAlign.Center)
        if (this.reminderTimes.length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.reminderTimes, (time: string) => {
              Text(`${time} ×`)
                .fontSize(QhType.bodySmallSize)
                .fontColor(qhColors(this.dark).primary)
                .padding({ left: 6, right: 6, top: 4, bottom: 4 })
                .onClick(() => {
                  this.reminderTimes = decodeReminderTimes(
                    withoutReminderTime(encodeReminderTimes(this.reminderTimes), time)
                  );
                  this.notifyDirty();
                })
            }, (time: string) => time)
          }
          .width('100%')
        }
        this.advancedSelectRow('看板', this.kanbanLabel(), () => {
          this.showKanbanPicker = true;
        })
        QhTextField({
          value: this.url,
          placeholder: '网页链接',
          dark: this.dark,
          onValueChange: (value: string) => {
            this.url = value;
            this.notifyDirty();
          }
        }).margin({ top: QhSpacing.xs })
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

  @Builder
  toolbarAction(icon: string, label: string, onTap: () => void) {
    Column({ space: 3 }) {
      QhIcon({
        name: icon,
        color: qhColors(this.dark).ink,
        iconSize: 22
      })
      Text(label)
        .fontSize(QhType.labelMediumSize)
        .lineHeight(QhType.labelMediumLine)
        .fontColor(qhColors(this.dark).mutedStrong)
        .maxLines(1)
    }
    .width(98)
    .height(50)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .borderRadius(QhRadius.md)
    .onClick(onTap)
    .accessibilityText(label)
  }

  @Builder
  editorToolbar() {
    Column() {
      Row()
        .width('100%')
        .height(QhBorder.hairline)
        .backgroundColor(qhColors(this.dark).line)
      Row({ space: QhSpacing.sm }) {
        Blank()
        this.toolbarAction(
          'tag',
          this.tagIds.length > 0 ? `标签 ${this.tagIds.length}` : '标签',
          () => {
            this.showTagPicker = true;
          }
        )
        this.toolbarAction(
          'checklist',
          this.checklistItems.length > 0
            ? `待办 ${this.checklistItems.length}`
            : '待办',
          () => {
            this.addChecklistItem();
          }
        )
        Blank()
      }
      .width('100%')
      .height(58)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
  }

  @Builder
  editorSaveBar() {
    Row() {
      Blank()
      QhButton({
        label: '保存任务',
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
    .padding({ left: 18, right: 18, top: QhSpacing.xs, bottom: 12 })
    .backgroundColor(qhColors(this.dark).surface)
  }

  @Builder
  dragHandle() {
    Row() {
      Row()
        .width(36)
        .height(4)
        .borderRadius(2)
        .backgroundColor(qhColors(this.dark).line)
    }
    .width('100%')
    .height(20)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  tagPicker() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.showTagPicker = false;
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
              this.showTagPicker = false;
            }
          })
        }
        .width('100%')
        .height(52)
        Scroll() {
          Column({ space: QhSpacing.sm }) {
            ForEach(groupTagsByProject(this.projects, this.tags), (group: ProjectTagGroup) => {
              Column({ space: QhSpacing.xs }) {
                Text(group.project.id === 'inbox' ? '收集箱' : group.project.name)
                  .width('100%')
                  .fontSize(QhType.labelLargeSize)
                  .fontColor(qhColors(this.dark).mutedStrong)
                if (group.tags.length === 0) {
                  Text('暂无标签')
                    .width('100%')
                    .fontSize(QhType.bodySmallSize)
                    .fontColor(qhColors(this.dark).muted)
                } else {
                  Flex({ wrap: FlexWrap.Wrap }) {
                    ForEach(group.tags, (tag: TaskTag) => {
                      QhChip({
                        label: `#${tag.name}`,
                        selected: this.tagIds.indexOf(tag.id) >= 0,
                        dark: this.dark,
                        onTap: () => {
                          this.toggleTag(tag.id);
                        }
                      })
                        .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
                    }, (tag: TaskTag) => tag.id)
                  }
                  .width('100%')
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }, (group: ProjectTagGroup) => group.project.id)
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
      .height('62%')
      .padding({ top: 8 })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: qhRole('editor', 'sheet').radius, topRight: qhRole('editor', 'sheet').radius })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  editorPanel() {
    Column() {
      this.dragHandle()
      this.editorHeader()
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
        if (qhAppearance('editor').layout('actions') === 'top') {
          this.editorSaveBar()
        }
        if (this.advancedOpen) {
          this.advancedBody()
        } else {
          this.editorBody()
          this.editorToolbar()
        }
        if (qhAppearance('editor').layout('actions') === 'bottom') {
          this.editorSaveBar()
        }
      }
    }
    .width('100%')
    .height('95%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius({ topLeft: qhRole('editor', 'sheet').radius, topRight: qhRole('editor', 'sheet').radius })
    .clip(true)
  }

  @Builder
  choiceOverlays() {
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
            this.notifyDirty();
          }
          this.showProjectPicker = false;
        }
      })
    }
    if (this.showCategoryPicker) {
      ChoiceSheet({
        title: '选择分类',
        options: this.categoryOptions(),
        selectedIndex: this.categoryIndex(),
        dark: this.dark,
        onClose: () => {
          this.showCategoryPicker = false;
        },
        onSelect: (index: number) => {
          if (index >= 0 && index < this.categories.length) {
            this.categoryId = this.categories[index].id;
            this.notifyDirty();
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
          this.notifyDirty();
          this.showPriorityPicker = false;
        }
      })
    }
    if (this.showParentPicker) {
      ChoiceSheet({
        title: '父任务',
        options: this.parentOptions(),
        selectedIndex: this.parentIndex(),
        dark: this.dark,
        onClose: () => {
          this.showParentPicker = false;
        },
        onSelect: (index: number) => {
          this.parentId = index <= 0 ? '' : this.parentChoices()[index - 1].id;
          this.notifyDirty();
          this.showParentPicker = false;
        }
      })
    }
    if (this.showKanbanPicker) {
      ChoiceSheet({
        title: '看板状态',
        options: this.kanbanOptions(),
        selectedIndex: this.kanbanIndex(),
        dark: this.dark,
        onClose: () => {
          this.showKanbanPicker = false;
        },
        onSelect: (index: number) => {
          this.kanbanStatus = this.kanbanColumns()[index]?.id ?? '';
          this.completed = this.kanbanStatus === BOARD_COMPLETED;
          this.notifyDirty();
          this.showKanbanPicker = false;
        }
      })
    }
  }

  @Builder
  dateTimeOverlays() {
    if (this.showDeadlinePicker) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(qhColors(this.dark).scrim)
          .onClick(() => { this.showDeadlinePicker = false; })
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
            this.showDatePicker = false;
            try {
              this.endDate = endDateAfterReschedule(this.scheduleDate, this.endDate, date);
              this.scheduleDate = date;
              this.notifyDirty();
            } catch (error) {
              this.saveError = '结束日期超出可用范围，请另选开始日期。';
            }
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
            this.notifyDirty();
            this.showTimePicker = false;
          }
        })
      }
      .width('100%')
      .height('100%')
    }
    if (this.showEndDatePicker) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(qhColors(this.dark).scrim)
          .onClick(() => {
            this.showEndDatePicker = false;
          })
        QhDatePickerDialog({
          dark: this.dark,
          initialDate: this.endDate.length > 0
            ? this.endDate
            : (this.scheduleDate.length > 0 ? this.scheduleDate : todayIso()),
          onDismiss: () => {
            this.showEndDatePicker = false;
          },
          onSelect: (date: string) => {
            this.endDate = date;
            this.notifyDirty();
            this.showEndDatePicker = false;
          }
        })
      }
      .width('100%')
      .height('100%')
    }
    if (this.showEndTimePicker) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(qhColors(this.dark).scrim)
          .onClick(() => {
            this.showEndTimePicker = false;
          })
        QhTimePickerDialog({
          dark: this.dark,
          initialTime: this.endTime.length > 0 ? this.endTime : '17:00',
          onDismiss: () => {
            this.showEndTimePicker = false;
          },
          onSelect: (time: string) => {
            this.endTime = time;
            this.notifyDirty();
            this.showEndTimePicker = false;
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
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(qhColors(this.dark).scrim)
          .onClick(() => {
            this.showDiscardDialog = false;
          })
        QhDialog({
          dark: this.dark,
          title: '放弃未保存的修改？',
          body: '当前编辑内容还没有保存，关闭后会丢失。',
          confirmLabel: '放弃修改',
          cancelLabel: '继续编辑',
          onCancel: () => {
            this.showDiscardDialog = false;
          },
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
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(qhColors(this.dark).scrim)
          .onClick(() => {
            this.showDeleteDialog = false;
          })
        QhDialog({
          dark: this.dark,
          title: this.isRepeatOccurrence && !this.editWholeSeries
            ? '跳过这一次？'
            : (this.editWholeSeries ? '删除整个重复系列？' : '删除这个任务？'),
          body: this.isRepeatOccurrence && !this.editWholeSeries
            ? '只会跳过当前日期，其他日期的重复任务保持不变。'
            : '删除后会立即从任务页移除，并保留软删除标记。',
          confirmLabel: this.isRepeatOccurrence && !this.editWholeSeries ? '跳过' : '删除',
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

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          if (this.advancedOpen) {
            this.toggleAdvanced(false);
          } else {
            this.requestDismiss();
          }
        })
      this.editorPanel()
      this.choiceOverlays()
      this.dateTimeOverlays()
      if (this.showTagPicker) {
        this.tagPicker()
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
            this.notifyDirty();
            this.showRepeatSheet = false;
          }
        })
      }
      this.dialogs()
    }
    .width('100%')
    .height('100%')
    .transition(
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ y: 48 }))
        .animation({ duration: QhMotion.sheetMs, curve: Curve.FastOutSlowIn })
    )
  }
}

@ComponentV2
struct TaskEditorDatePill {
  @Param icon: string = 'calendar';
  @Param label: string = '';
  @Param selected: boolean = false;
  @Param dark: boolean = false;
  @Param stretch: boolean = false;
  @Event onTap: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      QhIcon({
        name: this.icon,
        color: this.selected
          ? qhAccentContent(qhColors(this.dark), this.dark)
          : qhColors(this.dark).mutedStrong,
        iconSize: 17
      })
      Text(this.label)
        .minFontSize(9)
        .maxFontSize(QhType.labelLargeSize)
        .lineHeight(QhType.labelLargeLine)
        .fontWeight(QhWeights.medium)
        .fontColor(this.selected
          ? qhAccentContent(qhColors(this.dark), this.dark)
          : qhColors(this.dark).mutedStrong)
        .maxLines(2)
    }
    .width(this.stretch ? '100%' : undefined)
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.selected
      ? qhColors(this.dark).primarySoft
      : qhColors(this.dark).canvas)
    .borderRadius(QhRadius.md)
    .onClick(() => {
      this.onTap();
    })
    .accessibilityText(this.label)
  }
}

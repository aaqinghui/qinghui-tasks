import {
  QhBorder,
  QhControl,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { canSaveTask, cloneTask, todayIso } from '../data/TaskLogic';
import {
  buildEditorSignature,
  editorDateLabel,
  normalizeIdList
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
  @Param taskId: string = '';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onSaved: (task: Task) => void = (task: Task) => {};
  @Event onDeleted: () => void = () => {};
  @Event onDirtyChange: (dirty: boolean) => void = (dirty: boolean) => {};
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
  @Local taskOptions: Task[] = [];
  @Local showAdvanced: boolean = false;
  @Local showDatePicker: boolean = false;
  @Local showTimePicker: boolean = false;
  @Local showEndDatePicker: boolean = false;
  @Local showEndTimePicker: boolean = false;
  @Local showReminderPicker: boolean = false;
  @Local showProjectPicker: boolean = false;
  @Local showCategoryPicker: boolean = false;
  @Local showPriorityPicker: boolean = false;
  @Local showParentPicker: boolean = false;
  @Local showKanbanPicker: boolean = false;
  @Local showRepeatSheet: boolean = false;
  @Local showDeleteDialog: boolean = false;
  @Local showDiscardDialog: boolean = false;
  @Local saveError: string = '';
  @Local baselineSignature: string = '';
  private lastDirty: boolean = false;

  aboutToAppear(): void {
    this.load();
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
      updated.endDate = this.endDate;
      updated.endTime = this.endTime;
      updated.priority = this.priority;
      updated.completed = this.completed;
      updated.parentId = this.parentId;
      updated.kanbanStatus = this.kanbanStatus;
      updated.url = this.url.trim();
      updated.checklistJson = encodeChecklistItems(this.checklistItems);
      updated.remindersJson = encodeReminderTimes(this.reminderTimes);
      updated.tagIds = this.tagIds.slice();
      let saved: Task;
      if (this.isRepeatOccurrence && !this.editWholeSeries) {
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
      this.lastDirty = false;
      this.onDirtyChange(false);
      this.onSaved(saved);
    } catch (error) {
      this.saveError = '保存失败，请重试。';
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

  private kanbanOptions(): string[] {
    return ['不设置', '进行中', '短期', '长期', '已完成', '放弃'];
  }

  private kanbanIds(): string[] {
    return ['', 'doing', 'short_term', 'long_term', 'completed', 'abandoned'];
  }

  private kanbanIndex(): number {
    const ids = this.kanbanIds();
    for (let index = 0; index < ids.length; index += 1) {
      if (ids[index] === this.kanbanStatus) {
        return index;
      }
    }
    return 0;
  }

  private kanbanLabel(): string {
    return this.kanbanOptions()[this.kanbanIndex()];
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

  @Builder
  optionLabel(label: string) {
    Text(label)
      .width('100%')
      .fontSize(QhType.labelLargeSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).mutedStrong)
  }

  @Builder
  pill(label: string, selected: boolean, onTap: () => void) {
    Row() {
      Text(label)
        .minFontSize(9)
        .maxFontSize(QhType.labelLargeSize)
        .fontWeight(QhWeights.medium)
        .fontColor(selected ? qhColors(this.dark).primary : qhColors(this.dark).mutedStrong)
        .maxLines(1)
    }
    .height(QhControl.minTouch)
    .padding({ left: 14, right: 14 })
    .justifyContent(FlexAlign.Center)
    .backgroundColor(selected ? qhColors(this.dark).primarySoft : qhColors(this.dark).surface)
    .border({ width: QhBorder.hairline, color: selected ? qhColors(this.dark).primary : qhColors(this.dark).line })
    .borderRadius(QhRadius.pill)
    .onClick(onTap)
    .accessibilityText(label)
  }

  @Builder
  toolButton(label: string, onTap: () => void) {
    Row({ space: QhSpacing.xxs }) {
      QhIcon({ name: 'folder_open', color: qhColors(this.dark).mutedStrong, iconSize: 18 })
      Text(label)
        .constraintSize({ maxWidth: 92 })
        .fontSize(QhType.labelLargeSize)
        .fontColor(qhColors(this.dark).ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .height(QhControl.minTouch)
    .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
    .onClick(onTap)
  }

  @Builder
  editorHeader() {
    Column() {
      Row({ space: 1 }) {
        QhIconButton({
          icon: 'close',
          label: '关闭编辑',
          dark: this.dark,
          onTap: () => {
            this.requestDismiss();
          }
        })
        this.toolButton(this.projectName(), () => {
          this.showProjectPicker = true;
        })
        QhTextButton({
          label: this.priority === TaskPriority.none
            ? '◆'
            : `◆ ${TaskPriority.label(this.priority)}`,
          dark: this.dark,
          onTap: () => {
            this.showPriorityPicker = true;
          }
        })
        Blank()
        QhIconButton({
          icon: 'check',
          label: '保存任务',
          dark: this.dark,
          isEnabled: canSaveTask(this.title),
          onTap: () => {
            this.save();
          }
        })
        QhIconButton({
          icon: 'more_vertical',
          label: this.showAdvanced ? '收起高级字段' : '展开高级字段',
          dark: this.dark,
          onTap: () => {
            this.showAdvanced = !this.showAdvanced;
          }
        })
      }
      .width('100%')
      .height(QhControl.topBarHeight)
      .padding({ left: 2, right: 2 })
      .alignItems(VerticalAlign.Center)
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
      .padding({ top: QhSpacing.xs })
    }
  }

  @Builder
  dateAndCompletion() {
    Row({ space: QhSpacing.xs }) {
      this.pill(this.dateLabel(), this.scheduleDate.length > 0, () => {
        this.showDatePicker = true;
      })
      this.pill(this.scheduleTime.length > 0 ? this.scheduleTime : '设时间',
        this.scheduleTime.length > 0, () => {
          if (this.scheduleDate.length === 0) {
            this.scheduleDate = todayIso();
            this.notifyDirty();
          }
          this.showTimePicker = true;
        })
      Blank()
      Text('完成')
        .fontSize(QhType.bodyMediumSize)
        .fontColor(qhColors(this.dark).mutedStrong)
      QhTaskCheckbox({
        checked: this.completed,
        dark: this.dark,
        onCheckedChange: (checked: boolean) => {
          this.completed = checked;
          this.notifyDirty();
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: QhControl.minTouch })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  reminderSection() {
    this.optionLabel('提醒')
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.reminderTimes, (time: string) => {
        Row({ space: 2 }) {
          QhChip({
            label: time,
            selected: true,
            dark: this.dark,
            onTap: () => {}
          })
          QhIconButton({
            icon: 'close',
            label: `删除 ${time} 提醒`,
            dark: this.dark,
            onTap: () => {
              this.reminderTimes = decodeReminderTimes(
                withoutReminderTime(encodeReminderTimes(this.reminderTimes), time)
              );
              this.notifyDirty();
            }
          })
            .width(48)
            .height(48)
        }
      }, (time: string) => time)
      QhChip({
        label: '+ 提醒',
        selected: false,
        dark: this.dark,
        onTap: () => {
          this.showReminderPicker = true;
        }
      })
    }
    .width('100%')
  }

  @Builder
  checkboxRow() {
    Column({ space: QhSpacing.xs }) {
      ForEach(this.checklistItems, (item: ChecklistItem) => {
        Row({ space: QhSpacing.xs }) {
          QhTaskCheckbox({
            checked: item.completed,
            dark: this.dark,
            onCheckedChange: (checked: boolean) => {
              this.toggleChecklist(item.id, checked);
            }
          })
          Column() {
            QhTextField({
              value: item.title,
              placeholder: '检查项',
              dark: this.dark,
              onValueChange: (value: string) => {
                this.updateChecklistTitle(item.id, value);
              }
            })
          }
          .layoutWeight(1)
          QhIconButton({
            icon: 'close',
            label: '删除检查项',
            dark: this.dark,
            onTap: () => {
              this.removeChecklist(item.id);
            }
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }, (item: ChecklistItem) => item.id)
      Row() {
        QhTextButton({
          label: '+ 检查项',
          dark: this.dark,
          onTap: () => {
            this.addChecklistItem();
          }
        })
        Blank()
      }
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  tagSection() {
    this.optionLabel('标签')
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

  @Builder
  advancedFields() {
    Column({ space: QhSpacing.sm }) {
      Row() {
        Text('高级字段')
          .layoutWeight(1)
          .fontSize(QhType.titleMediumSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        QhTextButton({
          label: this.showAdvanced ? '收起' : '展开',
          dark: this.dark,
          onTap: () => {
            this.showAdvanced = !this.showAdvanced;
          }
        })
      }
      .width('100%')
      if (this.showAdvanced) {
        this.optionLabel('结束时间')
        Row({ space: QhSpacing.xs }) {
          this.pill(this.endDate.length > 0 ? this.endDate : '结束日期',
            this.endDate.length > 0, () => {
              this.showEndDatePicker = true;
            })
          this.pill(this.endTime.length > 0 ? this.endTime : '结束时间',
            this.endTime.length > 0, () => {
              this.showEndTimePicker = true;
            })
          if (this.endDate.length > 0 || this.endTime.length > 0) {
            QhTextButton({
              label: '清除',
              tone: 'danger',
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
        Row({ space: QhSpacing.xs }) {
          QhTextButton({
            label: `父任务：${this.parentLabel()}`,
            dark: this.dark,
            onTap: () => {
              this.showParentPicker = true;
            }
          })
          Blank()
        }
        .width('100%')
        Row({ space: QhSpacing.xs }) {
          QhTextButton({
            label: `看板：${this.kanbanLabel()}`,
            dark: this.dark,
            onTap: () => {
              this.showKanbanPicker = true;
            }
          })
          Blank()
        }
        .width('100%')
        this.optionLabel('链接')
        QhTextField({
          value: this.url,
          placeholder: 'https://',
          dark: this.dark,
          onValueChange: (value: string) => {
            this.url = value;
            this.notifyDirty();
          }
        })
        this.optionLabel('重复')
        Row() {
          QhTextButton({
            label: this.isRepeatOccurrence && !this.editWholeSeries
              ? `${repeatRuleLabel(this.repeatJson)} · 系列规则`
              : repeatRuleLabel(this.repeatJson),
            dark: this.dark,
            isEnabled: !this.isRepeatOccurrence || this.editWholeSeries,
            onTap: () => {
              this.showRepeatSheet = true;
            }
          })
          Blank()
        }
        .width('100%')
      }
    }
    .width('100%')
  }

  @Builder
  editorBody() {
    Scroll() {
      Column({ space: QhSpacing.md }) {
        this.scopeBanner()
        this.dateAndCompletion()
        Row({ space: QhSpacing.xs }) {
          QhTextButton({
            label: `分类：${this.categoryName()}`,
            dark: this.dark,
            onTap: () => {
              this.showCategoryPicker = true;
            }
          })
          Blank()
        }
        .width('100%')
        QhTextField({
          value: this.title,
          placeholder: '任务标题',
          dark: this.dark,
          onValueChange: (value: string) => {
            this.title = value;
            this.notifyDirty();
          }
        })
        QhTextField({
          value: this.note,
          placeholder: '补充描述',
          dark: this.dark,
          multiline: true,
          onValueChange: (value: string) => {
            this.note = value;
            this.notifyDirty();
          }
        })
        this.optionLabel('检查项')
        this.checkboxRow()
        this.reminderSection()
        this.tagSection()
        this.advancedFields()
        if (this.saveError.length > 0) {
          Text(this.saveError)
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).highRed)
        }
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
        Row().height(QhSpacing.xl)
      }
      .width('100%')
      .padding({
        left: QhSpacing.md,
        right: QhSpacing.md,
        top: QhSpacing.sm,
        bottom: QhSpacing.md
      })
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  bottomBar() {
    Row({ space: QhSpacing.xs }) {
      QhTextButton({
        label: '取消',
        dark: this.dark,
        onTap: () => {
          this.requestDismiss();
        }
      })
      Blank()
      QhButton({
        label: '保存任务',
        tone: 'primary',
        dark: this.dark,
        isEnabled: canSaveTask(this.title),
        onTap: () => {
          this.save();
        }
      })
    }
    .width('100%')
    .height(64)
    .padding({ left: QhSpacing.md, right: QhSpacing.md })
    .border({ width: { top: QhBorder.hairline }, color: qhColors(this.dark).line })
  }

  @Builder
  dragHandle() {
    Row() {
      Row()
        .width(38)
        .height(4)
        .borderRadius(2)
        .backgroundColor(qhColors(this.dark).line)
    }
    .width('100%')
    .height(20)
    .justifyContent(FlexAlign.Center)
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
        this.editorBody()
        this.bottomBar()
      }
    }
    .width('100%')
    .height('95%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius({ topLeft: 28, topRight: 28 })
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
          this.kanbanStatus = this.kanbanIds()[index];
          this.notifyDirty();
          this.showKanbanPicker = false;
        }
      })
    }
  }

  @Builder
  dateTimeOverlays() {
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
            this.notifyDirty();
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
          this.requestDismiss();
        })
      this.editorPanel()
      this.choiceOverlays()
      this.dateTimeOverlays()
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
  }
}

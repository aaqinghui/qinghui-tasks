import { QhTopBar } from '../components/QhNavigation';
import { QhButton, QhIconButton, QhTextButton, QhTextField } from '../components/QhPrimitives';
import { QhDatePickerDialog } from '../components/QhPickers';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { dayPlanReference, eligiblePlanProjects, resolvePlannedTask } from '../data/DayPlanLogic';
import { DayPlanItem, dayPlanKey, ORGANIZER_ITEM_LIMIT } from '../data/OrganizerModels';
import { addDaysIso, repeatOccurrence, repeatOccurrences, supportsRepeatExpansion } from '../data/RepeatProjection';
import { Task, TaskProject } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { todayIso } from '../data/TaskLogic';

@ComponentV2
export struct DayPlanPage {
  @Param dark: boolean = false;
  @Param date: string = '';
  @Param tasks: Task[] = [];
  @Param projects: TaskProject[] = [];
  @Event onClose: () => void = () => {};
  @Event onSaved: () => void = () => {};

  @Local selected: DayPlanItem[] = [];
  @Local candidates: Task[] = [];
  @Local query: string = '';
  @Local occurrenceDay: string = '';
  @Local datePickerOpen: boolean = false;
  @Local loading: boolean = true;
  @Local saving: boolean = false;
  @Local error: string = '';
  @Local candidateLimit: number = 40;
  private initial: DayPlanItem[] = [];
  private generation: number = -1;
  private taskMap: Map<string, Task> = new Map<string, Task>();
  private eligible: Set<string> = new Set<string>();

  aboutToAppear(): void {
    this.occurrenceDay = this.date;
    this.buildCandidates();
    this.load();
  }

  @Monitor('tasks', 'projects')
  reloadCandidates(): void {
    this.buildCandidates();
  }

  private async load(): Promise<void> {
    const repository = TaskRepository.shared();
    this.loading = true;
    this.error = '';
    this.generation = repository.accountGeneration;
    try {
      this.initial = await repository.dayPlan(this.date);
      this.selected = this.initial.slice();
    } catch (error) {
      this.generation = -1;
      this.error = '无法读取当日计划，请重新打开。';
    } finally {
      this.loading = false;
    }
  }

  private buildCandidates(): void {
    const query = this.query.trim().toLowerCase();
    this.taskMap = new Map<string, Task>();
    this.eligible = eligiblePlanProjects(this.projects);
    const names = new Map<string, string>();
    this.projects.forEach((project: TaskProject) => { names.set(project.id, project.name); });
    const filtered: Task[] = [];
    for (const task of this.tasks) {
      this.taskMap.set(task.id, task);
      if (task.deleted || (query.length > 0 &&
        !`${task.title} ${task.note} ${names.get(task.projectId) ?? ''}`.toLowerCase().includes(query))) {
        continue;
      }
      const occurrence = supportsRepeatExpansion(task)
        ? (repeatOccurrence(task, this.occurrenceDay) ??
          repeatOccurrences(task, this.occurrenceDay, addDaysIso(this.occurrenceDay, 90), 1)[0])
        : task;
      if (occurrence !== undefined && !occurrence.completed && this.eligible.has(occurrence.projectId)) {
        filtered.push(occurrence);
      }
    }
    this.candidates = filtered;
  }

  private plannedName(item: DayPlanItem): string {
    return resolvePlannedTask(item, this.taskMap, this.eligible)?.title ?? '任务已删除、归档或实例已取消';
  }

  private contains(task: Task): boolean {
    const key = dayPlanKey(dayPlanReference(task));
    return this.selected.some((item: DayPlanItem) => dayPlanKey(item) === key);
  }

  private add(task: Task): void {
    if (this.contains(task)) {
      return;
    }
    if (this.selected.length >= ORGANIZER_ITEM_LIMIT) {
      this.error = '每天最多安排 500 项。';
      return;
    }
    this.selected = this.selected.concat([dayPlanReference(task)]);
    this.error = '';
  }

  private move(index: number, direction: number): void {
    const target = index + direction;
    if (target < 0 || target >= this.selected.length) {
      return;
    }
    const next = this.selected.slice();
    const item = next[index];
    next[index] = next[target];
    next[target] = item;
    this.selected = next;
  }

  private async save(): Promise<void> {
    this.saving = true;
    this.error = '';
    try {
      if (this.date !== todayIso()) {
        this.error = '日期已变更。请返回今天页，打开新一天的计划。';
        return;
      }
      await TaskRepository.shared().saveDayPlan(this.date, this.selected, this.initial, this.generation);
      this.onSaved();
    } catch (error) {
      this.error = '计划无法保存，可能已有同步改动。重新读取后可以继续安排。';
    } finally {
      this.saving = false;
    }
  }

  @Builder
  plannedRow(item: DayPlanItem, index: number) {
    Row() {
      Column({ space: QhSpacing.xxs }) {
        Text(this.plannedName(item))
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).ink)
        if (item.occurrenceDate !== undefined) {
          Text(`实例 ${item.occurrenceDate}`)
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).mutedStrong)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      QhIconButton({
        icon: 'arrow_up', label: `上移 ${this.plannedName(item)}`, dark: this.dark,
        isEnabled: index > 0, onTap: () => { this.move(index, -1); }
      })
      QhIconButton({
        icon: 'arrow_down', label: `下移 ${this.plannedName(item)}`, dark: this.dark,
        isEnabled: index + 1 < this.selected.length, onTap: () => { this.move(index, 1); }
      })
      QhIconButton({
        icon: 'remove', label: `移出 ${this.plannedName(item)}`, dark: this.dark,
        onTap: () => {
          this.selected = this.selected.filter((value: DayPlanItem) => dayPlanKey(value) !== dayPlanKey(item));
        }
      })
    }
    .width('100%')
    .padding({ left: QhSpacing.sm })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.md)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        QhTopBar({
          title: '安排今天', subtitle: this.date, dark: this.dark, showBack: true,
          showSearch: false, showMore: false, onBack: this.onClose
        })
        Scroll() {
          Column({ space: QhSpacing.sm }) {
            if (this.loading) {
              Text('正在读取计划…').fontColor(qhColors(this.dark).mutedStrong)
            } else {
              Text(`已选 ${this.selected.length} 项`)
                .fontSize(QhType.titleMediumSize)
                .fontWeight(QhWeights.semibold)
                .fontColor(qhColors(this.dark).ink)
              if (this.selected.length === 0) {
                Text('从下方挑选想在今天处理的任务。')
                  .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
              }
              ForEach(this.selected, (item: DayPlanItem, index: number) => {
                this.plannedRow(item, index)
              }, (item: DayPlanItem, index: number) => `${dayPlanKey(item)}-${index}`)
              QhTextField({
                value: this.query, placeholder: '搜索任务或清单', dark: this.dark,
                onValueChange: (query: string) => {
                  this.query = query;
                  this.candidateLimit = 40;
                  this.buildCandidates();
                }
              })
              QhTextButton({
                label: `选择重复实例日期 · ${this.occurrenceDay}`, dark: this.dark,
                onTap: () => { this.datePickerOpen = true; }
              })
              if (this.candidates.length === 0) {
                Text('这个范围内没有可以添加的待办。')
                  .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
              }
              ForEach(this.candidates.slice(0, this.candidateLimit), (task: Task) => {
                Row() {
                  Column({ space: QhSpacing.xxs }) {
                    Text(task.title).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink)
                    Text((this.projects.find((project: TaskProject) => project.id === task.projectId)?.name ??
                      task.projectId) + (task.repeatInstanceDate.length > 0 ? ` · 实例 ${task.repeatInstanceDate}` : ''))
                      .fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  QhTextButton({
                    label: this.contains(task) ? '已添加' : '添加', dark: this.dark,
                    isEnabled: !this.contains(task), onTap: () => { this.add(task); }
                  })
                }
                .width('100%')
                .padding({ left: QhSpacing.sm })
                .backgroundColor(qhColors(this.dark).surface)
                .borderRadius(QhRadius.md)
              }, (task: Task) => task.id)
              if (this.candidates.length > this.candidateLimit) {
                QhTextButton({
                  label: '显示更多任务', dark: this.dark,
                  onTap: () => { this.candidateLimit += 40; }
                })
              }
            }
          }
          .width('100%')
          .padding(QhSpacing.md)
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .width('100%')
        Column({ space: QhSpacing.xs }) {
          if (this.error.length > 0) {
            Text(this.error)
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).highRed)
            QhTextButton({ label: '重新读取', dark: this.dark, onTap: () => { this.load(); } })
          }
          QhButton({
            label: '保存今日计划', dark: this.dark, stretch: true,
            isEnabled: !this.loading && this.generation >= 0 && !this.saving, loading: this.saving,
            onTap: () => { this.save(); }
          })
        }
        .width('100%')
        .padding(QhSpacing.md)
        .backgroundColor(qhColors(this.dark).surface)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
      if (this.datePickerOpen) {
        Column().width('100%').height('100%').backgroundColor(qhColors(this.dark).scrim)
          .onClick(() => { this.datePickerOpen = false; })
        QhDatePickerDialog({
          dark: this.dark, title: '选择重复实例日期', initialDate: this.occurrenceDay, allowClear: false,
          onDismiss: () => { this.datePickerOpen = false; },
          onSelect: (date: string) => {
            this.occurrenceDay = date;
            this.datePickerOpen = false;
            this.buildCandidates();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

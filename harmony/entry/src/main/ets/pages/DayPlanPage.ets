import { formatLongDate } from '../data/TaskLogic';
import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { ChildNavigation } from '../components/QhChildNavigation';
import { QhTopBar } from '../components/QhNavigation';
import { QhButton, QhIconButton, QhTextButton, QhTextField } from '../components/QhPrimitives';
import { QhDatePickerDialog } from '../components/QhPickers';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { dayPlanReference, eligiblePlanProjects, resolvePlannedTask } from '../data/DayPlanLogic';
import { DayPlanItem, dayPlanKey, ORGANIZER_ITEM_LIMIT } from '../data/OrganizerModels';
import { repeatOccurrence, supportsRepeatExpansion } from '../data/RepeatProjection';
import { Task, TaskProject } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { todayIso } from '../data/TaskLogic';

interface DayPlanCandidate {
  task: Task;
  detail: string;
  searchText: string;
}

@ComponentV2
export struct DayPlanPage {
  @Consumer('qhChildNavigation') navigation: ChildNavigation = new ChildNavigation();
  private readonly blockSaveBack: () => void = () => {};
  @Provider('qhAppearancePage') appearancePage: string = 'plan';
  @Param dark: boolean = false;
  @Param date: string = '';
  @Param tasks: Task[] = [];
  @Param projects: TaskProject[] = [];
  @Event onClose: () => void = () => {};
  @Event onSaved: () => void = () => {};

  @Local selected: DayPlanItem[] = [];
  @Local candidates: DayPlanCandidate[] = [];
  @Local query: string = '';
  @Local choosingSeries: Task | undefined = undefined;
  @Local loading: boolean = true;
  @Local saving: boolean = false;
  @Local error: string = '';
  @Local taskMap: Map<string, Task> = new Map<string, Task>();
  @Local eligible: Set<string> = new Set<string>();
  private initial: DayPlanItem[] = [];
  private generation: number = -1;

  @Computed
  get matchingCandidates(): DayPlanCandidate[] {
    const query = this.query.trim().toLowerCase();
    return query.length === 0 ? this.candidates :
      this.candidates.filter((candidate: DayPlanCandidate) => candidate.searchText.includes(query));
  }

  @Computed
  get selectedKeys(): Set<string> {
    return new Set<string>(this.selected.map((item: DayPlanItem) => dayPlanKey(item)));
  }

  aboutToAppear(): void {
    this.load();
  }

  aboutToDisappear(): void {
    this.navigation.removeLayer(this.blockSaveBack);
  }

  private back(): void {
    if (this.saving) { return; }
    if (this.choosingSeries !== undefined) { this.choosingSeries = undefined; }
    else { this.onClose(); }
  }

  @Monitor('tasks', 'projects')
  reloadCandidates(): void {
    if (!this.loading) {
      this.buildCandidates();
    }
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
      this.buildCandidates();
      this.loading = false;
    }
  }

  private buildCandidates(): void {
    const taskMap = new Map<string, Task>();
    const eligible = eligiblePlanProjects(this.projects);
    const names = new Map<string, string>();
    this.projects.forEach((project: TaskProject) => { names.set(project.id, project.name); });
    const candidates: DayPlanCandidate[] = [];
    for (const task of this.tasks) {
      taskMap.set(task.id, task);
      if (task.deleted) {
        continue;
      }
      if (!task.completed && task.kanbanStatus !== 'abandoned' && eligible.has(task.projectId)) {
        const project = names.get(task.projectId) ?? task.projectId;
        candidates.push({
          task: task, detail: project, searchText: `${task.title} ${task.note} ${project}`.toLowerCase()
        });
      }
    }
    this.taskMap = taskMap;
    this.eligible = eligible;
    this.candidates = candidates.sort((a: DayPlanCandidate, b: DayPlanCandidate) =>
      (names.get(a.task.projectId) ?? '').localeCompare(names.get(b.task.projectId) ?? '') || a.task.projectId.localeCompare(b.task.projectId));
  }

  private plannedName(item: DayPlanItem): string {
    return resolvePlannedTask(item, this.taskMap, this.eligible)?.title ?? '任务已删除、归档或实例已取消';
  }

  private contains(task: Task): boolean {
    return this.selectedKeys.has(dayPlanKey(dayPlanReference(task)));
  }

  private choose(task: Task): void {
    if (this.saving) { return; }
    if (supportsRepeatExpansion(task)) { this.choosingSeries = task; }
    else { this.add(task); }
  }

  private chooseDate(date: string): void {
    const series = this.choosingSeries;
    this.choosingSeries = undefined;
    if (!series) { return; }
    const occurrence = repeatOccurrence(series, date);
    if (!occurrence || occurrence.completed || occurrence.kanbanStatus === 'abandoned' || !this.eligible.has(occurrence.projectId)) {
      this.error = '这一天没有可加入的重复实例';
    } else { this.add(occurrence); }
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
    if (this.saving || this.loading || this.generation < 0) { return; }
    this.saving = true;
    this.navigation.addLayer(this.blockSaveBack);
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
      this.navigation.removeLayer(this.blockSaveBack);
      this.saving = false;
    }
  }

  @Builder
  plannedRow(item: DayPlanItem, index: number, name: string) {
    Row() {
      Column({ space: QhSpacing.xxs }) {
        Text(name)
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
        icon: 'arrow_up', label: `上移 ${name}`, dark: this.dark,
        isEnabled: !this.saving && index > 0, onTap: () => { this.move(index, -1); }
      })
      QhIconButton({
        icon: 'arrow_down', label: `下移 ${name}`, dark: this.dark,
        isEnabled: !this.saving && index + 1 < this.selected.length, onTap: () => { this.move(index, 1); }
      })
      QhIconButton({
        icon: 'remove', label: `移出 ${name}`, dark: this.dark, isEnabled: !this.saving,
        onTap: () => {
          this.selected = this.selected.filter((value: DayPlanItem) => dayPlanKey(value) !== dayPlanKey(item));
        }
      })
    }
    .width('100%')
    .padding({ left: QhSpacing.sm })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('plan', 'card').radius)
  }

  @Builder
  candidateRow(candidate: DayPlanCandidate) {
    Row() {
      Column({ space: QhSpacing.xxs }) {
        Text(candidate.task.title).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink)
        Text(candidate.detail).fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      QhTextButton({
        label: supportsRepeatExpansion(candidate.task) ? '选择重复日期' : (this.contains(candidate.task) ? '已添加' : '添加'), dark: this.dark,
        isEnabled: !this.saving && !this.contains(candidate.task), onTap: () => { this.choose(candidate.task); }
      })
    }
    .width('100%')
    .onClick(() => { if (!this.contains(candidate.task)) { this.choose(candidate.task); } })
    .padding({ left: QhSpacing.sm })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('plan', 'card').radius)
  }

  @Builder
  plannedSection() {
    ListItem() {
      Column({ space: QhSpacing.xs }) {
        Text(`已选 ${this.selected.length} 项`)
          .fontSize(QhType.titleMediumSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        if (this.selected.length === 0) {
          Text('挑选想在今天处理的任务。')
            .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
        }
      }
      .width('100%').alignItems(HorizontalAlign.Start)
    }
    Repeat(this.selected)
      .each((entry: RepeatItem<DayPlanItem>) => {
        ListItem() {
          this.plannedRow(entry.item, entry.index, this.plannedName(entry.item))
        }
      })
      .key((item: DayPlanItem) => dayPlanKey(item))
      .virtualScroll()
  }

  @Builder
  candidatesSection() {
    ListItem() {
      Column({ space: QhSpacing.sm }) {
        QhTextField({
          value: this.query, placeholder: '搜索任务或清单', dark: this.dark,
          onValueChange: (query: string) => { this.query = query; }
        })
        if (this.matchingCandidates.length === 0) {
          Text('这个范围内没有可以添加的待办。')
            .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
        }
      }
      .width('100%').alignItems(HorizontalAlign.Start)
    }
    Repeat(this.matchingCandidates)
      .each((entry: RepeatItem<DayPlanCandidate>) => {
        ListItem() {
          Column({ space: QhSpacing.xs }) {
            if (entry.index === 0 || this.matchingCandidates[entry.index - 1].task.projectId !== entry.item.task.projectId) {
              Text(this.projects.find((p: TaskProject) => p.id === entry.item.task.projectId)?.name ?? '收集箱')
                .fontSize(QhType.labelLargeSize).fontColor(qhColors(this.dark).mutedStrong)
            }
            this.candidateRow(entry.item)
          }.width('100%').alignItems(HorizontalAlign.Start)
        }
      })
      .key((candidate: DayPlanCandidate) => candidate.task.id)
      .virtualScroll()
  }

  @Builder
  planActions() {
    Column({ space: QhSpacing.xs }) {
      if (this.error.length > 0) {
        Text(this.error)
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).highRed)
        QhTextButton({ label: '重新读取', dark: this.dark, isEnabled: !this.saving, onTap: () => { this.load(); } })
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

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        QhTopBar({
          title: '安排今天', subtitle: formatLongDate(this.date), dark: this.dark, showBack: true,
          showSearch: false, showMore: false, onBack: () => { this.back(); }
        })
        if (qhAppearance('plan').layout('actions') === 'top') { this.planActions() }
        List({ space: qhRole('plan', 'card').gap }) {
          if (this.loading) {
            ListItem() {
              Text('正在读取计划…').fontColor(qhColors(this.dark).mutedStrong)
            }
          } else {
            ForEach(qhOrder('plan'), (slot: string) => {
              if (slot === 'planned') {
                if (this.selected.length > 0) { this.plannedSection() }
              } else { this.candidatesSection() }
            }, (slot: string) => slot)
          }
        }
        .layoutWeight(1)
        .width('100%')
        .padding(QhSpacing.md)
        .cachedCount(2)
        if (qhAppearance('plan').layout('actions') === 'bottom') { this.planActions() }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
      if (this.choosingSeries !== undefined) {
        QhDatePickerDialog({
          dark: this.dark, title: '选择重复实例的原日期', initialDate: this.date, allowClear: false,
          onDismiss: () => { this.choosingSeries = undefined; },
          onSelect: (date: string) => { this.chooseDate(date); }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

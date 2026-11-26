import { appearanceInlineField } from '../theme/AppearanceLayouts';
import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  CurrentTaskSearchScope, GlobalSearchResults, searchAllLists, searchExternalCalendarEvents
} from '../data/GlobalSearchLogic';
import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import { DayPlanItem } from '../data/OrganizerModels';
import { QhSpacing, QhType, QhWeights, qhColors, qhSecondaryContent } from '../theme/QinghuiTheme';
import {
  Task,
  TaskCategory,
  TaskProject,
  TaskTag
} from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { QhTopBar } from '../components/QhNavigation';
import { QhSearchResultCard } from '../components/QhBusiness';
import { QhTaskRow } from '../components/QhTaskRow';
import { QhExternalEventDetailSheet, QhExternalEventRow } from '../components/QhExternalCalendar';
import { QhChip, QhTextButton, QhTextField } from '../components/QhPrimitives';
import {
  subscribeTaskChanged,
  TaskChangeEvent,
  TaskChangeListener,
  unsubscribeTaskChanged
} from '../data/TaskChangeBus';
import { withRepeatInstanceCompleted } from '../data/RepeatProjection';

@ComponentV2
export struct TaskSearchPage {
  @Provider('qhAppearancePage') appearancePage: string = 'search';
  @Local searchWidth: number = 390;
  private readonly taskChangeListener: TaskChangeListener =
    (event: TaskChangeEvent): void => {
      if (event.reason === 'account-data-cleared') {
        this.query = '';
        this.global = true;
        this.tasks = [];
        this.projects = [];
        this.tags = [];
        this.categories = [];
        this.scopedTasks = undefined;
        this.results = [];
        this.groupResults = new GlobalSearchResults();
      }
      this.load();
    };
  @Param dark: boolean = false;
  @Param today: string = '';
  @Param currentScope: CurrentTaskSearchScope | undefined = undefined;
  @Param externalEvents: ExternalCalendarEvent[] = [];
  @Param externalDetail: ExternalCalendarEvent | undefined = undefined;
  @Param initialGlobal: boolean = true;
  @Param initialOffset: number = 0;
  @Param largeFont: boolean = false;
  @Param initialQuery: string = '';
  @Event onClose: () => void = () => {};
  @Event onOpenTask: (taskId: string, offset: number) => void = (taskId: string, offset: number) => {};
  @Event onOpenList: (projectId: string, tagId: string, offset: number) => void =
    (projectId: string, tagId: string, offset: number) => {};
  @Event onExternalDetailChange: (event: ExternalCalendarEvent | undefined) => void =
    (event: ExternalCalendarEvent | undefined) => {};
  @Event onScopeChange: (global: boolean) => void = (global: boolean) => {};
  @Event onQueryChange: (query: string) => void = (query: string) => {};
  @Local query: string = '';
  @Local global: boolean = true;
  @Local groupResults: GlobalSearchResults = new GlobalSearchResults();
  @Local tasks: Task[] = [];
  @Local projects: TaskProject[] = [];
  @Local limit: number = 80;
  private dayPlan: DayPlanItem[] = [];
  private scopedTasks: Task[] | undefined = undefined;
  private loadId: number = 0;
  private scroller: Scroller = new Scroller();
  private scrollTimer: number = -1;
  private restored: boolean = false;
  @Local categories: TaskCategory[] = [];
  @Local tags: TaskTag[] = [];
  @Local results: Task[] = [];
  @Local loading: boolean = true;
  @Local loadError: string = '';

  aboutToAppear(): void {
    this.query = this.initialQuery;
    this.global = this.initialGlobal;
    subscribeTaskChanged(this.taskChangeListener);
    this.load();
  }

  aboutToDisappear(): void {
    this.loadId += 1;
    if (this.scrollTimer >= 0) {
      clearTimeout(this.scrollTimer);
    }
    unsubscribeTaskChanged(this.taskChangeListener);
  }

  private async load(): Promise<void> {
    const loadId = ++this.loadId;
    const repository = TaskRepository.shared();
    const generation = repository.accountGeneration;
    this.loading = true;
    this.loadError = '';
    try {
      const tasks = await repository.getAllTasks();
      const projects = await repository.getProjects();
      const dayPlan = await repository.dayPlan(this.today);
      const categories = await repository.getCategories();
      const tags = await repository.getTags();
      if (loadId !== this.loadId || generation !== repository.accountGeneration) {
        return;
      }
      this.tasks = tasks;
      this.projects = projects;
      this.dayPlan = dayPlan;
      this.categories = categories;
      this.tags = tags;
      this.scopedTasks = undefined;
      this.refreshResults();
    } catch (error) {
      if (loadId === this.loadId && generation === repository.accountGeneration) {
        this.results = [];
        this.groupResults = new GlobalSearchResults();
        this.loadError = '搜索范围暂时无法读取，请重试。';
      }
    } finally {
      if (loadId === this.loadId && generation === repository.accountGeneration) {
        this.loading = false;
        if (!this.restored && this.initialOffset > 0) {
          this.limit = Math.max(this.limit, Math.ceil(this.initialOffset / 36) + 80);
          this.scrollTimer = setTimeout(() => {
            this.scroller.scrollTo({ xOffset: 0, yOffset: this.initialOffset });
          }, 40);
        }
        this.restored = true;
      }
    }
  }

  private setGlobal(global: boolean): void {
    if (this.global !== global) {
      this.global = global;
      this.onScopeChange(global);
      this.limit = 80;
      this.refreshResults();
      this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
    }
  }

  private refreshResults(): void {
    if (this.global) {
      this.groupResults = searchAllLists(this.tasks, this.projects, this.tags, this.query);
      this.results = this.groupResults.tasks;
      return;
    }
    const scope = this.currentScope;
    if (scope === undefined) {
      this.results = [];
      return;
    }
    if (this.scopedTasks === undefined) {
      this.scopedTasks = scope.project(this.tasks, this.projects, this.dayPlan);
    }
    this.results = scope.match(this.scopedTasks, this.query);
  }

  private async toggleTask(task: Task): Promise<void> {
    try {
      if (task.repeatInstanceDate.length > 0 && task.repeatSeriesId.length > 0) {
        const series = await TaskRepository.shared().getTask(task.repeatSeriesId);
        if (series === undefined) {
          throw new Error('Repeat series is unavailable');
        }
        const next = withRepeatInstanceCompleted(
          series,
          task.repeatInstanceDate,
          !task.completed
        );
        await TaskRepository.shared().saveTask(next, false);
      } else {
        await TaskRepository.shared().setTaskCompleted(task.id, !task.completed);
      }
      await this.load();
    } catch (error) {
      this.loadError = '任务状态更新失败，请重试。';
    }
  }

  private resultCount(): number {
    return this.global ? this.groupResults.count() : this.results.length + this.externalResults.length;
  }

  @Computed
  get externalResults(): ExternalCalendarEvent[] {
    const window = this.currentScope?.calendarWindow;
    return this.global || window === undefined ? [] :
      searchExternalCalendarEvents(this.externalEvents, window, this.query);
  }

  private projectName(id: string): string {
    return this.projects.find((project: TaskProject) => project.id === id)?.name ?? '清单';
  }

  private resultBody(): string {
    if (this.global) {
      return this.query.trim().length > 0 ? '全部清单中没有匹配的任务、清单或标签。' : '输入任务、清单或标签名称。';
    }
    if (this.query.trim().length > 0) {
      return this.currentScope?.calendarWindow === undefined
        ? '没有找到标题或描述匹配的任务' : '没有找到匹配的任务或外部日程';
    }
    return '当前视图和筛选条件下没有任务';
  }

  @Builder
  resultHeading(label: string) {
    Text(label)
      .width('100%')
      .padding({ top: QhSpacing.xs })
      .fontSize(QhType.titleMediumSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).ink)
  }

  @Builder
  projectResults() {
    if (this.groupResults.projects.length > 0) {
      this.resultHeading('清单')
      ForEach(this.groupResults.projects.slice(0, this.limit), (project: TaskProject) => {
        QhSearchResultCard({
          title: project.name,
          subtitle: project.archived ? '已归档' : '',
          dark: this.dark,
          largeFont: this.largeFont,
          onOpen: () => { this.onOpenList(project.id, '', this.scroller.offset()?.yOffset ?? 0); }
        })
      }, (project: TaskProject) => project.id)
    }
  }

  @Builder
  globalResults() {
    Column({ space: qhRole('search', 'row').gap }) {
      ForEach(qhOrder('search'), (slot: string, index: number) => {
        if (slot === 'group1') {
          if (this.results.length > 0) {
            this.resultHeading('任务')
            ForEach(this.results.slice(0, this.limit), (task: Task) => {
              QhSearchResultCard({
                title: task.title,
                subtitle: this.projectName(task.projectId),
                completed: task.completed,
                dark: this.dark,
                largeFont: this.largeFont,
                onOpen: () => { this.onOpenTask(task.id, this.scroller.offset()?.yOffset ?? 0); }
              })
            }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}`)
          }
        } else {
          if (this.groupResults.tags.length > 0) {
            this.resultHeading('标签')
            ForEach(this.groupResults.tags.slice(0, this.limit), (tag: TaskTag) => {
              QhSearchResultCard({
                title: `#${tag.name}`,
                subtitle: this.projectName(tag.projectId),
                dark: this.dark,
                largeFont: this.largeFont,
                onOpen: () => { this.onOpenList(tag.projectId, tag.id, this.scroller.offset()?.yOffset ?? 0); }
              })
            }, (tag: TaskTag) => tag.id)
          }
        }
        if (index === 0) { this.projectResults() }
      }, (slot: string, index: number) => `${index}:${slot}`)

    }
    .width('100%')
  }

  @Builder
  scopedResults() {
    if (this.externalResults.length > 0 && this.results.length > 0) {
      this.resultHeading('任务')
    }
    ForEach(this.results.slice(0, this.limit), (task: Task, index: number) => {
      QhTaskRow({
        task: task,
        categories: this.categories,
        tags: this.tags,
        today: this.today,
        dark: this.dark,
        largeFont: this.largeFont,
        showDivider: index < this.results.length - 1,
        onToggle: () => { this.toggleTask(task); },
        onTap: () => { this.onOpenTask(task.id, this.scroller.offset()?.yOffset ?? 0); }
      })
    }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}`)
    if (this.externalResults.length > 0) {
      this.resultHeading('外部日程')
      ForEach(this.externalResults.slice(0, this.limit), (event: ExternalCalendarEvent, index: number) => {
        QhExternalEventRow({
          event: event,
          dark: this.dark,
          showDivider: index < this.externalResults.length - 1,
          onTap: () => { this.onExternalDetailChange(event); }
        })
      }, (event: ExternalCalendarEvent) => `${event.subscriptionId}-${event.calendarId}-${event.id}`)
    }
  }

  private inlineScope(): boolean {
    return appearanceInlineField(qhAppearance('search').layout('search'), this.searchWidth, this.largeFont);
  }

  @Builder
  searchField() {
    QhTextField({
      value: this.query,
      placeholder: this.global ? '搜索任务、清单或标签' :
        (this.currentScope?.calendarWindow === undefined ? '搜索标题或描述' : '搜索任务或外部日程'),
      dark: this.dark,
      onValueChange: (value: string) => {
        this.query = value;
        this.limit = 80;
        this.onQueryChange(value);
        this.refreshResults();
      }
    })
  }

  @Builder
  scopePicker(inline: boolean) {
    Row({ space: QhSpacing.xs }) {
      QhChip({
        label: '当前范围', selected: !this.global, dark: this.dark, outlined: true,
        onTap: () => { this.setGlobal(false); }
      }).layoutWeight(1)
      QhChip({
        label: '全部清单', selected: this.global, dark: this.dark, outlined: true,
        onTap: () => { this.setGlobal(true); }
      }).layoutWeight(1)
    }
    .width(inline ? undefined : '100%')
    .layoutWeight(inline ? 1 : 0)
    .borderRadius(qhRole('search', 'segment').radius)
    .backgroundColor(qhRole('search', 'segment').accent === '' ? qhColors(this.dark).canvas :
      qhRoleColors(this.dark, 'search', 'segment').primarySoft)
    .padding(QhSpacing.xxs)
  }

  @Builder
  searchContent() {
    Column() {
      QhTopBar({
        title: '搜索',
        subtitle: this.loading ? '正在读取范围…' : `${this.resultCount()} 个结果`,
        dark: this.dark,
        showBack: true,
        showSearch: false,
        showMore: false,
        onBack: () => {
          this.onClose();
        }
      })
      Column({ space: QhSpacing.md }) {
        if (this.inlineScope()) {
          Row({ space: qhRole('search', 'segment').gap }) {
            Column() { this.searchField() }.layoutWeight(1)
            this.scopePicker(true)
          }
          .width('100%')
        } else {
          Column({ space: qhRole('search', 'segment').gap }) {
            this.searchField()
            this.scopePicker(false)
          }
          .width('100%')
        }
        Scroll(this.scroller) {
          Column() {
            if (this.loadError.length > 0) {
              Column({ space: QhSpacing.sm }) {
                Text(this.loadError)
                  .width('100%')
                  .fontSize(QhType.bodyMediumSize)
                  .fontColor(qhColors(this.dark).highRed)
                  .textAlign(TextAlign.Center)
                QhTextButton({
                  label: '重试',
                  dark: this.dark,
                  onTap: () => {
                    this.load();
                  }
                })
              }
              .width('100%')
              .padding({ top: 80 })
              .alignItems(HorizontalAlign.Center)
            } else if (!this.loading && this.resultCount() === 0) {
              Text(this.resultBody())
                .width('100%')
                .padding({ top: 80 })
                .fontSize(QhType.bodyMediumSize)
                .fontColor(qhSecondaryContent(qhColors(this.dark), this.dark))
                .textAlign(TextAlign.Center)
            } else {
              if (this.global) {
                this.globalResults()
              } else {
                this.scopedResults()
              }
              if (this.results.length > this.limit || this.externalResults.length > this.limit || (this.global &&
                (this.groupResults.projects.length > this.limit || this.groupResults.tags.length > this.limit))) {
                QhTextButton({ label: '显示更多结果', dark: this.dark, onTap: () => { this.limit += 80; } })
              }
            }
          }
          .width('100%')
          .constraintSize({ minHeight: '100%' })
          .justifyContent(FlexAlign.Start)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
      .layoutWeight(1)
      .width('100%')
      .padding(QhSpacing.md)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
    .onAreaChange((_old: Area, area: Area) => { this.searchWidth = Number(area.width); })
  }

  build() {
    Stack() {
      this.searchContent()
      if (this.externalDetail !== undefined) {
        QhExternalEventDetailSheet({
          event: this.externalDetail,
          dark: this.dark,
          onClose: () => { this.onExternalDetailChange(undefined); }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

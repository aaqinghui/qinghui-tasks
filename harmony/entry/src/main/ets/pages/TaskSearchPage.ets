import { GlobalSearchResults, searchAllLists } from '../data/GlobalSearchLogic';
import { DayPlanItem } from '../data/OrganizerModels';
import { QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import {
  CompletedTasksMode,
  Task,
  TaskCategory,
  TaskProject,
  TaskTag,
  TaskView
} from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { QhTopBar } from '../components/QhNavigation';
import { QhTaskRow } from '../components/QhTaskRow';
import { QhChip, QhTextButton, QhTextField } from '../components/QhPrimitives';
import {
  searchTasksForView,
  TaskFilterCriteria
} from '../data/TaskFilterLogic';
import {
  subscribeTaskChanged,
  TaskChangeEvent,
  TaskChangeListener,
  unsubscribeTaskChanged
} from '../data/TaskChangeBus';
import { withRepeatInstanceCompleted } from '../data/RepeatProjection';

@ComponentV2
export struct TaskSearchPage {
  private readonly taskChangeListener: TaskChangeListener =
    (event: TaskChangeEvent): void => {
      this.load().catch(() => {
        this.loadError = '搜索结果刷新失败，请重试。';
      });
    };
  @Param dark: boolean = false;
  @Param today: string = '';
  @Param selectedView: TaskView = TaskView.todayView();
  @Param criteria: TaskFilterCriteria = new TaskFilterCriteria();
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Param initialGlobal: boolean = false;
  @Param initialOffset: number = 0;
  @Param largeFont: boolean = false;
  @Param initialQuery: string = '';
  @Event onClose: () => void = () => {};
  @Event onOpenTask: (taskId: string, offset: number) => void = (taskId: string, offset: number) => {};
  @Event onOpenList: (projectId: string, tagId: string, offset: number) => void =
    (projectId: string, tagId: string, offset: number) => {};
  @Event onScopeChange: (global: boolean) => void = (global: boolean) => {};
  @Event onQueryChange: (query: string) => void = (query: string) => {};
  @Local query: string = '';
  @Local global: boolean = false;
  @Local groupResults: GlobalSearchResults = new GlobalSearchResults();
  @Local tasks: Task[] = [];
  @Local projects: TaskProject[] = [];
  @Local limit: number = 80;
  private dayPlan: DayPlanItem[] = [];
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
    if (this.scrollTimer >= 0) {
      clearTimeout(this.scrollTimer);
    }
    unsubscribeTaskChanged(this.taskChangeListener);
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.loadError = '';
    try {
      const repository = TaskRepository.shared();
      this.tasks = await repository.getAllTasks();
      this.projects = await repository.getProjects();
      this.dayPlan = await repository.dayPlan(this.today);
      this.categories = await repository.getCategories();
      this.tags = await repository.getTags();
      this.refreshResults();
    } catch (error) {
      this.results = [];
      this.groupResults = new GlobalSearchResults();
      this.loadError = '搜索范围暂时无法读取，请重试。';
    } finally {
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
    this.results = searchTasksForView(
      this.tasks,
      this.selectedView,
      this.criteria,
      this.completedMode,
      this.query,
      this.today,
      this.projects,
      this.dayPlan
    );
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
    return this.global ? this.groupResults.count() : this.results.length;
  }

  private projectName(id: string): string {
    return this.projects.find((project: TaskProject) => project.id === id)?.name ?? '清单';
  }

  private resultBody(): string {
    if (this.global) {
      return this.query.trim().length > 0 ? '全部清单中没有匹配的任务、清单或标签。' : '输入任务、清单或标签名称。';
    }
    if (this.query.trim().length > 0) {
      return '没有找到标题或描述匹配的任务';
    }
    return '当前视图和筛选条件下没有任务';
  }

  @Builder
  resultHeading(label: string) {
    Text(label)
      .width('100%')
      .padding({ top: QhSpacing.sm, bottom: QhSpacing.xs })
      .fontSize(QhType.titleMediumSize)
      .fontColor(qhColors(this.dark).mutedStrong)
  }

  @Builder
  organizationResult(label: string, subtitle: string, projectId: string, tagId: string) {
    Column({ space: QhSpacing.xxs }) {
      Text(label).fontSize(QhType.bodyLargeSize).fontColor(qhColors(this.dark).ink)
      if (subtitle.length > 0) {
        Text(subtitle).fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .onClick(() => { this.onOpenList(projectId, tagId, this.scroller.offset()?.yOffset ?? 0); })
  }

  build() {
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
        Flex({ wrap: FlexWrap.Wrap }) {
          QhChip({
            label: '当前范围', selected: !this.global, dark: this.dark, onTap: () => { this.setGlobal(false); }
          }).margin({ right: QhSpacing.xs })
          QhChip({
            label: '全部清单', selected: this.global, dark: this.dark, onTap: () => { this.setGlobal(true); }
          })
        }
        .width('100%')
        QhTextField({
          value: this.query,
          placeholder: this.global ? '搜索任务、清单或标签' : '搜索标题或描述',
          dark: this.dark,
          onValueChange: (value: string) => {
            this.query = value;
            this.limit = 80;
            this.onQueryChange(value);
            this.refreshResults();
          }
        })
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
                .fontColor(qhColors(this.dark).muted)
                .textAlign(TextAlign.Center)
            } else {
              if (this.global && this.results.length > 0) {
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
                  sourceLabel: this.global ? this.projectName(task.projectId) : '',
                  showDivider: index < this.results.length - 1,
                  onToggle: () => {
                    this.toggleTask(task);
                  },
                  onTap: () => {
                    this.onOpenTask(task.id, this.scroller.offset()?.yOffset ?? 0);
                  }
                })
              }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}`)
              if (this.global && this.groupResults.projects.length > 0) {
                this.resultHeading('清单')
                ForEach(this.groupResults.projects.slice(0, this.limit), (project: TaskProject) => {
                  this.organizationResult(project.name, project.archived ? '已归档' : '', project.id, '')
                }, (project: TaskProject) => project.id)
              }
              if (this.global && this.groupResults.tags.length > 0) {
                this.resultHeading('标签')
                ForEach(this.groupResults.tags.slice(0, this.limit), (tag: TaskTag) => {
                  this.organizationResult(`#${tag.name}`, this.projectName(tag.projectId), tag.projectId, tag.id)
                }, (tag: TaskTag) => tag.id)
              }
              if (this.results.length > this.limit || (this.global &&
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
  }
}

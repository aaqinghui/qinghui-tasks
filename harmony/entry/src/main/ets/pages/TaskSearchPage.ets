import { QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import {
  CompletedTasksMode,
  Task,
  TaskCategory,
  TaskTag,
  TaskView
} from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { QhTopBar } from '../components/QhNavigation';
import { QhTaskRow } from '../components/QhTaskRow';
import { QhTextButton, QhTextField } from '../components/QhPrimitives';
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
  @Param initialQuery: string = '';
  @Event onClose: () => void = () => {};
  @Event onOpenTask: (taskId: string) => void = (taskId: string) => {};
  @Event onQueryChange: (query: string) => void = (query: string) => {};
  @Local query: string = '';
  @Local tasks: Task[] = [];
  @Local categories: TaskCategory[] = [];
  @Local tags: TaskTag[] = [];
  @Local results: Task[] = [];
  @Local loading: boolean = true;
  @Local loadError: string = '';

  aboutToAppear(): void {
    this.query = this.initialQuery;
    subscribeTaskChanged(this.taskChangeListener);
    this.load();
  }

  aboutToDisappear(): void {
    unsubscribeTaskChanged(this.taskChangeListener);
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.loadError = '';
    try {
      const repository = TaskRepository.shared();
      this.tasks = await repository.getAllTasks();
      this.categories = await repository.getCategories();
      this.tags = await repository.getTags();
      this.refreshResults();
    } catch (error) {
      this.results = [];
      this.loadError = '搜索范围暂时无法读取，请重试。';
    } finally {
      this.loading = false;
    }
  }

  private refreshResults(): void {
    this.results = searchTasksForView(
      this.tasks,
      this.selectedView,
      this.criteria,
      this.completedMode,
      this.query,
      this.today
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

  private resultBody(): string {
    if (this.query.trim().length > 0) {
      return '没有找到标题或描述匹配的任务';
    }
    return '当前视图和筛选条件下没有任务';
  }

  build() {
    Column() {
      QhTopBar({
        title: '搜索',
        subtitle: this.loading ? '正在读取范围…' : `${this.results.length} 个结果`,
        dark: this.dark,
        showBack: true,
        showSearch: false,
        showMore: false,
        onBack: () => {
          this.onClose();
        }
      })
      Column({ space: QhSpacing.md }) {
        QhTextField({
          value: this.query,
          placeholder: '搜索标题或描述',
          dark: this.dark,
          onValueChange: (value: string) => {
            this.query = value;
            this.onQueryChange(value);
            this.refreshResults();
          }
        })
        Scroll() {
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
            } else if (!this.loading && this.results.length === 0) {
              Text(this.resultBody())
                .width('100%')
                .padding({ top: 80 })
                .fontSize(QhType.bodyMediumSize)
                .fontColor(qhColors(this.dark).muted)
                .textAlign(TextAlign.Center)
            } else {
              ForEach(this.results, (task: Task, index: number) => {
                QhTaskRow({
                  task: task,
                  categories: this.categories,
                  tags: this.tags,
                  today: this.today,
                  dark: this.dark,
                  showDivider: index < this.results.length - 1,
                  onToggle: () => {
                    this.toggleTask(task);
                  },
                  onTap: () => {
                    this.onOpenTask(task.id);
                  }
                })
              }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}`)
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

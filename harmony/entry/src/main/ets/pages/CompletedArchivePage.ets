import { subscribeTaskChanged, TaskChangeEvent, TaskChangeListener, unsubscribeTaskChanged } from '../data/TaskChangeBus';
import { addDaysIso } from '../data/RepeatProjection';
import { qhOrder } from '../theme/AppearanceTheme';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhEmptyState } from '../components/QhBusiness';
import { QhTaskRow } from '../components/QhTaskRow';
import { Task, TaskCategory, TaskTag } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { todayIso } from '../data/TaskLogic';
import { QhInteractionRules } from '../interaction/QhInteractionRules';

@ComponentV2
export struct CompletedArchivePage {
  @Provider('qhAppearancePage') appearancePage: string = 'archive';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onToggleTask: (task: Task) => void = (_task: Task) => {};
  @Event onOpenTask: (task: Task) => void = (task: Task) => {};
  @Event onQuickActions: (task: Task) => void = (task: Task) => {};
  private requestId: number = 0;
  private listener: TaskChangeListener = (_event: TaskChangeEvent): void => { this.load(); };
  @Local tasks: Task[] = [];
  @Local categories: TaskCategory[] = [];
  @Local tags: TaskTag[] = [];
  @Local loading: boolean = true;
  @Local error: string = '';

  aboutToAppear(): void {
    subscribeTaskChanged(this.listener);
    this.load();
  }

  aboutToDisappear(): void {
    this.requestId++;
    unsubscribeTaskChanged(this.listener);
  }

  private async load(): Promise<void> {
    const request = ++this.requestId;
    const repository = TaskRepository.shared();
    const account = repository.accountGeneration;
    this.error = '';
    try {
      const allTasks = await repository.getAllTasks();
      const categories = await repository.getCategories();
      const tags = await repository.getTags();
      if (request !== this.requestId || account !== repository.accountGeneration) { return; }
      this.tasks = allTasks
        .filter((task: Task) => task.completed && !task.deleted)
        .sort((left: Task, right: Task): number => {
          if (left.updatedAt !== right.updatedAt) {
            return right.updatedAt - left.updatedAt;
          }
          return left.title.localeCompare(right.title);
        });
      this.categories = categories;
      this.tags = tags;
    } catch (error) {
      if (request === this.requestId) { this.error = '已完成任务暂时无法读取，请重试。'; }
    } finally {
      if (request === this.requestId) { this.loading = false; }
    }
  }

  @Computed
  get archiveGroups(): Map<string, Task[]> {
    const now = new Date();
    const weekStart = addDaysIso(todayIso(), -((now.getDay() + 6) % 7));
    const weekStartMillis = new Date(`${weekStart}T00:00:00`).getTime();
    const groups: Map<string, Task[]> = new Map();
    for (const task of this.tasks) {
      const completedAt = task.completedAt > 0 ? task.completedAt : task.updatedAt;
      const key = QhInteractionRules.completedInCurrentWeek(completedAt, weekStartMillis)
        ? 'current' : 'previous';
      const items = groups.get(key) ?? [];
      items.push(task);
      groups.set(key, items);
    }
    return groups;
  }

  private completedTasks(slot: string): Task[] {
    return this.archiveGroups.get(slot) ?? [];
  }

  @Builder
  sectionHeading(title: string, count: number) {
    Row({ space: QhSpacing.xs }) {
      Row().width(7).height(7).borderRadius(4).backgroundColor(qhColors(this.dark).green)
      Text(title).fontSize(QhType.titleSmallSize).fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
      Text(`${count}`).fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
    }
    .width('100%')
    .padding({ left: 7, top: 20, bottom: 7 })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      QhTopBar({
        title: '已完成',
        dark: this.dark,
        boldTitle: true,
        showBack: true,
        showSearch: false,
        showMore: false,
        onBack: () => {
          this.onClose();
        }
      })
      if (this.loading) {
        Column() {
          Text('正在整理已完成任务…')
            .fontSize(QhType.bodyMediumSize)
            .fontColor(qhColors(this.dark).muted)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.error.length > 0) {
        Column({ space: QhSpacing.sm }) {
          QhEmptyState({
            dark: this.dark,
            title: '读取失败',
            body: this.error,
            iconKind: 'close',
            tone: 'danger',
            emptyHeight: 220
          })
          Text('重试读取')
            .fontSize(QhType.labelLargeSize)
            .fontColor(qhColors(this.dark).primary)
            .onClick(() => {
              this.load();
            })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.tasks.length === 0) {
        Column() {
          Text('还没有已完成任务').fontSize(QhType.titleMediumSize).fontColor(qhColors(this.dark).ink)
          Text('完成任务后会自动收纳到这里').padding({ top: 6 })
            .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: 2 }) {
            ForEach(qhOrder('archive'), (slot: string) => {
              if (this.completedTasks(slot).length > 0) {
                this.sectionHeading(slot === 'current' ? '本周' : '更早', this.completedTasks(slot).length)
                ForEach(this.completedTasks(slot), (task: Task, index: number) => {
                  QhTaskRow({
                    task: task, categories: this.categories, tags: this.tags, today: todayIso(), dark: this.dark,
                    showDivider: index < this.completedTasks(slot).length - 1,
                    onToggle: () => { this.onToggleTask(task); }, onTap: () => { this.onOpenTask(task); },
                    onQuickActions: () => { this.onQuickActions(task); }
                  })
                }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}`)
              }
            }, (slot: string) => slot)
          }
          .width('100%')
          .constraintSize({ minHeight: '100%' })
          .justifyContent(FlexAlign.Start)
          .padding({
            left: 14,
            right: 14,
            top: QhSpacing.xs,
            bottom: QhSpacing.xxl
          })
        }
        .layoutWeight(1)
        .width('100%')
        .backgroundColor(qhColors(this.dark).surface)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }
}

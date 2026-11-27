import { subscribeTaskChanged, TaskChangeEvent, TaskChangeListener, unsubscribeTaskChanged } from '../data/TaskChangeBus';
import { addDaysIso } from '../data/RepeatProjection';
import { updatedDateIso } from '../data/TaskLogic';
import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhEmptyState } from '../components/QhBusiness';
import { QhTaskRow } from '../components/QhTaskRow';
import { Task, TaskCategory, TaskTag } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { todayIso } from '../data/TaskLogic';

@ComponentV2
export struct CompletedArchivePage {
  @Provider('qhAppearancePage') appearancePage: string = 'archive';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onOpenTask: (task: Task) => void = (task: Task) => {};
  @Event onQuickActions: (task: Task) => void = (task: Task) => {};
  private requestId: number = 0;
  private listener: TaskChangeListener = (_event: TaskChangeEvent): void => { this.load(); };
  @Local tasks: Task[] = [];
  @Local categories: TaskCategory[] = [];
  @Local tags: TaskTag[] = [];
  @Local loading: boolean = true;
  @Local error: string = '';
  @Local notice: string = '';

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

  private async uncomplete(task: Task): Promise<void> {
    this.notice = '';
    try {
      await TaskRepository.shared().setTaskCompleted(task.id, false);
      this.notice = `已将「${task.title}」恢复为待办`;
      await this.load();
    } catch (error) {
      this.notice = '取消完成失败，请重试。';
    }
  }

  @Computed
  get archiveGroups(): Map<string, Task[]> {
    const now = new Date();
    const weekStart = addDaysIso(todayIso(), -((now.getDay() + 6) % 7));
    const groups: Map<string, Task[]> = new Map();
    for (const task of this.tasks) {
      const day = updatedDateIso(task.completedAt > 0 ? task.completedAt : task.updatedAt);
      const key = day >= weekStart ? 'current' : 'previous';
      const items = groups.get(key) ?? [];
      items.push(task);
      groups.set(key, items);
    }
    return groups;
  }

  @Builder
  completedGroup(title: string, tasks: Task[]) {
    if (tasks.length > 0) {
      Column() {
        Text(`${title} · ${tasks.length} 项`)
          .width('100%')
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .padding(qhRole('archive', 'heading').gap)
        ForEach(tasks, (task: Task, index: number) => {
          QhTaskRow({
            task: task, categories: this.categories, tags: this.tags, today: todayIso(), dark: this.dark,
            showDivider: index < tasks.length - 1,
            onToggle: () => { this.uncomplete(task); }, onTap: () => { this.onOpenTask(task); },
            onQuickActions: () => { this.onQuickActions(task); }
          })
        }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}`)
      }
      .width('100%')
      .clip(true)
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(qhRole('archive', 'card').radius)
    }
  }

  build() {
    Column() {
      QhTopBar({
        title: '已完成',
        subtitle: this.loading ? '正在读取…' : `${this.tasks.length} 项已归档`,
        dark: this.dark,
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
          QhEmptyState({
            dark: this.dark,
            title: '还没有已完成任务',
            body: '完成任务后会保留在这里，取消完成即可回到待办',
            iconKind: 'completed',
            emptyHeight: 260
          })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: qhRole('archive', 'card').gap }) {
            if (this.notice.length > 0) {
              Text(this.notice)
                .width('100%')
                .fontSize(QhType.labelLargeSize)
                .fontColor(qhColors(this.dark).primary)
                .padding(QhSpacing.sm)
            }
            ForEach(qhOrder('archive'), (slot: string) => {
              this.completedGroup(slot === 'current' ? '本周' : '更早', this.archiveGroups.get(slot) ?? [])
            }, (slot: string) => slot)
            Row().height(QhSpacing.xxl)
          }
          .width('100%')
          .constraintSize({ minHeight: '100%' })
          .justifyContent(FlexAlign.Start)
          .padding({
            left: 14,
            right: 14,
            top: QhSpacing.sm,
            bottom: QhSpacing.md
          })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }
}

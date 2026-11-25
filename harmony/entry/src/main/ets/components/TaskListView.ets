import { QhRadius, QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import { GalleryEmpty } from '../data/GalleryData';
import {
  CompletedTasksMode,
  FutureTaskGroup,
  Task,
  TaskCategory,
  TaskTag,
  TaskViewData
} from '../data/TaskModels';
import { QhEmptyState, QhSectionHeader } from './QhBusiness';
import { isBatchSeries } from '../data/TaskBatchLogic';
import { QhTaskRow } from './QhTaskRow';
import {
  taskViewHasVisibleContent,
  visibleCompletedTasks
} from '../data/TaskViewLogic';

@ObservedV2
export class TaskListSelection {
  @Trace active: boolean = false;
  @Trace ids: Set<string> = new Set<string>();
}

@ComponentV2
export struct TaskListView {
  @Param data: TaskViewData = new TaskViewData();
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param currentSectionTitle: string = '待办';
  @Param emptyIconKind: string = 'inbox';
  @Param emptyTitle: string = GalleryEmpty.title;
  @Param emptyBody: string = GalleryEmpty.body;
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Param completedExpanded: boolean = true;
  @Param revision: number = 0;
  @Param selection: TaskListSelection = new TaskListSelection();
  @Local shownData: TaskViewData = new TaskViewData();
  @Local rebuildTick: number = 0;
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onQuickActions: (task: Task) => void = (task: Task) => {};
  @Event onToggleCompleted: () => void = () => {};
  @Event onPostponeOverdue: () => void = () => {};

  aboutToAppear(): void {
    this.shownData = this.data;
  }

  @Monitor('data')
  onDataChanged(): void {
    this.shownData = this.data;
    this.rebuildTick += 1;
  }

  @Monitor('revision')
  onRevisionChanged(): void {
    this.shownData = this.data;
    this.rebuildTick += 1;
  }

  private hasVisibleContent(): boolean {
    return taskViewHasVisibleContent(this.shownData, this.completedMode);
  }

  build() {
    Scroll() {
      Column({ space: QhSpacing.sm }) {
        if (!this.hasVisibleContent()) {
          QhEmptyState({
            dark: this.dark,
            title: this.emptyTitle,
            body: this.emptyBody,
            emptyHeight: 300,
            iconKind: this.emptyIconKind
          })
            .margin({ bottom: 96 })
        } else if (this.shownData.futureGroups.length > 0) {
          ForEach(this.shownData.futureGroups, (group: FutureTaskGroup) => {
            if (group.active.length > 0 ||
              (this.completedMode !== CompletedTasksMode.hide && group.completed.length > 0)) {
              FutureGroupCard({
                group: group,
                categories: this.categories,
                tags: this.tags,
                today: this.today,
                dark: this.dark,
                largeFont: this.largeFont,
                completedMode: this.completedMode,
                completedExpanded: this.completedExpanded,
                revision: this.revision,
                selection: this.selection,
                onToggleTask: (task: Task) => {
                  this.onToggleTask(task);
                },
                onEditTask: (task: Task) => {
                  this.onEditTask(task);
                },
                onQuickActions: (task: Task) => {
                  this.onQuickActions(task);
                },
                onToggleCompleted: () => {
                  this.onToggleCompleted();
                }
              })
            }
          }, (group: FutureTaskGroup) => `${group.date}-${this.revision}`)
        } else {
          if (this.shownData.overdue.length > 0) {
            TaskSectionCard({
              title: '已过期',
              count: this.shownData.overdue.length,
              accent: 'red',
              tasks: this.shownData.overdue,
              categories: this.categories,
              tags: this.tags,
              today: this.today,
              dark: this.dark,
              largeFont: this.largeFont,
              revision: this.revision,
              selection: this.selection,
              actionLabel: this.selection.active ? '' : '顺延',
              onAction: () => {
                this.onPostponeOverdue();
              },
              onToggleTask: (task: Task) => {
                this.onToggleTask(task);
              },
              onEditTask: (task: Task) => {
                this.onEditTask(task);
              },
              onQuickActions: (task: Task) => {
                this.onQuickActions(task);
              }
            })
              .margin({ top: 6 })
          }
          TaskSectionCard({
            title: this.currentSectionTitle,
            count: this.shownData.current.length,
            accent: 'blue',
            tasks: this.shownData.current,
            categories: this.categories,
            tags: this.tags,
            today: this.today,
            dark: this.dark,
            largeFont: this.largeFont,
            revision: this.revision,
            selection: this.selection,
            emptyText: this.currentSectionTitle === '今天'
              ? '这一天没有安排'
              : '当前没有待办任务',
            onToggleTask: (task: Task) => {
              this.onToggleTask(task);
            },
            onEditTask: (task: Task) => {
              this.onEditTask(task);
            },
            onQuickActions: (task: Task) => {
              this.onQuickActions(task);
            }
          })
          if (this.shownData.completed.length > 0 && this.completedMode !== CompletedTasksMode.hide) {
            TaskCompletedCard({
              tasks: this.shownData.completed,
              categories: this.categories,
              tags: this.tags,
              today: this.today,
              dark: this.dark,
              largeFont: this.largeFont,
              completedMode: this.completedMode,
              completedExpanded: this.completedExpanded,
              revision: this.revision,
              selection: this.selection,
              onToggleCompleted: () => {
                this.onToggleCompleted();
              },
              onToggleTask: (task: Task) => {
                this.onToggleTask(task);
              },
              onEditTask: (task: Task) => {
                this.onEditTask(task);
              },
              onQuickActions: (task: Task) => {
                this.onQuickActions(task);
              }
            })
          }
        }
      }
      .width('100%')
      .constraintSize({ minHeight: '100%' })
      .justifyContent(this.hasVisibleContent() ? FlexAlign.Start : FlexAlign.Center)
      .padding({
        left: 14,
        right: 14,
        top: QhSpacing.xs,
        bottom: 100
      })
      .accessibilityText(`task-list-${this.rebuildTick}`)
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}

@ComponentV2
struct TaskSectionCard {
  @Param title: string = '';
  @Param count: number = 0;
  @Param accent: string = 'green';
  @Param tasks: Task[] = [];
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param revision: number = 0;
  @Param selection: TaskListSelection = new TaskListSelection();
  @Param actionLabel: string = '';
  @Param emptyText: string = '当前没有待办任务';
  @Event onAction: () => void = () => {};
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onQuickActions: (task: Task) => void = (task: Task) => {};

  build() {
    Column() {
      QhSectionHeader({
        title: this.title,
        count: this.count,
        accentTone: this.accent,
        expanded: true,
        collapsible: false,
        actionLabel: this.actionLabel,
        onAction: this.onAction,
        dark: this.dark
      })
      if (this.tasks.length === 0) {
        Row() {
          Text(this.emptyText)
            .fontSize(QhType.bodyMediumSize)
            .lineHeight(QhType.bodyMediumLine)
            .fontColor(qhColors(this.dark).mutedStrong)
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 22, bottom: 22 })
      } else {
        Column() {
          ForEach(this.tasks, (task: Task, index: number) => {
            QhTaskRow({
              task: task,
              selectionMode: this.selection.active,
              selected: this.selection.active && this.selection.ids.has(task.id),
              selectionAllowed: !this.selection.active || !isBatchSeries(task),
              categories: this.categories,
              tags: this.tags,
              today: this.today,
              dark: this.dark,
              largeFont: this.largeFont,
              showDivider: index < this.tasks.length - 1,
              onToggle: () => {
                this.onToggleTask(task);
              },
              onTap: () => {
                this.onEditTask(task);
              },
              onQuickActions: () => {
                this.onQuickActions(task);
              }
            })
          }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}-${this.revision}`)
        }
        .width('100%')
      }
    }
    .width('100%')
    .clip(true)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.card)
  }
}

@ComponentV2
struct TaskCompletedCard {
  @Param tasks: Task[] = [];
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Param completedExpanded: boolean = true;
  @Param revision: number = 0;
  @Param selection: TaskListSelection = new TaskListSelection();
  @Event onToggleCompleted: () => void = () => {};
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onQuickActions: (task: Task) => void = (task: Task) => {};

  build() {
    Column() {
      QhSectionHeader({
        title: '已完成',
        count: this.tasks.length,
        accentTone: 'green',
        expanded: this.completedExpanded,
        collapsible: this.completedMode === CompletedTasksMode.collapse,
        dark: this.dark,
        onToggle: () => {
          if (this.completedMode === CompletedTasksMode.collapse) {
            this.onToggleCompleted();
          }
        }
      })
      if (visibleCompletedTasks(
        this.tasks,
        this.completedMode,
        this.completedExpanded
      ).length > 0) {
        Column() {
          ForEach(this.tasks, (task: Task, index: number) => {
            QhTaskRow({
              task: task,
              selectionMode: this.selection.active,
              selected: this.selection.active && this.selection.ids.has(task.id),
              selectionAllowed: !this.selection.active || !isBatchSeries(task),
              categories: this.categories,
              tags: this.tags,
              today: this.today,
              dark: this.dark,
              largeFont: this.largeFont,
              showDivider: index < this.tasks.length - 1,
              onToggle: () => {
                this.onToggleTask(task);
              },
              onTap: () => {
                this.onEditTask(task);
              },
              onQuickActions: () => {
                this.onQuickActions(task);
              }
            })
          }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}-${this.revision}`)
        }
        .width('100%')
      }
    }
    .width('100%')
    .clip(true)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.card)
  }
}

@ComponentV2
struct FutureGroupCard {
  @Param group: FutureTaskGroup = new FutureTaskGroup('', '');
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Param completedExpanded: boolean = true;
  @Param revision: number = 0;
  @Param selection: TaskListSelection = new TaskListSelection();
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onQuickActions: (task: Task) => void = (task: Task) => {};
  @Event onToggleCompleted: () => void = () => {};

  build() {
    Column() {
      QhSectionHeader({
        title: this.group.title,
        count: this.group.active.length,
        accentTone: 'green',
        expanded: true,
        collapsible: false,
        dark: this.dark
      })
      Column() {
        ForEach(this.group.active, (task: Task, index: number) => {
          QhTaskRow({
            task: task,
            selectionMode: this.selection.active,
            selected: this.selection.active && this.selection.ids.has(task.id),
            selectionAllowed: !this.selection.active || !isBatchSeries(task),
            categories: this.categories,
            tags: this.tags,
            today: this.today,
            dark: this.dark,
            largeFont: this.largeFont,
            showDivider: index < this.group.active.length - 1 ||
              (this.group.completed.length > 0 && this.completedMode !== CompletedTasksMode.hide),
            onToggle: () => {
              this.onToggleTask(task);
            },
            onTap: () => {
              this.onEditTask(task);
            },
            onQuickActions: () => {
              this.onQuickActions(task);
            }
          })
        }, (task: Task) =>
          `${this.group.date}-${task.id}-${task.version}-${task.updatedAt}-${this.revision}`)
      }
      .width('100%')
      if (this.group.completed.length > 0 && this.completedMode !== CompletedTasksMode.hide) {
        QhSectionHeader({
          title: '已完成',
          count: this.group.completed.length,
          accentTone: 'green',
          expanded: this.completedExpanded,
          collapsible: this.completedMode === CompletedTasksMode.collapse,
          dark: this.dark,
          onToggle: () => {
            if (this.completedMode === CompletedTasksMode.collapse) {
              this.onToggleCompleted();
            }
          }
        })
        if (visibleCompletedTasks(
          this.group.completed,
          this.completedMode,
          this.completedExpanded
        ).length > 0) {
          Column() {
            ForEach(this.group.completed, (task: Task, index: number) => {
              QhTaskRow({
                task: task,
                selectionMode: this.selection.active,
                selected: this.selection.active && this.selection.ids.has(task.id),
                selectionAllowed: !this.selection.active || !isBatchSeries(task),
                categories: this.categories,
                tags: this.tags,
                today: this.today,
                dark: this.dark,
                largeFont: this.largeFont,
                showDivider: index < this.group.completed.length - 1,
                onToggle: () => {
                  this.onToggleTask(task);
                },
                onTap: () => {
                  this.onEditTask(task);
                },
                onQuickActions: () => {
                  this.onQuickActions(task);
                }
              })
            }, (task: Task) =>
              `${this.group.date}-done-${task.id}-${task.version}-${task.updatedAt}-${this.revision}`)
          }
          .width('100%')
        }
      }
    }
    .width('100%')
    .clip(true)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.card)
  }
}

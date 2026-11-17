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
import { QhTaskRow } from './QhTaskRow';
import {
  taskViewHasVisibleContent,
  visibleCompletedTasks
} from '../data/TaskViewLogic';

@ComponentV2
export struct TaskListView {
  @Param data: TaskViewData = new TaskViewData();
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param currentSectionTitle: string = '待办';
  @Param emptyIconKind: string = 'inbox';
  @Param emptyTitle: string = GalleryEmpty.title;
  @Param emptyBody: string = GalleryEmpty.body;
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Param completedExpanded: boolean = true;
  @Param revision: number = 0;
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onToggleCompleted: () => void = () => {};
  @Event onPostponeOverdue: () => void = () => {};

  @Builder
  taskSection(
    title: string,
    count: number,
    accent: string,
    expanded: boolean,
    tasks: Task[],
    actionLabel: string,
    onAction: () => void
  ) {
    Column() {
      QhSectionHeader({
        title: title,
        count: count,
        accentTone: accent,
        expanded: expanded,
        collapsible: false,
        actionLabel: actionLabel,
        onAction: onAction,
        dark: this.dark
      })
      if (expanded) {
        Column() {
          ForEach(tasks, (task: Task, index: number) => {
            QhTaskRow({
              task: task,
              categories: this.categories,
              tags: this.tags,
              today: this.today,
              dark: this.dark,
              showDivider: index < tasks.length - 1,
              onToggle: () => {
                this.onToggleTask(task);
              },
              onTap: () => {
                this.onEditTask(task);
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
    .border({ width: 1, color: qhColors(this.dark).line })
    .borderRadius(QhRadius.lg)
  }

  @Builder
  futureGroup(group: FutureTaskGroup) {
    Column() {
      QhSectionHeader({
        title: group.title,
        count: group.active.length,
        accentTone: 'green',
        expanded: true,
        collapsible: false,
        dark: this.dark
      })
      Column() {
        ForEach(group.active, (task: Task, index: number) => {
          QhTaskRow({
            task: task,
            categories: this.categories,
            tags: this.tags,
            today: this.today,
            dark: this.dark,
            showDivider: index < group.active.length - 1 ||
              (group.completed.length > 0 && this.completedMode !== CompletedTasksMode.hide),
            onToggle: () => {
              this.onToggleTask(task);
            },
            onTap: () => {
              this.onEditTask(task);
            }
          })
        }, (task: Task) => `${group.date}-${task.id}-${task.version}-${task.updatedAt}-${this.revision}`)
      }
      .width('100%')
      if (group.completed.length > 0 && this.completedMode !== CompletedTasksMode.hide) {
        QhSectionHeader({
          title: '已完成',
          count: group.completed.length,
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
          group.completed,
          this.completedMode,
          this.completedExpanded
        ).length > 0) {
          Column() {
            ForEach(group.completed, (task: Task, index: number) => {
              QhTaskRow({
                task: task,
                categories: this.categories,
                tags: this.tags,
                today: this.today,
                dark: this.dark,
                showDivider: index < group.completed.length - 1,
                onToggle: () => {
                  this.onToggleTask(task);
                },
                onTap: () => {
                  this.onEditTask(task);
                }
              })
            }, (task: Task) => `${group.date}-done-${task.id}-${task.version}-${task.updatedAt}-${this.revision}`)
          }
          .width('100%')
        }
      }
    }
    .width('100%')
    .clip(true)
    .backgroundColor(qhColors(this.dark).surface)
    .border({ width: 1, color: qhColors(this.dark).line })
    .borderRadius(QhRadius.lg)
  }

  build() {
    Scroll() {
      Column({ space: QhSpacing.sm }) {
        if (!taskViewHasVisibleContent(this.data, this.completedMode)) {
          Column({ space: QhSpacing.md }) {
            QhEmptyState({
              dark: this.dark,
              title: this.emptyTitle,
              body: this.emptyBody,
              emptyHeight: 230,
              iconKind: this.emptyIconKind
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
        } else if (this.data.futureGroups.length > 0) {
          ForEach(this.data.futureGroups, (group: FutureTaskGroup) => {
            if (group.active.length > 0 ||
              (this.completedMode !== CompletedTasksMode.hide && group.completed.length > 0)) {
              this.futureGroup(group)
            }
          }, (group: FutureTaskGroup) => `${group.date}-${this.revision}`)
        } else {
          if (this.data.overdue.length > 0) {
            this.taskSection(
              '已过期',
              this.data.overdue.length,
              'red',
              true,
              this.data.overdue,
              '顺延',
              (): void => {
                this.onPostponeOverdue();
              }
            )
          }
          if (this.data.current.length > 0) {
            this.taskSection(
              this.currentSectionTitle,
              this.data.current.length,
              'green',
              true,
              this.data.current,
              '',
              (): void => {}
            )
          }
          if (this.data.completed.length > 0 && this.completedMode !== CompletedTasksMode.hide) {
            Column() {
              QhSectionHeader({
                title: '已完成',
                count: this.data.completed.length,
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
                this.data.completed,
                this.completedMode,
                this.completedExpanded
              ).length > 0) {
                Column() {
                  ForEach(this.data.completed, (task: Task, index: number) => {
                    QhTaskRow({
                      task: task,
                      categories: this.categories,
                      tags: this.tags,
                      today: this.today,
                      dark: this.dark,
                      showDivider: index < this.data.completed.length - 1,
                      onToggle: () => {
                        this.onToggleTask(task);
                      },
                      onTap: () => {
                        this.onEditTask(task);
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
            .border({ width: 1, color: qhColors(this.dark).line })
            .borderRadius(QhRadius.lg)
          }
        }
        Row().height(96)
      }
      .width('100%')
      .constraintSize({ minHeight: '100%' })
      .justifyContent(this.data.isEmpty() ? FlexAlign.Center : FlexAlign.Start)
      .padding({
        left: 14,
        right: 14,
        top: QhSpacing.md,
        bottom: QhSpacing.md
      })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}

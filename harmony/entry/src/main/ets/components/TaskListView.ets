// Task list renderer shared by today/inbox/project/all and saved-filter views. A completed
// row is held in a local snapshot until the repository refresh removes it, so the check
// animation finishes instead of snapping; changing the view clears those snapshots.
// Drag reorder is cancelled whenever selection, grouping or eligibility changes.
// Android counterpart: MainActivity task list + design/QhTaskRow.kt.
import { qhAppearance, qhOrder, qhRole } from '../theme/AppearanceTheme';
import { accessibility } from '@kit.AccessibilityKit';
import { addDaysIso } from '../data/RepeatProjection';
import { calendarAgendaDateLabel } from '../data/CalendarViewLogic';
import { QhBorder, QhRadius, QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import { GalleryEmpty } from '../data/GalleryData';
import {
  CompletedTasksMode,
  FutureTaskGroup,
  Task,
  TaskCategory,
  TaskTag,
  TaskViewData
} from '../data/TaskModels';
import { BoardColumn } from '../data/OrganizerModels';
import { QhEmptyState, QhSectionHeader } from './QhBusiness';
import { QhTaskRow } from './QhTaskRow';
import { TASK_LIST_VIEWPORT_ID, TaskDragRect, TaskListReorder } from './TaskListReorder';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import {
  TaskCompletionSnapshot,
  completionSnapshot,
  mergeCompletionSnapshots,
  shouldReleaseCompletionSnapshot,
  shouldStartCompletionTransition,
  withoutCompletionSnapshots
} from '../data/TaskCompletionTransition';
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
  @Param page: string = '';
  @Param viewKey: string = '';
  @Provider('qhAppearancePage') appearancePage: string = '';

  @Monitor('page')
  updateAppearancePage(): void { this.appearancePage = this.page; }

  @Param data: TaskViewData = new TaskViewData();
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param kanbanColumns: BoardColumn[] = [];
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
  @Param reorderEnabled: boolean = false;
  @Local reorder: TaskListReorder = new TaskListReorder();
  @Param scroller: Scroller = new Scroller();
  @Local shownData: TaskViewData = new TaskViewData();
  @Local pendingCompletions: TaskCompletionSnapshot[] = [];
  private completionTimers: Map<string, number> = new Map<string, number>();
  @Event onToggleTask: (task: Task) => void = (task: Task) => {};
  @Event onEditTask: (task: Task) => void = (task: Task) => {};
  @Event onQuickActions: (task: Task) => void = (task: Task) => {};
  @Event onToggleCompleted: () => void = () => {};
  @Event onPostponeOverdue: () => void = () => {};
  @Event onCompletionPendingCountChanged: (count: number) => void = (count: number) => {};
  @Event onReorder: (sourceId: string, targetId: string, before: boolean) => void =
    (sourceId: string, targetId: string, before: boolean) => {};

  aboutToAppear(): void {
    this.updateAppearancePage();
    this.shownData = this.data;
    this.reorder.connect(this.scroller, this.getUIContext(), (id: string): TaskDragRect => {
      const context = this.getUIContext();
      const rect = context.getComponentUtils().getRectangleById(id);
      return new TaskDragRect(context.px2vp(rect.windowOffset.y), context.px2vp(rect.size.height));
    }, (sourceId: string, targetId: string, before: boolean): void => {
      if (this.reorderEnabled && !this.selection.active) {
        this.onReorder(sourceId, targetId, before);
      }
    });
  }

  aboutToDisappear(): void {
    this.reorder.cancel();
    this.completionTimers.forEach((timer: number) => clearTimeout(timer));
    this.completionTimers.clear();
    this.onCompletionPendingCountChanged(0);
  }

  @Monitor('viewKey')
  onViewKeyChanged(): void {
    this.clearCompletionTransitions();
  }

  @Monitor('reorderEnabled', 'selection.active', 'completedExpanded', 'completedMode')
  onReorderContextChanged(): void {
    this.reorder.cancel();
  }

  @Monitor('data')
  onDataChanged(): void {
    this.reorder.cancel();
    this.shownData = this.data;
    this.notifyCompletionPendingCount();
  }

  @Monitor('revision')
  onRevisionChanged(): void {
    this.shownData = this.data;
    this.notifyCompletionPendingCount();
  }

  private hasVisibleContent(): boolean {
    return taskViewHasVisibleContent(this.visibleData, this.completedMode);
  }

  private futureGroupRenderKey(group: FutureTaskGroup): string {
    // ForEach retains the builder for an unchanged key. Refresh only the day whose rows changed.
    const active = group.active.map((task: Task) => `${task.id}:${task.version}:${task.updatedAt}`).join(',');
    const completed = group.completed.map((task: Task) => `${task.id}:${task.version}:${task.updatedAt}`).join(',');
    return `${group.date}|${group.title}|${active}|${completed}`;
  }

  private emptyTitleForView(): string {
    if (this.page === 'upcoming' && this.completedMode === CompletedTasksMode.hide &&
      this.visibleData.completed.length > 0) {
      return '待办都完成了';
    }
    return this.emptyTitle;
  }

  private emptyBodyForView(): string {
    if (this.page === 'upcoming' && this.completedMode === CompletedTasksMode.hide &&
      this.visibleData.completed.length > 0) {
      return '可在已完成任务中查看';
    }
    return this.emptyBody;
  }

  @Computed
  get visibleData(): TaskViewData {
    const data = new TaskViewData();
    data.overdue = mergeCompletionSnapshots(this.shownData.overdue, this.pendingCompletions, 'overdue');
    data.current = mergeCompletionSnapshots(this.shownData.current, this.pendingCompletions, 'current');
    data.completed = withoutCompletionSnapshots(this.shownData.completed, this.pendingCompletions);
    data.futureGroups = this.shownData.futureGroups.map((group: FutureTaskGroup) => {
      const copy = new FutureTaskGroup(group.date, group.title);
      copy.active = mergeCompletionSnapshots(group.active, this.pendingCompletions, `future:${group.date}`);
      copy.completed = withoutCompletionSnapshots(group.completed, this.pendingCompletions);
      return copy;
    });
    const knownFutureDates = new Set<string>();
    data.futureGroups.forEach((group: FutureTaskGroup) => knownFutureDates.add(group.date));
    this.pendingCompletions.forEach((snapshot: TaskCompletionSnapshot) => {
      if (!snapshot.section.startsWith('future:')) {
        return;
      }
      const date = snapshot.section.substring('future:'.length);
      if (!knownFutureDates.has(date)) {
        const group = new FutureTaskGroup(date, calendarAgendaDateLabel(date, this.today));
        group.active = [snapshot.task];
        data.futureGroups.push(group);
        knownFutureDates.add(date);
      }
    });
    data.futureGroups.sort((left: FutureTaskGroup, right: FutureTaskGroup) => left.date.localeCompare(right.date));
    data.taskDepths = this.shownData.taskDepths;
    data.reorderableIds = this.shownData.reorderableIds;
    return data;
  }

  private completionSection(task: Task): string {
    if (this.shownData.overdue.some((item: Task) => item.id === task.id)) {
      return 'overdue';
    }
    for (let index = 0; index < this.shownData.futureGroups.length; index += 1) {
      const group = this.shownData.futureGroups[index];
      if (group.active.some((item: Task) => item.id === task.id)) {
        return `future:${group.date}`;
      }
    }
    return 'current';
  }

  private completionSource(section: string): Task[] {
    if (section === 'overdue') {
      return this.shownData.overdue;
    }
    if (section.startsWith('future:')) {
      const date = section.substring('future:'.length);
      const group = this.shownData.futureGroups.find((item: FutureTaskGroup) => item.date === date);
      return group === undefined ? [] : group.active;
    }
    return this.shownData.current;
  }

  private requestCompletion(task: Task): void {
    if (task.completed) {
      this.onToggleTask(task);
      return;
    }
    if (!shouldStartCompletionTransition(this.selection.active, task, this.pendingCompletions)) {
      if (this.selection.active) {
        this.onToggleTask(task);
      }
      return;
    }
    const startedAt = Date.now();
    const section = this.completionSection(task);
    const snapshot = completionSnapshot(task, this.completionSource(section), section);
    this.pendingCompletions = [...this.pendingCompletions, snapshot];
    this.notifyCompletionPendingCount();
    this.onToggleTask(task);
    this.scheduleCompletionRelease(task.id, startedAt);
  }

  private completingIds(): string[] {
    return this.pendingCompletions.map((snapshot: TaskCompletionSnapshot) => snapshot.task.id);
  }

  private taskIsVisibleActive(id: string): boolean {
    if (this.shownData.overdue.some((task: Task) => task.id === id && !task.completed) ||
      this.shownData.current.some((task: Task) => task.id === id && !task.completed)) {
      return true;
    }
    return this.shownData.futureGroups.some((group: FutureTaskGroup) =>
      group.active.some((task: Task) => task.id === id && !task.completed)
    );
  }

  private notifyCompletionPendingCount(): void {
    this.onCompletionPendingCountChanged(
      this.pendingCompletions.filter((snapshot: TaskCompletionSnapshot) =>
        !this.taskIsVisibleActive(snapshot.task.id)
      ).length
    );
  }

  private completionHoldMillis(): number {
    return accessibility.isAnimationReduceEnabledSync() ? 0 : QhInteractionRules.completionHoldMillis;
  }

  private scheduleCompletionRelease(taskId: string, startedAt: number): void {
    const timer = setTimeout(() => this.checkCompletionRelease(taskId, startedAt), this.completionHoldMillis());
    this.completionTimers.set(taskId, timer);
  }

  // Release is polled instead of scheduled once: the refresh that removes the completed
  // task has no deterministic timing, so wait until the row is no longer visible-active
  // and enforce a timeout so a failed refresh cannot keep the row pending forever.
  private checkCompletionRelease(taskId: string, startedAt: number): void {
    const elapsed = Date.now() - startedAt;
    if (shouldReleaseCompletionSnapshot(
      this.taskIsVisibleActive(taskId),
      elapsed,
      this.completionHoldMillis(),
      QhInteractionRules.completionTimeoutMillis
    )) {
      this.pendingCompletions = this.pendingCompletions.filter(
        (snapshot: TaskCompletionSnapshot) => snapshot.task.id !== taskId
      );
      this.completionTimers.delete(taskId);
      this.notifyCompletionPendingCount();
      return;
    }
    const timer = setTimeout(() => this.checkCompletionRelease(taskId, startedAt), 50);
    this.completionTimers.set(taskId, timer);
  }

  private clearCompletionTransitions(): void {
    this.completionTimers.forEach((timer: number) => clearTimeout(timer));
    this.completionTimers.clear();
    if (this.pendingCompletions.length > 0) {
      this.pendingCompletions = [];
      this.notifyCompletionPendingCount();
    }
  }

  private futureSlot(group: FutureTaskGroup): string {
    const day = new Date(`${group.date}T12:00:00`).getDay();
    return group.date !== addDaysIso(this.today, 1) && (day === 0 || day === 6) ? 'weekend' : 'tomorrow';
  }

  @Computed
  get scheduledToday(): Task[] {
    return this.datedTasks(true);
  }

  @Computed
  get later(): Task[] {
    return this.datedTasks(false);
  }

  private datedTasks(today: boolean): Task[] {
    // Keep an indented task with its visible parent when an entire group changes position.
    let groupToday = false;
    return this.visibleData.current.filter((task: Task) => {
      if ((this.visibleData.taskDepths.get(task.id) ?? 0) === 0) {
        groupToday = task.scheduleDate === this.today;
      }
      return groupToday === today;
    });
  }

  private upcomingSlotTasks(slot: string): Task[] {
    const tomorrow = addDaysIso(this.today, 1);
    return this.visibleData.current.filter((task: Task) => {
      if (slot === 'tomorrow') {
        return task.scheduleDate === tomorrow;
      }
      const day = new Date(`${task.scheduleDate}T12:00:00`).getDay();
      const weekend = day === 0 || day === 6;
      if (slot === 'weekend') {
        return task.scheduleDate !== tomorrow && weekend;
      }
      return task.scheduleDate !== tomorrow && !weekend;
    });
  }

  private sectionTasks(slot: string): Task[] {
    if (this.page === 'upcoming') { return this.upcomingSlotTasks(slot); }
    if (slot === 'today') { return this.scheduledToday; }
    if (slot === 'later') { return this.later; }
    return this.visibleData.current;
  }

  private sectionTitle(slot: string): string {
    if (this.page === 'upcoming') {
      if (slot === 'tomorrow') {
        return calendarAgendaDateLabel(addDaysIso(this.today, 1), this.today);
      }
      if (slot === 'weekend') { return '周末'; }
      return this.currentSectionTitle;
    }
    if (slot === 'today') { return '今天'; }
    if (slot === 'later') { return '稍后'; }
    return this.currentSectionTitle;
  }

  @Builder
  currentSection(slot: string) {
    TaskSectionCard({
      title: this.sectionTitle(slot),
      count: this.sectionTasks(slot).length,
      accent: 'blue',
      tasks: this.sectionTasks(slot),
      categories: this.categories,
      tags: this.tags,
      today: this.today,
      dark: this.dark,
      largeFont: this.largeFont,
      selection: this.selection,
      reorder: this.reorder,
      reorderEnabled: this.reorderEnabled,
      orderData: this.visibleData,
      completingIds: this.completingIds(),
      emptyText: this.sectionTitle(slot) === '今天'
        ? '这一天没有安排'
        : '当前没有待办任务',
      onToggleTask: (task: Task) => {
        this.requestCompletion(task);
      },
      onEditTask: (task: Task) => {
        this.onEditTask(task);
      },
      onQuickActions: (task: Task) => {
        this.onQuickActions(task);
      }
    })
  }

  @Builder
  completedSection() {
    if (this.visibleData.completed.length > 0 && this.completedMode !== CompletedTasksMode.hide) {
      TaskSectionCard({
        title: '已完成',
        accent: 'green',
        count: this.visibleData.completed.length,
        collapsed: this.completedMode === CompletedTasksMode.collapse && !this.completedExpanded,
        collapsible: this.completedMode === CompletedTasksMode.collapse,
        tasks: this.visibleData.completed,
        categories: this.categories,
        tags: this.tags,
        today: this.today,
        dark: this.dark,
        largeFont: this.largeFont,
        selection: this.selection,
        reorder: this.reorder,
        reorderEnabled: this.reorderEnabled,
        orderData: this.visibleData,
        onToggle: () => {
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

  build() {
    Scroll(this.scroller) {
      Column({ space: qhRole(this.appearancePage, 'card').gap }) {
        if (!this.hasVisibleContent()) {
          QhEmptyState({
            dark: this.dark,
            title: this.emptyTitleForView(),
            body: this.emptyBodyForView(),
            emptyHeight: 300,
            iconKind: this.emptyIconKind
          })
            .margin({ bottom: 96 })
        } else if (this.visibleData.futureGroups.length > 0) {
          ForEach(qhOrder('upcoming'), (slot: string) => {
            ForEach(this.visibleData.futureGroups.filter((group: FutureTaskGroup) => this.futureSlot(group) === slot), (group: FutureTaskGroup) => {
              if (group.active.length > 0 ||
                (this.completedMode !== CompletedTasksMode.hide && group.completed.length > 0)) {
                FutureGroupCard({
                  group: group,
                  categories: this.categories,
                  tags: this.tags,
                  kanbanColumns: this.kanbanColumns,
                  today: this.today,
                  dark: this.dark,
                  largeFont: this.largeFont,
                  completedMode: this.completedMode,
                  completedExpanded: this.completedExpanded,
                  selection: this.selection,
                  completingIds: this.completingIds(),
                  onToggleTask: (task: Task) => {
                    this.requestCompletion(task);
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
            }, (group: FutureTaskGroup) => this.futureGroupRenderKey(group))
          }, (slot: string) => slot)
        } else if (this.page === 'upcoming') {
          ForEach(qhOrder('upcoming'), (slot: string) => {
            if (this.upcomingSlotTasks(slot).length > 0) {
              this.currentSection(slot)
            }
          }, (slot: string) => `upcoming:${slot}`)
          if (this.upcomingSlotTasks('other').length > 0) {
            this.currentSection('other')
          }
          this.completedSection()
        } else {
          if (this.visibleData.overdue.length > 0) {
            TaskSectionCard({
              title: '已过期',
              count: this.visibleData.overdue.length,
              accent: 'red',
              tasks: this.visibleData.overdue,
              categories: this.categories,
              tags: this.tags,
            kanbanColumns: this.kanbanColumns,
              today: this.today,
              dark: this.dark,
              largeFont: this.largeFont,
              selection: this.selection,
              completingIds: this.completingIds(),
              actionLabel: this.selection.active ? '' : '顺延',
              onAction: () => {
                this.onPostponeOverdue();
              },
              onToggleTask: (task: Task) => {
                this.requestCompletion(task);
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
          ForEach(qhOrder(this.page), (slot: string) => {
            if (this.page === 'work') {
              if (slot === 'group1' && this.scheduledToday.length > 0) {
                this.currentSection('today')
              } else if (slot === 'group2' && (this.later.length > 0 || this.scheduledToday.length === 0)) {
                this.currentSection('later')
              }
            } else if (slot === 'open' || slot === 'group1') {
              this.currentSection('open')
            } else {
              this.completedSection()
            }
          }, (slot: string) => `${this.page}:${slot}`)
          if (this.page === 'work') {
            this.completedSection()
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
    }
    .width('100%')
    .height('100%')
    .id(TASK_LIST_VIEWPORT_ID)
    .onDidScroll(() => {
      this.reorder.scrolled();
    })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}

@ComponentV2
struct TaskSectionCard {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param reorder: TaskListReorder = new TaskListReorder();
  @Param reorderEnabled: boolean = false;
  @Param orderData: TaskViewData = new TaskViewData();
  @Param collapsible: boolean = false;
  @Param collapsed: boolean = false;
  @Event onToggle: () => void = () => {};
  @Param title: string = '';
  @Param count: number = 0;
  @Param accent: string = 'green';
  @Param tasks: Task[] = [];
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param kanbanColumns: BoardColumn[] = [];
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param selection: TaskListSelection = new TaskListSelection();
  @Param completingIds: string[] = [];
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
        expanded: !this.collapsed,
        collapsible: this.collapsible,
        inlineDisclosure: this.collapsible,
        onToggle: this.onToggle,
        actionLabel: this.actionLabel,
        onAction: this.onAction,
        dark: this.dark
      })
      if (!this.collapsed) {
        this.rows()
      }
    }
    .width('100%')
    .clip(true)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole(this.appearancePage, 'card').radius)
  }

  @Builder
  rows() {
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
        // Keep unaffected rows mounted when the parent recalculates the list.
        ForEach(this.tasks, (task: Task, index: number) => {
          QhTaskRow({
            task: task,
            selectionMode: this.selection.active,
            selected: this.selection.active && this.selection.ids.has(task.id),
            depth: this.orderData.taskDepths.get(task.id) ?? 0,
            dragEnabled: this.reorderEnabled && this.orderData.reorderableIds.has(task.id) &&
              !this.selection.active && this.completingIds.indexOf(task.id) < 0,
            dragging: this.reorder.sourceId === task.id,
            insertBefore: this.reorder.targetId === task.id && this.reorder.insertBefore,
            insertAfter: this.reorder.targetId === task.id && !this.reorder.insertBefore,
            onReorderStart: (event: GestureEvent) => {
              // Only rows with a mounted drag handle have measurable drop coordinates.
              const candidates = this.tasks.filter((sibling: Task) =>
                this.orderData.reorderableIds.has(sibling.id) && this.completingIds.indexOf(sibling.id) < 0);
              this.reorder.start(task, candidates, event);
            },
            onReorderMove: (event: GestureEvent) => {
              this.reorder.move(event);
            },
            onReorderFinish: (event: GestureEvent) => {
              this.reorder.finish(event);
            },
            onReorderCancel: () => {
              this.reorder.cancel();
            },
            categories: this.categories,
            tags: this.tags,
            kanbanColumns: this.kanbanColumns,
            today: this.today,
            dark: this.dark,
            largeFont: this.largeFont,
            showDivider: index < this.tasks.length - 1,
            completionTransition: this.completingIds.indexOf(task.id) >= 0,
            completionPending: this.completingIds.indexOf(task.id) >= 0,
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
        }, (task: Task) => `${task.id}-${task.version}-${task.updatedAt}`)
      }
      .width('100%')
    }
  }
}

@ComponentV2
struct FutureGroupCard {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param group: FutureTaskGroup = new FutureTaskGroup('', '');
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param kanbanColumns: BoardColumn[] = [];
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Param completedExpanded: boolean = true;
  @Param selection: TaskListSelection = new TaskListSelection();
  @Param completingIds: string[] = [];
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
            categories: this.categories,
            tags: this.tags,
            today: this.today,
            dark: this.dark,
            largeFont: this.largeFont,
            completionTransition: this.completingIds.indexOf(task.id) >= 0,
            completionPending: this.completingIds.indexOf(task.id) >= 0,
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
          `${this.group.date}-${task.id}-${task.version}-${task.updatedAt}`)
      }
      .width('100%')
      if (this.group.completed.length > 0 && this.completedMode !== CompletedTasksMode.hide) {
        QhSectionHeader({
          title: '已完成',
          count: this.group.completed.length,
          accentTone: 'green',
          expanded: this.completedExpanded,
          collapsible: this.completedMode === CompletedTasksMode.collapse,
          inlineDisclosure: true,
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
              `${this.group.date}-done-${task.id}-${task.version}-${task.updatedAt}`)
          }
          .width('100%')
        }
      }
    }
    .width('100%')
    .clip(true)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole(this.appearancePage, 'card').radius)
  }
}

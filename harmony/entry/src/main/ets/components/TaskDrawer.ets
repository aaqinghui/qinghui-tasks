import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  QhControl,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import {
  matchesTaskFilter,
  SavedTaskFilter,
  visibleTaskFilterSummaries
} from '../data/TaskFilterLogic';
import {
  Task,
  TaskCategory,
  TaskProject,
  TaskView
} from '../data/TaskModels';
import { QhIcon } from './QhIcon';
import { QhIconButton } from './QhPrimitives';

@ComponentV2
export struct TaskDrawer {
  @Provider('qhAppearancePage') appearancePage: string = 'drawer';
  @Param scrollY: number = 0;
  @Param hidden: string[] = [];
  @Param homeCategory: string = '';
  @Event onScrollY: (y: number) => void = (y: number) => {};
  private scroller: Scroller = new Scroller();
  @Param projects: TaskProject[] = [];
  @Param categories: TaskCategory[] = [];
  @Param tasks: Task[] = [];
  @Param selectedView: TaskView = TaskView.todayView();
  @Param selectedCategoryId: string = 'all';
  @Param savedFilters: SavedTaskFilter[] = [];
  @Param activeFilterId: string = '';
  @Param inboxCount: number = 0;
  @Param todayCount: number = 0;
  @Param upcomingCount: number = 0;
  @Param completedCount: number = 0;
  @Param today: string = '';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param progress: number = 1;
  @Param drawerWidth: number = 328;
  @Event onClose: () => void = () => {};
  @Event onDrawerDragStart: () => void = () => {};
  @Event onDrawerDragUpdate: (offsetX: number) => void = (offsetX: number) => {};
  @Event onDrawerDragCancel: () => void = () => {};
  @Event onDrawerDragEnd: (offsetX: number, velocityX: number) => void =
    (offsetX: number, velocityX: number) => {};
  @Event onSelectView: (view: TaskView) => void = (view: TaskView) => {};
  @Event onSelectCategory: (categoryId: string) => void = (categoryId: string) => {};
  @Event onApplySaved: (filter: SavedTaskFilter) => void = (filter: SavedTaskFilter) => {};
  @Event onOpenRecentlyDeleted: () => void = () => {};
  @Event onOpenReview: () => void = () => {};
  @Event onShowCompleted: () => void = () => {};
  @Event onOpenSearch: () => void = () => {};
  @Event onOpenManagement: () => void = () => {};
  @Event onOpenSettings: () => void = () => {};

  private isSelected(type: string, projectId: string = ''): boolean {
    return this.activeFilterId === '' && this.selectedCategoryId === 'all' && this.selectedView.type === type &&
      (type !== TaskView.project || this.selectedView.projectId === projectId);
  }

  private activeProjectCount(projectId: string): number {
    return this.tasks.filter((task: Task) =>
      !task.deleted && !task.completed && task.projectId === projectId).length;
  }

  private savedFilterCount(filter: SavedTaskFilter): number {
    return this.tasks.filter((task: Task) =>
      matchesTaskFilter(task, filter.criteria, this.today)).length;
  }

  private visibleProjects(): TaskProject[] {
    return this.projects.filter((project: TaskProject) =>
      project.id !== 'inbox' && !project.archived);
  }

  private visibleFilters(): SavedTaskFilter[] {
    return visibleTaskFilterSummaries(this.savedFilters).filter((f: SavedTaskFilter) => !this.hidden.includes('custom:' + f.id));
  }

  private categoryTint(color: string): string {
    const hex = color.startsWith('#') ? color.substring(1) : color;
    return /^[0-9a-fA-F]{6}$/.test(hex) ? `#21${hex}` : qhRoleColors(this.dark, 'drawer', 'drawer').primarySoft;
  }

  @Builder
  navItem(
    icon: string,
    label: string,
    count: number,
    selected: boolean,
    onTap: () => void
  ) {
    Row({ space: 14 }) {
      QhIcon({
        name: icon,
        color: selected ? qhRoleColors(this.dark, 'drawer', 'drawer').primary : qhColors(this.dark).muted,
        iconSize: QhControl.iconMd
      })
      Text(label)
        .layoutWeight(1)
        .fontSize(QhType.titleSmallSize)
        .lineHeight(QhType.titleSmallLine)
        .fontWeight(selected ? QhWeights.semibold : QhWeights.regular)
        .fontColor(selected ? qhRoleColors(this.dark, 'drawer', 'drawer').primary : qhColors(this.dark).ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (count > 0) {
        Text(`${count}`)
          .fontSize(QhType.bodySmallSize)
          .lineHeight(QhType.bodySmallLine)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(1)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({ left: 13, right: 13, top: 11, bottom: 11 })
    .borderRadius(qhRole('drawer', 'row').radius)
    .backgroundColor(selected ? qhRoleColors(this.dark, 'drawer', 'drawer').primarySoft : qhColors(this.dark).transparent)
    .onClick(onTap)
    .accessibilityText(`${label}${count > 0 ? `，${count} 项` : ''}`)
  }

  @Builder
  sectionLabel(label: string) {
    Text(label)
      .width('100%')
      .fontSize(QhType.labelMediumSize)
      .lineHeight(QhType.labelMediumLine)
      .fontColor(qhColors(this.dark).muted)
      .padding({ left: 11, top: 2 })
  }

  @Builder
  divider() {
    Row()
      .width('100%')
      .height(1)
      .backgroundColor(qhColors(this.dark).line)
      .margin({ top: 6, bottom: 6 })
  }

  @Builder
  categoryShortcut(category: TaskCategory) {
    Column() {
      Text(category.icon)
        .fontSize(this.largeFont ? 30 : 24)
        .fontColor(category.color)
        .maxLines(1)
      Text(category.name)
        .fontSize(QhType.labelMediumSize)
        .lineHeight(QhType.labelMediumLine)
        .fontColor(this.homeCategory === category.id &&
          this.selectedCategoryId === category.id
          ? category.color
          : qhColors(this.dark).ink)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .margin({ top: QhSpacing.xxs })
    }
    .width(this.largeFont ? 104 : 68)
    .height(this.largeFont ? 92 : 72)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .borderRadius(QhRadius.input)
    .backgroundColor(this.homeCategory === category.id &&
      this.selectedCategoryId === category.id
      ? this.categoryTint(category.color)
      : qhColors(this.dark).canvas)
    .onClick(() => {
      this.onSelectCategory(category.id);
    })
    .accessibilityText(`分类：${category.name}`)
  }

  @Builder
  allShortcut() {
    Column() {
      QhIcon({
        name: 'tune',
        color: qhRoleColors(this.dark, 'drawer', 'drawer').primary,
        iconSize: 21
      })
      Text('所有任务')
        .fontSize(QhType.labelMediumSize)
        .lineHeight(QhType.labelMediumLine)
        .fontColor(qhColors(this.dark).ink)
        .maxLines(2)
        .textAlign(TextAlign.Center)
        .margin({ top: QhSpacing.xxs })
    }
    .width(this.largeFont ? 104 : 68)
    .height(this.largeFont ? 92 : 72)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .borderRadius(QhRadius.input)
    .backgroundColor(this.isSelected(TaskView.all) && this.homeCategory === '' && this.activeFilterId === ''
      ? qhRoleColors(this.dark, 'drawer', 'drawer').primarySoft
      : qhColors(this.dark).canvas)
    .onClick(() => {
      this.onSelectView(TaskView.allView());
    })
    .accessibilityText('所有任务')
  }

  @Builder
  projectItem(project: TaskProject) {
    Row({ space: 14 }) {
      Row()
        .width(9)
        .height(9)
        .borderRadius(5)
        .backgroundColor(qhRoleColors(this.dark, 'drawer', 'drawer').primary)
      Text(project.name)
        .layoutWeight(1)
        .fontSize(QhType.titleSmallSize)
        .lineHeight(QhType.titleSmallLine)
        .fontColor(this.isSelected(TaskView.project, project.id)
          ? qhRoleColors(this.dark, 'drawer', 'drawer').primary
          : qhColors(this.dark).ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.activeProjectCount(project.id) > 0) {
        Text(`${this.activeProjectCount(project.id)}`)
          .fontSize(QhType.bodySmallSize)
          .lineHeight(QhType.bodySmallLine)
          .fontColor(qhColors(this.dark).muted)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
    .borderRadius(qhRole('drawer', 'row').radius)
    .backgroundColor(this.isSelected(TaskView.project, project.id)
      ? qhRoleColors(this.dark, 'drawer', 'drawer').primarySoft
      : qhColors(this.dark).transparent)
    .onClick(() => {
      this.onSelectView(TaskView.projectView(project.id, project.name));
    })
    .accessibilityText(`${project.name}，${this.activeProjectCount(project.id)} 项`)
  }

  @Builder
  savedFilterItem(filter: SavedTaskFilter) {
    Row({ space: 14 }) {
      QhIcon({
        name: 'filter',
        color: this.activeFilterId === filter.id
          ? qhRoleColors(this.dark, 'drawer', 'drawer').primary
          : qhColors(this.dark).muted,
        iconSize: QhControl.iconMd
      })
      Text(filter.name)
        .layoutWeight(1)
        .fontSize(QhType.titleSmallSize)
        .lineHeight(QhType.titleSmallLine)
        .fontColor(this.activeFilterId === filter.id
          ? qhRoleColors(this.dark, 'drawer', 'drawer').primary
          : qhColors(this.dark).ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.savedFilterCount(filter) > 0) {
        Text(`${this.savedFilterCount(filter)}`)
          .fontSize(QhType.bodySmallSize)
          .lineHeight(QhType.bodySmallLine)
          .fontColor(qhColors(this.dark).muted)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: QhControl.minTouch })
    .padding({ left: 13, right: 13, top: 11, bottom: 11 })
    .borderRadius(qhRole('drawer', 'row').radius)
    .backgroundColor(this.activeFilterId === filter.id
      ? qhRoleColors(this.dark, 'drawer', 'drawer').primarySoft
      : qhColors(this.dark).transparent)
    .onClick(() => {
      this.onApplySaved(filter);
    })
    .accessibilityText(`${filter.name}，${this.savedFilterCount(filter)} 项`)
  }

  @Builder
  taskViews() {
    this.divider()
    if (!this.hidden.includes('system:inbox')) {
    this.navItem('inbox', '收集箱', this.inboxCount, this.isSelected(TaskView.inbox), (): void => {
      this.onSelectView(TaskView.inboxView());
    })
    }
    if (!this.hidden.includes('system:today')) {
    this.navItem('today', '今天', this.todayCount, this.isSelected(TaskView.today), (): void => {
      this.onSelectView(TaskView.todayView());
    })
    }
    if (!this.hidden.includes('system:upcoming')) {
    this.navItem(
      'event_note',
      '未来 7 天',
      this.upcomingCount,
      this.isSelected(TaskView.upcoming),
      (): void => {
        this.onSelectView(TaskView.upcomingView());
      }
    )
    }
    this.sectionLabel('历史记录')
    if (!this.hidden.includes('system:completed')) {
    this.navItem('completed', '已完成', this.completedCount, false, (): void => {
      this.onShowCompleted();
    })
    }
    this.navItem('delete', '最近删除', 0, false, this.onOpenRecentlyDeleted)
  }

  @Builder
  listViews() {
    if (this.visibleFilters().length > 0) {
      this.divider()
      this.sectionLabel('我的筛选器')
      ForEach(this.visibleFilters(), (filter: SavedTaskFilter) => {
        this.savedFilterItem(filter)
      }, (filter: SavedTaskFilter) => filter.id)
    }
    if (this.visibleProjects().length > 0) {
      this.sectionLabel('我的清单')
      ForEach(this.visibleProjects(), (project: TaskProject) => { this.projectItem(project) },
        (project: TaskProject) => project.id)
    }
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).drawerScrim)
        .opacity(this.progress)
        .onClick(() => {
          this.onClose();
        })
      Column() {
        Scroll(this.scroller) {
          Column({ space: 7 }) {
            Row({ space: QhSpacing.sm }) {
              Stack({ alignContent: Alignment.Center }) {
                Text('清')
                  .fontSize(QhType.titleLargeSize)
                  .fontWeight(QhWeights.semibold)
                  .fontColor(qhColors(this.dark).onPrimary)
              }
              .width(44)
              .height(44)
              .borderRadius(QhRadius.input)
              .backgroundColor(qhRoleColors(this.dark, 'drawer', 'drawer').primary)
              Column({ space: 2 }) {
                Text('清辉清单')
                  .fontSize(QhType.titleLargeSize)
                  .lineHeight(QhType.titleLargeLine)
                  .fontWeight(QhWeights.semibold)
                  .fontColor(qhColors(this.dark).ink)
                Text('任务与日程')
                  .fontSize(QhType.bodySmallSize)
                  .lineHeight(QhType.bodySmallLine)
                  .fontColor(qhColors(this.dark).muted)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              QhIconButton({
                icon: 'search',
                label: '搜索',
                dark: this.dark,
                iconSize: 21,
                buttonSize: 42,
                onTap: () => {
                  this.onOpenSearch();
                }
              })

            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
            .alignItems(VerticalAlign.Center)
            Scroll() {
              Row({ space: QhSpacing.xs }) {
                ForEach(this.categories.filter((c: TaskCategory) => !this.hidden.includes('category:' + c.id)), (category: TaskCategory) => {
                  this.categoryShortcut(category)
                }, (category: TaskCategory) => category.id)
                if (!this.hidden.includes('system:all')) { this.allShortcut() }
              }
            }
            .width('100%')
            .height(this.largeFont ? 92 : 72)
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
            ForEach(qhOrder('drawer'), (slot: string) => {
              if (slot === 'views') { this.taskViews() }
              else if (slot === 'lists') { this.listViews() }
              else {
                this.divider()
                this.navItem('settings', '设置', 0, false, this.onOpenSettings)
              }
            }, (slot: string) => slot)
            Row().height(QhSpacing.xs)
          }
          .width('100%')
          .constraintSize({ minHeight: '100%' })
          .padding({ left: 17, right: 17, top: 8 })
          .alignItems(HorizontalAlign.Start)
        }
        .onAppear(() => { this.scroller.scrollTo({ xOffset: 0, yOffset: this.scrollY }); })
        .onDidScroll(() => { this.onScrollY(this.scroller.offset()?.yOffset ?? 0); })
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        Row()
          .width('100%')
          .height(1)
          .backgroundColor(qhColors(this.dark).line)
        Row() {
          Row({ space: 7 }) {
            QhIcon({
              name: 'tune',
              color: qhRoleColors(this.dark, 'drawer', 'drawer').primary,
              iconSize: 18
            })
            Text('管理')
              .fontSize(QhType.labelLargeSize)
              .fontWeight(QhWeights.semibold)
              .fontColor(qhRoleColors(this.dark, 'drawer', 'drawer').primary)
          }
          .height(QhControl.minTouch)
          .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.onOpenManagement();
          })
          .accessibilityText('管理')
        }
        .width('100%')
        .height(58)
        .padding({ left: QhSpacing.sm, right: QhSpacing.sm })
        .alignItems(VerticalAlign.Center)
        .justifyContent(FlexAlign.Center)
      }
      .width(this.drawerWidth)
      .height('100%')
      .clip(true)
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topRight: qhRole('drawer', 'drawer').radius, bottomRight: qhRole('drawer', 'drawer').radius })
      .shadow({ radius: 12, color: qhColors(this.dark).shadowStrong, offsetX: 4, offsetY: 0 })
      .translate({ x: -this.drawerWidth * (1 - this.progress) })
    }
    .width('100%')
    .height('100%')
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 12 })
        .onActionStart(() => {
          this.onDrawerDragStart();
        })
        .onActionUpdate((event: GestureEvent) => {
          this.onDrawerDragUpdate(event.offsetX);
        })
        .onActionEnd((event: GestureEvent) => {
          this.onDrawerDragEnd(event.offsetX, event.velocityX);
        }).onActionCancel(() => { this.onDrawerDragCancel(); })
    )
  }
}

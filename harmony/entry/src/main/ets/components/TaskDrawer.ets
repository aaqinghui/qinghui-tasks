// Side drawer content: system views, lists, categories, saved filters and utility routes.
// Group order comes from qhOrder('drawer') so the appearance editor controls it; hidden
// keys are filtered here, and the scroll offset is lifted to Index because the panel is
// rebuilt on each open. Android mirror: design/QhDrawer.kt + QinghuiDrawerSheet.kt.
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

export const DRAWER_CATEGORY_STRIP: string = 'drawer-category-strip';
export const DRAWER_CATEGORY_ITEMS: string = 'drawer-category-items';

@ComponentV2
struct QhDrawerRoute {
  @Param icon: string = '';
  @Param label: string = '';
  @Param count: number = 0;
  @Param selected: boolean = false;
  @Param dark: boolean = false;
  @Event onTap: () => void = () => {};

  build() {
    Row({ space: 14 }) {
      QhIcon({
        name: this.icon,
        color: this.selected ? qhRoleColors(this.dark, 'drawer', 'drawer').primary : qhColors(this.dark).muted,
        iconSize: QhControl.iconMd
      })
      Text(this.label)
        .layoutWeight(1)
        .fontSize(QhType.titleSmallSize)
        .lineHeight(QhType.titleSmallLine)
        .fontWeight(this.selected ? QhWeights.semibold : QhWeights.regular)
        .fontColor(this.selected ? qhRoleColors(this.dark, 'drawer', 'drawer').primary : qhColors(this.dark).ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.count > 0) {
        Text(`${this.count}`)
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
    .backgroundColor(this.selected ? qhRoleColors(this.dark, 'drawer', 'drawer').primarySoft : qhColors(this.dark).transparent)
    .onClick(this.onTap)
    .id('drawer-route-' + this.icon)
    .accessibilitySelected(this.selected)
    .accessibilityText(`${this.label}${this.count > 0 ? `，${this.count} 项` : ''}`)
  }
}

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
    return this.activeFilterId === '' && this.homeCategory === '' && this.selectedView.type === type &&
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
        .backgroundColor(project.color)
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
      QhDrawerRoute({ icon: 'inbox', label: '收集箱', count: this.inboxCount, selected: this.isSelected(TaskView.inbox),
        dark: this.dark, onTap: () => { this.onSelectView(TaskView.inboxView()); } })
    }
    if (!this.hidden.includes('system:today')) {
      QhDrawerRoute({ icon: 'today', label: '今天', count: this.todayCount, selected: this.isSelected(TaskView.today),
        dark: this.dark, onTap: () => { this.onSelectView(TaskView.todayView()); } })
    }
    if (!this.hidden.includes('system:upcoming')) {
      QhDrawerRoute({ icon: 'event_note', label: '未来 7 天', count: this.upcomingCount, selected: this.isSelected(TaskView.upcoming),
        dark: this.dark, onTap: () => { this.onSelectView(TaskView.upcomingView()); } })
    }
  }

  @Builder
  utilityViews() {
    this.divider()
    this.sectionLabel('历史记录')
    if (!this.hidden.includes('system:completed')) {
      QhDrawerRoute({ icon: 'completed', label: '已完成', count: this.completedCount, dark: this.dark, onTap: this.onShowCompleted })
    }
    QhDrawerRoute({ icon: 'delete', label: '最近删除', dark: this.dark, onTap: this.onOpenRecentlyDeleted })
    this.divider()
    QhDrawerRoute({ icon: 'settings', label: '设置', dark: this.dark, onTap: this.onOpenSettings })
    QhDrawerRoute({ icon: 'tune', label: '管理', dark: this.dark, onTap: this.onOpenManagement })
  }

  @Builder
  listViews() {
    if (this.visibleFilters().length > 0) {
      this.divider()
      this.sectionLabel('我的筛选器')
      ForEach(this.visibleFilters(), (filter: SavedTaskFilter) => {
        this.savedFilterItem(filter)
      }, (filter: SavedTaskFilter) => JSON.stringify(filter))
    }
    if (this.visibleProjects().length > 0) {
      this.sectionLabel('我的清单')
      ForEach(this.visibleProjects(), (project: TaskProject) => { this.projectItem(project) },
        (project: TaskProject) => JSON.stringify(project))
    }
  }

  build() {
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
              }, (category: TaskCategory) => JSON.stringify(category))
              if (!this.hidden.includes('system:all')) { this.allShortcut() }
            }.id(DRAWER_CATEGORY_ITEMS)
          }
          .id(DRAWER_CATEGORY_STRIP)
          .width('100%')
          .height(this.largeFont ? 92 : 72)
          .align(Alignment.Start)
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          ForEach(qhOrder('drawer'), (slot: string) => {
            if (slot === 'views') { this.taskViews() }
            else if (slot === 'lists') { this.listViews() }
            else {
              this.utilityViews()
            }
          }, (slot: string) => slot)
          Row().height(QhSpacing.xs)
        }
        .width('100%')
        .justifyContent(FlexAlign.Start)
        .padding({ left: 17, right: 17, top: 8 })
        .alignItems(HorizontalAlign.Start)
      }
      .align(Alignment.TopStart)
      // The drawer is rebuilt on every open, so the previous offset can only be restored
      // here; onDidScroll feeds changes back up for the next open.
      .onAppear(() => { this.scroller.scrollTo({ xOffset: 0, yOffset: this.scrollY }); })
      .onDidScroll(() => { this.onScrollY(this.scroller.offset()?.yOffset ?? 0); })
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius({ topRight: qhRole('drawer', 'drawer').radius, bottomRight: qhRole('drawer', 'drawer').radius })
  }
}

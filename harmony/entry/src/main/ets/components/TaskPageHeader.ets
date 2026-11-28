import { qhAppearance, qhRole } from '../theme/AppearanceTheme';
import {
  QhBorder,
  QhControl,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { TaskCategory, TaskProject, TaskTag } from '../data/TaskModels';
import { TaskFilterCriteria } from '../data/TaskFilterLogic';
import { QhChip, QhIconButton, QhTextButton } from './QhPrimitives';
import { QhMenu, QhMenuItem } from './QhMenu';
import { TaskFilterBar } from './TaskFilterBar';

export const TASK_MENU_TRIGGER: string = 'qh-task-menu';
export const TASK_SELECTION_HEADING: string = 'qh-task-selection-heading';

@ComponentV2
export struct TaskPageHeader {
  @Param page: string = '';
  @Provider('qhAppearancePage') appearancePage: string = '';

  aboutToAppear(): void { this.updateAppearancePage(); }

  @Monitor('page')
  updateAppearancePage(): void { this.appearancePage = this.page; }

  @Param searching: boolean = false;
  @Param inboxRail: boolean = false;
  @Param namedFilter: boolean = false;
  @Param title: string = '';
  @Param dateLabel: string = '';
  @Param pendingCount: number = 0;
  @Param showTodayMeta: boolean = false;
  @Param showFilter: boolean = false;
  @Param filterActive: boolean = false;
  @Param criteria: TaskFilterCriteria = new TaskFilterCriteria();
  @Param projects: TaskProject[] = [];
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param palette: string | undefined = undefined;
  @Param boardSelected: boolean = false;
  @Param showTemplates: boolean = false;
  @Param templateActions: boolean = false;
  @Param backLabel: string = '返回搜索';
  @Param backFocusId: string = '';
  @Param jumpActive: boolean = false;
  @Param actionsEnabled: boolean = true;
  @Param sortValue: string = '';
  @Param menuOpen: boolean = false;
  @Param choosing: boolean = false;
  @Param selectionCount: number = 0;
  @Param busy: boolean = false;
  @Event onCancelSelection: () => void = () => {};
  @Event onBoardSelected: (board: boolean) => void = (board: boolean) => {};
  @Event onSaveTemplate: () => void = () => {};
  @Event onApplyTemplate: () => void = () => {};
  @Event onBackToSearch: () => void = () => {};
  @Event onMenu: () => void = () => {};
  @Event onWeeklyReview: () => void = () => {};
  @Event onPlanToday: () => void = () => {};
  @Event onSearch: () => void = () => {};
  @Event onSelectTasks: () => void = () => {};
  @Event onSort: () => void = () => {};
  @Event onMenuVisibilityChange: (visible: boolean) => void = () => {};
  @Event onOpenFilter: () => void = () => {};

  private menuItems(): QhMenuItem[] {
    const items: QhMenuItem[] = [{
      id: 'select', label: '多选任务', icon: 'checklist', enabled: this.actionsEnabled,
      transfersFocus: true, action: () => { this.onSelectTasks(); }
    }];
    if (this.showTodayMeta && !this.searching) {
      items.unshift({ id: 'review', label: '每周回顾', icon: 'calendar', transfersFocus: true, action: this.onWeeklyReview });
    }
    if (this.showFilter && !this.searching) {
      items.unshift({ id: 'filter', label: this.namedFilter ? '编辑筛选器' : '筛选', icon: 'filter',
        transfersFocus: true, action: this.onOpenFilter });
    }
    if (this.sortValue.length > 0) {
      items.push({
        id: 'sort', label: '排序方式', icon: 'sort', value: this.sortValue, sectionStart: true,
        enabled: this.actionsEnabled, transfersFocus: true, action: () => { this.onSort(); }
      });
    }
    if (this.templateActions) {
      items.push({
        id: 'saveTemplate', label: '保存为模板', icon: 'list', enabled: this.actionsEnabled,
        sectionStart: true, transfersFocus: true, action: this.onSaveTemplate
      });
    }
    if (this.showTemplates) {
      items.push({
        id: 'applyTemplate', label: '清单模板', icon: 'folder_open', enabled: this.actionsEnabled,
        transfersFocus: true, action: this.onApplyTemplate
      });
    }
    return items;
  }

  build() {
    Column() {
      if (this.choosing) {
        Row() {
          Text(`已选 ${this.selectionCount} 项`)
            .id(TASK_SELECTION_HEADING)
            .focusable(true)
            .layoutWeight(1)
            .fontSize(QhType.titleLargeSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
            .accessibilityGroup(true)
          QhTextButton({
            label: '取消',
            dark: this.dark,
            isEnabled: !this.busy,
            onTap: this.onCancelSelection
          })
        }
        .width('100%')
        .height(QhControl.topBarHeight)
        .padding({ left: QhSpacing.lg, right: QhSpacing.xs })
        .alignItems(VerticalAlign.Center)
      } else {
        this.normalHeader()
      }
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole(this.appearancePage, 'top').radius)
  }

  @Builder
  normalHeader() {
    Row() {
      QhIconButton({
        icon: this.jumpActive ? 'arrow_back' : 'menu',
        label: this.jumpActive ? this.backLabel : '打开清单导航',
        focusId: this.backFocusId,
        dark: this.dark,
        iconColor: qhColors(this.dark).ink,
        iconSize: QhControl.iconLg,
        onTap: () => {
          if (this.jumpActive) { this.onBackToSearch(); } else { this.onMenu(); }
        }
      })
      Text(this.title)
        .layoutWeight(1)
        .fontSize(QhType.headlineSize)
        .lineHeight(QhType.headlineLine)
        .fontWeight(QhWeights.bold)
        .fontColor(qhColors(this.dark).ink)
        .maxLines(2)
        .textAlign(qhAppearance(this.appearancePage).layout('title') === 'centre' ? TextAlign.Center : TextAlign.Start)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      QhIconButton({
        icon: this.searching ? 'close' : 'search',
        label: this.searching ? '关闭搜索' : '搜索任务', focusId: 'qh-task-search',
        dark: this.dark,
        iconColor: qhColors(this.dark).ink,
        iconSize: QhControl.iconLg,
        onTap: () => {
          this.onSearch();
        }
      })
      QhMenu({
        triggerId: TASK_MENU_TRIGGER,
        triggerIconSize: QhControl.iconLg,
        dark: this.dark,
        largeFont: this.largeFont,
        palette: this.palette,
        items: this.menuItems(),
        open: this.menuOpen,
        onVisibilityChange: this.onMenuVisibilityChange
      })
    }
    .width('100%')
    .height(QhControl.topBarHeight)
    .padding({ left: QhSpacing.xxs, right: QhSpacing.xs })
    .alignItems(VerticalAlign.Center)
    if (this.showTodayMeta && !this.searching) {
      Row() {
        Text(this.dateLabel)
          .fontSize(QhType.labelLargeSize)
          .lineHeight(QhType.labelLargeLine)
          .fontColor(qhColors(this.dark).mutedStrong)
          .maxLines(1)
        Blank()
        Text(`${this.pendingCount} 项待完成`)
          .fontSize(QhType.labelMediumSize)
          .lineHeight(QhType.labelMediumLine)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(1)
        QhIconButton({ icon: 'event_note', label: '安排今天', dark: this.dark,
          onTap: this.onPlanToday })
      }
      .width('100%')
      .padding({
        left: QhSpacing.lg,
        right: QhSpacing.lg,
        bottom: 10
      })
      .alignItems(VerticalAlign.Center)
    }
    if (this.templateActions) {
      Flex({ wrap: FlexWrap.Wrap }) {
        QhChip({
          label: '列表', dark: this.dark, selected: !this.boardSelected,
          onTap: () => { this.onBoardSelected(false); }
        }).margin({ right: QhSpacing.xs })
        QhChip({
          label: '看板', dark: this.dark, selected: this.boardSelected,
          onTap: () => { this.onBoardSelected(true); }
        })
      }
      .width('100%')
      .padding({ left: QhSpacing.lg, bottom: QhSpacing.xs })
    }
    if (this.inboxRail && !this.searching) {
      TaskFilterBar({
        criteria: this.criteria,
        projects: this.projects,
        categories: this.categories,
        tags: this.tags,
        filterActive: this.filterActive,
        dark: this.dark,
        onOpen: () => {
          this.onOpenFilter();
        }
      })
    } else if (qhAppearance(this.appearancePage).layout('divider') === 'inset') {
      Row()
        .width('100%')
        .height(QhBorder.hairline)
        .backgroundColor(qhColors(this.dark).line)
    }
  }
}

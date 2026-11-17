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
import { QhIconButton } from './QhPrimitives';
import { TaskFilterBar } from './TaskFilterBar';

@ComponentV2
export struct TaskPageHeader {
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
  @Event onMenu: () => void = () => {};
  @Event onSearch: () => void = () => {};
  @Event onMore: () => void = () => {};
  @Event onOpenFilter: () => void = () => {};

  build() {
    Column() {
      Row() {
        QhIconButton({
          icon: 'menu',
          label: '打开清单导航',
          dark: this.dark,
          iconColor: qhColors(this.dark).ink,
          iconSize: QhControl.iconLg,
          onTap: () => {
            this.onMenu();
          }
        })
        Text(this.title)
          .layoutWeight(1)
          .fontSize(QhType.headlineSize)
          .lineHeight(QhType.headlineLine)
          .fontWeight(QhWeights.bold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        QhIconButton({
          icon: 'search',
          label: '搜索任务',
          dark: this.dark,
          iconColor: qhColors(this.dark).ink,
          iconSize: QhControl.iconLg,
          onTap: () => {
            this.onSearch();
          }
        })
        QhIconButton({
          icon: 'more_vertical',
          label: '更多操作',
          dark: this.dark,
          iconColor: qhColors(this.dark).ink,
          iconSize: QhControl.iconLg,
          onTap: () => {
            this.onMore();
          }
        })
      }
      .width('100%')
      .height(QhControl.topBarHeight)
      .padding({ left: QhSpacing.xxs, right: QhSpacing.xs })
      .alignItems(VerticalAlign.Center)
      if (this.showTodayMeta) {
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
        }
        .width('100%')
        .padding({
          left: QhSpacing.lg,
          right: QhSpacing.lg,
          bottom: 10
        })
        .alignItems(VerticalAlign.Center)
      }
      if (this.showFilter) {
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
      } else {
        Row()
          .width('100%')
          .height(QhBorder.hairline)
          .backgroundColor(qhColors(this.dark).line)
      }
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
  }
}

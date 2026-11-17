import { QhBorder, QhControl, QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import {
  filterCriteriaSummary,
  TaskFilterCriteria
} from '../data/TaskFilterLogic';
import { TaskCategory, TaskProject, TaskTag } from '../data/TaskModels';
import { QhFilterChip } from './QhPrimitives';

@ComponentV2
export struct TaskFilterBar {
  @Param criteria: TaskFilterCriteria = new TaskFilterCriteria();
  @Param projects: TaskProject[] = [];
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param filterActive: boolean = false;
  @Param dark: boolean = false;
  @Event onOpen: () => void = () => {};

  private summary(): string {
    return filterCriteriaSummary(this.criteria, this.projects, this.categories, this.tags);
  }

  build() {
    Row({ space: QhSpacing.xs }) {
      QhFilterChip({
        label: '筛选',
        leadingIcon: 'tune',
        selected: this.filterActive,
        compact: true,
        dark: this.dark,
        onTap: () => {
          this.onOpen();
        }
      })
      Text(this.summary())
        .layoutWeight(1)
        .fontSize(QhType.labelMediumSize)
        .lineHeight(QhType.labelMediumLine)
        .fontColor(qhColors(this.dark).mutedStrong)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(QhControl.taskFilterRailHeight)
    .padding({ left: QhSpacing.sm, right: QhSpacing.sm })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(qhColors(this.dark).surface)
    .border({
      width: { bottom: QhBorder.hairline },
      color: qhColors(this.dark).line
    })
  }
}

import { QhBorder, QhSpacing, qhColors } from '../theme/QinghuiTheme';
import {
  filterCriteriaSummary,
  SavedTaskFilter,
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
  @Param savedFilters: SavedTaskFilter[] = [];
  @Param activeFilterId: string = '';
  @Param dark: boolean = false;
  @Event onOpen: () => void = () => {};
  @Event onClear: () => void = () => {};
  @Event onApplySaved: (filter: SavedTaskFilter) => void = (filter: SavedTaskFilter) => {};

  private summary(): string {
    return filterCriteriaSummary(this.criteria, this.projects, this.categories, this.tags);
  }

  build() {
    Scroll() {
      Row({ space: QhSpacing.xs }) {
        QhFilterChip({
          label: '筛选',
          leadingIcon: 'tune',
          selected: !this.criteria.isDefault() || this.activeFilterId.length > 0,
          dark: this.dark,
          onTap: () => {
            this.onOpen();
          }
        })
        QhFilterChip({
          label: this.summary(),
          selected: false,
          dark: this.dark,
          onTap: () => {
            this.onOpen();
          }
        })
          .constraintSize({ maxWidth: 270 })
        if (!this.criteria.isDefault() || this.activeFilterId.length > 0) {
          QhFilterChip({
            label: '全部',
            leadingIcon: 'close',
            selected: false,
            dark: this.dark,
            onTap: () => {
              this.onClear();
            }
          })
        }
        ForEach(this.savedFilters, (filter: SavedTaskFilter) => {
          QhFilterChip({
            label: filter.name,
            selected: this.activeFilterId === filter.id,
            dark: this.dark,
            onTap: () => {
              this.onApplySaved(filter);
            }
          })
            .constraintSize({ maxWidth: 220 })
        }, (filter: SavedTaskFilter) => `${filter.id}-${filter.version}-${filter.updatedAt}`)
      }
      .width('100%')
      .height(56)
      .padding({ left: 14, right: 14 })
      .alignItems(VerticalAlign.Center)
      .justifyContent(FlexAlign.Start)
    }
    .width('100%')
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor(qhColors(this.dark).surface)
    .border({
      width: { bottom: QhBorder.hairline },
      color: qhColors(this.dark).line
    })
  }
}

import { QhFormHost } from './QhFormHost';
import { qhFormColumn } from './QhFormLayout';
import { qhAppearance, qhOrder, qhRole } from '../theme/AppearanceTheme';
import {
  QhBorder,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import { TaskCategory, TaskPriority, TaskProject, TaskTag } from '../data/TaskModels';
import { QhButton, QhChip, QhFilterChip, QhIconButton, QhTextButton } from './QhPrimitives';

export class ContextFilterSelection {
  categoryIds: string[];
  projectId: string;
  tagId: string;
  priority: string;

  constructor(categoryIds: string[], projectId: string, tagId: string, priority: string = 'all') {
    this.categoryIds = categoryIds.slice();
    this.projectId = projectId;
    this.tagId = tagId;
    this.priority = priority;
  }

  isDefault(): boolean {
    return this.categoryIds.length === 0 &&
      this.projectId === 'all' &&
      this.tagId === 'all' && this.priority === 'all';
  }
}

@ComponentV2
export struct ContextFilterSheet {
  @Provider('qhAppearancePage') appearancePage: string = 'matrix';
  @Param selectedPriority: string = 'all';
  @Local priority: string = 'all';

  private rows(): boolean {
    return qhAppearance(this.appearancePage).layout('options') === 'rows';
  }

  @Param titleFocusId: string = '';
  @Param dark: boolean = false;
  @Param largeFont: boolean = false;
  @Param categories: TaskCategory[] = [];
  @Param projects: TaskProject[] = [];
  @Param tags: TaskTag[] = [];
  @Param selectedCategoryIds: string[] = [];
  @Param selectedProjectId: string = 'all';
  @Param selectedTagId: string = 'all';
  @Param showPriority: boolean = true;
  @Event onClose: () => void = () => {};
  @Event onApply: (selection: ContextFilterSelection) => void =
    (selection: ContextFilterSelection) => {};
  @Local categoryIds: string[] = [];
  @Local projectId: string = 'all';
  @Local tagId: string = 'all';

  aboutToAppear(): void {
    this.appearancePage = this.showPriority ? 'matrix' : 'calendar';
    this.priority = this.selectedPriority;
    this.categoryIds = this.selectedCategoryIds.slice();
    this.projectId = this.selectedProjectId;
    this.tagId = this.selectedTagId;
  }

  private toggleCategory(categoryId: string): void {
    const next = this.categoryIds.includes(categoryId)
      ? this.categoryIds.filter((id: string) => id !== categoryId) : this.categoryIds.concat([categoryId]);
    this.categoryIds = this.categories.length > 0 && this.categories.every((category: TaskCategory) => next.includes(category.id))
      ? [] : next;
  }

  private clearAll(): void {
    this.categoryIds = [];
    this.projectId = 'all';
    this.tagId = 'all';
    this.priority = 'all';
  }

  private apply(): void {
    this.onApply(new ContextFilterSelection(
      this.categoryIds,
      this.projectId,
      this.tagId,
      this.priority
    ));
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .width('100%')
      .fontSize(QhType.labelLargeSize)
      .lineHeight(QhType.labelLargeLine)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).mutedStrong)
  }

  @Builder
  choiceChip(label: string, selected: () => boolean, onTap: () => void) {
    if (this.rows()) {
      QhChip({ label: label, selected: selected(), dark: this.dark, outlined: true, onTap: onTap })
        .margin({ bottom: QhSpacing.xxs })
    } else {
      QhFilterChip({ label: label, selected: selected(), dark: this.dark, onTap: onTap })
        .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
    }
  }

  @Builder
  categorySection() {
    Column({ space: QhSpacing.xxs }) {
      this.sectionTitle('来源/分类')
      Flex({ wrap: FlexWrap.Wrap }) {
        this.choiceChip('全部来源', () => this.categoryIds.length === 0, () => {
          this.categoryIds = [];
        })
        ForEach(this.categories, (category: TaskCategory) => {
          this.choiceChip(
            category.name,
            () => this.categoryIds.indexOf(category.id) >= 0,
            () => {
              this.toggleCategory(category.id);
            }
          )
        }, (category: TaskCategory) => category.id)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  projectSection() {
    Column({ space: QhSpacing.xxs }) {
      this.sectionTitle('清单')
      Flex({ wrap: FlexWrap.Wrap }) {
        this.choiceChip('全部清单', () => this.projectId === 'all', () => {
          this.projectId = 'all';
        })
        ForEach(this.projects, (project: TaskProject) => {
          this.choiceChip(
            project.archived ? `${project.name}（已归档）` : project.name,
            () => this.projectId === project.id,
            () => {
              this.projectId = project.id;
            }
          )
        }, (project: TaskProject) => project.id)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  tagSection() {
    Column({ space: QhSpacing.xxs }) {
      this.sectionTitle('标签')
      Flex({ wrap: FlexWrap.Wrap }) {
        this.choiceChip('全部标签', () => this.tagId === 'all', () => {
          this.tagId = 'all';
        })
        ForEach(this.tags, (tag: TaskTag) => {
          this.choiceChip(
            `#${tag.name}`,
            () => this.tagId === tag.id,
            () => {
              this.tagId = tag.id;
            }
          )
        }, (tag: TaskTag) => tag.id)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  prioritySection() {
    Column({ space: QhSpacing.xxs }) {
      this.sectionTitle('优先级')
      Flex({ wrap: FlexWrap.Wrap }) {
        this.choiceChip('全部优先级', () => this.priority === 'all', () => { this.priority = 'all'; })
        ForEach([TaskPriority.high, TaskPriority.medium, TaskPriority.low, TaskPriority.none], (priority: string) => {
          this.choiceChip(TaskPriority.label(priority), () => this.priority === priority, () => { this.priority = priority; })
        }, (priority: string) => priority)
      }
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  filterActions() {
    Column() {
      Row()
        .width('100%')
        .height(QhBorder.hairline)
        .backgroundColor(qhColors(this.dark).line)
      Row({ space: QhSpacing.xs }) {
        QhTextButton({
          label: '清除筛选',
          dark: this.dark,
          onTap: () => {
            this.clearAll();
          }
        })
        Blank()
        QhButton({
          label: '应用',
          tone: 'primary',
          dark: this.dark,
          onTap: () => {
            this.apply();
          }
        })
      }
      .width('100%')
      .padding({ top: QhSpacing.sm })
      .alignItems(VerticalAlign.Center)
    }.width('100%').flexShrink(0)
  }

  @Builder
  sheetPanel() {
    Flex(qhFormColumn()) {
      Row() {
        Row()
          .width(38)
          .height(4)
          .borderRadius(2)
          .backgroundColor(qhColors(this.dark).line)
        Blank()
        QhIconButton({
          icon: 'close',
          label: '关闭筛选',
          dark: this.dark,
          onTap: () => {
            this.onClose();
          }
        })
      }
      .width('100%')
      .height(44)
      .flexShrink(0)
      .alignItems(VerticalAlign.Center)
      Text('筛选')
        .id(this.titleFocusId)
        .focusable(this.titleFocusId.length > 0)
        .width('100%')
        .flexShrink(0)
        .fontSize(QhType.titleLargeSize)
        .lineHeight(QhType.titleLargeLine)
        .fontWeight(QhWeights.bold)
        .fontColor(qhColors(this.dark).ink)
      if (qhAppearance(this.appearancePage).layout('actions') === 'top') { this.filterActions() }
      Scroll() {
        Column({ space: QhSpacing.md }) {
          this.categorySection()
          ForEach(qhOrder('filter'), (slot: string) => {
            if (slot === 'project') { this.projectSection() }
            else if (slot === 'tag') { this.tagSection() }
            else if (slot === 'priority' && this.showPriority) { this.prioritySection() }
          }, (slot: string) => slot)
          Row().height(QhSpacing.xs)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .flexShrink(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      if (qhAppearance(this.appearancePage).layout('actions') !== 'top') { this.filterActions() }
    }
    .width('100%')
    .height('auto')
    .constraintSize({ maxHeight: '84%' })
    .padding({
      left: QhSpacing.lg,
      right: QhSpacing.lg,
      top: QhSpacing.xs,
      bottom: QhSpacing.xxl
    })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius({ topLeft: qhRole(this.appearancePage, 'sheet').radius,
      topRight: qhRole(this.appearancePage, 'sheet').radius })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      QhFormHost({ presentation: 'sheet', dismissOnBackdrop: false, page: this.appearancePage, dark: this.dark, customPanel: true,
        initialFocusId: this.titleFocusId, onDismiss: this.onClose, body: () => { this.sheetPanel() } })
    }
    .width('100%')
    .height('100%')
  }
}

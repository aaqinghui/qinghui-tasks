import { ChildNavigation } from './QhChildNavigation';
import { QhChip } from './QhPrimitives';
import { qhAppearance, qhRole } from '../theme/AppearanceTheme';
import {
  QhBorder,
  QhMotion,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import {
  isValidFilterName,
  normalizeFilterName,
  SavedTaskFilter,
  TASK_FILTER_ALL,
  TaskFilterCriteria,
  TaskFilterDateScope
} from '../data/TaskFilterLogic';
import {
  TaskCategory,
  TaskPriority,
  TaskProject,
  TaskTag
} from '../data/TaskModels';
import { QhDialog } from './QhFeedback';
import {
  QhButton,
  QhFilterChip,
  QhIconButton,
  QhSwitch,
  QhTextButton,
  QhTextField
} from './QhPrimitives';

export class TaskFilterOption {
  value: string;
  label: string;

  constructor(value: string, label: string) {
    this.value = value;
    this.label = label;
  }
}

@ComponentV2
struct TaskFilterOptions {
  @Consumer('qhAppearancePage') appearancePage: string = '';

  private rows(): boolean { return qhAppearance(this.appearancePage).layout('options') === 'rows'; }
  @Param options: TaskFilterOption[] = [];
  @Param selectedValue: string = '';
  @Param dark: boolean = false;
  @Event onSelect: (value: string) => void = (value: string) => {};

  build() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.options, (option: TaskFilterOption) => {
        if (this.rows()) {
          QhChip({ label: option.label, selected: this.selectedValue === option.value, dark: this.dark,
            outlined: true, onTap: () => { this.onSelect(option.value); } })
            .margin({ bottom: QhSpacing.xxs })
        } else {
          QhFilterChip({
            label: option.label,
            selected: this.selectedValue === option.value,
            dark: this.dark,
            onTap: () => {
              this.onSelect(option.value);
            }
          })
            .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
        }
      }, (option: TaskFilterOption) => option.value)
    }
    .width('100%')
  }
}

@ComponentV2
export struct TaskFilterSheet {
  @Consumer('qhChildNavigation') childNavigation: ChildNavigation = new ChildNavigation();
  private closeLayer: () => void = () => { this.onClose(); };
  aboutToDisappear(): void { this.childNavigation.removeLayer(this.closeLayer); }

  @Param page: string = 'manage';
  @Provider('qhAppearancePage') appearancePage: string = 'manage';
  @Param dark: boolean = false;
  @Param criteria: TaskFilterCriteria = new TaskFilterCriteria();
  @Param activeFilter: SavedTaskFilter = new SavedTaskFilter('', '');
  @Param hasActiveFilter: boolean = false;
  @Param projects: TaskProject[] = [];
  @Param categories: TaskCategory[] = [];
  @Param tags: TaskTag[] = [];
  @Param inboxOnly: boolean = false;
  @Param showSave: boolean = true;
  @Param showApply: boolean = true;
  @Param initialName: string = '';
  @Event onClose: () => void = () => {};
  @Event onApply: (criteria: TaskFilterCriteria) => void =
    (criteria: TaskFilterCriteria) => {};
  @Event onSave: (name: string, criteria: TaskFilterCriteria) => void =
    (name: string, criteria: TaskFilterCriteria) => {};
  @Event onDelete: () => void = () => {};
  @Local projectId: string = TASK_FILTER_ALL;
  @Local categoryId: string = TASK_FILTER_ALL;
  @Local tagId: string = TASK_FILTER_ALL;
  @Local priority: string = TASK_FILTER_ALL;
  @Local dateScope: string = TaskFilterDateScope.all;
  @Local includeCompleted: boolean = false;
  @Local name: string = '';
  @Local localError: string = '';
  @Local confirmDelete: boolean = false;

  aboutToAppear(): void {
    this.childNavigation.addLayer(this.closeLayer);
    this.appearancePage = this.page;
    this.resetFromProps();
  }

  private resetFromProps(): void {
    this.projectId = this.inboxOnly ? 'inbox' : this.criteria.projectId;
    this.categoryId = this.criteria.categoryId;
    this.tagId = this.criteria.tagId;
    this.priority = this.criteria.priority;
    this.dateScope = this.criteria.dateScope;
    this.includeCompleted = this.criteria.includeCompleted;
    this.name = this.initialName.length > 0
      ? this.initialName
      : (this.hasActiveFilter ? this.activeFilter.name : '');
    this.localError = '';
  }

  private currentCriteria(): TaskFilterCriteria {
    return new TaskFilterCriteria(
      this.projectId,
      this.categoryId,
      this.tagId,
      this.priority,
      this.dateScope,
      this.includeCompleted
    );
  }

  private resetCriteria(): void {
    this.projectId = this.inboxOnly ? 'inbox' : TASK_FILTER_ALL;
    this.categoryId = TASK_FILTER_ALL;
    this.tagId = TASK_FILTER_ALL;
    this.priority = TASK_FILTER_ALL;
    this.dateScope = TaskFilterDateScope.all;
    this.includeCompleted = false;
    this.localError = '';
  }

  private submitSave(): void {
    const normalized = normalizeFilterName(this.name);
    if (!isValidFilterName(normalized)) {
      this.localError = normalized.length === 0
        ? '筛选器名称不能为空'
        : '筛选器名称最多 40 个字';
      return;
    }
    this.localError = '';
    this.onSave(normalized, this.currentCriteria());
  }

  private title(): string {
    if (!this.showApply) {
      return this.hasActiveFilter ? '编辑筛选器' : '新建筛选器';
    }
    return '筛选任务';
  }

  private projectFilterOptions(): TaskFilterOption[] {
    const options: TaskFilterOption[] = [new TaskFilterOption(TASK_FILTER_ALL, '全部')];
    this.projects.forEach((project: TaskProject) => {
      options.push(new TaskFilterOption(
        project.id,
        project.archived ? `${project.name}（已归档）` : project.name
      ));
    });
    return options;
  }

  private categoryFilterOptions(): TaskFilterOption[] {
    const options: TaskFilterOption[] = [new TaskFilterOption(TASK_FILTER_ALL, '全部')];
    this.categories.forEach((category: TaskCategory) => {
      options.push(new TaskFilterOption(category.id, category.name));
    });
    return options;
  }

  private tagFilterOptions(): TaskFilterOption[] {
    const options: TaskFilterOption[] = [new TaskFilterOption(TASK_FILTER_ALL, '全部')];
    this.tags.forEach((tag: TaskTag) => {
      options.push(new TaskFilterOption(tag.id, `#${tag.name}`));
    });
    return options;
  }

  private priorityFilterOptions(): TaskFilterOption[] {
    return [
      new TaskFilterOption(TASK_FILTER_ALL, '全部'),
      new TaskFilterOption(TaskPriority.high, '高'),
      new TaskFilterOption(TaskPriority.medium, '中'),
      new TaskFilterOption(TaskPriority.low, '低'),
      new TaskFilterOption(TaskPriority.none, '无')
    ];
  }

  private dateFilterOptions(): TaskFilterOption[] {
    return [
      new TaskFilterOption(TaskFilterDateScope.all, '全部'),
      new TaskFilterOption(TaskFilterDateScope.today, '今天'),
      new TaskFilterOption(TaskFilterDateScope.overdue, '已逾期'),
      new TaskFilterOption(TaskFilterDateScope.next7Days, '未来 7 天'),
      new TaskFilterOption(TaskFilterDateScope.noDate, '无日期')
    ];
  }

  @Builder
  filterTitle(title: string) {
    Text(title)
      .width('100%')
      .fontSize(QhType.labelLargeSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).mutedStrong)
  }

  @Builder
  completedOption() {
    Row({ space: QhSpacing.sm }) {
      Column({ space: 2 }) {
        Text('显示已完成')
          .width('100%')
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        Text('默认只显示未完成任务，已完成显示策略仍会生效')
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      QhSwitch({
        checked: this.includeCompleted,
        dark: this.dark,
        onCheckedChange: (checked: boolean) => {
          this.includeCompleted = checked;
        }
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  nameField() {
    Column({ space: QhSpacing.xxs }) {
      QhTextField({
        value: this.name,
        label: '筛选器名称',
        placeholder: '例如：本周工作重点',
        helper: `${this.name.length}/40`,
        dark: this.dark,
        isError: this.localError.length > 0,
        onValueChange: (value: string) => {
          this.name = value.substring(0, 40);
          this.localError = '';
        }
      })
      if (this.localError.length > 0) {
        Text(this.localError)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).highRed)
      }
    }
    .width('100%')
  }

  @Builder
  footerActions() {
    Column({ space: QhSpacing.xs }) {
      Row() {
        QhTextButton({
          label: '重置',
          dark: this.dark,
          onTap: () => {
            this.resetCriteria();
          }
        })
        Blank()
        QhTextButton({
          label: '取消',
          dark: this.dark,
          onTap: () => {
            this.onClose();
          }
        })
      }
      .width('100%')
      Row({ space: QhSpacing.xs }) {
        if (this.showApply) {
          QhButton({
            label: '应用',
            tone: 'secondary',
            dark: this.dark,
            onTap: () => {
              this.onApply(this.currentCriteria());
            }
          })
        }
        if (this.showSave) {
          Blank()
          QhButton({
            label: this.hasActiveFilter && !this.showApply ? '保存修改' : '保存筛选器',
            tone: 'primary',
            dark: this.dark,
            isEnabled: this.name.trim().length > 0,
            onTap: () => {
              this.submitSave();
            }
          })
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding({ top: QhSpacing.xs })
  }

  @Builder
  sheetPanel() {
    Column() {
      Row() {
        Row()
          .width(38)
          .height(4)
          .borderRadius(2)
          .backgroundColor(qhColors(this.dark).line)
        Blank()
        if (this.hasActiveFilter) {
          QhIconButton({
            icon: 'delete',
            label: '删除筛选器',
            dark: this.dark,
            onTap: () => {
              this.confirmDelete = true;
            }
          })
        }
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
      .height(48)
      .alignItems(VerticalAlign.Center)
      Text(this.title())
        .width('100%')
        .fontSize(QhType.titleLargeSize)
        .fontWeight(QhWeights.bold)
        .fontColor(qhColors(this.dark).ink)
        .margin({ bottom: QhSpacing.xs })
      Scroll() {
        Column({ space: QhSpacing.sm }) {
          if (this.showSave) { this.nameField() }
          if (!this.inboxOnly) {
            Column({ space: QhSpacing.xxs }) {
              this.filterTitle('清单')
              TaskFilterOptions({
                options: this.projectFilterOptions(),
                selectedValue: this.projectId,
                dark: this.dark,
                onSelect: (value: string) => {
                  this.projectId = value;
                }
              })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          Column({ space: QhSpacing.xxs }) {
            this.filterTitle('分类')
            TaskFilterOptions({
              options: this.categoryFilterOptions(),
              selectedValue: this.categoryId,
              dark: this.dark,
              onSelect: (value: string) => {
                this.categoryId = value;
              }
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          Column({ space: QhSpacing.xxs }) {
            this.filterTitle('标签')
            TaskFilterOptions({
              options: this.tagFilterOptions(),
              selectedValue: this.tagId,
              dark: this.dark,
              onSelect: (value: string) => {
                this.tagId = value;
              }
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          Column({ space: QhSpacing.xxs }) {
            this.filterTitle('优先级')
            TaskFilterOptions({
              options: this.priorityFilterOptions(),
              selectedValue: this.priority,
              dark: this.dark,
              onSelect: (value: string) => {
                this.priority = value;
              }
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          Column({ space: QhSpacing.xxs }) {
            this.filterTitle('日期')
            TaskFilterOptions({
              options: this.dateFilterOptions(),
              selectedValue: this.dateScope,
              dark: this.dark,
              onSelect: (value: string) => {
                this.dateScope = value;
              }
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          this.completedOption()
          Row().height(QhSpacing.xs)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      Row()
        .width('100%')
        .height(QhBorder.hairline)
        .backgroundColor(qhColors(this.dark).line)
      this.footerActions()
    }
    .width('100%')
    .height('90%')
    .padding({
      left: QhSpacing.lg,
      right: QhSpacing.lg,
      top: QhSpacing.xs,
      bottom: QhSpacing.sm
    })
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius({ topLeft: qhRole(this.appearancePage, 'sheet').radius,
      topRight: qhRole(this.appearancePage, 'sheet').radius })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.onClose();
        })
      this.sheetPanel()
      if (this.confirmDelete) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(qhColors(this.dark).scrim)
            .onClick(() => {
              this.confirmDelete = false;
            })
          QhDialog({
            dark: this.dark,
            title: '删除筛选器？',
            body: `将删除“${this.name.trim()}”，界面会立即隐藏，删除标记会保留供后续同步。`,
            confirmLabel: '删除',
            cancelLabel: '取消',
            onCancel: () => {
              this.confirmDelete = false;
            },
            onConfirm: () => {
              this.confirmDelete = false;
              this.onDelete();
            }
          })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
    .transition(
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ y: 40 }))
        .animation({ duration: QhMotion.sheetMs, curve: Curve.FastOutSlowIn })
    )
  }
}

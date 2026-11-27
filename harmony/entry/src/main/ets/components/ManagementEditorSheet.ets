import { QhFormHost } from './QhFormHost';
import {
  QhBorder,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors,
  qhWithAlpha
} from '../theme/QinghuiTheme';
import { TaskProject } from '../data/TaskModels';
import {
  CATEGORY_COLORS,
  CATEGORY_ICON_GROUPS,
  CategoryIconGroup,
  CategoryIconOption,
  ManagementSection
} from '../data/TaskManagementLogic';
import { QH_PROJECT_COLORS } from '../data/ColorPalettes';
import { QhChip, QhTextField } from './QhPrimitives';

@ComponentV2
export struct ManagementEditorSheet {
  @Param dark: boolean = false;
  @Param section: string = ManagementSection.lists;
  @Param isNew: boolean = true;
  @Param initialName: string = '';
  @Param initialColor: string = CATEGORY_COLORS[0];
  @Param initialIcon: string = '';
  @Param initialProjectId: string = 'inbox';
  @Param projects: TaskProject[] = [];
  @Param returnFocusId: string = '';
  @Param busy: boolean = false;
  @Param error: string = '';
  @Event onClose: () => void = () => {};
  @Event onSave: (name: string, color: string, icon: string, projectId: string) => void =
    (name: string, color: string, icon: string, projectId: string) => {};
  @Local name: string = '';
  @Local color: string = CATEGORY_COLORS[0];
  @Local icon: string = '';
  @Local projectId: string = 'inbox';
  @Local localError: string = '';

  aboutToAppear(): void {
    this.name = this.initialName;
    this.color = this.initialColor;
    this.icon = this.initialIcon;
    this.projectId = this.initialProjectId;
  }

  private title(): string {
    if (this.section === ManagementSection.categories) {
      return this.isNew ? '新建分类' : '编辑分类';
    }
    if (this.section === ManagementSection.tags) {
      return this.isNew ? '新建标签' : '重命名标签';
    }
    return this.isNew ? '新建清单' : '编辑清单';
  }

  private submit(): void {
    if (this.name.trim().length === 0) {
      this.localError = '名称不能为空';
      return;
    }
    this.localError = '';
    this.onSave(
      this.name,
      this.color,
      this.icon,
      this.projectId
    );
  }

  @Builder
  colorChoice(color: string) {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(color)
      if (this.color === color) {
        Text('✓')
          .fontSize(16)
          .fontWeight(QhWeights.bold)
          .fontColor(qhColors(this.dark).onPrimary)
      }
    }
    .width(48)
    .height(48)
    .borderRadius(24)
    .backgroundColor(qhWithAlpha(color, '18'))
    .border({
      width: this.color === color ? QhBorder.selected : QhBorder.hairline,
      color: this.color === color ? color : qhColors(this.dark).line
    })
    .onClick(() => {
      this.color = color;
    })
    .accessibilityText(`选择${this.section === ManagementSection.categories ? '分类' : '清单'}颜色 ${color}`)
  }

  @Builder
  iconChoice(option: CategoryIconOption) {
    Column({ space: 2 }) {
      Text(option.symbol)
        .fontSize(24)
      Text(option.label)
        .fontSize(QhType.labelMediumSize)
        .fontColor(qhColors(this.dark).muted)
    }
    .width(62)
    .height(62)
    .justifyContent(FlexAlign.Center)
    .borderRadius(QhRadius.md)
    .backgroundColor(this.icon === option.symbol
      ? qhColors(this.dark).primarySoft
      : qhColors(this.dark).canvas)
    .border({
      width: this.icon === option.symbol ? QhBorder.selected : QhBorder.hairline,
      color: this.icon === option.symbol ? qhColors(this.dark).primary : qhColors(this.dark).line
    })
    .onClick(() => {
      this.icon = option.symbol;
    })
    .accessibilityText(`选择图标 ${option.label}`)
  }

  @Builder
  colorFields(colors: string[]) {
    Text('颜色')
      .width('100%')
      .fontSize(QhType.titleSmallSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).ink)
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(colors, (color: string) => {
        this.colorChoice(color)
      }, (color: string) => color)
    }
    .width('100%')
  }

  @Builder
  categoryFields() {
    this.colorFields(CATEGORY_COLORS)
    Text('内置图标')
      .width('100%')
      .fontSize(QhType.titleSmallSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).ink)
    Scroll() {
      Column({ space: QhSpacing.xs }) {
        if (this.icon && !CATEGORY_ICON_GROUPS.some((group: CategoryIconGroup) =>
          group.options.some((item: CategoryIconOption) => item.symbol === this.icon))) {
          this.iconChoice(new CategoryIconOption(this.icon, '当前图标'))
        }
        ForEach(CATEGORY_ICON_GROUPS, (group: CategoryIconGroup) => {
          Column({ space: QhSpacing.xs }) {
            Text(group.title)
              .width('100%')
              .fontSize(QhType.labelLargeSize)
              .fontColor(qhColors(this.dark).mutedStrong)
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(group.options, (option: CategoryIconOption) => {
                this.iconChoice(option)
              }, (option: CategoryIconOption) => option.symbol)
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }, (group: CategoryIconGroup) => group.title)
        QhChip({ label: '不使用图标', selected: !this.icon, dark: this.dark, onTap: () => { this.icon = ''; } })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.width('100%').constraintSize({ maxHeight: 228 })
  }

  @Builder
  tagProjectFields() {
    Text('所属清单')
      .width('100%')
      .fontSize(QhType.titleSmallSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).ink)
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.projects, (project: TaskProject) => {
        QhChip({
          label: project.id === 'inbox' ? '收集箱' : project.name,
          selected: this.projectId === project.id,
          dark: this.dark,
          onTap: () => {
            this.projectId = project.id;
          }
        })
          .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
      }, (project: TaskProject) => project.id)
    }
    .width('100%')
  }

  @Builder
  fields() {
    Column({ space: QhSpacing.sm }) {
      QhTextField({
        focusId: 'manage-edit-name', value: this.name, label: ManagementSection.label(this.section) + '名称',
        placeholder: this.section === ManagementSection.tags ? '例如：等待回复' : '输入名称',
        dark: this.dark, isError: !!(this.localError || this.error),
        onValueChange: (value: string) => { this.name = value; this.localError = ''; }
      })
      if (this.localError || this.error) {
        Text(this.localError || this.error).width('100%').fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).highRed)
      }
      if (this.section === ManagementSection.categories) {
        this.categoryFields()
      } else if (this.section === ManagementSection.lists && !this.isNew) {
        this.colorFields(QH_PROJECT_COLORS)
      } else if (this.section === ManagementSection.tags && this.isNew) {
        this.tagProjectFields()
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    QhFormHost({ presentation: 'dialog', page: 'manage', dark: this.dark, title: this.title(),
      primaryLabel: this.isNew ? '创建' : '保存', primaryEnabled: !this.busy && this.name.trim().length > 0,
      onPrimary: () => { this.submit(); }, onDismiss: this.onClose,
      initialFocusId: 'manage-edit-name', returnFocusId: this.returnFocusId, body: () => { this.fields() } })
  }
}

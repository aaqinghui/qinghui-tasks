import { ChildNavigation } from './QhChildNavigation';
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
import { QhButton, QhChip, QhIconButton, QhTextField } from './QhPrimitives';

@ComponentV2
export struct ManagementEditorSheet {
  @Consumer('qhChildNavigation') childNavigation: ChildNavigation = new ChildNavigation();
  private closeLayer: () => void = () => { this.onClose(); };
  aboutToDisappear(): void { this.childNavigation.removeLayer(this.closeLayer); }

  @Param dark: boolean = false;
  @Param section: string = ManagementSection.lists;
  @Param isNew: boolean = true;
  @Param initialName: string = '';
  @Param initialColor: string = CATEGORY_COLORS[0];
  @Param initialIcon: string = '';
  @Param initialProjectId: string = 'inbox';
  @Param projects: TaskProject[] = [];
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
    this.childNavigation.addLayer(this.closeLayer);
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
    return this.isNew ? '新建清单' : '重命名清单';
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
    .accessibilityText(`选择分类颜色 ${color}`)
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
  categoryFields() {
    Text('颜色')
      .width('100%')
      .fontSize(QhType.titleSmallSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).ink)
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(CATEGORY_COLORS, (color: string) => {
        this.colorChoice(color)
      }, (color: string) => color)
    }
    .width('100%')
    Text('内置图标')
      .width('100%')
      .fontSize(QhType.titleSmallSize)
      .fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).ink)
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

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.onClose();
        })
      Column() {
        Row() {
          Row()
            .width(38)
            .height(4)
            .borderRadius(2)
            .backgroundColor(qhColors(this.dark).line)
          Blank()
          QhIconButton({
            icon: 'close',
            label: '关闭编辑',
            dark: this.dark,
            onTap: () => {
              this.onClose();
            }
          })
        }
        .width('100%')
        .height(QhSpacing.xl)
        .alignItems(VerticalAlign.Center)
        Text(this.title())
          .width('100%')
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.bold)
          .fontColor(qhColors(this.dark).ink)
        QhTextField({
          value: this.name,
          label: '名称',
          placeholder: this.section === ManagementSection.tags ? '例如：等待回复' : '输入名称',
          dark: this.dark,
          isError: (this.localError.length > 0 || this.error.length > 0),
          onValueChange: (value: string) => {
            this.name = value;
            this.localError = '';
          }
        })
        if (this.localError.length > 0 || this.error.length > 0) {
          Text(this.localError.length > 0 ? this.localError : this.error)
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).highRed)
        }
        Scroll() {
          Column({ space: QhSpacing.sm }) {
            if (this.section === ManagementSection.categories) {
              this.categoryFields()
            } else if (this.section === ManagementSection.tags) {
              this.tagProjectFields()
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        Row({ space: QhSpacing.xs }) {
          QhButton({
            label: '取消',
            tone: 'secondary',
            dark: this.dark,
            onTap: () => {
              this.onClose();
            }
          })
          Blank()
          QhButton({
            label: '保存',
            tone: 'primary',
            dark: this.dark,
            isEnabled: this.name.trim().length > 0,
            onTap: () => {
              this.submit();
            }
          })
        }
        .width('100%')
      }
      .width('100%')
      .height('78%')
      .padding({
        left: QhSpacing.lg,
        right: QhSpacing.lg,
        top: QhSpacing.xs,
        bottom: QhSpacing.lg
      })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: QhRadius.xl, topRight: QhRadius.xl })
    }
    .width('100%')
    .height('100%')
  }
}

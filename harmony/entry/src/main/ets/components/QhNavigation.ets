import { QhBorder, QhColors, QhControl, QhMotion, QhRadius, QhSpacing, QhType, QhWeights,
  qhColors } from '../theme/QinghuiTheme';
import { QhIcon } from './QhIcon';
import { QhIconButton } from './QhPrimitives';

@ComponentV2
export struct QhTopBar {
  @Param title: string = '';
  @Param subtitle: string = '';
  @Param metaLabel: string = '';
  @Param dark: boolean = false;
  @Param showBack: boolean = false;
  @Param showMenu: boolean = false;
  @Param showSearch: boolean = true;
  @Param showMore: boolean = true;
  @Param showAdd: boolean = false;
  @Param moreBadge: boolean = false;
  @Param minHeight: number = QhControl.topBarHeight;
  @Param iconColor: string = '';
  @Param boldTitle: boolean = false;
  @Param showDivider: boolean = true;
  @Param subtitleSmall: boolean = false;
  @Event onBack: () => void = () => {};
  @Event onMenu: () => void = () => {};
  @Event onSearch: () => void = () => {};
  @Event onMore: () => void = () => {};
  @Event onAdd: () => void = () => {};
  @BuilderParam trailingAction: () => void = this.emptyAction;

  @Builder
  emptyAction() {}

  build() {
    Column() {
      Row({ space: QhSpacing.xs }) {
        if (this.showBack) {
          QhIconButton({
            icon: 'arrow_back',
            dark: this.dark,
            iconColor: this.iconColor,
            onTap: () => {
              this.onBack();
            }
          })
        } else if (this.showMenu) {
          QhIconButton({
            icon: 'menu',
            dark: this.dark,
            iconColor: this.iconColor,
            onTap: () => {
              this.onMenu();
            }
          })
        } else {
          Stack({ alignContent: Alignment.Center }) {
            QhIcon({ name: 'check', color: qhColors(this.dark).primary, iconSize: 18 })
          }
          .width(34)
          .height(34)
          .borderRadius(10)
          .backgroundColor(qhColors(this.dark).primarySoft)
          .margin({ left: QhSpacing.xxs })
        }
        Column({ space: 1 }) {
          Text(this.title)
            .fontSize(QhType.headlineSize)
            .lineHeight(QhType.headlineLine)
            .fontWeight(this.boldTitle ? QhWeights.bold : QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
            .minFontSize(18)
            .maxFontSize(QhType.headlineSize)
            .maxLines(1)
          if (this.subtitle.length > 0) {
            Text(this.subtitle)
              .fontSize(this.subtitleSmall ? QhType.labelMediumSize : QhType.labelLargeSize)
              .lineHeight(this.subtitleSmall ? QhType.labelMediumLine : QhType.labelLargeLine)
              .fontColor(qhColors(this.dark).mutedStrong)
              .minFontSize(10)
              .maxFontSize(this.subtitleSmall ? QhType.labelMediumSize : QhType.labelLargeSize)
              .maxLines(1)
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (this.metaLabel.length > 0) {
          Text(this.metaLabel)
            .fontSize(QhType.labelLargeSize)
            .fontWeight(QhWeights.medium)
            .fontColor(qhColors(this.dark).mutedStrong)
            .maxLines(1)
        }
        if (this.showSearch) {
          QhIconButton({
            icon: 'search',
            dark: this.dark,
            iconColor: this.iconColor,
            onTap: () => {
              this.onSearch();
            }
          })
        }
        if (this.showMore) {
          Stack({ alignContent: Alignment.TopEnd }) {
            QhIconButton({
              icon: 'more_vertical',
              dark: this.dark,
              iconColor: this.iconColor,
              onTap: () => {
                this.onMore();
              }
            })
            if (this.moreBadge) {
              Row()
                .width(7)
                .height(7)
                .borderRadius(4)
                .backgroundColor(qhColors(this.dark).primary)
                .margin({ top: 9, right: 9 })
                .accessibilityText('筛选已启用')
            }
          }
        }
        this.trailingAction()
        if (this.showAdd) {
          QhIconButton({
            icon: 'add',
            dark: this.dark,
            iconColor: this.iconColor,
            onTap: () => {
              this.onAdd();
            }
          })
        }
      }
      .width('100%')
      .constraintSize({ minHeight: this.minHeight })
      .padding({
        left: QhSpacing.xs,
        right: QhSpacing.xxs,
        top: QhSpacing.xxs,
        bottom: QhSpacing.xxs
      })
      .alignItems(VerticalAlign.Center)
      if (this.showDivider) {
        Row()
          .width('100%')
          .height(1)
          .backgroundColor(qhColors(this.dark).line)
      }
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
  }
}

@ComponentV2
export struct QhBottomBar {
  @Param sections: string[] = ['tasks', 'matrix', 'calendar'];
  @Param selectedSection: string = 'tasks';
  @Param dark: boolean = false;
  @Event onSelect: (section: string) => void = (section: string) => {};

  private label(section: string): string {
    if (section === 'matrix') {
      return '矩阵';
    }
    if (section === 'calendar') {
      return '日历';
    }
    return '任务';
  }

  private icon(section: string): string {
    if (section === 'matrix') {
      return 'matrix';
    }
    if (section === 'calendar') {
      return 'calendar';
    }
    return 'list';
  }

  build() {
    Column() {
      Row()
        .width('100%')
        .height(0.75)
        .backgroundColor(qhColors(this.dark).line)
      Row() {
        ForEach(this.sections, (section: string) => {
          Column({ space: QhSpacing.xxs }) {
            Stack({ alignContent: Alignment.Center }) {
              Row()
                .width(56)
                .height(28)
                .borderRadius(QhRadius.pill)
                .backgroundColor(qhColors(this.dark).primarySoft)
                .opacity(this.selectedSection === section ? 1 : 0)
                .animation({
                  duration: this.selectedSection === section ? QhMotion.quickMs : 0
                })
              QhIcon({
                name: this.icon(section),
                color: qhColors(this.dark).muted,
                iconSize: 22
              })
                .opacity(this.selectedSection === section ? 0 : 1)
                .animation({
                  duration: this.selectedSection === section ? QhMotion.quickMs : 0
                })
              QhIcon({
                name: this.icon(section),
                color: qhColors(this.dark).primary,
                iconSize: 22
              })
                .opacity(this.selectedSection === section ? 1 : 0)
                .animation({
                  duration: this.selectedSection === section ? QhMotion.quickMs : 0
                })
            }
            .width(64)
            .height(30)
            Text(this.label(section))
              .fontSize(QhType.labelMediumSize)
              .fontWeight(this.selectedSection === section
                ? QhWeights.semibold
                : QhWeights.medium)
              .fontColor(this.selectedSection === section
                ? qhColors(this.dark).primary
                : qhColors(this.dark).muted)
              .animation({
                duration: this.selectedSection === section ? QhMotion.quickMs : 0
              })
          }
          .layoutWeight(1)
          .height(QhControl.bottomBarHeight)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.onSelect(section);
          })
          .accessibilityText(this.label(section))
        }, (section: string) => section)
      }
      .width('100%')
      .height(QhControl.bottomBarHeight)
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
  }
}

@ComponentV2
export struct QhSegmented {
  @Param labels: string[] = [];
  @Param selected: number = 0;
  @Param dark: boolean = false;
  @Param compact: boolean = false;
  @Event onSelect: (index: number) => void = (index: number) => {};

  build() {
    Row({ space: 2 }) {
      ForEach(this.labels, (label: string, index: number) => {
        Row() {
          Text(label)
            .fontSize(this.compact ? QhType.labelMediumSize : QhType.labelLargeSize)
            .fontWeight(this.selected === index ? QhWeights.semibold : QhWeights.medium)
            .fontColor(this.selected === index ? qhColors(this.dark).primary : qhColors(this.dark).mutedStrong)
            .maxLines(1)
        }
        .layoutWeight(1)
        .height(this.compact ? 32 : 40)
        .justifyContent(FlexAlign.Center)
        .borderRadius(QhRadius.md)
        .backgroundColor(this.selected === index ? qhColors(this.dark).surface : qhColors(this.dark).transparent)
        .shadow(this.selected === index
          ? { radius: 4, color: qhColors(this.dark).shadowSoft, offsetX: 0, offsetY: 1 }
          : { radius: 0, color: qhColors(this.dark).transparent, offsetX: 0, offsetY: 0 })
        .animation({ duration: QhMotion.quickMs })
        .onClick(() => {
          this.onSelect(index);
        })
        .accessibilityText(label)
      }, (label: string) => label)
    }
    .width('100%')
    .padding(2)
    .backgroundColor(qhColors(this.dark).canvas)
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
    .borderRadius(QhRadius.input)
  }
}

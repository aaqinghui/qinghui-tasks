import { qhAppearance, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhBorder, QhColors, QhControl, QhMotion, QhRadius, QhSpacing, QhType, QhWeights,
  qhAccentContent, qhColors } from '../theme/QinghuiTheme';
import { QhIcon } from './QhIcon';
import { QhIconButton } from './QhPrimitives';
import { QhProgressMotion } from './QhProgressMotion';

@ComponentV2
export struct QhTopBar {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param page: string = '';

  private scope(): string {
    return this.page.length > 0 ? this.page : this.appearancePage;
  }

  @Param title: string = '';
  @Param subtitle: string = '';
  @Param metaLabel: string = '';
  @Param dark: boolean = false;
  @Param showBack: boolean = false;
  @Param backIcon: string = 'arrow_back';
  @Param backLabel: string = '返回';
  @Param showMenu: boolean = false;
  @Param showBrand: boolean = true;
  @Param searching: boolean = false;
  @Param showSearch: boolean = true;
  @Param showMore: boolean = true;
  @Param showAdd: boolean = false;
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
      Row({ space: qhRole(this.scope(), 'top').gap }) {
        if (this.showBack) {
          QhIconButton({
            icon: this.backIcon, label: this.backLabel,
            dark: this.dark,
            iconColor: this.iconColor,
            onTap: () => {
              this.onBack();
            }
          })
        } else if (this.showMenu) {
          QhIconButton({
            icon: 'menu', label: '打开清单导航',
            dark: this.dark,
            iconColor: this.iconColor,
            onTap: () => {
              this.onMenu();
            }
          })
        } else if (this.showBrand) {
          Stack({ alignContent: Alignment.Center }) {
            QhIcon({ name: 'check', color: qhRoleColors(this.dark, this.scope(), 'top').primary, iconSize: 18 })
          }
          .width(34)
          .height(34)
          .borderRadius(10)
          .backgroundColor(qhRoleColors(this.dark, this.scope(), 'top').primarySoft)
          .margin({ left: QhSpacing.xxs })
        }
        Column({ space: QhSpacing.xxs }) {
          Text(this.title)
            .fontSize(QhType.headlineSize)
            .lineHeight(QhType.headlineLine)
            .fontWeight(this.boldTitle ? QhWeights.bold : QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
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
        .alignItems(qhAppearance(this.scope()).layout('title') === 'centre'
          ? HorizontalAlign.Center : HorizontalAlign.Start)
        if (this.metaLabel.length > 0) {
          Text(this.metaLabel)
            .fontSize(QhType.labelLargeSize)
            .fontWeight(QhWeights.medium)
            .fontColor(qhColors(this.dark).mutedStrong)
            .maxLines(1)
        }
        if (this.showSearch) {
          QhIconButton({
            icon: this.searching ? 'close' : 'search',
            label: this.searching ? '关闭搜索' : '搜索任务',
            dark: this.dark,
            iconColor: this.iconColor,
            onTap: () => {
              this.onSearch();
            }
          })
        }
        if (this.showMore) {
          QhIconButton({
            icon: 'more_vertical',
            dark: this.dark,
            iconColor: this.iconColor,
            onTap: () => {
              this.onMore();
            }
          })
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
      if (this.showDivider && qhAppearance(this.scope()).layout('divider') === 'inset') {
        Row()
          .width('100%')
          .height(1)
          .backgroundColor(qhColors(this.dark).line)
      }
    }
    .width('100%')
    .borderRadius(qhRole(this.scope(), 'top').radius)
    .background(qhColors(this.dark).surface, {
      ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.TOP]
    })
  }
}

@ComponentV2
struct QhBottomSelection {
  @Param selected: boolean = false;
  @Param fill: string = '';
  @Local progress: number = 0;
  private motion: QhProgressMotion = new QhProgressMotion();

  aboutToAppear(): void { this.progress = this.selected ? 1 : 0; }
  aboutToDisappear(): void { this.motion.cancel(); }

  @Monitor('selected')
  updateSelection(): void {
    // A tab change also invalidates the displayed page. Only animate this indicator's opacity.
    this.motion.settle(this.getUIContext(), this.progress, this.selected ? 1 : 0,
      this.selected ? QhMotion.standardMs : 0, 'ease-in-out', (value: number) => { this.progress = value; });
  }

  build() {
    Row()
      .width('100%')
      .height('100%')
      .backgroundColor(this.fill)
      .borderRadius(QhRadius.pill)
      .opacity(this.progress)
      .accessibilityLevel('no')
      .hitTestBehavior(HitTestMode.None)
  }
}

@ComponentV2
export struct QhBottomBar {
  @Param sections: string[] = ['tasks', 'matrix', 'calendar'];
  @Param selectedSection: string = 'tasks';
  @Param dark: boolean = false;
  @Param page: string = '';
  @Param largeFont: boolean = false;
  @Event onSelect: (section: string) => void = (section: string) => {};

  private label(section: string): string {
    if (section === 'profile') { return '我的'; }
    if (section === 'matrix') {
      return '矩阵';
    }
    if (section === 'calendar') {
      return '日历';
    }
    if (section === 'assistant') {
      return '助手';
    }
    return '任务';
  }

  private icon(section: string): string {
    if (section === 'profile') { return 'person'; }
    if (section === 'matrix') {
      return 'matrix';
    }
    if (section === 'calendar') {
      return 'calendar';
    }
    if (section === 'assistant') {
      return 'assistant';
    }
    return 'list';
  }

  private inline(): boolean {
    return !this.largeFont && qhAppearance(this.page).layout('nav') === 'inline';
  }

  @Builder
  item(section: string) {
    Flex({ direction: this.inline() ? FlexDirection.Row : FlexDirection.Column,
      alignItems: ItemAlign.Center, justifyContent: FlexAlign.Center }) {
      Stack() {
        QhBottomSelection({ selected: this.selectedSection === section,
          fill: qhRoleColors(this.dark, this.page, 'nav').primarySoft })
        QhIcon({ name: this.icon(section), iconSize: 22,
          color: this.selectedSection === section ? qhAccentContent(qhRoleColors(this.dark, this.page, 'nav'), this.dark)
            : qhColors(this.dark).mutedStrong })
      }.width(this.inline() ? 30 : 56).height(28)
      Text(this.label(section))
        .fontSize(QhType.labelMediumSize)
        .fontWeight(this.selectedSection === section ? QhWeights.semibold : QhWeights.medium)
        .fontColor(this.selectedSection === section ? qhAccentContent(qhRoleColors(this.dark, this.page, 'nav'), this.dark)
          : qhColors(this.dark).mutedStrong)
        .margin(this.inline() ? { left: qhRole(this.page, 'nav').gap } : { top: QhSpacing.xxs })
    }
    .layoutWeight(1)
    .height('100%')
    .padding({ top: QhSpacing.xxs, bottom: QhSpacing.xxs })
    .focusable(true)
    .id(`main-tab-${section}`).accessibilityRole(AccessibilityRoleType.BUTTON)
    .onClick(() => { if (section !== this.selectedSection) { this.onSelect(section); } })
    .accessibilityText(this.label(section))
    .accessibilitySelected(this.selectedSection === section)
  }

  build() {
    if (this.sections.length > 1) {
      Column() {
        if (qhAppearance(this.page).layout('divider') === 'inset') {
          Row().width('100%').height(QhBorder.hairline).backgroundColor(qhColors(this.dark).line)
        }
        Row({ space: QhSpacing.xxs }) {
          ForEach(this.sections, (section: string) => {
            this.item(section)
          }, (section: string) => section)
        }
        .width('100%')
        .height(this.largeFont ? 80 : QhControl.bottomBarHeight)
        .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
      }
      .width('100%')
      .background(qhColors(this.dark).surface, {
        ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM]
      })
    }
  }
}

@ComponentV2
export struct QhSegmented {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param page: string = '';
  @Param labels: string[] = [];
  @Param selected: number = 0;
  @Param dark: boolean = false;
  @Param compact: boolean = false;
  @Param fixedWidth: number = 0;
  @Event onSelect: (index: number) => void = (index: number) => {};

  private scope(): string { return this.page.length > 0 ? this.page : this.appearancePage; }

  build() {
    Row() {
      ForEach(this.labels, (label: string, index: number) => {
        Stack({ alignContent: Alignment.Center }) {
          Row() {
            Text(label)
              .fontSize(this.compact ? QhType.labelMediumSize : QhType.labelLargeSize)
              .fontWeight(this.selected === index ? QhWeights.semibold : QhWeights.medium)
              .fontColor(this.selected === index
                ? qhRoleColors(this.dark, this.scope(), 'segment').primary
                : qhColors(this.dark).mutedStrong)
              .textAlign(TextAlign.Center)
              .maxLines(2)
          }
          .width('100%')
          .constraintSize({ minHeight: 36 })
          .justifyContent(FlexAlign.Center)
          .borderRadius(qhRole(this.scope(), 'segment').radius)
          .backgroundColor(this.selected === index ? qhColors(this.dark).surface : qhColors(this.dark).transparent)
          .animation({ duration: this.selected === index ? QhMotion.quickMs : 0 })
        }
        .layoutWeight(1)
        .constraintSize({ minHeight: QhControl.minTouch })
        .padding({ left: QhSpacing.xxs, right: QhSpacing.xxs, top: 6, bottom: 6 })
        .focusable(true)
        .onClick(() => {
          this.onSelect(index);
        })
        .accessibilityText(label)
        .accessibilitySelected(this.selected === index)
      }, (label: string) => label)
    }
    .width(this.fixedWidth > 0 ? this.fixedWidth : '100%')
    .constraintSize({ minHeight: QhControl.minTouch })
    .backgroundColor(qhColors(this.dark).line)
    .borderRadius(qhRole(this.scope(), 'segment').radius)
  }
}

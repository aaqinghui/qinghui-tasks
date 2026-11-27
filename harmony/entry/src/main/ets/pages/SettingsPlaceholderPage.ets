import { QhBorder, QhControl, QhRadius, QhSpacing, QhType, QhWeights,
  paletteSeed, qhAccentContent, qhColors } from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhChip, QhIconButton, QhRadioButton, QhSwitch } from '../components/QhPrimitives';
import { QhIcon } from '../components/QhIcon';
import {
  QhSettingsActionRow,
  QhSettingsIconTile,
  QhSettingsSectionTitle,
  QhSettingsSurface
} from '../components/QhSettings';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import {
  AppTextSize,
  CalendarTaskTextSize,
  MainSection,
  ThemeMode,
  ThemePalette
} from '../data/AppPreferences';
import { CompletedTasksMode } from '../data/TaskModels';
import { qhAppearance, qhRole } from '../theme/AppearanceTheme';

@ComponentV2
export struct SettingsPlaceholderPage {
  @Provider('qhAppearancePage') appearancePage: string = 'settings';
  @Param section: string = 'appearance';
  @Param dark: boolean = false;
  @Param themeMode: string = ThemeMode.system;
  @Param themePalette: string = ThemePalette.qinghui;
  @Param appTextSize: string = AppTextSize.standard;
  @Param dynamicColor: boolean = false;
  @Param completedMode: string = CompletedTasksMode.collapse;
  @Param calendarMaxTasks: number = 5;
  @Param calendarTitleChars: number = 8;
  @Param calendarTaskTextSize: string = CalendarTaskTextSize.standard;
  @Param mainSections: string[] = MainSection.defaults();
  @Event onClose: () => void = () => {};
  @Event onThemeModeChange: (mode: string) => void = (mode: string) => {};
  @Event onThemePaletteChange: (palette: string) => void = (palette: string) => {};
  @Event onAppTextSizeChange: (size: string) => void = (size: string) => {};
  @Event onDynamicColorChange: (enabled: boolean) => void = (enabled: boolean) => {};
  @Event onCompletedModeChange: (mode: string) => void = (mode: string) => {};
  @Event onCalendarMaxTasksChange: (value: number) => void = (value: number) => {};
  @Event onCalendarTitleCharsChange: (value: number) => void = (value: number) => {};
  @Event onCalendarTaskTextSizeChange: (value: string) => void = (value: string) => {};
  @Event onMainSectionsChange: (sections: string[]) => void =
    (sections: string[]) => {};
  @Event onOpenCompleted: () => void = () => {};

  private themeLabel(mode: string): string {
    if (mode === ThemeMode.light) {
      return '浅色';
    }
    if (mode === ThemeMode.dark) {
      return '深色';
    }
    return '跟随系统';
  }

  private textSizeLabel(size: string): string {
    if (size === AppTextSize.compact) {
      return '紧凑';
    }
    if (size === AppTextSize.large) {
      return '大号';
    }
    return '标准';
  }

  private paletteLabel(palette: string): string {
    if (palette === ThemePalette.ocean) {
      return '海松青';
    }
    if (palette === ThemePalette.amber) {
      return '琥珀橙';
    }
    if (palette === ThemePalette.rose) {
      return '暮云红';
    }
    return '清辉蓝';
  }

  private calendarTextSizeLabel(size: string): string {
    if (size === CalendarTaskTextSize.small) {
      return '小';
    }
    if (size === CalendarTaskTextSize.large) {
      return '大';
    }
    if (size === CalendarTaskTextSize.extraLarge) {
      return '特大';
    }
    return '标准';
  }

  private completedLabel(mode: string): string {
    return QhInteractionRules.settingsCompletedModeTitle(mode);
  }

  private completedDescription(mode: string): string {
    return QhInteractionRules.settingsCompletedModeDescription(mode);
  }

  private hiddenSections(): string[] {
    return MainSection.defaults().filter((section: string) =>
      this.mainSections.indexOf(section) < 0);
  }

  private optionsPageTitle(): string {
    if (this.section === 'tabs') {
      return QhInteractionRules.settingsHomeLabel('mainTabs');
    }
    if (this.section === 'monthDisplay') {
      return QhInteractionRules.settingsHomeLabel('calendarDisplay');
    }
    return QhInteractionRules.settingsHomeLabel('completedOptions');
  }

  private moveSection(index: number, delta: number): void {
    const next = this.mainSections.slice();
    const target = index + delta;
    if (target < 0 || target >= next.length) {
      return;
    }
    const value = next[index];
    next[index] = next[target];
    next[target] = value;
    this.onMainSectionsChange(next);
  }

  private removeSection(section: string): void {
    if (this.mainSections.length <= 1) {
      return;
    }
    this.onMainSectionsChange(
      this.mainSections.filter((item: string) => item !== section)
    );
  }

  @Builder
  choicePill(label: string, selected: () => boolean, checked: boolean, onTap: () => void) {
    QhChip({ label: (checked && selected() ? '✓  ' : '') + label, selected: selected(),
      dark: this.dark, onTap: onTap })
      .margin({ right: QhSpacing.xs, bottom: QhSpacing.xxs })
  }

  @Builder
  optionRow(title: string, description: string, selected: () => boolean, onTap: () => void) {
    Row({ space: QhSpacing.xs }) {
      QhRadioButton({
        selected: selected(),
        dark: this.dark,
        onTap: onTap
      })
      Column({ space: 2 }) {
        Text(title)
          .width('100%')
          .fontSize(QhType.titleSmallSize)
          .lineHeight(QhType.titleSmallLine)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
        Text(description)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .lineHeight(QhType.bodySmallLine)
          .fontColor(qhColors(this.dark).mutedStrong)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 6, right: 6, top: 10, bottom: 10 })
    .focusable(true)
    .onClick(onTap)
    .accessibilityText(`${title}，${selected() ? '已选中' : '未选中'}`)
  }

  @Builder
  divider(inset: number) {
    if (qhAppearance('settings').layout('divider') === 'inset') {
      Row()
        .width('100%')
        .height(QhBorder.hairline)
        .borderRadius(qhRole('settings', 'line').radius)
        .backgroundColor(qhColors(this.dark).line)
        .margin({ left: inset, right: inset, top: QhSpacing.xs, bottom: QhSpacing.xs })
    } else {
      Blank().height(qhRole('settings', 'row').gap)
    }
  }

  @Builder
  appearanceCard() {
    Column() {
      QhSettingsSectionTitle({ title: '显示', page: 'appearance', dark: this.dark })
      QhSettingsSurface({ page: 'appearance', dark: this.dark }) {
        Column({ space: QhSpacing.xs }) {
          Text('显示模式').width('100%').fontSize(QhType.titleSmallSize)
            .fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach([ThemeMode.system, ThemeMode.light, ThemeMode.dark], (mode: string) => {
              this.choicePill(this.themeLabel(mode), () => this.themeMode === mode, false,
                () => { this.onThemeModeChange(mode); })
            }, (mode: string) => mode)
          }.width('100%')
          Text('字体大小').width('100%').fontSize(QhType.titleSmallSize)
            .fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(AppTextSize.values(), (size: string) => {
              this.choicePill(this.textSizeLabel(size), () => this.appTextSize === size, false,
                () => { this.onAppTextSizeChange(size); })
            }, (size: string) => size)
          }.width('100%')
          Text('品牌配色').width('100%').fontSize(QhType.titleSmallSize)
            .fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
          Row() {
            ForEach(ThemePalette.values(), (palette: string) => {
              Column({ space: 4 }) {
                Stack({ alignContent: Alignment.Center }) {
                  Row().width(30).height(30).borderRadius(15).backgroundColor(paletteSeed(palette).primary)
                  if (this.themePalette === palette) {
                    QhIcon({ name: 'check', color: qhColors(this.dark).onPrimary, iconSize: 17 })
                  }
                }.width(30).height(30)
                Text(this.paletteLabel(palette)).width('100%').fontSize(QhType.labelMediumSize)
                  .lineHeight(QhType.labelMediumLine)
                  .fontColor(this.themePalette === palette
                    ? qhAccentContent(qhColors(this.dark), this.dark)
                    : qhColors(this.dark).mutedStrong)
                  .textAlign(TextAlign.Center).maxLines(1)
              }
              .width(66).padding({ top: 4, bottom: 4 }).borderRadius(QhRadius.md)
              .onClick(() => { this.onThemePaletteChange(palette); })
              .accessibilityText(this.paletteLabel(palette))
            }, (palette: string) => palette)
            Blank()
          }.width('100%')
          Row({ space: QhSpacing.sm }) {
            Text('动态取色').layoutWeight(1).fontSize(QhType.titleSmallSize)
              .fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
            QhSwitch({
              checked: this.dynamicColor,
              dark: this.dark,
              onCheckedChange: (enabled: boolean) => { this.onDynamicColorChange(enabled); }
            })
          }.width('100%')
        }
        .width('100%')
        .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.sm, bottom: QhSpacing.sm })
        .alignItems(HorizontalAlign.Start)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  calendarCard() {
    QhSettingsSurface({ page: 'settings', dark: this.dark }) {
      Column() {
        Text('每天最多任务').width('100%').fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach([3, 4, 5, 6], (value: number) => {
            this.choicePill(`${value} 项`, () => this.calendarMaxTasks === value, false,
              () => { this.onCalendarMaxTasksChange(value); })
          }, (value: number) => value.toString())
        }.width('100%').margin({ top: 4 })
        Row().height(QhSpacing.md)
        Text('标题最多字数').width('100%').fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
        Row().height(QhSpacing.xs)
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach([4, 6, 8, 10, 12, 16], (value: number) => {
            this.choicePill(`${value} 字`, () => this.calendarTitleChars === value, false,
              () => { this.onCalendarTitleCharsChange(value); })
          }, (value: number) => value.toString())
        }.width('100%')
        Row().height(QhSpacing.md)
        Text('月视图任务字号').width('100%').fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
        Row().height(QhSpacing.xs)
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(CalendarTaskTextSize.values(), (value: string) => {
            this.choicePill(this.calendarTextSizeLabel(value), () => this.calendarTaskTextSize === value, false,
              () => { this.onCalendarTaskTextSizeChange(value); })
          }, (value: string) => value)
        }.width('100%')
      }
      .width('100%')
      .padding({ left: QhSpacing.md, right: QhSpacing.md, top: 14, bottom: 14 })
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  mainNavigationCard() {
    QhSettingsSurface({ page: 'settings', dark: this.dark }) {
      Column() {
        Row({ space: QhSpacing.sm }) {
          QhSettingsIconTile({ icon: 'settings_suggest', dark: this.dark })
          Column({ space: 1 }) {
            Text('底栏页面')
              .width('100%')
              .fontSize(QhType.titleSmallSize)
              .lineHeight(QhType.titleSmallLine)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).ink)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ bottom: QhSpacing.xs })
        ForEach(this.mainSections, (section: string, index: number) => {
          Row({ space: 6 }) {
            Stack({ alignContent: Alignment.Center }) {
              Row()
                .width(28)
                .height(28)
                .borderRadius(14)
                .backgroundColor(qhColors(this.dark).canvas)
              Text(`${index + 1}`)
                .fontSize(QhType.labelMediumSize)
                .fontWeight(QhWeights.bold)
                .fontColor(qhColors(this.dark).mutedStrong)
            }
            .width(28)
            .height(28)
            Text(MainSection.label(section))
              .layoutWeight(1)
              .fontSize(QhType.titleSmallSize)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).ink)
            QhIconButton({
              icon: 'arrow_up',
              label: `上移${MainSection.label(section)}`,
              dark: this.dark,
              buttonSize: 38,
              isEnabled: index > 0,
              onTap: () => {
                this.moveSection(index, -1);
              }
            })
            QhIconButton({
              icon: 'arrow_down',
              label: `下移${MainSection.label(section)}`,
              dark: this.dark,
              buttonSize: 38,
              isEnabled: index < this.mainSections.length - 1,
              onTap: () => {
                this.moveSection(index, 1);
              }
            })
            QhIconButton({
              icon: 'remove',
              label: `隐藏${MainSection.label(section)}`,
              dark: this.dark,
              buttonSize: 38,
              isEnabled: this.mainSections.length > 1,
              onTap: () => {
                this.removeSection(section);
              }
            })
          }
          .width('100%')
          .padding({ top: 4, bottom: 4 })
        }, (section: string) => section)
        if (this.hiddenSections().length > 0) {
          this.divider(0)
          Text('可添加页面')
            .width('100%')
            .margin({ top: QhSpacing.xs, bottom: 2 })
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).mutedStrong)
          ForEach(this.hiddenSections(), (section: string) => {
            Row({ space: 10 }) {
              QhIcon({
                name: 'add',
                color: qhColors(this.dark).primary,
                iconSize: 18
              })
              Text(MainSection.label(section))
                .layoutWeight(1)
                .fontSize(QhType.bodyMediumSize)
                .fontColor(qhColors(this.dark).ink)
              Text('添加')
                .fontSize(QhType.labelLargeSize)
                .fontColor(qhColors(this.dark).primary)
            }
            .width('100%')
            .height(QhControl.minTouch)
            .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
            .borderRadius(QhRadius.md)
            .onClick(() => {
              this.onMainSectionsChange(this.mainSections.concat([section]));
            })
            .accessibilityText(`添加${MainSection.label(section)}`)
          }, (section: string) => section)
        }
      }
      .width('100%')
      .padding({ left: QhSpacing.md, right: QhSpacing.md, top: 14, bottom: 14 })
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  completedCard() {
    QhSettingsSurface({ page: 'settings', dark: this.dark }) {
      Column() {
        ForEach(CompletedTasksMode.values(), (mode: string) => {
          this.optionRow(
            this.completedLabel(mode),
            this.completedDescription(mode),
            () => this.completedMode === mode,
            () => {
              this.onCompletedModeChange(mode);
            }
          )
        }, (mode: string) => mode)
        this.divider(0)
        QhSettingsActionRow({
          page: 'settings',
          dark: this.dark,
          icon: 'task_alt',
          title: '查看已完成任务',
          onTap: this.onOpenCompleted
        })
      }
      .width('100%')
      .padding({ left: 6, right: 0, top: 12, bottom: 0 })
    }
  }

  @Builder
  optionsPage() {
    Stack() {
      Column() {
        QhTopBar({
          title: this.optionsPageTitle(),
          dark: this.dark,
          showBack: true,
          showSearch: false,
          showMore: false,
          boldTitle: true,
          onBack: () => {
            this.onClose();
          }
        })
        Scroll() {
          Column({ space: 0 }) {
            if (this.section === 'monthDisplay') { this.calendarCard() }
            else if (this.section === 'tabs') { this.mainNavigationCard() }
            else { this.completedCard() }
            Row().height(QhSpacing.xxl)
          }
          .width('100%')
          .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .align(Alignment.TopStart)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }
  build() {
    if (this.section === 'appearance') { this.appearanceCard() } else { this.optionsPage() }
  }

}

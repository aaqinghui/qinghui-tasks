// Shared options page behind settings routes such as tabs, month display, completed
// options and recently-deleted options. It owns no persistence: each row emits an event
// for Index to write through AppPreferences, so leaving the page cannot strand unsaved
// local state. Android mirror: AppSettingsScreen.kt.
import { QhBorder, QhControl, QhRadius, QhSpacing, QhType, QhWeights,
  paletteSeed, qhColors } from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhIconButton, QhRadioButton, QhSwitch } from '../components/QhPrimitives';
import { QhIcon } from '../components/QhIcon';
import {
  QhSettingsActionRow,
  QhSettingsChoiceGrid,
  QhSettingsIconTile,
  QhSettingsSectionTitle,
  QhSettingsSurface
} from '../components/QhSettings';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import {
  AppTextSize,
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
  @Param trashRetentionDays: number = QhInteractionRules.trashRetentionDefaultDays;
  @Param calendarMaxTasks: number = QhInteractionRules.calendarTaskLimitDefault;
  @Param calendarTitleChars: number = QhInteractionRules.calendarTitleCharsLong;
  @Param showLunar: boolean = false;
  @Param showHolidays: boolean = false;
  @Param showObservances: boolean = false;
  @Param mainSections: string[] = MainSection.defaults();
  @Event onClose: () => void = () => {};
  @Event onThemeModeChange: (mode: string) => void = (mode: string) => {};
  @Event onThemePaletteChange: (palette: string) => void = (palette: string) => {};
  @Event onAppTextSizeChange: (size: string) => void = (size: string) => {};
  @Event onDynamicColorChange: (enabled: boolean) => void = (enabled: boolean) => {};
  @Event onCompletedModeChange: (mode: string) => void = (mode: string) => {};
  @Event onTrashRetentionChange: (days: number) => void = (days: number) => {};
  @Event onCalendarMaxTasksChange: (value: number) => void = (value: number) => {};
  @Event onCalendarTitleCharsChange: (value: number) => void = (value: number) => {};
  @Event onCalendarShowLunarChange: (value: boolean) => void = (value: boolean) => {};
  @Event onCalendarShowHolidaysChange: (value: boolean) => void = (value: boolean) => {};
  @Event onCalendarShowObservancesChange: (value: boolean) => void = (value: boolean) => {};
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

  private calendarTitleCharOptions(): number[] {
    return [
      QhInteractionRules.calendarTitleCharsShort,
      QhInteractionRules.calendarTitleCharsMedium,
      QhInteractionRules.calendarTitleCharsLong
    ];
  }

  private calendarTaskLimitOptions(): number[] {
    const values: number[] = [];
    for (
      let value = QhInteractionRules.calendarTaskLimitMin;
      value <= QhInteractionRules.calendarTaskLimitMax;
      value += 1
    ) {
      values.push(value);
    }
    return values;
  }

  private selectedThemeModeIndex(): number {
    const values: string[] = [ThemeMode.system, ThemeMode.light, ThemeMode.dark];
    return values.indexOf(this.themeMode);
  }

  private selectedTextSizeIndex(): number {
    return AppTextSize.values().indexOf(this.appTextSize);
  }

  private selectedThemePaletteIndex(): number {
    return this.dynamicColor ? -1 : ThemePalette.values().indexOf(this.themePalette);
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
    if (this.section === 'recentlyDeletedOptions') {
      return QhInteractionRules.settingsHomeLabel('recentlyDeletedOptions');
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
          QhSettingsChoiceGrid({
            page: 'appearance',
            values: [ThemeMode.system, ThemeMode.light, ThemeMode.dark],
            labels: [this.themeLabel(ThemeMode.system), this.themeLabel(ThemeMode.light),
              this.themeLabel(ThemeMode.dark)],
            selectedIndex: this.selectedThemeModeIndex(),
            columns: 3,
            dark: this.dark,
            onSelect: (index: number) => {
              const values: string[] = [ThemeMode.system, ThemeMode.light, ThemeMode.dark];
              this.onThemeModeChange(values[index]);
            }
          })
          Text('字体大小').width('100%').fontSize(QhType.titleSmallSize)
            .fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
          QhSettingsChoiceGrid({
            page: 'appearance',
            values: AppTextSize.values(),
            labels: AppTextSize.values().map((size: string) => this.textSizeLabel(size)),
            selectedIndex: this.selectedTextSizeIndex(),
            columns: 3,
            dark: this.dark,
            onSelect: (index: number) => {
              this.onAppTextSizeChange(AppTextSize.values()[index]);
            }
          })
          Text('品牌配色').width('100%').fontSize(QhType.titleSmallSize)
            .fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
          QhSettingsChoiceGrid({
            page: 'appearance',
            values: ThemePalette.values(),
            labels: ThemePalette.values().map((palette: string) => this.paletteLabel(palette)),
            leadingColors: ThemePalette.values().map((palette: string) => paletteSeed(palette).primary),
            selectedIndex: this.selectedThemePaletteIndex(),
            columns: 2,
            dark: this.dark,
            onSelect: (index: number) => {
              this.onThemePaletteChange(ThemePalette.values()[index]);
            }
          })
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
  calendarToggleRow(
    title: string,
    description: string,
    checked: boolean,
    isEnabled: boolean,
    onChange: (value: boolean) => void
  ) {
    Row({ space: QhSpacing.sm }) {
      Column({ space: 2 }) {
        Text(title)
          .width('100%')
          .fontSize(QhType.titleSmallSize)
          .lineHeight(QhType.titleSmallLine)
          .fontWeight(QhWeights.medium)
          .fontColor(isEnabled ? qhColors(this.dark).ink : qhColors(this.dark).muted)
        Text(description)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .lineHeight(QhType.bodySmallLine)
          .fontColor(isEnabled ? qhColors(this.dark).mutedStrong : qhColors(this.dark).muted)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        if (isEnabled) {
          onChange(!checked);
        }
      })
      QhSwitch({
        checked: checked,
        dark: this.dark,
        isEnabled: isEnabled,
        onCheckedChange: (value: boolean) => {
          onChange(value);
        }
      })
    }
    .width('100%')
    .padding({ top: 6, bottom: 6 })
    .accessibilityText(`${title}，${checked ? '已开启' : '已关闭'}${isEnabled ? '' : '，不可用'}`)
  }

  @Builder
  calendarCard() {
    QhSettingsSurface({ page: 'settings', dark: this.dark }) {
      Column() {
        this.calendarToggleRow(
          '农历与节气',
          '在日期下显示农历日期和二十四节气',
          this.showLunar,
          true,
          (value: boolean) => { this.onCalendarShowLunarChange(value); }
        )
        this.calendarToggleRow(
          '节假日',
          '用节日名称替代农历，法定假期显示「休」，调休上班显示「班」',
          this.showHolidays,
          true,
          (value: boolean) => {
            this.onCalendarShowHolidaysChange(value);
            if (!value) {
              this.onCalendarShowObservancesChange(false);
            }
          }
        )
        this.calendarToggleRow(
          '纪念日',
          '显示记者节、国家公祭日等纪念日',
          this.showObservances,
          this.showHolidays,
          (value: boolean) => { this.onCalendarShowObservancesChange(value); }
        )
        this.divider(0)
        Text('每天最多任务').width('100%').fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
        QhSettingsChoiceGrid({
          page: 'settings',
          values: this.calendarTaskLimitOptions().map((value: number) => `${value}`),
          labels: this.calendarTaskLimitOptions().map((value: number) => `${value} 项`),
          selectedIndex: this.calendarTaskLimitOptions().indexOf(this.calendarMaxTasks),
          columns: 4,
          dark: this.dark,
          onSelect: (index: number) => {
            this.onCalendarMaxTasksChange(this.calendarTaskLimitOptions()[index]);
          }
        })
        Row().height(QhSpacing.xs)
        Text('标题最多字数').width('100%').fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
        QhSettingsChoiceGrid({
          page: 'settings',
          values: this.calendarTitleCharOptions().map((value: number) => `${value}`),
          labels: this.calendarTitleCharOptions().map((value: number) => `${value} 字`),
          selectedIndex: this.calendarTitleCharOptions().indexOf(this.calendarTitleChars),
          columns: 3,
          dark: this.dark,
          onSelect: (index: number) => {
            this.onCalendarTitleCharsChange(this.calendarTitleCharOptions()[index]);
          }
        })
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
  trashCard() {
    QhSettingsSurface({ page: 'settings', dark: this.dark }) {
      Column({ space: QhSpacing.xs }) {
        Text(QhInteractionRules.trashRetentionTitle)
          .width('100%')
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
        QhSettingsChoiceGrid({
          page: 'settings',
          values: QhInteractionRules.trashRetentionDays.map((days: number) => `${days}`),
          labels: QhInteractionRules.trashRetentionDays.map((days: number) =>
            QhInteractionRules.trashRetentionLabel(days)),
          selectedIndex: QhInteractionRules.trashRetentionDays.indexOf(this.trashRetentionDays),
          columns: 2,
          dark: this.dark,
          onSelect: (index: number) => {
            const days = QhInteractionRules.trashRetentionDays[index];
            this.onTrashRetentionChange(days);
          }
        })
        Text(QhInteractionRules.trashRetentionDescription)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).mutedStrong)
      }
      .width('100%')
      .padding({ left: QhSpacing.md, right: QhSpacing.md, top: 14, bottom: 14 })
      .alignItems(HorizontalAlign.Start)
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
            else if (this.section === 'recentlyDeletedOptions') { this.trashCard() }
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

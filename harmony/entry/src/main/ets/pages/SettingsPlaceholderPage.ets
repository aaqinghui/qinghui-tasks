import { QhBorder, QhControl, QhRadius, QhSpacing, QhType, QhWeights,
  paletteSeed, qhAccentContent, qhColors } from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhIconButton, QhSwitch, QhTextButton } from '../components/QhPrimitives';
import { QhIcon } from '../components/QhIcon';
import {
  AppTextSize,
  CalendarTaskTextSize,
  MainSection,
  ThemeMode,
  ThemePalette
} from '../data/AppPreferences';
import { CompletedTasksMode } from '../data/TaskModels';
import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { SyncSettingsPage } from './SyncSettingsPage';

@ComponentV2
export struct SettingsPlaceholderPage {
  @Provider('qhAppearancePage') appearancePage: string = 'settings';
  @Event onOpenAppearance: () => void = () => {};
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
  @Param appVersion: string = '1.2.0';
  @Param syncOpen: boolean = false;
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
  @Event onSyncOpenChange: (open: boolean) => void = (open: boolean) => {};
  @Event onOpenSyncS3: () => void = () => {};
  @Event onOpenExternalCalendar: () => void = () => {};
  @Local aboutOpen: boolean = false;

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
    if (mode === CompletedTasksMode.show) {
      return '展开';
    }
    if (mode === CompletedTasksMode.hide) {
      return '隐藏';
    }
    return '折叠';
  }

  private completedDescription(mode: string): string {
    if (mode === CompletedTasksMode.show) {
      return '已完成任务持续显示在列表中';
    }
    if (mode === CompletedTasksMode.hide) {
      return '只隐藏列表中的已完成任务，数据仍会保留';
    }
    return '只显示“已完成 N”，点击后展开';
  }

  private hiddenSections(): string[] {
    return MainSection.defaults().filter((section: string) =>
      this.mainSections.indexOf(section) < 0);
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
  sectionTitle(title: string) {
    Text(title)
      .width('100%')
      .padding({ left: QhSpacing.xxs, top: QhSpacing.sm + 4, bottom: 7 })
      .fontSize(QhType.labelLargeSize)
      .lineHeight(QhType.labelLargeLine)
      .fontWeight(QhWeights.medium)
      .fontColor(qhColors(this.dark).mutedStrong)
  }

  @Builder
  iconTile(icon: string, color: string, background: string) {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(34)
        .height(34)
        .borderRadius(11)
        .backgroundColor(background)
      QhIcon({ name: icon, color: color, iconSize: 19 })
    }
    .width(34)
    .height(34)
  }

  @Builder
  choicePill(label: string, selected: boolean, checked: boolean, onTap: () => void) {
    Row({ space: 5 }) {
      Text((checked && selected ? '✓  ' : '') + label)
        .fontSize(QhType.labelLargeSize)
        .lineHeight(QhType.labelLargeLine)
        .fontWeight(QhWeights.medium)
        .fontColor(selected ? qhAccentContent(qhRoleColors(this.dark, 'settings', 'chip'), this.dark) : qhColors(this.dark).mutedStrong)
        .maxLines(1)
        .minFontSize(10)
        .maxFontSize(QhType.labelLargeSize)
    }
    .height(QhControl.minTouch)
    .padding({ left: 14, right: 14 })
    .justifyContent(FlexAlign.Center)
    .backgroundColor(selected
      ? qhRoleColors(this.dark, 'settings', 'chip').primarySoft
      : qhColors(this.dark).canvas)
    .borderRadius(qhRole('settings', 'chip').radius)
    .border({ width: selected ? 0 : QhBorder.hairline, color: qhColors(this.dark).line })
    .margin({ right: QhSpacing.xs, bottom: 4 })
    .onClick(onTap)
    .accessibilityText(label)
    .accessibilitySelected(selected)
  }

  @Builder
  optionRow(title: string, description: string, selected: boolean, onTap: () => void) {
    Row({ space: QhSpacing.xs }) {
      Column({ space: 1 }) {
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
      Stack({ alignContent: Alignment.Center }) {
        Row()
          .width(20)
          .height(20)
          .borderRadius(qhRole('settings', 'radio').radius)
          .border({
            width: selected ? 2 : 1.5,
            color: selected ? qhRoleColors(this.dark, 'settings', 'radio').primary : qhColors(this.dark).line
          })
        if (selected) {
          Row()
            .width(10)
            .height(10)
            .borderRadius(5)
            .backgroundColor(qhRoleColors(this.dark, 'settings', 'radio').primary)
        }
      }
      .width(QhControl.minTouch)
      .height(QhControl.minTouch)
    }
    .width('100%')
    .padding({ left: QhSpacing.xs, right: 0, top: 2, bottom: 2 })
    .onClick(onTap)
    .accessibilityText(`${title}，${selected ? '已选中' : '未选中'}`)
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
      Column() {
        Row({ space: QhSpacing.sm }) {
          this.iconTile(
            'dark_mode',
            qhColors(this.dark).primary,
            qhColors(this.dark).primarySoft
          )
          Column({ space: 1 }) {
            Text('主题模式')
              .width('100%')
              .fontSize(QhType.titleSmallSize)
              .lineHeight(QhType.titleSmallLine)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).ink)
            Text('跟随系统时会自动切换浅色和深色')
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .lineHeight(QhType.bodySmallLine)
              .fontColor(qhColors(this.dark).mutedStrong)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          this.choicePill(
            this.themeLabel(ThemeMode.system),
            this.themeMode === ThemeMode.system,
            true,
            () => {
              this.onThemeModeChange(ThemeMode.system);
            }
          )
          this.choicePill(
            this.themeLabel(ThemeMode.light),
            this.themeMode === ThemeMode.light,
            true,
            () => {
              this.onThemeModeChange(ThemeMode.light);
            }
          )
          this.choicePill(
            this.themeLabel(ThemeMode.dark),
            this.themeMode === ThemeMode.dark,
            true,
            () => {
              this.onThemeModeChange(ThemeMode.dark);
            }
          )
        }
        .width('100%')
        .margin({ top: 8 })
        this.divider(0)
        Column({ space: 1 }) {
          Text('字体大小')
            .width('100%')
            .fontSize(QhType.titleSmallSize)
            .lineHeight(QhType.titleSmallLine)
            .fontWeight(QhWeights.medium)
            .fontColor(qhColors(this.dark).ink)
          Text('应用内字号会与系统字体缩放叠加')
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .lineHeight(QhType.bodySmallLine)
            .fontColor(qhColors(this.dark).mutedStrong)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(AppTextSize.values(), (size: string) => {
            this.choicePill(
              this.textSizeLabel(size),
              this.appTextSize === size,
              false,
              () => {
                this.onAppTextSizeChange(size);
              }
            )
          }, (size: string) => size)
        }
        .width('100%')
        .margin({ top: 8 })
        this.divider(0)
        Row({ space: QhSpacing.sm }) {
          this.iconTile(
            'palette',
            qhColors(this.dark).primary,
            qhColors(this.dark).primarySoft
          )
          Column({ space: 1 }) {
            Text('品牌配色')
              .width('100%')
              .fontSize(QhType.titleSmallSize)
              .lineHeight(QhType.titleSmallLine)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).ink)
            Text(this.dynamicColor
              ? '动态取色已开启；选择品牌配色会关闭动态取色'
              : '主色会应用到导航、按钮和选中状态')
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .lineHeight(QhType.bodySmallLine)
              .fontColor(qhColors(this.dark).mutedStrong)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        Row() {
          ForEach(ThemePalette.values(), (palette: string) => {
            Column({ space: 4 }) {
              Stack({ alignContent: Alignment.Center }) {
                Row()
                  .width(30)
                  .height(30)
                  .borderRadius(15)
                  .backgroundColor(paletteSeed(palette).primary)
                if (this.themePalette === palette) {
                  QhIcon({
                    name: 'check',
                    color: qhColors(this.dark).onPrimary,
                    iconSize: 17
                  })
                }
              }
              .width(30)
              .height(30)
              Text(this.paletteLabel(palette))
                .width('100%')
                .fontSize(11)
                .lineHeight(15)
                .fontColor(this.themePalette === palette
                  ? qhAccentContent(qhColors(this.dark), this.dark)
                  : qhColors(this.dark).mutedStrong)
                .textAlign(TextAlign.Center)
                .maxLines(1)
            }
            .width(66)
            .padding({ top: 6, bottom: 6 })
            .borderRadius(QhRadius.md)
            .onClick(() => {
              this.onThemePaletteChange(palette);
            })
            .accessibilityText(this.paletteLabel(palette))
          }, (palette: string) => palette)
          Blank()
        }
        .width('100%')
        .margin({ top: 10 })
        this.divider(0)
        Row({ space: QhSpacing.sm }) {
          this.iconTile(
            'system_update',
            qhColors(this.dark).primary,
            qhColors(this.dark).primarySoft
          )
          Column({ space: 1 }) {
            Text('动态取色')
              .width('100%')
              .fontSize(QhType.titleSmallSize)
              .lineHeight(QhType.titleSmallLine)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).ink)
            Text('使用 HarmonyOS 系统取色；关闭时使用清辉品牌配色')
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .lineHeight(QhType.bodySmallLine)
              .fontColor(qhColors(this.dark).mutedStrong)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          QhSwitch({
            checked: this.dynamicColor,
            dark: this.dark,
            onCheckedChange: (enabled: boolean) => {
              this.onDynamicColorChange(enabled);
            }
          })
        }
        .width('100%')
        .margin({ top: 2 })
      }
      .width('100%')
      .padding({ left: QhSpacing.md, right: QhSpacing.md, top: 14, bottom: 14 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('settings', 'card').radius)
    .clip(true)
  }

  @Builder
  calendarCard() {
    Column() {
      Column() {
        Row({ space: QhSpacing.sm }) {
          this.iconTile(
            'calendar',
            qhColors(this.dark).primary,
            qhColors(this.dark).primarySoft
          )
          Column({ space: 1 }) {
            Text('月视图任务')
              .width('100%')
              .fontSize(QhType.titleSmallSize)
              .lineHeight(QhType.titleSmallLine)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).ink)
            Text('控制每个日期格显示的任务数量、标题长度和字号')
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .lineHeight(QhType.bodySmallLine)
              .fontColor(qhColors(this.dark).mutedStrong)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        Text('每天最多任务')
          .width('100%')
          .margin({ top: 10, bottom: 4 })
          .fontSize(QhType.titleSmallSize)
          .lineHeight(QhType.titleSmallLine)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach([3, 4, 5, 6], (value: number) => {
            this.choicePill(
              `${value} 项`,
              this.calendarMaxTasks === value,
              false,
              () => {
                this.onCalendarMaxTasksChange(value);
              }
            )
          }, (value: number) => value.toString())
        }
        .width('100%')
        this.divider(0)
        Text('标题最多字数')
          .width('100%')
          .margin({ top: 10, bottom: 1 })
          .fontSize(QhType.titleSmallSize)
          .lineHeight(QhType.titleSmallLine)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
        Text('超出后直接截断，完整标题仍会保存在任务里')
          .width('100%')
          .margin({ bottom: 6 })
          .fontSize(QhType.bodySmallSize)
          .lineHeight(QhType.bodySmallLine)
          .fontColor(qhColors(this.dark).mutedStrong)
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach([4, 6, 8, 10, 12, 16], (value: number) => {
            this.choicePill(
              `${value} 字`,
              this.calendarTitleChars === value,
              false,
              () => {
                this.onCalendarTitleCharsChange(value);
              }
            )
          }, (value: number) => value.toString())
        }
        .width('100%')
        this.divider(0)
        Text('月视图任务字号')
          .width('100%')
          .margin({ top: 10, bottom: 1 })
          .fontSize(QhType.titleSmallSize)
          .lineHeight(QhType.titleSmallLine)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
        Text('只影响月历任务条，字号会与系统字体缩放叠加')
          .width('100%')
          .margin({ bottom: 6 })
          .fontSize(QhType.bodySmallSize)
          .lineHeight(QhType.bodySmallLine)
          .fontColor(qhColors(this.dark).mutedStrong)
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(CalendarTaskTextSize.values(), (value: string) => {
            this.choicePill(
              this.calendarTextSizeLabel(value),
              this.calendarTaskTextSize === value,
              false,
              () => {
                this.onCalendarTaskTextSizeChange(value);
              }
            )
          }, (value: string) => value)
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: QhSpacing.md, right: QhSpacing.md, top: 14, bottom: 14 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('settings', 'card').radius)
    .clip(true)
  }

  @Builder
  mainNavigationCard() {
    Column() {
      Column() {
        Row({ space: QhSpacing.sm }) {
          this.iconTile(
            'settings_suggest',
            qhColors(this.dark).primary,
            qhColors(this.dark).primarySoft
          )
          Column({ space: 1 }) {
            Text('底栏页面')
              .width('100%')
              .fontSize(QhType.titleSmallSize)
              .lineHeight(QhType.titleSmallLine)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).ink)
            Text('至少保留一个页面，可调整显示顺序')
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .lineHeight(QhType.bodySmallLine)
              .fontColor(qhColors(this.dark).mutedStrong)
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
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('settings', 'card').radius)
    .clip(true)
  }

  @Builder
  completedCard() {
    Column() {
      Column() {
        ForEach(CompletedTasksMode.values(), (mode: string) => {
          this.optionRow(
            this.completedLabel(mode),
            this.completedDescription(mode),
            this.completedMode === mode,
            () => {
              this.onCompletedModeChange(mode);
            }
          )
        }, (mode: string) => mode)
        this.divider(0)
        Row({ space: QhSpacing.sm }) {
          this.iconTile(
            'task_alt',
            qhColors(this.dark).primary,
            qhColors(this.dark).primarySoft
          )
          Column({ space: 1 }) {
            Text('查看已完成任务')
              .width('100%')
              .fontSize(QhType.titleSmallSize)
              .lineHeight(QhType.titleSmallLine)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).ink)
            Text('所有已完成任务都会保留在这里')
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .lineHeight(QhType.bodySmallLine)
              .fontColor(qhColors(this.dark).mutedStrong)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          QhIcon({
            name: 'chevron_right',
            color: qhColors(this.dark).mutedStrong,
            iconSize: 16
          })
        }
        .width('100%')
        .padding({ left: QhSpacing.md, right: QhSpacing.md, top: 12, bottom: 12 })
        .onClick(() => {
          this.onOpenCompleted();
        })
        .accessibilityText('查看已完成任务')
      }
      .width('100%')
      .padding({ left: 6, right: 0, top: 12, bottom: 0 })
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('settings', 'card').radius)
    .clip(true)
  }

  @Builder
  actionRow(icon: string, title: string, description: string, onTap: () => void) {
    Row({ space: QhSpacing.sm }) {
      this.iconTile(
        icon,
        qhColors(this.dark).primary,
        qhColors(this.dark).primarySoft
      )
      Column({ space: 1 }) {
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
      QhIcon({
        name: 'chevron_right',
        color: qhColors(this.dark).mutedStrong,
        iconSize: 16
      })
    }
    .width('100%')
    .padding({ left: QhSpacing.md, right: QhSpacing.md, top: 14, bottom: 14 })
    .onClick(onTap)
    .accessibilityText(title)
  }

  @Builder
  dataCard() {
    Column() {
      Column() {
        this.actionRow(
          'cloud_sync',
          '同步与备份',
          '清辉服务器、思源、S3、冲突和本地备份',
          () => {
            this.onSyncOpenChange(true);
          }
        )
        this.divider(QhSpacing.md)
        this.actionRow(
          'calendar',
          '外部日历订阅',
          '通过 ICS / WebCal 或 CalDAV 订阅只读日程',
          () => {
            this.onOpenExternalCalendar();
          }
        )
        this.divider(QhSpacing.md)
        this.actionRow(
          'info',
          '关于清辉清单',
          `版本 ${this.appVersion} · 多用户任务与日程`,
          () => {
            this.aboutOpen = true;
          }
        )
      }
      .width('100%')
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('settings', 'card').radius)
    .clip(true)
  }

  @Builder
  aboutDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.aboutOpen = false;
        })
      Column({ space: QhSpacing.sm }) {
        Text('关于清辉清单')
          .width('100%')
          .fontSize(QhType.headlineSize)
          .lineHeight(QhType.headlineLine)
          .fontWeight(QhWeights.bold)
          .fontColor(qhColors(this.dark).ink)
        Text(`版本 ${this.appVersion}`)
          .width('100%')
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
        Text('本地优先的多用户任务与日程应用。任务默认保存在本机，可在设置中登录自己的清辉服务器，或配置思源、S3 备份。')
          .width('100%')
          .fontSize(QhType.bodyMediumSize)
          .lineHeight(QhType.bodyMediumLine)
          .fontColor(qhColors(this.dark).mutedStrong)
        Text('数据与凭据不会写入源码或调试日志；服务器令牌和密钥使用系统安全存储保存。')
          .width('100%')
          .fontSize(QhType.bodyMediumSize)
          .lineHeight(QhType.bodyMediumLine)
          .fontColor(qhColors(this.dark).mutedStrong)
        Row() {
          Blank()
          QhTextButton({
            label: '知道了',
            dark: this.dark,
            onTap: () => {
              this.aboutOpen = false;
            }
          })
        }
        .width('100%')
      }
      .width('86%')
      .padding(QhSpacing.xl)
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(QhRadius.xl)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  syncOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.onSyncOpenChange(false);
        })
      Column() {
        SyncSettingsPage({
          dark: this.dark,
          modal: true,
          onClose: () => {
            this.onSyncOpenChange(false);
          },
          onOpenS3: () => {
            this.onOpenSyncS3();
          }
        })
      }
      .width('92%')
      .height('84%')
      .constraintSize({ maxWidth: 420, maxHeight: 720 })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(QhRadius.xl)
      .clip(true)
      .shadow({
        radius: 18,
        color: qhColors(this.dark).shadowStrong,
        offsetX: 0,
        offsetY: 8
      })
      .onClick(() => {
      })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack() {
      Column() {
        QhTopBar({
          title: '设置',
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
            ForEach(qhOrder('settings'), (slot: string) => {
              if (slot === 'display') {
                this.sectionTitle('外观与导航')
                Column() {
                  this.actionRow('dark_mode', '外观', '布局预设、页面例外与规则文本', this.onOpenAppearance)
                }
                .width('100%')
                .backgroundColor(qhColors(this.dark).surface)
                .borderRadius(qhRole('settings', 'card').radius)
                .margin({ bottom: qhRole('settings', 'card').gap })
                this.appearanceCard()
                this.sectionTitle('日历显示')
                this.calendarCard()
                this.sectionTitle('主导航')
                this.mainNavigationCard()
                this.sectionTitle('已完成任务')
                this.completedCard()
              } else {
                this.sectionTitle('数据与服务')
                this.dataCard()
              }
            }, (slot: string) => slot)
            Row().height(QhSpacing.xxl)
          }
          .width('100%')
          .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
      if (this.aboutOpen) {
        this.aboutDialog()
      }
      if (this.syncOpen) {
        this.syncOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }
}

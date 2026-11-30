import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhAccentContent, qhColors } from '../theme/QinghuiTheme';
import { qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhIcon } from './QhIcon';
import { QhTopBar } from './QhNavigation';
import { QhSettingsSectionTitle, QhSettingsSurface } from './QhSettings';
import { QhInteractionRules } from '../interaction/QhInteractionRules';

class SettingsItem {
  readonly route: string;
  readonly icon: string;

  constructor(route: string, icon: string) {
    this.route = route;
    this.icon = icon;
  }
}
const preferenceItems: SettingsItem[] = [new SettingsItem('appearance', 'palette'),
  new SettingsItem('tabs', 'list'), new SettingsItem('monthDisplay', 'calendar'),
  new SettingsItem('completedOptions', 'task_alt'),
  new SettingsItem('recentlyDeletedOptions', 'delete')];
const accountItems: SettingsItem[] = [new SettingsItem('sync', 'cloud_sync'),
  new SettingsItem('externalCalendar', 'link'), new SettingsItem('about', 'info')];

@ComponentV2
export struct QhSettingsHome {
  @Provider('qhAppearancePage') page: string = 'settings';
  @Param profile: boolean = false;
  @Param account: string = '';
  @Param workspace: string = '';
  @Param dark: boolean = false;
  @Event onNavigate: () => void = () => {};
  @Event onOpen: (name: string) => void = (name: string) => {};

  private roleForeground(role: string, fallback: string): string {
    return qhRole(this.page, role).accent.length > 0
      ? qhAccentContent(qhRoleColors(this.dark, this.page, role), this.dark) : fallback;
  }

  private pageKeyForRoute(route: string): string {
    if (route === 'tabs') { return 'mainTabs'; }
    if (route === 'monthDisplay') { return 'calendarDisplay'; }
    if (route === 'externalCalendar') { return 'externalCalendars'; }
    return route;
  }

  @Builder
  group(groupKey: string, entries: SettingsItem[]) {
    Column() {
      QhSettingsSectionTitle({
        title: QhInteractionRules.settingsHomeSectionTitle(groupKey),
        page: this.page,
        dark: this.dark
      })
      QhSettingsSurface({ page: this.page, dark: this.dark }) {
        GridRow({ columns: QhInteractionRules.settingsShortcutGridColumns(entries.length) }) {
          ForEach(entries, (item: SettingsItem) => {
            GridCol() {
              Column({ space: QhSpacing.xs }) {
                QhIcon({ name: item.icon, color: this.roleForeground('row', qhColors(this.dark).ink), iconSize: 22 })
                Text(QhInteractionRules.settingsHomeLabel(this.pageKeyForRoute(item.route)))
                  .fontSize(QhType.labelLargeSize).fontColor(qhColors(this.dark).ink).textAlign(TextAlign.Center)
              }
              .width('100%').constraintSize({ minHeight: QhControl.minTouch }).padding(QhSpacing.xs)
              .justifyContent(FlexAlign.Center).focusable(true).onClick(() => { this.onOpen(item.route); })
              .id(`settings-home-${this.profile}-${item.route}`).accessibilityGroup(true)
              .accessibilityText(QhInteractionRules.settingsHomeLabel(this.pageKeyForRoute(item.route)))
            }
          }, (item: SettingsItem) => item.route)
        }.width('100%')
        .padding(QhSpacing.xxs)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      QhTopBar({ title: this.profile ? '我的' : '设置', dark: this.dark, boldTitle: true,
        showBack: !this.profile, showMenu: this.profile, showSearch: false, showMore: false,
        onMenu: this.onNavigate, onBack: this.onNavigate })
      Scroll() {
        Column({ space: QhSpacing.xs }) {
          Row({ space: QhSpacing.md }) {
            Stack() {
              QhIcon({ name: 'person', iconSize: QhControl.iconLg, color: qhColors(this.dark).primary })
            }.width(QhControl.minTouch).height(QhControl.minTouch).borderRadius(QhControl.minTouch / 2)
            .backgroundColor(qhColors(this.dark).primarySoft)
            Column({ space: QhSpacing.xs }) {
              Text(this.account || '本机工作区').fontSize(QhType.titleLargeSize).fontColor(qhColors(this.dark).ink)
              if (this.account && this.workspace) {
                Text(this.workspace).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
              }
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            QhIcon({ name: 'chevron_right', color: qhColors(this.dark).mutedStrong })
          }.id(`settings-home-${this.profile}-account`).width('100%').padding({ top: QhSpacing.md, bottom: QhSpacing.md })
          .focusable(true).onClick(() => { this.onOpen('account'); }).accessibilityGroup(true)
          .accessibilityText(`${this.account || '本机工作区'}，账号设置`)
          ForEach(qhOrder('settings'), (slot: string) => {
            if (slot === 'display') { this.group('display', preferenceItems) }
            else { this.group('account', accountItems) }
          }, (slot: string) => slot)
        }.width('100%').padding(QhSpacing.md).alignItems(HorizontalAlign.Start)
      }.layoutWeight(1).width('100%').align(Alignment.Top).scrollBar(BarState.Off)
    }.width('100%').height('100%').backgroundColor(qhColors(this.dark).canvas)
  }
}

import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhAccentContent, qhColors } from '../theme/QinghuiTheme';
import { qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhIcon } from './QhIcon';
import { QhTopBar } from './QhNavigation';

class SettingsItem {
  readonly route: string;
  readonly label: string;
  readonly icon: string;

  constructor(route: string, label: string, icon: string) {
    this.route = route;
    this.label = label;
    this.icon = icon;
  }
}
const preferenceItems: SettingsItem[] = [new SettingsItem('appearance', '外观', 'palette'),
  new SettingsItem('tabs', '底栏页面', 'list'), new SettingsItem('monthDisplay', '月视图显示', 'calendar'),
  new SettingsItem('completedOptions', '已完成任务', 'task_alt')];
const accountItems: SettingsItem[] = [new SettingsItem('sync', '同步与备份', 'cloud_sync'),
  new SettingsItem('externalCalendar', '外部日历订阅', 'link'), new SettingsItem('about', '关于清辉清单', 'info')];

@ComponentV2
export struct QhSettingsHome {
  @Provider('qhAppearancePage') page: string = 'settings';
  @Param profile: boolean = false;
  @Param account: string = '';
  @Param workspace: string = '';
  @Param dark: boolean = false;
  @Param fontScale: number = 1;
  @Local gridWidth: number = 0;
  @Event onNavigate: () => void = () => {};
  @Event onOpen: (name: string) => void = (name: string) => {};

  private roleForeground(role: string, fallback: string): string {
    return qhRole(this.page, role).accent.length > 0
      ? qhAccentContent(qhRoleColors(this.dark, this.page, role), this.dark) : fallback;
  }

  @Builder
  group(title: string, entries: SettingsItem[]) {
    Column({ space: QhSpacing.sm }) {
      Text(title).fontSize(QhType.titleSmallSize).fontColor(this.roleForeground('heading', qhColors(this.dark).mutedStrong))
      GridRow({ columns: Math.max(1, Math.min(4, entries.length, Math.floor(this.gridWidth / (80 * Math.max(1, this.fontScale))))) }) {
        ForEach(entries, (item: SettingsItem) => {
          GridCol() {
            Column({ space: QhSpacing.xs }) {
              QhIcon({ name: item.icon, color: this.roleForeground('row', qhColors(this.dark).ink), iconSize: QhControl.iconLg })
              Text(item.label).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink).textAlign(TextAlign.Center)
            }
            .width('100%').constraintSize({ minHeight: QhControl.minTouch }).padding(QhSpacing.xs)
            .justifyContent(FlexAlign.Center).focusable(true).onClick(() => { this.onOpen(item.route); })
            .id(`settings-home-${this.profile}-${item.route}`).accessibilityGroup(true).accessibilityText(item.label)
          }
        }, (item: SettingsItem) => item.route)
      }.width('100%').onSizeChange((_before, size) => { this.gridWidth = Number(size.width); })
      .padding({ top: QhSpacing.sm, bottom: QhSpacing.sm })
      .backgroundColor(qhRole(this.page, 'card').accent.length > 0
        ? qhRoleColors(this.dark, this.page, 'card').primarySoft : qhColors(this.dark).surface)
      .borderRadius(qhRole(this.page, 'card').radius)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      QhTopBar({ title: this.profile ? '我的' : '设置', dark: this.dark, boldTitle: true,
        showBack: !this.profile, showMenu: this.profile, showSearch: false, showMore: false,
        onMenu: this.onNavigate, onBack: this.onNavigate })
      Scroll() {
        Column({ space: QhSpacing.lg }) {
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
            if (slot === 'display') { this.group('偏好设置', preferenceItems) }
            else { this.group('账号与数据', accountItems) }
          }, (slot: string) => slot)
        }.width('100%').padding(QhSpacing.md).alignItems(HorizontalAlign.Start)
      }.layoutWeight(1).width('100%').align(Alignment.Top)
    }.width('100%').height('100%').backgroundColor(qhColors(this.dark).canvas)
  }
}

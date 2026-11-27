import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { qhRole } from '../theme/AppearanceTheme';
import { ExternalCalendarInfo, ExternalCalendarSubscription } from '../data/ExternalCalendarModels';
import { normalizeExternalColor } from '../data/ExternalCalendarLogic';
import { QhIcon } from './QhIcon';
import { QhIconButton } from './QhPrimitives';

@ComponentV2
export struct ExternalCalendarSubscriptionCard {
  @Param subscription: ExternalCalendarSubscription = new ExternalCalendarSubscription();
  @Param dark: boolean = false;
  @Param busy: boolean = false;
  @Event onEdit: () => void = () => {};
  @Event onRefresh: () => void = () => {};
  @Event onDelete: () => void = () => {};

  build() {
    Column({ space: QhSpacing.sm }) {
      Row({ space: QhSpacing.sm }) {
        Stack() { QhIcon({ name: 'calendar', color: qhColors(this.dark).onPrimary, iconSize: 21 }) }
          .width(38).height(38).borderRadius(QhRadius.input).backgroundColor(normalizeExternalColor(this.subscription.color))
        Column() {
          Text(this.subscription.name).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontSize(QhType.titleSmallSize).fontWeight(QhWeights.semibold).fontColor(qhColors(this.dark).ink)
          Text(this.subscription.kind === 'caldav' ? 'CalDAV' : 'ICS / WebCal')
            .fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        QhIconButton({ icon: 'edit', label: '编辑订阅颜色', dark: this.dark,
          isEnabled: !this.busy, onTap: this.onEdit })
        QhIconButton({ icon: 'refresh', label: '立即刷新', dark: this.dark, isEnabled: !this.busy, onTap: this.onRefresh })
        QhIconButton({ icon: 'delete', label: '删除订阅', dark: this.dark, iconColor: qhColors(this.dark).highRed,
          isEnabled: !this.busy, onTap: this.onDelete })
      }.width('100%')
      if (this.subscription.status === 'error') {
        Text(this.subscription.lastError || '刷新失败，请检查日历来源后重试。').width('100%')
          .fontSize(QhType.bodySmallSize).fontColor(qhColors(this.dark).highRed)
      } else {
        ForEach(this.subscription.calendars, (calendar: ExternalCalendarInfo) => {
          Row({ space: QhSpacing.sm }) {
            Circle().width(8).height(8).fill(normalizeExternalColor(calendar.color))
            Text(calendar.name).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink)
            Text(calendar.enabled ? '只读' : '已隐藏').fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
          }.width('100%')
        }, (calendar: ExternalCalendarInfo) => JSON.stringify(calendar))
      }
    }.width('100%').padding(QhSpacing.md).alignItems(HorizontalAlign.Start)
      .borderRadius(qhRole('external', 'card').radius).backgroundColor(qhColors(this.dark).surface)
  }
}

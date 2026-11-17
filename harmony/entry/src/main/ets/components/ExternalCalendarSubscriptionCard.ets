import {
  QhBorder,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors
} from '../theme/QinghuiTheme';
import {
  QhIconButton,
  QhSwitch,
  QhTextButton
} from './QhPrimitives';
import {
  ExternalCalendarInfo,
  ExternalCalendarSubscription
} from '../data/ExternalCalendarModels';
import {
  externalSubscriptionLastSyncLabel,
  externalSubscriptionStatus,
  externalSubscriptionStatusLabel,
  externalSubscriptionTypeLabel,
  ExternalSubscriptionStatus,
  normalizeExternalColor
} from '../data/ExternalCalendarLogic';

@ComponentV2
export struct ExternalCalendarSubscriptionCard {
  @Param subscription: ExternalCalendarSubscription = new ExternalCalendarSubscription();
  @Param dark: boolean = false;
  @Param busy: boolean = false;
  @Param calendarBusyKey: string = '';
  @Param expanded: boolean = false;
  @Event onToggleSubscription: (enabled: boolean) => void = (enabled: boolean) => {};
  @Event onRefresh: () => void = () => {};
  @Event onEdit: () => void = () => {};
  @Event onDelete: () => void = () => {};
  @Event onToggleExpanded: () => void = () => {};
  @Event onToggleCalendar: (calendar: ExternalCalendarInfo, enabled: boolean) => void =
    (calendar: ExternalCalendarInfo, enabled: boolean) => {};

  private subscriptionTone(): string {
    const status = externalSubscriptionStatus(this.subscription);
    if (status === ExternalSubscriptionStatus.error) {
      return 'danger';
    }
    if (status === ExternalSubscriptionStatus.ok) {
      return 'success';
    }
    if (status === ExternalSubscriptionStatus.pending) {
      return 'warning';
    }
    return 'muted';
  }

  private toneColor(): string {
    const tone = this.subscriptionTone();
    if (tone === 'danger') {
      return qhColors(this.dark).highRed;
    }
    if (tone === 'success') {
      return qhColors(this.dark).green;
    }
    if (tone === 'warning') {
      return qhColors(this.dark).amber;
    }
    return qhColors(this.dark).muted;
  }

  @Builder
  calendarRow(calendar: ExternalCalendarInfo) {
    Row({ space: QhSpacing.sm }) {
      Row()
        .width(8)
        .height(8)
        .borderRadius(4)
        .backgroundColor(calendar.color)
      Column({ space: 1 }) {
        Text(calendar.name.length > 0 ? calendar.name : '未命名日历')
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(calendar.enabled ? qhColors(this.dark).ink : qhColors(this.dark).muted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(calendar.readOnly ? '服务器只读' : '外部日历')
          .width('100%')
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(1)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      QhSwitch({
        checked: calendar.enabled,
        dark: this.dark,
        isEnabled: !this.busy && this.calendarBusyKey.length === 0,
        onCheckedChange: (checked: boolean) => {
          this.onToggleCalendar(calendar, checked);
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 42 })
    .padding({ left: QhSpacing.md, right: QhSpacing.xs })
  }

  build() {
    Column({ space: QhSpacing.sm }) {
      Row({ space: QhSpacing.sm }) {
        Row()
          .width(4)
          .height(38)
          .borderRadius(2)
          .backgroundColor(normalizeExternalColor(this.subscription.color))
        Column({ space: 3 }) {
          Text(this.subscription.name)
            .width('100%')
            .fontSize(QhType.titleSmallSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Row({ space: QhSpacing.xs }) {
            Text(externalSubscriptionTypeLabel(this.subscription))
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).primary)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(QhRadius.sm)
              .backgroundColor(qhColors(this.dark).primarySoft)
            Text(`${this.subscription.calendars.length} 个日历`)
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).muted)
            Text('只读')
              .fontSize(QhType.labelMediumSize)
              .fontColor(qhColors(this.dark).mutedStrong)
          }
          .width('100%')
          Text(`${externalSubscriptionStatusLabel(this.subscription)} · ${
            externalSubscriptionLastSyncLabel(this.subscription)
          }`)
            .width('100%')
            .fontSize(QhType.labelMediumSize)
            .fontColor(this.toneColor())
            .maxLines(2)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        QhSwitch({
          checked: this.subscription.enabled,
          dark: this.dark,
          isEnabled: !this.busy,
          onCheckedChange: (checked: boolean) => {
            this.onToggleSubscription(checked);
          }
        })
      }
      .width('100%')
      if (this.subscription.lastError.length > 0) {
        Text(this.subscription.lastError)
          .width('100%')
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).highRed)
          .padding(QhSpacing.xs)
          .backgroundColor(qhColors(this.dark).redSoft)
          .borderRadius(QhRadius.sm)
          .maxLines(3)
      }
      if (this.subscription.calendars.length > 0) {
        Row({ space: QhSpacing.xs }) {
          Text(this.expanded ? '收起子日历' : '查看子日历与显示开关')
            .layoutWeight(1)
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).mutedStrong)
            .maxLines(1)
          QhIconButton({
            icon: this.expanded ? 'chevron_up' : 'chevron_down',
            label: '展开子日历',
            dark: this.dark,
            isEnabled: !this.busy,
            onTap: () => {
              this.onToggleExpanded();
            }
          })
        }
        .width('100%')
        if (this.expanded) {
          Column() {
            ForEach(this.subscription.calendars, (calendar: ExternalCalendarInfo) => {
              this.calendarRow(calendar)
            }, (calendar: ExternalCalendarInfo) =>
              `${this.subscription.id}-${calendar.id}-${calendar.enabled}`)
          }
          .width('100%')
          .backgroundColor(qhColors(this.dark).canvas)
          .borderRadius(QhRadius.md)
        }
      }
      Row({ space: QhSpacing.xs }) {
        QhTextButton({
          label: this.busy ? '刷新中' : '立即刷新',
          dark: this.dark,
          isEnabled: !this.busy,
          onTap: () => {
            this.onRefresh();
          }
        })
        Blank()
        QhTextButton({
          label: '编辑',
          dark: this.dark,
          isEnabled: !this.busy,
          onTap: () => {
            this.onEdit();
          }
        })
        QhTextButton({
          label: '删除',
          tone: 'danger',
          dark: this.dark,
          isEnabled: !this.busy,
          onTap: () => {
            this.onDelete();
          }
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(QhSpacing.md)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(QhRadius.lg)
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
  }
}

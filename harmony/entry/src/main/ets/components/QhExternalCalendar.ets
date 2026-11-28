import { QhContentDialog } from './QhContentDialog';
import { common } from '@kit.AbilityKit';
import { qhAppearance, qhRole } from '../theme/AppearanceTheme';
import {
  QhBorder,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhAccentContent,
  qhColors,
  qhWithAlpha
} from '../theme/QinghuiTheme';
import {
  ExternalCalendarEvent
} from '../data/ExternalCalendarModels';
import {
  externalEventDateLabel,
  externalEventStatusLabel,
  externalEventTimeLabel
} from '../data/ExternalCalendarLogic';
import { formatLongDate } from '../data/TaskLogic';
import {
  QhIconButton,
  QhTextButton
} from './QhPrimitives';
import { QhIcon } from './QhIcon';

@ComponentV2
export struct QhExternalEventRow {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param event: ExternalCalendarEvent = new ExternalCalendarEvent();
  @Param dark: boolean = false;
  @Param showDivider: boolean = true;
  @Event onTap: () => void = () => {};

  build() {
    Column() {
      Row({ space: QhSpacing.sm }) {
        Row()
          .width(3)
          .height(38)
          .borderRadius(2)
          .backgroundColor(this.event.calendarColor)
        Column({ space: 2 }) {
          Text(this.event.title)
            .width('100%')
            .fontSize(QhType.bodyLargeSize)
            .fontWeight(QhWeights.medium)
            .fontColor(qhColors(this.dark).ink)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(`${externalEventTimeLabel(this.event)} · ${
            this.event.sourceName.length > 0 ? this.event.sourceName : this.event.calendarName
          }`)
            .width('100%')
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).mutedStrong)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text('只读')
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(qhRole(this.appearancePage, 'event').radius)
          .backgroundColor(qhWithAlpha(this.event.calendarColor, '18'))
      }
      .width('100%')
      .constraintSize({ minHeight: 54 })
      .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs, bottom: QhSpacing.xs })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.onTap();
      })
      .accessibilityText(
        `${this.event.title}，${externalEventTimeLabel(this.event)}，${
          this.event.sourceName.length > 0 ? this.event.sourceName : this.event.calendarName
        }，只读外部日程`
      )
      if (this.showDivider && qhAppearance(this.appearancePage).layout('divider') === 'inset') {
        Row()
          .width('100%')
          .height(QhBorder.hairline)
          .backgroundColor(qhColors(this.dark).line)
          .margin({ left: QhSpacing.md })
      }
    }
    .width('100%')
  }
}

@ComponentV2
export struct QhExternalCalendarStatus {
  @Param dark: boolean = false;
  @Param loading: boolean = false;
  @Param message: string = '';
  @Param tone: string = 'warning';
  @Event onRetry: () => void = () => {};

  private color(): string {
    if (this.tone === 'danger') {
      return qhColors(this.dark).highRed;
    }
    if (this.tone === 'primary') {
      return qhAccentContent(qhColors(this.dark), this.dark);
    }
    return qhColors(this.dark).mutedStrong;
  }

  build() {
    if (this.loading || this.message.length > 0) {
      Row({ space: QhSpacing.xs }) {
        QhIcon({
          name: this.loading ? 'refresh' : 'info',
          color: this.color(),
          iconSize: 16
        })
        Text(this.loading ? '正在更新外部日历…' : this.message)
          .layoutWeight(1)
          .fontSize(QhType.labelMediumSize)
          .fontColor(this.color())
          .maxLines(2)
        if (!this.loading && this.message.length > 0) {
          QhTextButton({
            label: '重试',
            dark: this.dark,
            onTap: () => {
              this.onRetry();
            }
          })
        }
      }
      .width('100%')
      .constraintSize({ minHeight: 36 })
      .padding({ left: QhSpacing.sm, right: QhSpacing.xs })
      .backgroundColor(this.tone === 'danger'
        ? qhColors(this.dark).redSoft
        : qhColors(this.dark).surface)
      .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
      .borderRadius(QhRadius.md)
      .margin({ left: QhSpacing.sm, right: QhSpacing.sm, bottom: QhSpacing.xs })
    }
  }
}

@ComponentV2
export struct QhExternalEventDialog {
  @Param event: ExternalCalendarEvent = new ExternalCalendarEvent();
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Local linkError: string = '';

  @Builder
  details() {
    Text(`${this.event.startDate}${this.event.allDay || !this.event.startTime ? '' : ' ' + this.event.startTime}${
      this.event.endDate !== this.event.startDate ? ' 至 ' + this.event.endDate + (this.event.endTime ? ' ' + this.event.endTime : '') :
      this.event.allDay ? ' · 全天' : this.event.endTime ? ' 至 ' + this.event.endTime : ''}`)
      .fontSize(QhType.bodyLargeSize).fontColor(qhColors(this.dark).ink)
    if (this.event.location) { Text(this.event.location).fontColor(qhColors(this.dark).mutedStrong) }
    if (this.event.description) {
      Text(this.event.description).width('100%').fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink)
        .copyOption(CopyOptions.LocalDevice)
    }
    Text(`来源：${this.event.sourceName || this.event.calendarName}`).fontSize(QhType.bodySmallSize).fontColor(qhColors(this.dark).mutedStrong)
    Text('如需为这项日程设置提醒，可复制标题后新建任务。').fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
    if (this.linkError) { Text(this.linkError).fontColor(qhColors(this.dark).highRed) }
  }

  build() {
    QhContentDialog({ page: 'external', dark: this.dark, title: this.event.title, subtitle: '外部日历 · 只读',
      subtitleColor: this.event.calendarColor,
      secondaryLabel: /^https?:\/\//i.test(this.event.url) ? '打开来源' : '', body: () => { this.details() },
      onPrimary: this.onClose, onDismiss: this.onClose, onSecondary: () => {
        const host = this.getUIContext().getHostContext() as common.UIAbilityContext;
        host.openLink(this.event.url).catch(() => { this.linkError = '无法打开来源链接'; });
      } })
  }
}

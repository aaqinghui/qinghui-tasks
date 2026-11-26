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
export struct QhExternalEventDetailSheet {
  @Provider('qhAppearancePage') appearancePage: string = 'external';
  @Param event: ExternalCalendarEvent = new ExternalCalendarEvent();
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};

  @Builder
  detailBadge(label: string) {
    Text(label)
      .fontSize(QhType.labelLargeSize)
      .fontColor(qhColors(this.dark).mutedStrong)
      .padding({ left: QhSpacing.sm, right: QhSpacing.sm, top: QhSpacing.xs, bottom: QhSpacing.xs })
      .backgroundColor(qhColors(this.dark).canvas)
      .borderRadius(QhRadius.chip)
  }

  @Builder
  detailLine(label: string, value: string) {
    if (value.length > 0) {
      Row({ space: QhSpacing.sm }) {
        Text(label)
          .width(64)
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
        Text(value)
          .layoutWeight(1)
          .fontSize(QhType.bodyMediumSize)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(4)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.onClose();
        })
      Column() {
        Row() {
          Row()
            .width(38)
            .height(4)
            .borderRadius(2)
            .backgroundColor(qhColors(this.dark).line)
          Blank()
          QhIconButton({
            icon: 'close',
            label: '关闭外部日程详情',
            dark: this.dark,
            onTap: () => {
              this.onClose();
            }
          })
        }
        .width('100%')
        .height(48)
        Scroll() {
          Column({ space: QhSpacing.md }) {
            Row({ space: QhSpacing.xs }) {
              Row()
                .width(4)
                .height(28)
                .borderRadius(2)
                .backgroundColor(this.event.calendarColor)
              this.detailBadge('只读日程')
              if (this.event.recurring) {
                this.detailBadge('来自重复日程')
              }
              Blank()
            }
            .width('100%')
            Text(this.event.title)
              .width('100%')
              .fontSize(QhType.headlineSize)
              .fontWeight(QhWeights.bold)
              .fontColor(qhColors(this.dark).ink)
            Column({ space: QhSpacing.sm }) {
              this.detailLine('日期', externalEventDateLabel(this.event) === this.event.startDate
                ? formatLongDate(this.event.startDate)
                : `${formatLongDate(this.event.startDate)} 至 ${formatLongDate(this.event.endDate)}`)
              this.detailLine('时间', externalEventTimeLabel(this.event))
              this.detailLine('来源', this.event.sourceName.length > 0
                ? this.event.sourceName
                : this.event.calendarName)
              this.detailLine('地点', this.event.location)
              this.detailLine('状态', externalEventStatusLabel(this.event.status))
              this.detailLine('说明', this.event.description)
            }
            .width('100%')
            .padding(QhSpacing.md)
            .backgroundColor(qhColors(this.dark).canvas)
            .borderRadius(QhRadius.lg)
            Text('外部日历由服务器只读同步。这里不会出现完成、编辑或加入矩阵的操作。')
              .width('100%')
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .width('100%')
          .padding({ left: QhSpacing.lg, right: QhSpacing.lg, bottom: QhSpacing.lg })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('74%')
      .padding({ top: QhSpacing.xs })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: qhRole('external', 'sheet').radius, topRight: qhRole('external', 'sheet').radius })
      .shadow({
        radius: 18,
        color: qhColors(this.dark).shadowStrong,
        offsetX: 0,
        offsetY: -4
      })
    }
    .width('100%')
    .height('100%')
  }
}

import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { qhRole } from '../theme/AppearanceTheme';
import { QhButton, QhTextButton } from './QhPrimitives';
import { QhIcon } from './QhIcon';

export class AgentApprovalField {
  label: string;
  value: string;

  constructor(label: string, value: string) {
    this.label = label;
    this.value = value;
  }
}

export class AgentApprovalView {
  operationId: string;
  name: string;
  label: string;
  title: string;
  summary: string;
  fields: AgentApprovalField[];
  warning: string;
  details: string;

  constructor(
    operationId: string,
    name: string,
    label: string,
    title: string,
    summary: string,
    fields: AgentApprovalField[],
    warning: string,
    details: string,
  ) {
    this.operationId = operationId;
    this.name = name;
    this.label = label;
    this.title = title;
    this.summary = summary;
    this.fields = fields;
    this.warning = warning;
    this.details = details;
  }

  static empty(): AgentApprovalView {
    return new AgentApprovalView('', '', '', '', '', [], '', '');
  }
}

/**
 * Friendly approval sheet body. The page hosts it in a bottom window dialog; cancel,
 * backdrop and system back are handled by the host and reject the call.
 */
@ComponentV2
export struct AgentApprovalSheet {
  @Consumer('qhAppearancePage') appearancePage: string = '';

  private sheetRadius(): number {
    const sheet = qhRole(this.appearancePage, 'sheet');
    return sheet.customRadius ? sheet.radius : QhRadius.xl;
  }
  @Param approval: AgentApprovalView = AgentApprovalView.empty();
  @Param dark: boolean = false;
  @Param bottomInset: number = 0;
  @Event onAllow: () => void = () => {};
  @Event onReject: () => void = () => {};
  @Local detailsOpen: boolean = false;

  private destructive(): boolean {
    return ['task_delete', 'task_purge', 'category_delete', 'tag_delete', 'filter_delete']
      .indexOf(this.approval.name) >= 0;
  }

  @Builder
  fieldsBlock() {
    Column({ space: QhSpacing.xs }) {
      ForEach(this.approval.fields, (field: AgentApprovalField) => {
        Row() {
          Text(field.label)
            .width(QhSpacing.xxl * 2 + QhSpacing.xs)
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
          Text(field.value)
            .layoutWeight(1)
            .fontSize(QhType.bodyMediumSize)
            .fontColor(qhColors(this.dark).ink)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }, (field: AgentApprovalField) => `${field.label}:${field.value}`)
    }
    .width('100%')
    .padding(QhSpacing.sm)
    .backgroundColor(qhColors(this.dark).controlSurface)
    .borderRadius(QhRadius.md)
  }

  @Builder
  detailsBlock() {
    Column({ space: QhSpacing.xs }) {
      Row() {
        Text('详情')
          .layoutWeight(1)
          .fontSize(QhType.labelLargeSize)
          .fontColor(qhColors(this.dark).mutedStrong)
        QhIcon({
          name: this.detailsOpen ? 'chevron_up' : 'chevron_down',
          color: qhColors(this.dark).muted,
          iconSize: 18
        })
      }
      .width('100%')
      .constraintSize({ minHeight: QhControl.minTouch })
      .alignItems(VerticalAlign.Center)
      .onClick(() => { this.detailsOpen = !this.detailsOpen; })
      .accessibilityGroup(true)
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText(this.detailsOpen ? '收起详情' : '展开详情')
      if (this.detailsOpen) {
        Text(this.approval.details)
          .width('100%')
          .padding(QhSpacing.sm)
          .fontSize(QhType.bodySmallSize)
          .lineHeight(QhType.bodySmallLine)
          .fontColor(qhColors(this.dark).mutedStrong)
          .copyOption(CopyOptions.LocalDevice)
          .backgroundColor(qhColors(this.dark).controlSurface)
          .borderRadius(QhRadius.sm)
      }
    }
    .width('100%')
  }

  build() {
    Column({ space: QhSpacing.sm }) {
      Row()
        .width(QhControl.sheetHandleWidth)
        .height(QhControl.sheetHandleHeight)
        .borderRadius(QhControl.sheetHandleHeight / 2)
        .backgroundColor(qhColors(this.dark).line)
        .margin({ top: QhSpacing.xs })
      Scroll() {
        Column({ space: QhSpacing.sm }) {
          Text('允许执行这个操作？')
            .width('100%')
            .fontSize(QhType.titleLargeSize)
            .lineHeight(QhType.titleLargeLine)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          Column({ space: 2 }) {
            Text(this.approval.title.length > 0 ? this.approval.title : this.approval.label)
              .width('100%')
              .fontSize(QhType.titleMediumSize)
              .fontWeight(QhWeights.medium)
              .fontColor(qhColors(this.dark).ink)
            if (this.approval.summary.length > 0) {
              Text(this.approval.summary)
                .width('100%')
                .fontSize(QhType.bodyMediumSize)
                .fontColor(qhColors(this.dark).mutedStrong)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          if (this.approval.fields.length > 0) {
            this.fieldsBlock()
          }
          if (this.approval.warning.length > 0) {
            Text(this.approval.warning)
              .width('100%')
              .padding(QhSpacing.sm)
              .fontSize(QhType.bodySmallSize)
              .fontColor(qhColors(this.dark).amber)
              .backgroundColor(qhColors(this.dark).amberSoft)
              .borderRadius(QhRadius.md)
          }
          if (this.approval.details.length > 0) {
            this.detailsBlock()
          }
          Row({ space: QhSpacing.sm }) {
            Blank()
            QhTextButton({
              label: '取消',
              dark: this.dark,
              onTap: () => { this.onReject(); }
            })
            QhButton({
              label: this.destructive() ? '继续删除' : '允许一次',
              tone: this.destructive() ? 'danger' : 'primary',
              dark: this.dark,
              onTap: () => { this.onAllow(); }
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .constraintSize({ maxHeight: 560 })
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .padding({ left: QhSpacing.lg, right: QhSpacing.lg, top: QhSpacing.xs,
      bottom: QhSpacing.md + this.bottomInset })
    .background(qhColors(this.dark).surface, {
      ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM]
    })
    .borderRadius({ topLeft: this.sheetRadius(), topRight: this.sheetRadius() })
    .alignItems(HorizontalAlign.Center)
  }
}

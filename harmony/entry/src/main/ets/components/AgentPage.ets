import { QhButton, QhChip, QhTextField } from './QhPrimitives';
import { QhTopBar } from './QhNavigation';
import { QhIcon } from './QhIcon';
import { QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';

@ComponentV2
export struct AgentPage {
  @Param dark: boolean = false;
  @Param page: string = '';
  @Local draft: string = '';

  private suggestions(): string[] {
    return [
      '明天下午三点提醒我交周报',
      '这周还有哪些没完成的任务',
      '把「整理书桌」移到生活清单'
    ];
  }

  build() {
    Column() {
      QhTopBar({
        page: this.page,
        title: '助手',
        dark: this.dark,
        showSearch: false,
        showMore: false,
        showDivider: true
      })
      Column({ space: QhSpacing.md }) {
        Column({ space: QhSpacing.sm }) {
          Stack() {
            QhIcon({ name: 'assistant', iconSize: 32, color: qhColors(this.dark).primary })
          }
          .width(64)
          .height(64)
          .borderRadius(32)
          .backgroundColor(qhColors(this.dark).primarySoft)
          Text('清辉助手')
            .fontSize(QhType.titleLargeSize)
            .fontWeight(QhWeights.semibold)
            .fontColor(qhColors(this.dark).ink)
          Text('模型尚未配置。配置后可以直接创建、整理和查询任务。')
            .fontSize(QhType.bodyMediumSize)
            .fontColor(qhColors(this.dark).muted)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)

        Column({ space: QhSpacing.xs }) {
          ForEach(this.suggestions(), (suggestion: string) => {
            QhChip({
              label: suggestion,
              selected: false,
              dark: this.dark,
              outlined: true,
              onTap: () => { this.draft = suggestion; }
            })
          }, (suggestion: string) => suggestion)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: QhSpacing.xl, right: QhSpacing.xl })
      .justifyContent(FlexAlign.Center)

      Row({ space: QhSpacing.xs }) {
        QhTextField({
          value: this.draft,
          placeholder: '配置模型后开始',
          dark: this.dark,
          multiline: false,
          onValueChange: (value: string) => { this.draft = value; }
        })
          .layoutWeight(1)
        QhButton({
          label: '发送',
          dark: this.dark,
          isEnabled: false,
          onTap: () => {}
        })
      }
      .width('100%')
      .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.sm, bottom: QhSpacing.sm })
      .alignItems(VerticalAlign.Bottom)
    }
    .width('100%')
    .height('100%')
  }
}

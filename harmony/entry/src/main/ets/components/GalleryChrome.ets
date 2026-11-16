import { QhBorder, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhSegmented } from './QhNavigation';

@ComponentV2
export struct QhGalleryHero {
  @Param dark: boolean = false;
  @Event onThemeChange: (dark: boolean) => void = (dark: boolean) => {};

  build() {
    Column({ space: QhSpacing.md }) {
      Row({ space: QhSpacing.sm }) {
        Column({ space: QhSpacing.xxs }) {
          Text('清辉组件契约')
            .fontSize(QhType.displayMediumSize)
            .fontWeight(QhWeights.bold)
            .fontColor(qhColors(this.dark).ink)
          Text('ArkUI · Stage · API 26')
            .fontSize(QhType.bodySmallSize)
            .fontColor(qhColors(this.dark).muted)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Row() {
          QhSegmented({
            labels: ['浅色', '深色'],
            selected: this.dark ? 1 : 0,
            dark: this.dark,
            compact: true,
            onSelect: (index: number) => {
              this.onThemeChange(index === 1);
            }
          })
        }
        .width(132)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      Row({ space: QhSpacing.xs }) {
        QhGlyphMini({ label: '固定数据', dark: this.dark, tone: 'primary' })
        QhGlyphMini({ label: '语义 token', dark: this.dark, tone: 'green' })
        QhGlyphMini({ label: 'Qh* 组件', dark: this.dark, tone: 'violet' })
      }
      .width('100%')
    }
    .width('100%')
    .padding(QhSpacing.lg)
    .backgroundColor(qhColors(this.dark).surface)
    .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
    .borderRadius(QhRadius.xl)
    .shadow({ radius: 8, color: qhColors(this.dark).shadowSoft, offsetX: 0, offsetY: 3 })
  }
}

@ComponentV2
export struct QhGallerySectionHeading {
  @Param number: string = '';
  @Param title: string = '';
  @Param note: string = '';
  @Param dark: boolean = false;

  build() {
    Row({ space: QhSpacing.sm }) {
      Row() {
        Text(this.number)
          .fontSize(QhType.labelMediumSize)
          .fontWeight(QhWeights.bold)
          .fontColor(qhColors(this.dark).primary)
      }
      .width(34)
      .height(26)
      .borderRadius(13)
      .backgroundColor(qhColors(this.dark).primarySoft)
      .justifyContent(FlexAlign.Center)
      Column({ space: 1 }) {
        Text(this.title)
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.bold)
          .fontColor(qhColors(this.dark).ink)
        Text(this.note)
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }
}

@ComponentV2
export struct QhGlyphMini {
  @Param label: string = '';
  @Param dark: boolean = false;
  @Param tone: string = 'primary';

  private computeForeground(): string {
    if (this.tone === 'green') {
      return qhColors(this.dark).green;
    }
    if (this.tone === 'violet') {
      return qhColors(this.dark).violet;
    }
    return qhColors(this.dark).primary;
  }

  private computeBackground(): string {
    if (this.tone === 'green') {
      return qhColors(this.dark).greenSoft;
    }
    if (this.tone === 'violet') {
      return qhColors(this.dark).violetSoft;
    }
    return qhColors(this.dark).primarySoft;
  }

  build() {
    Row({ space: QhSpacing.xxs }) {
      Row()
        .width(6)
        .height(6)
        .borderRadius(3)
        .backgroundColor(this.computeForeground())
      Text(this.label)
        .fontSize(QhType.labelMediumSize)
        .fontWeight(QhWeights.medium)
        .fontColor(this.computeForeground())
    }
    .height(28)
    .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
    .borderRadius(14)
    .backgroundColor(this.computeBackground())
    .alignItems(VerticalAlign.Center)
  }
}

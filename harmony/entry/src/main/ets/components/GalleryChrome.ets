import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';

@ComponentV2
export struct QhGallerySectionHeading {
  @Param number: string = '';
  @Param title: string = '';
  @Param note: string = '';
  @Param dark: boolean = false;

  build() {
    Row({ space: QhSpacing.sm }) {
      Text(this.number)
        .width(30)
        .fontSize(QhType.labelMediumSize)
        .fontWeight(QhWeights.bold)
        .fontColor(qhColors(this.dark).primary)
      Column({ space: 1 }) {
        Text(this.title)
          .fontSize(QhType.titleMediumSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        Text(this.note)
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .constraintSize({ minHeight: 40 })
    .padding({
      left: QhSpacing.xs,
      right: QhSpacing.xs,
      top: 2,
      bottom: 2
    })
    .borderRadius(QhRadius.sm)
    .backgroundColor(qhColors(this.dark).canvas)
    .alignItems(VerticalAlign.Center)
  }
}

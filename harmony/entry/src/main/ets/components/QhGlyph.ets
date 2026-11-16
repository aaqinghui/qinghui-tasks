@ComponentV2
export struct QhGlyph {
  @Param kind: string = 'plus';
  @Param color: string = '';
  @Param glyphSize: number = 24;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.kind === 'plus') {
        Row()
          .width(this.glyphSize * 0.58)
          .height(2)
          .borderRadius(1)
          .backgroundColor(this.color)
        Row()
          .width(2)
          .height(this.glyphSize * 0.58)
          .borderRadius(1)
          .backgroundColor(this.color)
      } else if (this.kind === 'search') {
        Row()
          .width(this.glyphSize * 0.52)
          .height(this.glyphSize * 0.52)
          .border({ width: 2, color: this.color })
          .borderRadius(this.glyphSize)
          .offset({ x: -this.glyphSize * 0.08, y: -this.glyphSize * 0.08 })
        Row()
          .width(2)
          .height(this.glyphSize * 0.31)
          .borderRadius(1)
          .backgroundColor(this.color)
          .rotate({ angle: -45 })
          .offset({ x: this.glyphSize * 0.26, y: this.glyphSize * 0.26 })
      } else if (this.kind === 'check') {
        Row()
          .width(this.glyphSize * 0.34)
          .height(2)
          .borderRadius(1)
          .backgroundColor(this.color)
          .rotate({ angle: 45 })
          .offset({ x: -this.glyphSize * 0.12, y: this.glyphSize * 0.08 })
        Row()
          .width(this.glyphSize * 0.58)
          .height(2)
          .borderRadius(1)
          .backgroundColor(this.color)
          .rotate({ angle: -48 })
          .offset({ x: this.glyphSize * 0.08, y: -this.glyphSize * 0.01 })
      } else if (this.kind === 'task') {
        Stack() {
          Row()
            .width(this.glyphSize * 0.5)
            .height(1.5)
            .borderRadius(1)
            .backgroundColor(this.color)
            .offset({ x: this.glyphSize * 0.08, y: -this.glyphSize * 0.18 })
          Row()
            .width(this.glyphSize * 0.34)
            .height(1.5)
            .borderRadius(1)
            .backgroundColor(this.color)
            .offset({ x: this.glyphSize * 0.02, y: 0 })
        }
        .width(this.glyphSize * 0.74)
        .height(this.glyphSize * 0.66)
        .border({ width: 1.8, color: this.color })
        .borderRadius(this.glyphSize * 0.15)
      } else if (this.kind === 'matrix') {
        Column({ space: this.glyphSize * 0.12 }) {
          Row({ space: this.glyphSize * 0.12 }) {
            Row().width(this.glyphSize * 0.27).height(this.glyphSize * 0.27)
              .backgroundColor(this.color).borderRadius(2)
            Row().width(this.glyphSize * 0.27).height(this.glyphSize * 0.27)
              .backgroundColor(this.color).borderRadius(2)
          }
          Row({ space: this.glyphSize * 0.12 }) {
            Row().width(this.glyphSize * 0.27).height(this.glyphSize * 0.27)
              .backgroundColor(this.color).borderRadius(2)
            Row().width(this.glyphSize * 0.27).height(this.glyphSize * 0.27)
              .backgroundColor(this.color).borderRadius(2)
          }
        }
      } else if (this.kind === 'calendar') {
        Column() {
          Row()
            .width(this.glyphSize * 0.68)
            .height(1.8)
            .backgroundColor(this.color)
            .margin({ top: this.glyphSize * 0.16 })
          Row()
            .width(this.glyphSize * 0.32)
            .height(this.glyphSize * 0.3)
            .border({ width: 1.5, color: this.color })
            .borderRadius(3)
            .margin({ top: this.glyphSize * 0.1 })
        }
        .width(this.glyphSize * 0.72)
        .height(this.glyphSize * 0.66)
        .border({ width: 1.8, color: this.color })
        .borderRadius(this.glyphSize * 0.15)
      } else if (this.kind === 'inbox') {
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width(this.glyphSize * 0.78)
            .height(this.glyphSize * 0.58)
            .border({ width: 1.8, color: this.color })
            .borderRadius(this.glyphSize * 0.12)
          Row()
            .width(this.glyphSize * 0.42)
            .height(1.8)
            .borderRadius(1)
            .backgroundColor(this.color)
            .offset({ x: 0, y: this.glyphSize * 0.08 })
          Row()
            .width(this.glyphSize * 0.13)
            .height(1.8)
            .borderRadius(1)
            .backgroundColor(this.color)
            .offset({ x: 0, y: -this.glyphSize * 0.04 })
        }
        .width(this.glyphSize * 0.9)
        .height(this.glyphSize * 0.8)
      } else if (this.kind === 'more') {
        Row({ space: this.glyphSize * 0.1 }) {
          Row().width(this.glyphSize * 0.1).height(this.glyphSize * 0.1)
            .borderRadius(this.glyphSize).backgroundColor(this.color)
          Row().width(this.glyphSize * 0.1).height(this.glyphSize * 0.1)
            .borderRadius(this.glyphSize).backgroundColor(this.color)
          Row().width(this.glyphSize * 0.1).height(this.glyphSize * 0.1)
            .borderRadius(this.glyphSize).backgroundColor(this.color)
        }
      } else if (this.kind === 'back') {
        Row()
          .width(this.glyphSize * 0.34)
          .height(2)
          .borderRadius(1)
          .backgroundColor(this.color)
          .rotate({ angle: -45 })
          .offset({ x: -this.glyphSize * 0.04, y: -this.glyphSize * 0.11 })
        Row()
          .width(this.glyphSize * 0.34)
          .height(2)
          .borderRadius(1)
          .backgroundColor(this.color)
          .rotate({ angle: 45 })
          .offset({ x: -this.glyphSize * 0.04, y: this.glyphSize * 0.11 })
        Row()
          .width(this.glyphSize * 0.54)
          .height(2)
          .borderRadius(1)
          .backgroundColor(this.color)
          .offset({ x: this.glyphSize * 0.06 })
      } else if (this.kind === 'chevron') {
        Row()
          .width(this.glyphSize * 0.35)
          .height(2)
          .borderRadius(1)
          .backgroundColor(this.color)
          .rotate({ angle: 45 })
          .offset({ x: -this.glyphSize * 0.08, y: -this.glyphSize * 0.1 })
        Row()
          .width(this.glyphSize * 0.35)
          .height(2)
          .borderRadius(1)
          .backgroundColor(this.color)
          .rotate({ angle: -45 })
          .offset({ x: -this.glyphSize * 0.08, y: this.glyphSize * 0.1 })
      } else if (this.kind === 'close') {
        Row()
          .width(this.glyphSize * 0.6)
          .height(2)
          .borderRadius(1)
          .backgroundColor(this.color)
          .rotate({ angle: 45 })
        Row()
          .width(this.glyphSize * 0.6)
          .height(2)
          .borderRadius(1)
          .backgroundColor(this.color)
          .rotate({ angle: -45 })
      } else if (this.kind === 'menu') {
        Column({ space: this.glyphSize * 0.16 }) {
          Row().width(this.glyphSize * 0.68).height(2)
            .borderRadius(1).backgroundColor(this.color)
          Row().width(this.glyphSize * 0.68).height(2)
            .borderRadius(1).backgroundColor(this.color)
          Row().width(this.glyphSize * 0.48).height(2)
            .borderRadius(1).backgroundColor(this.color)
        }
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width(this.glyphSize)
    .height(this.glyphSize)
  }
}

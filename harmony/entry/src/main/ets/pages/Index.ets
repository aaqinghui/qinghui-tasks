@Entry
@ComponentV2
struct Index {
  build() {
    Column() {
      Text('清辉清单')
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor('#182033')
      Text('Qh Gallery')
        .fontSize(16)
        .fontColor('#6F778A')
        .margin({ top: 8 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#F7F8FB')
  }
}

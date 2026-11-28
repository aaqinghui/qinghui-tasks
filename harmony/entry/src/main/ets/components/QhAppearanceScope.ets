@ComponentV2
export struct QhAppearanceScope {
  @Param page: string = '';
  @Provider('qhAppearancePage') appearancePage: string = '';
  @BuilderParam content: () => void = this.empty;

  aboutToAppear(): void { this.updateScope(); }

  @Monitor('page')
  updateScope(): void { this.appearancePage = this.page; }

  @Builder
  empty() {}

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

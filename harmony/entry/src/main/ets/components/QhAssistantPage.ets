import { qhColors } from '../theme/QinghuiTheme';

/**
 * Root of an assistant child page. The page replaces the assistant conversation inside the
 * main section; the shell hides the bottom bar while it is open. It is deliberately not a
 * dialog: no scrim, no second window and no platform window corners.
 */
@ComponentV2
export struct QhAssistantPage {
  @Param dark: boolean = false;
  @BuilderParam content: () => void;

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
  }
}

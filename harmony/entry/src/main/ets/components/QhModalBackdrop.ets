import { qhColors } from '../theme/QinghuiTheme';

@ComponentV2
export struct QhModalBackdrop {
  @Param dark: boolean = false;
  @Param progress: number = 1;
  @Event onDismiss: () => void = () => {};

  build() {
    Column().width('100%').height('100%').backgroundColor(qhColors(this.dark).scrim)
      .opacity(this.progress).onClick(this.onDismiss).accessibilityLevel('no')
  }
}

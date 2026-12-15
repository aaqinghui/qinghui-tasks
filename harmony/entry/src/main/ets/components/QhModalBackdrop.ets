import { qhScrimColor } from '../theme/QinghuiTheme';

@ComponentV2
export struct QhModalBackdrop {
  @Param dark: boolean = false;
  @Param progress: number = 1;
  @Param surface: string = 'dialog';
  @Param fill: ResourceColor | undefined = undefined;
  @Event onDismiss: () => void = () => {};

  build() {
    Column().width('100%').height('100%')
      .background(this.fill ?? qhScrimColor(this.surface), {
        ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM]
      })
      .opacity(this.progress).onClick(this.onDismiss).accessibilityLevel('no')
  }
}

import { QhContentDialog } from './QhContentDialog';
import { qhFormColumn } from './QhFormLayout';
import { requestQhFocus } from './QhFocus';
import { QhModalFrame } from './QhModalFrame';
import { QhButton, QhTextButton } from './QhPrimitives';
import { qhRole } from '../theme/AppearanceTheme';
import { QhControl, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';

@ComponentV2
export struct QhSheetHandle {
  @Param dark: boolean = false;

  build() {
    Row() {
      Row()
        .width(QhControl.sheetHandleWidth)
        .height(QhControl.sheetHandleHeight)
        .borderRadius(QhControl.sheetHandleHeight / 2)
        .backgroundColor(qhColors(this.dark).line)
    }
    .width('100%')
    .padding({ top: QhSpacing.xs, bottom: QhSpacing.xxs / 2 })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .flexShrink(0)
  }
}

@ComponentV2
export struct QhFormHost {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param ready: boolean = true;
  @Param dismissOnBackdrop: boolean = true;
  @Param presentation: string = 'dialog';
  @Param page: string = '';
  @Param dark: boolean = false;
  @Param title: string = '';
  @Param titleActionIcon: string = '';
  @Param titleActionLabel: string = '';
  @Param primaryLabel: string = '保存';
  @Param secondaryLabel: string = '取消';
  @Param primaryEnabled: boolean = true;
  @Param primaryFilled: boolean = true;
  @Param customPanel: boolean = false;
  @Param initialFocusId: string = '';
  @Param returnFocusId: string = '';
  @Event onDismiss: () => void = () => {};
  @Event onTitleAction: () => void = () => {};
  @Event onPrimary: () => void = () => {};
  @Event onSecondary: () => void = () => { this.onDismiss(); };
  @BuilderParam body: () => void;

  aboutToAppear(): void {
    if (this.initialFocusId) { requestQhFocus(this.getUIContext(), this.initialFocusId); }
  }

  aboutToDisappear(): void {
    if (this.returnFocusId) { requestQhFocus(this.getUIContext(), this.returnFocusId); }
  }

  @Builder
  sheet() {
    if (this.customPanel) { this.body() } else {
      Flex(qhFormColumn(QhSpacing.sm)) {
        Text(this.title).fontSize(QhType.titleLargeSize).fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink).width('100%').flexShrink(0)
        Scroll() {
          Column({ space: QhSpacing.sm }) { this.body() }.alignItems(HorizontalAlign.Start).width('100%')
        }.width('100%').flexShrink(1).scrollBar(BarState.Off)
        Row({ space: QhSpacing.xs }) {
          if (this.secondaryLabel) { QhTextButton({ dark: this.dark, label: this.secondaryLabel, onTap: this.onSecondary }) }
          Blank()
          QhButton({ dark: this.dark, label: this.primaryLabel, isEnabled: this.primaryEnabled, onTap: this.onPrimary })
        }.width('100%').flexShrink(0)
      }.width('100%').height('auto').constraintSize({ maxHeight: '92%' }).padding(QhSpacing.lg)
        .background(qhColors(this.dark).surface, {
          ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM]
        })
        .borderRadius({ topLeft: qhRole(this.page || this.appearancePage, 'sheet').radius,
          topRight: qhRole(this.page || this.appearancePage, 'sheet').radius })
    }
  }

  build() {
    if (this.presentation === 'sheet') {
      QhModalFrame({ dark: this.dark, bottom: true, ready: this.ready, dismissOnBackdrop: this.dismissOnBackdrop,
        onDismiss: this.onDismiss, panel: () => { this.sheet() } })
    } else {
      QhContentDialog({ dark: this.dark, ready: this.ready, dismissOnBackdrop: this.dismissOnBackdrop, page: this.page || this.appearancePage, title: this.title,
        titleActionIcon: this.titleActionIcon, titleActionLabel: this.titleActionLabel,
        primaryLabel: this.primaryLabel, secondaryLabel: this.secondaryLabel, primaryEnabled: this.primaryEnabled,
        primaryFilled: this.primaryFilled,
        onTitleAction: this.onTitleAction,
        onPrimary: this.onPrimary, onSecondary: this.onSecondary, onDismiss: this.onDismiss,
        body: () => { this.body() } })
    }
  }
}

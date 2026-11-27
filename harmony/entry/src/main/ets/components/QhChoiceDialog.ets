import { qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhControl, QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import { QhFormHost } from './QhFormHost';
import { QhIcon } from './QhIcon';

@ComponentV2
export struct QhChoiceDialog {
  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param page: string = '';
  @Param title: string = '';
  @Param titleFocusId: string = '';
  @Param closeLabel: string = '取消';
  @Param options: string[] = [];
  @Param selectedIndex: number = -1;
  @Param dark: boolean = false;
  @Event onSelect: (index: number) => void = () => {};
  @Event onClose: () => void = () => {};

  @Builder
  optionsList() {
    Column() {
      ForEach(this.options, (option: string, index: number) => {
        Row({ space: QhSpacing.xs }) {
          Text(option).layoutWeight(1).fontSize(QhType.bodyLargeSize).fontColor(qhColors(this.dark).ink)
          if (index === this.selectedIndex) {
            QhIcon({ name: 'check', color: qhRoleColors(this.dark, this.page || this.appearancePage, 'row').primary,
              iconSize: QhControl.iconMd })
          }
        }.id(this.titleFocusId ? this.titleFocusId + '-' + index : '').width('100%')
        .constraintSize({ minHeight: QhControl.minTouch }).padding({ left: QhSpacing.sm, right: QhSpacing.sm })
        .borderRadius(qhRole(this.page || this.appearancePage, 'row').radius)
        .focusable(true).defaultFocus(this.selectedIndex === index)
        .accessibilityRole(AccessibilityRoleType.BUTTON).accessibilityText(option).accessibilitySelected(this.selectedIndex === index)
        .onClick(() => { this.onSelect(index); })
      }, (option: string, index: number) => `${index}-${option}`)
    }.width('100%')
  }

  build() {
    QhFormHost({ presentation: 'dialog', dark: this.dark, page: this.page || this.appearancePage, title: this.title,
      primaryFilled: false,
      primaryLabel: this.closeLabel, secondaryLabel: '', onPrimary: this.onClose, onDismiss: this.onClose,
      initialFocusId: this.titleFocusId && this.selectedIndex >= 0 ? this.titleFocusId + '-' + this.selectedIndex : '',
      body: () => { this.optionsList() } })
  }
}

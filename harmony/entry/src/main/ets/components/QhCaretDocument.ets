import { QhControl, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { requestQhInputFocus } from './QhFocus';

// Keep the same native text node through the first tap, IME resize and editing.
@ComponentV2
export struct QhCaretDocument {
  @Param value: string = '';
  @Param hint: string = '';
  @Param titleField: boolean = false;
  @Param editing: boolean = false;
  @Param dark: boolean = false;
  @Param limit: number = 100000;
  @Event onEdit: () => void = () => {};
  @Event onKeyInput: () => void = () => {};
  @Event onValue: (value: string) => void = (value: string) => {};

  build() {
    TextArea({ text: this.value, placeholder: this.hint })
      .id(this.titleField ? 'detail-title-input' : 'detail-note-input')
      .width('100%').minLines(1).constraintSize({ minHeight: QhControl.minTouch })
      .fontSize(this.titleField ? QhType.titleLargeSize : QhType.bodyLargeSize)
      .lineHeight(this.titleField ? QhType.titleLargeLine : QhType.bodyLargeLine)
      .fontWeight(this.titleField ? QhWeights.semibold : QhWeights.regular)
      .fontColor(qhColors(this.dark).ink).placeholderColor(qhColors(this.dark).mutedStrong)
      .backgroundColor(qhColors(this.dark).transparent).border({ width: 0 })
      .padding({ left: 0, right: 0, top: QhSpacing.xs, bottom: QhSpacing.xs })
      .maxLength(Math.max(this.value.length, this.limit)).defaultFocus(false)
      .focusOnTouch(this.editing).enableKeyboardOnFocus(this.editing)
      .onEditChange((editing: boolean) => { if (editing && !this.editing) { this.onEdit(); } })
      .onKeyEvent((event: KeyEvent) => {
        if (event.type === KeyType.Down && event.keyText.length > 0) { this.onKeyInput(); }
        return false;
      })
      .onClick(() => {
        if (!this.editing) {
          this.onEdit();
          requestQhInputFocus(this.getUIContext(), this.titleField ? 'detail-title-input' : 'detail-note-input');
        }
      })
      .onChange((value: string) => { this.onValue(value); })
  }
}

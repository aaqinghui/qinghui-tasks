import { QhFormHost } from './QhFormHost';
import { qhFormColumn } from './QhFormLayout';
import { ChecklistItem, newChecklistId } from '../data/TaskJson';
import { QhControl, QhSpacing, QhType, qhColors } from '../theme/QinghuiTheme';
import { qhRole } from '../theme/AppearanceTheme';
import { QhButton, QhIconButton, QhTaskCheckbox, QhTextButton } from './QhPrimitives';
import { requestQhInputFocus } from './QhFocus';

@ComponentV2
export struct QhChecklistSheet {
  @Param items: ChecklistItem[] = [];
  @Param dark: boolean = false;
  @Param returnFocusId: string = '';
  @Event onClose: () => void = () => {};
  @Event onApply: (items: ChecklistItem[]) => void = (items: ChecklistItem[]) => {};
  @Local draft: ChecklistItem[] = [];
  @Local editingId: string = '';

  aboutToAppear(): void { this.draft = this.items.map((it: ChecklistItem) => new ChecklistItem(it.id, it.title, it.completed)); }

  private edit(id: string): void {
    this.editingId = id;
    requestQhInputFocus(this.getUIContext(), 'checklist-entry-' + id);
  }

  private current(id: string): ChecklistItem {
    return this.draft.find((item: ChecklistItem) => item.id === id) ?? new ChecklistItem(id, '', false);
  }

  private update(id: string, title: string, done: boolean): void {
    this.draft = this.draft.map((it: ChecklistItem) => it.id === id ? new ChecklistItem(it.id, title, done) : it);
  }

  @Builder
  sheetPanel() {
    Flex(qhFormColumn(QhSpacing.xs)) {
      Row() {
        Row().width(36).height(4).borderRadius(2).backgroundColor(qhColors(this.dark).line)
      }.width('100%').justifyContent(FlexAlign.Center).flexShrink(0)
      Row() {
        Text('待办').layoutWeight(1).fontSize(QhType.titleLargeSize).fontColor(qhColors(this.dark).ink)
        QhIconButton({ icon: 'close', label: '关闭待办编辑', dark: this.dark, onTap: this.onClose })
        QhIconButton({ icon: 'check', label: '完成待办编辑', dark: this.dark, iconColor: qhColors(this.dark).primary,
          onTap: () => { this.onApply(this.draft.filter((item: ChecklistItem) => item.title.trim().length > 0)); } })
      }.width('100%').flexShrink(0)
      Scroll() {
        Column() {
          ForEach(this.draft.map((item: ChecklistItem) => item.id), (id: string) => {
            Row() {
              QhTaskCheckbox({ checked: this.current(id).completed, dark: this.dark,
                onCheckedChange: (done: boolean) => { this.update(id, this.current(id).title, done); } })
              if (this.editingId === id) {
                TextInput({ text: this.current(id).title, placeholder: '输入待办' }).id('checklist-entry-' + id)
                  .layoutWeight(1).maxLength(Math.max(300, this.current(id).title.length)).fontColor(qhColors(this.dark).ink).backgroundColor(qhColors(this.dark).transparent)
                  .onChange((value: string) => { this.update(id, value, this.current(id).completed); })
              } else {
                Text(this.current(id).title).layoutWeight(1).fontColor(qhColors(this.dark).ink).onClick(() => { this.edit(id); })
              }
              QhIconButton({ icon: 'remove', label: '移除待办', dark: this.dark,
                onTap: () => { this.draft = this.draft.filter((it: ChecklistItem) => it.id !== id); } })
            }.width('100%').constraintSize({ minHeight: QhControl.minTouch })
          }, (key: string) => key)

        }.width('100%').alignItems(HorizontalAlign.Start)
      }.width('100%').flexShrink(1)
      Row({ space: QhSpacing.xs }) {
        QhButton({ label: '添加待办', dark: this.dark, onTap: () => {
          const item = new ChecklistItem(newChecklistId(), '', false);
          this.draft = this.draft.concat([item]); this.edit(item.id);
        } }).layoutWeight(1)
        if (this.draft.length > 0) {
          QhTextButton({ label: '清空', dark: this.dark, onTap: () => { this.draft = []; this.editingId = ''; } })
        }
      }.width('100%').flexShrink(0)
    }.width('100%').height('auto').constraintSize({ maxHeight: '100%' }).padding(QhSpacing.md)
      .background(qhColors(this.dark).surface, {
        ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM]
      })
    .borderRadius({ topLeft: qhRole('editor', 'sheet').radius, topRight: qhRole('editor', 'sheet').radius })
  }

  build() {
    QhFormHost({ presentation: 'sheet', dismissOnBackdrop: false, page: 'editor', dark: this.dark, customPanel: true,
        onDismiss: this.onClose, returnFocusId: this.returnFocusId, body: () => { this.sheetPanel() } })
  }
}

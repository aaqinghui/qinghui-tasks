import { LengthMetrics } from '@kit.ArkUI';
import { TaskTag } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { QhFormHost } from './QhFormHost';
import { QhSpacing, qhColors } from '../theme/QinghuiTheme';
import { QhChip, QhIconButton, QhTextField } from './QhPrimitives';

@ComponentV2
export struct QhProjectTagsDialog {
  @Param projectId: string = 'inbox';
  @Param tags: TaskTag[] = [];
  @Param selected: string[] = [];
  @Param createOnly: boolean = false;
  @Param dark: boolean = false;
  @Param returnFocusId: string = '';
  @Event onClose: () => void = () => {};
  @Event onToggle: (tag: TaskTag) => void = () => {};
  @Event onCreated: (tag: TaskTag) => void = () => {};
  @Local name: string = '';
  @Local errorText: string = '';
  @Local saving: boolean = false;

  private async addTag(): Promise<void> {
    if (this.saving || !this.name.trim()) { return; }
    this.saving = true;
    const project = this.projectId;
    try {
      const tag = await TaskRepository.shared().findOrCreateTag(project, this.name);
      if (this.projectId === project) {
        this.onCreated(tag);
        this.name = '';
        if (this.createOnly) { this.onClose(); }
      }
    } catch (_) { this.errorText = '标签保存失败，请重试'; }
    finally { this.saving = false; }
  }

  private dismiss(): void {
    if (!this.saving) { this.onClose(); }
  }

  build() {
    QhFormHost({ presentation: 'dialog', page: 'editor', dark: this.dark, title: this.createOnly ? '新建标签' : '标签',
      primaryLabel: this.createOnly ? '创建并选中' : '完成', secondaryLabel: this.createOnly ? '取消' : '',
      primaryEnabled: !this.saving && (!this.createOnly || !!this.name.trim()),
      onPrimary: () => { if (this.createOnly) { this.addTag(); } else { this.dismiss(); } },
      onDismiss: () => { this.dismiss(); }, returnFocusId: this.returnFocusId,
      body: () => { this.fields() } }).id('task-tags-dialog')
  }

  @Builder
  fields() {
    Column({ space: QhSpacing.md }) {
      if (!this.createOnly && this.tags.some((tag: TaskTag) => tag.projectId === this.projectId)) {
        Scroll() {
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(QhSpacing.xs), cross: LengthMetrics.vp(QhSpacing.xxs) } }) {
            ForEach(this.tags.filter((tag: TaskTag) => tag.projectId === this.projectId), (tag: TaskTag) => {
              QhChip({ label: `#${tag.name}`, selected: this.selected.includes(tag.id), dark: this.dark,
                onTap: () => { this.onToggle(tag); } })
            }, (tag: TaskTag) => tag.id)
          }.width('100%')
        }.constraintSize({ maxHeight: 212 }).width('100%')
      }
      Row({ space: QhSpacing.xs }) {
        Column() {
          QhTextField({ focusId: 'editor-tag-name', value: this.name, dark: this.dark, placeholder: this.createOnly ? '标签名称' : '新建标签', maxLength: 40,
            onValueChange: (value: string) => { this.name = value; this.errorText = ''; } })
        }.layoutWeight(1)
        if (!this.createOnly) {
          QhIconButton({ focusId: 'editor-tag-add', icon: 'add', label: '创建并选中', dark: this.dark,
          isEnabled: !!this.name.trim() && !this.saving, onTap: () => { this.addTag(); } })
        }
      }.width('100%')
      if (this.errorText) { Text(this.errorText).fontColor(qhColors(this.dark).highRed) }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

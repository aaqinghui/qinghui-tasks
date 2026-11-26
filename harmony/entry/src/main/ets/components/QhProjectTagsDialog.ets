import { LengthMetrics } from '@kit.ArkUI';
import { TaskTag } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { qhRole } from '../theme/AppearanceTheme';
import { QhMotion, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhChip, QhTextButton, QhTextField } from './QhPrimitives';

@ComponentV2
export struct QhProjectTagsDialog {
  @Param projectId: string = 'inbox';
  @Param tags: TaskTag[] = [];
  @Param selected: string[] = [];
  @Param createOnly: boolean = false;
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onToggle: (tag: TaskTag) => void = () => {};
  @Event onCreated: (tag: TaskTag) => void = () => {};
  @Local name: string = '';
  @Local errorText: string = '';
  @Local saving: boolean = false;

  private async create(): Promise<void> {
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

  build() {
    Stack() {
      Column().width('100%').height('100%').backgroundColor(qhColors(this.dark).scrim).onClick(this.onClose)
      Column({ space: QhSpacing.md }) {
        Text(this.createOnly ? '新建标签' : '标签').fontSize(QhType.headlineSize)
          .fontWeight(QhWeights.semibold).fontColor(qhColors(this.dark).ink)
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
        QhTextField({ value: this.name, dark: this.dark, placeholder: '标签名称', maxLength: 40,
          onValueChange: (value: string) => { this.name = value; this.errorText = ''; } })
        if (this.errorText) { Text(this.errorText).fontColor(qhColors(this.dark).highRed) }
        Row({ space: QhSpacing.xs }) {
          Blank()
          QhTextButton({ label: this.createOnly ? '取消' : '完成', dark: this.dark, onTap: this.onClose })
          QhTextButton({ label: '创建并选中', dark: this.dark, isEnabled: !!this.name.trim() && !this.saving,
            onTap: () => { this.create(); } })
        }.width('100%')
      }.width('86%').constraintSize({ maxWidth: 400 }).padding(QhSpacing.lg).alignItems(HorizontalAlign.Start)
      .backgroundColor(qhColors(this.dark).surface).borderRadius(qhRole('editor', 'dialog').radius)
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.96, y: 0.96 })).animation({ duration: QhMotion.standardMs }))
    }.width('100%').height('100%').id('task-tags-dialog')
  }
}

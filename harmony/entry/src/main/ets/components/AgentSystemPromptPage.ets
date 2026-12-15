import { AgentPromptTemplate, AgentPromptVariable } from '../agent/AgentSettingsModels';
import { QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhAssistantPage } from './QhAssistantPage';
import { QhChip, QhTextField, QhTextButton } from './QhPrimitives';
import { QhSettingsSurface } from './QhSettings';

/** Custom system prompt page; the page host saves and closes it. */
@ComponentV2
export struct AgentSystemPromptPage {
  @Param dark: boolean = false;
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Param initial: string = '';
  @Event onBack: () => void = () => {};
  @Event onSave: (prompt: string) => string = (_prompt: string) => '';
  @Local prompt: string = '';
  @Local error: string = '';

  aboutToAppear(): void {
    this.prompt = this.initial;
    this.error = '';
  }

  private appendVariable(name: string): void {
    const macro = `{{${name}}}`;
    if (this.prompt.length + macro.length > AgentPromptTemplate.MAX_LENGTH) {
      return;
    }
    if (this.prompt.length === 0 || this.prompt.endsWith(' ') || this.prompt.endsWith('\n')) {
      this.prompt = this.prompt + macro;
    } else {
      this.prompt = `${this.prompt} ${macro}`;
    }
    this.error = '';
  }

  private save(): void {
    const validation = AgentPromptTemplate.validate(this.prompt);
    if (validation.length > 0) {
      this.error = validation;
      return;
    }
    const message = this.onSave(this.prompt.trim());
    if (message.length > 0) {
      this.error = message;
    } else {
      this.error = '';
      this.onBack();
    }
  }

  @Builder
  header() {
    Row({ space: QhSpacing.xs }) {
      QhTextButton({
        label: '取消',
        dark: this.dark,
        onTap: () => { this.onBack(); }
      })
      Text('自定义系统提示词')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .fontSize(QhType.titleLargeSize)
        .fontWeight(QhWeights.semibold)
        .fontColor(qhColors(this.dark).ink)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      QhTextButton({
        label: '保存',
        dark: this.dark,
        onTap: () => { this.save(); }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: QhSpacing.xs, right: QhSpacing.xs })
    .background(qhColors(this.dark).surface, {
      ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.TOP]
    })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    QhAssistantPage({ dark: this.dark }) {
      Column() {
      this.header()
      Scroll() {
        Column({ space: QhSpacing.sm }) {
          Text('追加在系统规则之后，不能覆盖时间、审批和工具规则；仅保存在本机。')
            .width('100%')
            .fontSize(QhType.bodySmallSize)
            .lineHeight(QhType.bodySmallLine)
            .fontColor(qhColors(this.dark).mutedStrong)
          QhSettingsSurface({ page: 'settings', dark: this.dark }) {
            Column({ space: QhSpacing.xs }) {
              QhTextField({
                value: this.prompt,
                label: '指令',
                placeholder: '例如：回答先给结论，再给必要步骤。',
                dark: this.dark,
                multiline: true,
                autoGrow: true,
                maxLength: AgentPromptTemplate.MAX_LENGTH,
                filled: true,
                isError: this.error.length > 0,
                helper: this.error,
                onValueChange: (value: string) => {
                  this.prompt = value;
                  this.error = '';
                }
              })
              Text(`${this.prompt.length}/${AgentPromptTemplate.MAX_LENGTH}`)
                .width('100%')
                .textAlign(TextAlign.End)
                .fontSize(QhType.labelMediumSize)
                .fontColor(qhColors(this.dark).muted)
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(AgentPromptTemplate.variables(), (variable: AgentPromptVariable) => {
                  QhChip({
                    label: `{{${variable.name}}}`,
                    selected: false,
                    dark: this.dark,
                    onTap: () => { this.appendVariable(variable.name); }
                  })
                    .margin({ right: QhSpacing.xs, bottom: QhSpacing.xs })
                }, (variable: AgentPromptVariable) => variable.name)
              }
              .width('100%')
              ForEach(AgentPromptTemplate.variables(), (variable: AgentPromptVariable) => {
                Text(`{{${variable.name}}}：${variable.description}`)
                  .width('100%')
                  .fontSize(QhType.labelMediumSize)
                  .fontColor(qhColors(this.dark).muted)
              }, (variable: AgentPromptVariable) => `desc-${variable.name}`)
            }
            .width('100%')
            .padding(QhSpacing.sm)
          }
          Row().height(QhSpacing.xl)
        }
        .width('100%')
        .padding({ left: QhSpacing.md, right: QhSpacing.md, top: QhSpacing.xs,
          bottom: this.bottomInset + QhSpacing.lg })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(qhColors(this.dark).canvas)
    }
  }
}

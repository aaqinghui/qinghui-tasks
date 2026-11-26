import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhDatePickerDialog } from '../components/QhPickers';
import { QhButton, QhChip, QhTextButton, QhTextField } from '../components/QhPrimitives';
import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { defaultTemplateDate } from '../data/ListTemplateLogic';
import { ListTemplateData, OrganizerEntity, OrganizerKind, validOrganizerName } from '../data/OrganizerModels';
import { Task, TaskProject } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { todayIso } from '../data/TaskLogic';

@ComponentV2
export struct ListTemplatesPage {
  @Provider('qhAppearancePage') appearancePage: string = 'templates';
  @Param sourceProject: TaskProject | undefined = undefined;
  @Param tasks: Task[] = [];
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onApplied: (project: TaskProject) => void = (project: TaskProject) => {};

  @Local templates: OrganizerEntity[] = [];
  @Local template: OrganizerEntity | undefined = undefined;
  @Local name: string = '';
  @Local date: string = '';
  @Local picker: boolean = false;
  @Local savingTemplate: boolean = false;
  @Local loading: boolean = true;
  @Local busy: boolean = false;
  @Local message: string = '';
  @Local error: string = '';
  private generation: number = -1;

  aboutToAppear(): void {
    this.generation = TaskRepository.shared().accountGeneration;
    const source = this.sourceProject;
    if (source !== undefined) {
      this.savingTemplate = true;
      this.name = source.name;
      this.date = defaultTemplateDate(this.tasks, source.id, todayIso());
    }
    this.load();
  }

  private async load(): Promise<void> {
    this.loading = true;
    try {
      this.templates = await TaskRepository.shared().organizerEntities(OrganizerKind.listTemplate);
    } catch (error) {
      this.error = '暂时无法读取模板，请重试。';
    } finally {
      this.loading = false;
    }
  }

  private beginApply(template: OrganizerEntity): void {
    this.template = template;
    this.name = (template.data as ListTemplateData).name;
    this.date = todayIso();
    this.message = '';
    this.error = '';
  }

  private cancelForm(): void {
    if (this.savingTemplate) {
      this.onClose();
    } else {
      this.template = undefined;
      this.error = '';
    }
  }

  private async submit(): Promise<void> {
    if (this.busy || !validOrganizerName(this.name)) {
      return;
    }
    this.busy = true;
    this.error = '';
    const repository = TaskRepository.shared();
    const source = this.sourceProject;
    try {
      if (this.savingTemplate && source !== undefined) {
        await repository.saveListTemplate(source.id, this.name, this.date, this.generation);
        this.savingTemplate = false;
        this.message = `模板「${this.name.trim()}」已保存`;
        await this.load();
      } else if (this.template !== undefined) {
        const project = await repository.applyListTemplate(this.template.id, this.name, this.date, this.generation);
        this.onApplied(project);
      }
    } catch (error) {
      const cause = error as Error;
      this.error = ['已有同名清单，请换一个名称', '请选择有效基准日，单个模板最多包含 500 项',
        '清单中存在循环的父子任务关系', '套用后的日期超出范围，请调整基准日'].includes(cause.message)
        ? cause.message : '模板暂时无法保存或套用，请检查清单和日期。';
    } finally {
      this.busy = false;
    }
  }

  @Builder
  templateAction() {
    QhButton({
      label: this.savingTemplate ? '保存模板' : '创建清单', dark: this.dark, stretch: true,
      loading: this.busy, isEnabled: !this.busy && validOrganizerName(this.name),
      onTap: () => { this.submit(); }
    })
  }

  @Builder
  templateForm() {
    Column({ space: qhRole('templates', 'card').gap }) {
      if (qhAppearance('templates').layout('actions') === 'top') { this.templateAction() }
      if (this.template !== undefined) {
        Text(`${(this.template.data as ListTemplateData).name} · ${(this.template.data as ListTemplateData).items.length} 项`)
          .width('100%').fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
      }
      QhTextField({
        label: this.savingTemplate ? '模板名称' : '新清单名称', value: this.name, dark: this.dark, maxLength: 120,
        onValueChange: (value: string) => { this.name = value; }
      })
      QhChip({
        label: `基准日 · ${this.date}`, dark: this.dark, onTap: () => { this.picker = true; }
      })
      if (qhAppearance('templates').layout('actions') === 'bottom') { this.templateAction() }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  templateLibrary() {
    if (this.loading) {
      Text('正在读取模板…').fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
    } else if (this.templates.length === 0 && this.error.length === 0) {
      Text('还没有个人模板。打开一个普通清单，在更多菜单中选择「保存为模板」。')
        .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
    }
    ForEach(this.templates, (entry: OrganizerEntity) => {
      Row() {
        Column({ space: QhSpacing.xxs }) {
          Text((entry.data as ListTemplateData).name)
            .fontSize(QhType.bodyLargeSize).fontWeight(QhWeights.medium).fontColor(qhColors(this.dark).ink)
          Text(`${(entry.data as ListTemplateData).items.length} 项`)
            .fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        QhTextButton({ label: this.template?.id === entry.id ? '已选模板' : '套用', dark: this.dark,
          isEnabled: this.template?.id !== entry.id && !this.busy, onTap: () => { this.beginApply(entry); } })
      }
      .width('100%')
      .constraintSize({ minHeight: QhControl.minTouch })
      .padding({ left: QhSpacing.md })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius(qhRole('templates', 'card').radius)
    }, (entry: OrganizerEntity) => `${entry.id}-${entry.modifiedAt}`)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        QhTopBar({
          title: this.savingTemplate ? '保存为模板' : (this.template !== undefined ? '套用模板' : '清单模板'),
          dark: this.dark, showBack: true, showMore: false, showSearch: false,
          onBack: () => { this.template !== undefined || this.savingTemplate ? this.cancelForm() : this.onClose(); }
        })
        Scroll() {
          Column({ space: QhSpacing.md }) {
            if (this.error.length > 0) {
              Text(this.error).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).highRed)
              if (this.template === undefined && !this.savingTemplate) {
                QhTextButton({ label: '重试', dark: this.dark, onTap: () => { this.load(); } })
              }
            } else if (this.message.length > 0) {
              Text(this.message).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).primary)
            }
            ForEach(qhOrder('templates'), (slot: string) => {
              if (slot === 'mine' && !this.savingTemplate) {
                this.templateLibrary()
              } else if (slot === 'target' && (this.savingTemplate || this.template !== undefined)) {
                this.templateForm()
              }
            }, (slot: string) => slot)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(QhSpacing.md)
        }
        .layoutWeight(1)
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
      if (this.picker) {
        Column().width('100%').height('100%').backgroundColor(qhColors(this.dark).scrim)
          .onClick(() => { this.picker = false; })
        QhDatePickerDialog({
          dark: this.dark, title: '选择基准日', initialDate: this.date, allowClear: false,
          onDismiss: () => { this.picker = false; },
          onSelect: (value: string) => {
            this.date = value;
            this.picker = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

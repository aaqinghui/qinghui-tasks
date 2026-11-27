import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { ChildNavigation } from '../components/QhChildNavigation';
import { QhFormHost } from '../components/QhFormHost';
import { QhTopBar } from '../components/QhNavigation';
import { QhDatePickerDialog } from '../components/QhPickers';
import { QhButton, QhTextButton, QhTextField } from '../components/QhPrimitives';
import { QhControl, QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { defaultTemplateDate } from '../data/ListTemplateLogic';
import { ListTemplateData, OrganizerEntity, OrganizerKind, validOrganizerName } from '../data/OrganizerModels';
import { Task, TaskProject } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { todayIso } from '../data/TaskLogic';

@ComponentV2
export struct ListTemplatesPage {
  @Provider('qhAppearancePage') appearancePage: string = 'templates';
  @Consumer('qhChildNavigation') navigation: ChildNavigation = new ChildNavigation();
  private closeForm: () => void = () => { if (!this.busy) { this.cancelForm(); } };
  aboutToDisappear(): void { this.navigation.removeLayer(this.closeForm); }
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onApplied: (project: TaskProject) => void = (project: TaskProject) => {};

  @Local templates: OrganizerEntity[] = [];
  private listScroller: Scroller = new Scroller();
  @Local template: OrganizerEntity | undefined = undefined;
  @Local name: string = '';
  @Local date: string = '';
  @Local picker: boolean = false;
  @Local loading: boolean = true;
  @Local busy: boolean = false;
  @Local error: string = '';
  private generation: number = -1;

  aboutToAppear(): void {
    this.generation = TaskRepository.shared().accountGeneration;
    this.load();
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.error = '';
    try {
      this.templates = await TaskRepository.shared().organizerEntities(OrganizerKind.listTemplate);
    } catch (error) {
      this.error = '暂时无法读取模板，请重试。';
    } finally {
      this.loading = false;
    }
  }

  private beginApply(template: OrganizerEntity): void {
    this.navigation.addLayer(this.closeForm);
    this.template = template;
    this.name = (template.data as ListTemplateData).name;
    this.date = todayIso();
    this.error = '';
  }

  private cancelForm(): void {
    this.navigation.removeLayer(this.closeForm);
    this.template = undefined;
    this.error = '';
  }

  private async submit(): Promise<void> {
    if (this.busy || !validOrganizerName(this.name)) {
      return;
    }
    this.busy = true;
    this.error = '';
    const repository = TaskRepository.shared();
    try {
      if (this.template !== undefined) {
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
    Flex({ wrap: FlexWrap.Wrap }) {
      QhTextButton({ label: '取消', dark: this.dark, isEnabled: !this.busy, onTap: () => { this.closeForm(); } })
      QhButton({ label: '确认', dark: this.dark, loading: this.busy, isEnabled: !this.busy && validOrganizerName(this.name),
        onTap: () => { this.submit(); } })
    }.width('100%')
  }

  @Builder
  templateForm() {
    Column({ space: qhRole('templates', 'card').gap }) {
      Text('套用到新清单').fontSize(QhType.titleMediumSize).fontColor(qhColors(this.dark).ink)
      if (qhAppearance('templates').layout('actions') === 'top') { this.templateAction() }
      QhTextField({ label: '新清单名称', value: this.name, dark: this.dark, maxLength: 120,
        onValueChange: (value: string) => { this.name = value; } })
      QhTextButton({ label: `基准日 ${this.date}`, dark: this.dark, isEnabled: !this.busy,
        onTap: () => { this.picker = true; } })
      if (this.error) { Text(this.error).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).highRed) }
      if (qhAppearance('templates').layout('actions') === 'bottom') { this.templateAction() }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(QhSpacing.sm)
      .backgroundColor(qhColors(this.dark).surface).borderRadius(qhRole('templates', 'card').radius)
      .onSizeChange((previous, current) => {
        if (Number(previous.height) === 0 && Number(current.height) > 0) {
          this.listScroller.scrollEdge(qhOrder('templates')[0] === 'target' ? Edge.Top : Edge.Bottom);
        }
      })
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
          title: '清单模板',
          dark: this.dark, showBack: true, showMore: false, showSearch: false,
          onBack: () => { if (this.template !== undefined) { this.closeForm(); } else { this.onClose(); } }
        })
        Scroll(this.listScroller) {
          Column({ space: QhSpacing.md }) {
            if (this.error.length > 0 && this.template === undefined) {
              Text(this.error).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).highRed)
              QhTextButton({ label: '重试', dark: this.dark, onTap: () => { this.load(); } })

            }
            ForEach(qhOrder('templates'), (slot: string) => {
              if (slot === 'mine') {
                this.templateLibrary()
              } else if (slot === 'target' && this.template !== undefined) {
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


@ComponentV2
export struct SaveTemplateDialog {
  @Param project: TaskProject = new TaskProject('', '');
  @Param tasks: Task[] = [];
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};
  @Event onSaved: () => void = () => {};
  @Local name: string = '';
  @Local date: string = '';
  @Local pickingDate: boolean = false;
  @Local busy: boolean = false;
  @Local error: string = '';
  private generation: number = -1;

  aboutToAppear(): void {
    this.generation = TaskRepository.shared().accountGeneration;
    this.name = this.project.name;
    this.date = defaultTemplateDate(this.tasks, this.project.id, todayIso());
  }

  private async save(): Promise<void> {
    if (this.busy || !validOrganizerName(this.name)) { return; }
    this.busy = true;
    try {
      await TaskRepository.shared().saveListTemplate(this.project.id, this.name.trim(), this.date, this.generation);
      this.onSaved();
    } catch (cause) {
      this.error = '无法保存模板，请确认清单仍可用，任务未超过 500 项。';
    } finally { this.busy = false; }
  }

  @Builder
  fields() {
    Column({ space: QhSpacing.sm }) {
      QhTextField({ focusId: 'save-template-name', label: '模板名称', value: this.name, dark: this.dark,
        maxLength: 120, onValueChange: (name: string) => { this.name = name; } })
      QhTextButton({ label: `基准日 ${this.date}`, dark: this.dark, onTap: () => { this.pickingDate = true; } })
      if (this.error) { Text(this.error).fontColor(qhColors(this.dark).highRed) }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      QhFormHost({ presentation: 'dialog', page: 'templates', title: '保存为模板', primaryLabel: '确认', dark: this.dark,
        primaryEnabled: validOrganizerName(this.name) && !this.busy, initialFocusId: 'save-template-name',
        onPrimary: () => { this.save(); }, onDismiss: () => { if (!this.busy) { this.onClose(); } },
        body: () => { this.fields() } })
      if (this.pickingDate) {
        QhDatePickerDialog({ title: '选择基准日', dark: this.dark, initialDate: this.date, allowClear: false,
          onDismiss: () => { this.pickingDate = false; },
          onSelect: (date: string) => { this.date = date; this.pickingDate = false; } })
      }
    }.width('100%').height('100%')
  }
}

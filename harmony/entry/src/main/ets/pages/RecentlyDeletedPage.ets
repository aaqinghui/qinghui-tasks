import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { ChoiceSheet } from '../components/ChoiceSheet';
import { QhTopBar } from '../components/QhNavigation';
import { QhTextButton } from '../components/QhPrimitives';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { decodeChecklistItems, decodeReminderTimes } from '../data/TaskJson';
import { updatedDateIso } from '../data/TaskLogic';
import { Task, TaskProject } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { SyncEngine } from '../data/SyncEngine';
import { subscribeTaskChanged, TaskChangeEvent, TaskChangeListener, unsubscribeTaskChanged } from '../data/TaskChangeBus';

@ComponentV2
export struct RecentlyDeletedPage {
  @Provider('qhAppearancePage') appearancePage: string = 'trash';
  @Param dark: boolean = false;
  @Event onClose: () => void = () => {};

  @Local tasks: Task[] = [];
  @Local projects: TaskProject[] = [];
  @Local pendingCount: number = 0;
  @Local target: Task | undefined = undefined;
  @Local loading: boolean = true;
  @Local busy: boolean = false;
  @Local status: string = '';
  @Local error: string = '';
  @Local limit: number = 50;
  private generation: number = -1;
  private requestId: number = 0;
  private listener: TaskChangeListener = (event: TaskChangeEvent): void => {
    this.load();
  };

  aboutToAppear(): void {
    this.generation = TaskRepository.shared().accountGeneration;
    subscribeTaskChanged(this.listener);
    this.load();
  }

  aboutToDisappear(): void {
    unsubscribeTaskChanged(this.listener);
  }

  private async load(): Promise<void> {
    const id = ++this.requestId;
    const repository = TaskRepository.shared();
    this.loading = true;
    try {
      const deleted = await repository.recentDeleted();
      const projects = await repository.getProjects();
      const pending = await repository.pendingRestores();
      if (id === this.requestId && this.generation === repository.accountGeneration) {
        this.tasks = deleted;
        this.projects = projects;
        this.pendingCount = pending.length;
      }
    } catch (error) {
      if (id === this.requestId) {
        this.error = '无法读取最近删除，请重试。';
      }
    } finally {
      if (id === this.requestId) {
        this.loading = false;
      }
    }
  }

  private destinations(): TaskProject[] {
    return this.projects.filter((project: TaskProject) => !project.archived);
  }

  private projectName(id: string): string {
    return this.projects.find((project: TaskProject) => project.id === id)?.name ?? '原清单不可用';
  }

  private originalAvailable(id: string): boolean {
    return this.destinations().some((project: TaskProject) => project.id === id);
  }

  private async restore(task: Task, projectId: string): Promise<void> {
    if (this.busy) {
      return;
    }
    this.target = undefined;
    this.error = '';
    this.status = '';
    this.busy = true;
    try {
      if (!await TaskRepository.shared().restoreTask(task.id, projectId, this.generation)) {
        throw new Error('Task snapshot no longer exists');
      }
      this.status = `已还原「${task.title}」到${this.projectName(projectId)}`;
      await this.load();
    } catch (error) {
      this.error = '无法还原到该清单，请选择仍可用的清单。';
      await this.load();
    } finally {
      this.busy = false;
    }
  }

  private async retrySync(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      const outcome = await SyncEngine.shared().syncNow();
      this.status = outcome.message;
      await this.load();
    } finally {
      this.busy = false;
    }
  }

  private detail(task: Task): string {
    const deletedAt = task.deletedAt > 0 ? updatedDateIso(task.deletedAt) : '';
    const source = this.projectName(task.projectId);
    const count = decodeChecklistItems(task.checklistJson).length;
    const reminders = decodeReminderTimes(task.remindersJson).length;
    return [deletedAt, source, count > 0 ? `${count} 个检查项` : '', reminders > 0 ? `${reminders} 个提醒` : '']
      .filter((value: string) => value.length > 0).join(' · ');
  }

  @Builder
  deletedDetails(task: Task) {
    Text(task.title).width('100%').fontSize(QhType.bodyLargeSize).fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).ink)
    if (task.note.length > 0) {
      Text(task.note).width('100%').fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink)
        .maxLines(4).textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    Text(this.detail(task)).width('100%').fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
  }

  @Builder
  restoreLocation(task: Task) {
    if (task.title.trim().length > 0) {
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
        if (this.originalAvailable(task.projectId)) {
          QhTextButton({
            label: '还原', dark: this.dark, isEnabled: !this.busy,
            onTap: () => { this.restore(task, task.projectId); }
          })
        }
        QhTextButton({
          label: '还原到其他清单', dark: this.dark, isEnabled: !this.busy,
          onTap: () => { this.target = task; }
        })
      }
      .width('100%')
    }
  }

  @Builder
  deletedRow(task: Task) {
    Column({ space: QhSpacing.xs }) {
      ForEach(qhOrder('trash'), (slot: string) => {
        if (slot === 'items') {
          this.deletedDetails(task)
        } else {
          this.restoreLocation(task)
        }
      }, (slot: string) => slot)
    }
    .width('100%')
    .padding(QhSpacing.md)
    .alignItems(HorizontalAlign.Start)
    .borderRadius(qhRole('trash', 'card').radius)
    .backgroundColor(qhColors(this.dark).surface)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        QhTopBar({
          title: '最近删除', dark: this.dark, showBack: true, showSearch: false, showMore: false,
          onBack: this.onClose
        })
        Scroll() {
          Column({ space: qhRole('trash', 'card').gap }) {
            if (this.status.length > 0) {
              Text(this.status).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).primary)
            }
            if (this.error.length > 0) {
              Text(this.error).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).highRed)
              QhTextButton({ label: '重试读取', dark: this.dark, onTap: () => { this.load(); } })
            }
            if (this.pendingCount > 0) {
              Row() {
                Text(`${this.pendingCount} 项还原待同步`).layoutWeight(1)
                  .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
                QhTextButton({
                  label: '立即同步', dark: this.dark, isEnabled: !this.busy, onTap: () => { this.retrySync(); }
                })
              }
              .width('100%')
            }
            if (this.tasks.length === 0 && this.error.length === 0) {
              Text(this.loading ? '正在读取最近删除…' : '最近删除里没有任务。')
                .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
            }
            ForEach(this.tasks.slice(0, this.limit), (task: Task) => {
              this.deletedRow(task)
            }, (task: Task) => `${task.id}-${task.deletedAt}-${task.version}`)
            if (this.tasks.length > this.limit) {
              QhTextButton({ label: '显示更多', dark: this.dark, onTap: () => { this.limit += 50; } })
            }
          }
          .width('100%').alignItems(HorizontalAlign.Start).padding(QhSpacing.md)
        }
        .layoutWeight(1).width('100%')
      }
      .width('100%').height('100%').backgroundColor(qhColors(this.dark).canvas)
      if (this.target !== undefined) {
        ChoiceSheet({
          title: '选择还原到的清单', dark: this.dark,
          options: this.destinations().map((project: TaskProject) => project.name),
          onClose: () => { this.target = undefined; },
          onSelect: (index: number) => {
            const project = this.destinations()[index];
            if (project !== undefined && this.target !== undefined) {
              this.restore(this.target, project.id);
            }
          }
        })
      }
    }
    .width('100%').height('100%')
  }
}

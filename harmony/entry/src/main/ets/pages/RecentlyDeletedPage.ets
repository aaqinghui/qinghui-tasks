import { ChildNavigation } from '../components/QhChildNavigation';
import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhTextButton } from '../components/QhPrimitives';
import { QhDialog, QhSnackbar } from '../components/QhFeedback';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { decodeChecklistItems } from '../data/TaskJson';
import { updatedDateIso } from '../data/TaskLogic';
import { Task, TaskProject } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { SyncEngine } from '../data/SyncEngine';
import { subscribeTaskChanged, TaskChangeEvent, TaskChangeListener, unsubscribeTaskChanged } from '../data/TaskChangeBus';

@ComponentV2
export struct RecentlyDeletedPage {
  @Consumer('qhChildNavigation') navigation: ChildNavigation = new ChildNavigation();
  private dismissTarget: () => void = () => {
    if (!this.busy) {
      if (this.deleteTarget !== undefined) { this.deleteTarget = undefined; }
      else { this.target = undefined; }
    }
  };
  @Monitor('target', 'busy', 'deleteTarget')
  targetChanged(): void {
    if (this.target || this.busy || this.deleteTarget) { this.navigation.addLayer(this.dismissTarget); }
    else { this.navigation.removeLayer(this.dismissTarget); }
  }

  @Provider('qhAppearancePage') appearancePage: string = 'trash';
  @Param dark: boolean = false;
  @Param retentionDays: number = QhInteractionRules.trashRetentionDefaultDays;
  @Event onClose: () => void = () => {};

  private listScroller: Scroller = new Scroller();
  @Local tasks: Task[] = [];
  @Local projects: TaskProject[] = [];
  @Local pendingCount: number = 0;
  @Local target: Task | undefined = undefined;
  @Local deleteTarget: Task | undefined = undefined;
  @Local loading: boolean = true;
  @Local busy: boolean = false;
  @Local status: string = '';
  @Local error: string = '';
  @Local readError: string = '';
  @Local limit: number = 50;
  @Local snackbarVisible: boolean = false;
  @Local snackbarMessage: string = '';
  @Local snackbarAction: string = '';
  @Local snackbarTask: Task | undefined = undefined;
  private generation: number = -1;
  private requestId: number = 0;
  private snackbarTimer: number = -1;
  private listener: TaskChangeListener = (event: TaskChangeEvent): void => {
    this.load();
  };

  aboutToAppear(): void {
    this.generation = TaskRepository.shared().accountGeneration;
    subscribeTaskChanged(this.listener);
    this.load();
  }

  aboutToDisappear(): void {
    this.requestId += 1;
    if (this.snackbarTimer >= 0) {
      clearTimeout(this.snackbarTimer);
      this.snackbarTimer = -1;
    }
    this.navigation.removeLayer(this.dismissTarget);
    unsubscribeTaskChanged(this.listener);
  }

  private async load(): Promise<void> {
    const id = ++this.requestId;
    const repository = TaskRepository.shared();
    this.loading = true;
    this.readError = '';
    try {
      const deleted = await repository.recentDeleted(this.retentionDays);
      const projects = await repository.getProjects();
      const pending = await repository.pendingRestores();
      if (id === this.requestId && this.generation === repository.accountGeneration) {
        this.tasks = deleted;
        this.projects = projects;
        this.pendingCount = pending.length;
      }
    } catch (error) {
      if (id === this.requestId) {
        this.readError = '无法读取最近删除，请重试。';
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
      await this.load();
      this.error = '无法恢复到该清单，请选择仍可用的清单。';
    } finally {
      this.busy = false;
    }
  }

  private showSnackbar(message: string, action: string = '', task: Task | undefined = undefined): void {
    if (this.snackbarTimer >= 0) {
      clearTimeout(this.snackbarTimer);
      this.snackbarTimer = -1;
    }
    this.snackbarMessage = message;
    this.snackbarAction = action;
    this.snackbarTask = task;
    this.snackbarVisible = true;
    this.snackbarTimer = setTimeout(() => {
      this.snackbarVisible = false;
      this.snackbarTask = undefined;
      this.snackbarTimer = -1;
    }, QhInteractionRules.shortFeedbackMillis);
  }

  private async purge(task: Task): Promise<void> {
    if (this.busy) {
      return;
    }
    this.deleteTarget = undefined;
    this.error = '';
    this.status = '';
    this.busy = true;
    try {
      if (!await TaskRepository.shared().purgeFromTrash(task.id)) {
        throw new Error('Task was removed');
      }
      await this.load();
      this.showSnackbar(
        QhInteractionRules.trashDeletedMessageTemplate.replace('%s', task.title),
        QhInteractionRules.trashUndoAction,
        task
      );
    } catch (error) {
      await this.load();
      this.error = '删除失败，请重试。';
    } finally {
      this.busy = false;
    }
  }

  private async undoPurge(task: Task): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      if (!await TaskRepository.shared().clearTrashPurge(task.id)) {
        throw new Error('Task was synced');
      }
      this.snackbarVisible = false;
      this.snackbarTask = undefined;
      await this.load();
    } catch (error) {
      this.showSnackbar(QhInteractionRules.trashUndoFailed);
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
    return [source, deletedAt].filter((value: string) => value.length > 0).join(' · ');
  }

  private cardBackground(): string {
    return qhRole('trash', 'card').accent.length > 0
      ? qhRoleColors(this.dark, 'trash', 'card').primarySoft : qhColors(this.dark).surface;
  }

  @Builder
  deletedDetails(task: Task) {
    Text(task.title).width('100%').fontSize(QhType.bodyLargeSize).fontWeight(QhWeights.semibold)
      .fontColor(qhColors(this.dark).ink)
    Text(this.detail(task)).width('100%').fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).mutedStrong)
    if (task.note.length > 0) {
      Text(task.note).width('100%').fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink)
        .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    if (decodeChecklistItems(task.checklistJson).length > 0) {
      Text(`${decodeChecklistItems(task.checklistJson).length} 项检查项`).fontSize(QhType.bodySmallSize)
        .fontColor(qhColors(this.dark).mutedStrong)
    }
  }

  @Builder
  restoreLocation(task: Task) {
    Row() {
      QhTextButton({ label: '恢复', dark: this.dark, isEnabled: !this.busy && task.title.trim().length > 0,
        onTap: () => {
          if (this.originalAvailable(task.projectId)) { this.restore(task, task.projectId); }
          else { this.target = task; }
        } })
      Blank()
      QhTextButton({ label: QhInteractionRules.trashDeleteAction, tone: 'danger', dark: this.dark,
        isEnabled: !this.busy, onTap: () => { this.deleteTarget = task; } })
    }.width('100%')
  }

  @Builder
  targetPicker(task: Task) {
    Column({ space: QhSpacing.xs }) {
      Text('选择恢复到的清单').fontSize(QhType.titleSmallSize).fontColor(qhColors(this.dark).ink)
      Text(task.title).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
      ForEach(this.destinations(), (project: TaskProject) => {
        QhTextButton({ label: project.name, dark: this.dark, isEnabled: !this.busy, onTap: () => { this.restore(task, project.id); } })
      }, (project: TaskProject) => project.id)
      QhTextButton({ label: '取消', dark: this.dark, onTap: () => { this.target = undefined; } })
    }.width('100%').padding(QhSpacing.md).alignItems(HorizontalAlign.Start)
      .onSizeChange((_previous, current) => {
        if (this.target && Number(current.height) > 0) {
          this.listScroller.scrollEdge(qhOrder('trash')[0] === 'dest' ? Edge.Top : Edge.Bottom);
        }
      })
      .backgroundColor(this.cardBackground()).borderRadius(qhRole('trash', 'card').radius)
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
    .backgroundColor(this.cardBackground())
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        QhTopBar({
          title: '最近删除', dark: this.dark, showBack: true, showSearch: false, showMore: false,
          onBack: () => {
            if (this.target || this.deleteTarget) { this.dismissTarget(); }
            else if (!this.busy) { this.onClose(); }
          }
        })
        Scroll(this.listScroller) {
          Column({ space: qhRole('trash', 'card').gap }) {
            if (this.status.length > 0) {
              Text(this.status).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).primary)
            }
            if (this.error.length > 0) {
              Text(this.error).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).highRed)
            }
            if (this.readError.length > 0) {
              Text(this.readError).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).highRed)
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
            if (this.tasks.length === 0 && this.readError.length === 0) {
              Text(this.loading ? '正在读取最近删除…' : '没有最近删除的任务。')
                .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
            }
            if (this.target !== undefined && qhOrder('trash')[0] === 'dest') { this.targetPicker(this.target) }
            ForEach(this.tasks.slice(0, this.limit), (task: Task) => {
              this.deletedRow(task)
            }, (task: Task) => `${task.id}-${task.deletedAt}-${task.version}`)
            if (this.tasks.length > this.limit) {
              QhTextButton({ label: '显示更多', dark: this.dark, onTap: () => { this.limit += 50; } })
            }
            if (this.target !== undefined && qhOrder('trash')[0] !== 'dest') { this.targetPicker(this.target) }
          }
          .width('100%').alignItems(HorizontalAlign.Start).padding(QhSpacing.md)
        }
        .layoutWeight(1).width('100%').align(Alignment.TopStart)
      }
      .width('100%').height('100%').backgroundColor(qhColors(this.dark).canvas)
      if (this.deleteTarget !== undefined) {
        QhDialog({
          dark: this.dark,
          page: 'trash',
          title: QhInteractionRules.trashDeleteTitle,
          body: QhInteractionRules.trashDeleteBodyTemplate.replace('%s', this.deleteTarget.title),
          confirmLabel: QhInteractionRules.trashDeleteAction,
          cancelLabel: '取消',
          confirmTone: 'danger',
          cancelTone: 'secondary',
          onCancel: () => { this.deleteTarget = undefined; },
          onConfirm: () => { this.purge(this.deleteTarget as Task); }
        })
      }
      if (this.snackbarVisible) {
        QhSnackbar({
          dark: this.dark,
          page: 'trash',
          message: this.snackbarMessage,
          action: this.snackbarAction,
          onAction: () => {
            const task = this.snackbarTask;
            if (task !== undefined) {
              this.undoPurge(task);
            }
          }
        })
        .margin({ left: QhSpacing.md, right: QhSpacing.md, bottom: QhSpacing.md })
      }
    }
    .width('100%').height('100%')
  }
}

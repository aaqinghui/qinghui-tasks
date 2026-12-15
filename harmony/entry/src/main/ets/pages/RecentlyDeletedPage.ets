// Recently deleted archive: restore to a chosen list, permanent delete, multi-select
// delete and undo. load() purges expired snapshots with the configured retention so the
// visible list matches what will sync. Android mirror: RecentlyDeletedScreen.kt;
// retention, undo window and copy: QhInteractionRules.
import { ChildNavigation } from '../components/QhChildNavigation';
import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhButton, QhCheckbox, QhDivider, QhTextButton } from '../components/QhPrimitives';
import { QhConfirmDialog, QhSnackbar } from '../components/QhFeedback';
import { QhInteractionRules } from '../interaction/QhInteractionRules';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { decodeChecklistItems } from '../data/TaskJson';
import { Task, TaskProject } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { SyncEngine } from '../data/SyncEngine';
import { subscribeTaskChanged, TaskChangeEvent, TaskChangeListener, unsubscribeTaskChanged } from '../data/TaskChangeBus';
import { TrashLifecycle, TrashPurgeReceipt } from '../data/TrashLifecycle';

@ComponentV2
export struct RecentlyDeletedPage {
  @Consumer('qhChildNavigation') navigation: ChildNavigation = new ChildNavigation();
  private dismissTarget: () => void = () => {
    if (!this.busy) {
      if (this.deleteTargets.length > 0) { this.deleteTargets = []; }
      else if (this.target !== undefined) { this.target = undefined; }
      else if (this.selecting) { this.exitSelection(); }
    }
  };
  // Keep exactly one Back layer registered while any local surface is open (selection,
  // target picker or delete confirmation). It dismisses the topmost one only, so Back
  // never leaves the page while a dialog is visible.
  @Monitor('target', 'busy', 'deleteTargets', 'selecting')
  targetChanged(): void {
    if (this.target || this.busy || this.deleteTargets.length > 0 || this.selecting) {
      this.navigation.addLayer(this.dismissTarget);
    } else {
      this.navigation.removeLayer(this.dismissTarget);
    }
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
  @Local deleteTargets: Task[] = [];
  @Local loading: boolean = true;
  @Local busy: boolean = false;
  @Local restoringId: string = '';
  @Local deletingIds: string[] = [];
  @Local selecting: boolean = false;
  @Local selectedIds: string[] = [];
  @Local readError: string = '';
  @Local limit: number = 50;
  @Local snackbarVisible: boolean = false;
  @Local snackbarMessage: string = '';
  @Local snackbarAction: string = '';
  @Local snackbarReceipt: TrashPurgeReceipt | undefined = undefined;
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

  private requestBackgroundSync(): void {
    SyncEngine.shared().autoSync().catch(() => {
      console.error('QH trash sync request failed');
    });
  }

  private async load(): Promise<void> {
    const id = ++this.requestId;
    const repository = TaskRepository.shared();
    this.loading = true;
    this.readError = '';
    try {
      const purged = await repository.purgeExpiredTrash(this.retentionDays, false);
      if (purged > 0) {
        this.requestBackgroundSync();
      }
      const deleted = await repository.recentDeleted();
      const projects = await repository.getProjects();
      const pending = await repository.pendingRestores();
      if (id === this.requestId && this.generation === repository.accountGeneration) {
        this.tasks = deleted;
        this.projects = projects;
        this.pendingCount = pending.length;
        this.selectedIds = TrashLifecycle.availableSelected(this.selectedIds,
          deleted.map((task: Task) => task.id));
        if (this.selecting && deleted.length === 0) {
          this.exitSelection();
        }
      }
    } catch (error) {
      if (id === this.requestId) {
        this.readError = QhInteractionRules.trashReadError;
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
    return this.projects.find((project: TaskProject) => project.id === id)?.name
      ?? QhInteractionRules.trashOriginalMissing;
  }

  private originalAvailable(id: string): boolean {
    return this.destinations().some((project: TaskProject) => project.id === id);
  }

  private availableIds(): string[] {
    return this.tasks.map((task: Task) => task.id);
  }

  private selectedTasks(): Task[] {
    return this.tasks.filter((task: Task) => this.selectedIds.indexOf(task.id) >= 0);
  }

  private selectedCount(): number {
    return this.selectedTasks().length;
  }

  private allSelected(): boolean {
    return TrashLifecycle.allSelected(this.selectedIds, this.availableIds());
  }

  private startSelection(): void {
    if (this.busy) {
      return;
    }
    this.target = undefined;
    this.selectedIds = [];
    this.selecting = true;
  }

  private exitSelection(): void {
    this.selecting = false;
    this.selectedIds = [];
  }

  private toggleSelection(id: string): void {
    if (this.busy) {
      return;
    }
    this.selectedIds = TrashLifecycle.toggleSelected(this.selectedIds, id);
  }

  private toggleSelectAll(): void {
    if (this.busy) {
      return;
    }
    this.selectedIds = TrashLifecycle.toggleAllSelected(this.selectedIds, this.availableIds());
  }

  private displayedTasks(): Task[] {
    return this.selecting ? this.tasks : this.tasks.slice(0, this.limit);
  }

  private async restore(task: Task, projectId: string): Promise<void> {
    if (this.busy || this.selecting) {
      return;
    }
    this.target = undefined;
    this.busy = true;
    this.restoringId = task.id;
    try {
      if (!await TaskRepository.shared().restoreTask(task.id, projectId, this.generation)) {
        throw new Error('Task snapshot no longer exists');
      }
      this.showSnackbar(
        QhInteractionRules.trashRestoreSuccess(task.title, this.projectName(projectId))
      );
      this.requestBackgroundSync();
      await this.load();
    } catch (error) {
      await this.load();
      this.showSnackbar(QhInteractionRules.trashRestoreFailure);
    } finally {
      this.restoringId = '';
      this.busy = false;
    }
  }

  private showSnackbar(message: string, action: string = '', receipt: TrashPurgeReceipt | undefined = undefined): void {
    if (this.snackbarTimer >= 0) {
      clearTimeout(this.snackbarTimer);
      this.snackbarTimer = -1;
    }
    this.snackbarMessage = message;
    this.snackbarAction = action;
    this.snackbarReceipt = receipt;
    this.snackbarVisible = true;
    this.snackbarTimer = setTimeout(() => {
      this.snackbarVisible = false;
      this.snackbarReceipt = undefined;
      this.snackbarTimer = -1;
    }, QhInteractionRules.shortFeedbackMillis);
  }

  private async purge(tasks: Task[]): Promise<void> {
    if (this.busy || tasks.length === 0) {
      return;
    }
    const ids = tasks.map((task: Task) => task.id);
    this.deleteTargets = [];
    this.busy = true;
    this.deletingIds = ids;
    try {
      const receipt = await TaskRepository.shared().purgeFromTrashMany(ids, this.generation);
      if (receipt.rows.length === 0) {
        throw new Error('Task was removed');
      }
      this.exitSelection();
      this.requestBackgroundSync();
      await this.load();
      this.showSnackbar(
        tasks.length === 1
          ? QhInteractionRules.trashDeletedMessageTemplate.replace('%s', receipt.rows[0].title)
          : QhInteractionRules.trashBatchDeletedMessageTemplate.replace('%d', `${receipt.rows.length}`),
        QhInteractionRules.trashUndoAction,
        receipt
      );
    } catch (error) {
      await this.load();
      this.showSnackbar(QhInteractionRules.trashDeleteFailure);
    } finally {
      this.deletingIds = [];
      this.busy = false;
    }
  }

  // Undo only changes tombstones written by the corresponding confirmation.
  private async undoPurge(receipt: TrashPurgeReceipt | undefined): Promise<void> {
    if (this.busy || receipt === undefined) {
      return;
    }
    this.busy = true;
    try {
      const restored = await TaskRepository.shared().clearTrashPurgeMany(receipt);
      this.snackbarVisible = false;
      this.snackbarReceipt = undefined;
      if (restored.length > 0) { this.requestBackgroundSync(); }
      await this.load();
      if (restored.length < receipt.rows.length) {
        this.showSnackbar(restored.length === 0 ? QhInteractionRules.trashUndoFailed :
          `已撤销 ${restored.length} 项，另有 ${receipt.rows.length - restored.length} 项已变更，无法撤销。`);
      }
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
      this.showSnackbar(outcome.message);
      await this.load();
    } catch (error) {
      this.showSnackbar('同步失败，请稍后重试。');
    } finally {
      this.busy = false;
    }
  }

  private detail(task: Task): string {
    const deletedAt = task.deletedAt > 0 ? TrashLifecycle.deletedAtLabel(task.deletedAt) : '';
    const source = this.projectName(task.projectId);
    return [source, deletedAt].filter((value: string) => value.length > 0).join(' · ');
  }

  private cardBackground(): string {
    return qhRole('trash', 'card').accent.length > 0
      ? qhRoleColors(this.dark, 'trash', 'card').primarySoft : qhColors(this.dark).surface;
  }

  private selectedBackground(): string {
    return qhRole('trash', 'card').accent.length > 0
      ? qhRoleColors(this.dark, 'trash', 'card').primarySoft
      : qhRoleColors(this.dark, 'trash', 'row').primarySoft;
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
      QhTextButton({ label: this.restoringId === task.id ? QhInteractionRules.trashRestoringLabel : '恢复',
        dark: this.dark, isEnabled: !this.busy && task.title.trim().length > 0,
        onTap: () => {
          if (this.originalAvailable(task.projectId)) { this.restore(task, task.projectId); }
          else { this.target = task; }
        } })
      Blank()
      QhTextButton({ label: this.deletingIds.indexOf(task.id) >= 0
        ? QhInteractionRules.trashDeletingLabel : QhInteractionRules.trashDeleteAction,
        tone: 'danger', dark: this.dark,
        isEnabled: !this.busy, onTap: () => { this.deleteTargets = [task]; } })
    }.width('100%')
  }

  @Builder
  targetPicker(task: Task) {
    Column({ space: QhSpacing.xs }) {
      Text(QhInteractionRules.trashRestorePickerTitle)
        .fontSize(QhType.titleSmallSize).fontColor(qhColors(this.dark).ink)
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
          Row({ space: QhSpacing.xs }) {
            if (this.selecting) {
              QhCheckbox({
                checked: this.selectedIds.indexOf(task.id) >= 0,
                dark: this.dark,
                isEnabled: !this.busy,
                accessibilityLabel:
                  `${this.selectedIds.indexOf(task.id) >= 0 ? '取消选择' : '选择'}：${task.title}`,
                onCheckedChange: () => { this.toggleSelection(task.id); }
              })
            }
            Column({ space: QhSpacing.xs }) {
              this.deletedDetails(task)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            .onClick(() => {
              if (this.selecting) { this.toggleSelection(task.id); }
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        } else if (!this.selecting) {
          this.restoreLocation(task)
        }
      }, (slot: string) => slot)
    }
    .width('100%')
    .padding(QhSpacing.md)
    .alignItems(HorizontalAlign.Start)
    .borderRadius(qhRole('trash', 'card').radius)
    .backgroundColor(this.selecting && this.selectedIds.indexOf(task.id) >= 0
      ? this.selectedBackground() : this.cardBackground())
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        QhTopBar({
          title: this.selecting
            ? QhInteractionRules.trashSelectedCountTemplate.replace('%d', `${this.selectedCount()}`)
            : '最近删除',
          dark: this.dark,
          showBack: true,
          backIcon: this.selecting ? 'close' : 'arrow_back',
          backLabel: this.selecting ? QhInteractionRules.trashExitSelection : '返回',
          showSearch: false,
          showMore: false,
          onBack: () => {
            if (this.deleteTargets.length > 0 || this.target !== undefined || this.selecting) {
              this.dismissTarget();
            } else if (!this.busy) {
              this.onClose();
            }
          },
          trailingAction: () => {
            if (this.selecting) {
              QhTextButton({
                label: this.allSelected()
                  ? QhInteractionRules.trashDeselectAll : QhInteractionRules.trashSelectAll,
                dark: this.dark,
                isEnabled: !this.busy && this.tasks.length > 0,
                onTap: () => { this.toggleSelectAll(); }
              })
            } else if (this.tasks.length > 0) {
              QhTextButton({
                label: QhInteractionRules.trashSelectAction,
                dark: this.dark,
                isEnabled: !this.busy,
                onTap: () => { this.startSelection(); }
              })
            }
          }
        })
        Scroll(this.listScroller) {
          Column({ space: qhRole('trash', 'card').gap }) {
            if (this.readError.length > 0) {
              Text(this.readError).fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).highRed)
              QhTextButton({ label: QhInteractionRules.trashRetryRead, dark: this.dark, onTap: () => { this.load(); } })
            }
            if (this.pendingCount > 0) {
              Row() {
                Text(QhInteractionRules.trashPendingSyncTemplate.replace('%d', `${this.pendingCount}`)).layoutWeight(1)
                  .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
                QhTextButton({
                  label: QhInteractionRules.trashSyncNow, dark: this.dark, isEnabled: !this.busy,
                  onTap: () => { this.retrySync(); }
                })
              }
              .width('100%')
            }
            if (this.tasks.length === 0 && this.readError.length === 0) {
              Text(this.loading ? QhInteractionRules.trashLoadingText : QhInteractionRules.trashEmptyText)
                .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).mutedStrong)
            }
            if (this.target !== undefined && qhOrder('trash')[0] === 'dest') { this.targetPicker(this.target) }
            ForEach(this.displayedTasks(), (task: Task) => {
              this.deletedRow(task)
            }, (task: Task) => `${task.id}-${task.deletedAt}-${task.version}`)
            if (!this.selecting && this.tasks.length > this.limit) {
              QhTextButton({ label: QhInteractionRules.trashShowMore, dark: this.dark, onTap: () => { this.limit += 50; } })
            }
            if (this.target !== undefined && qhOrder('trash')[0] !== 'dest') { this.targetPicker(this.target) }
          }
          .width('100%').alignItems(HorizontalAlign.Start).padding(QhSpacing.md)
        }
        .layoutWeight(1).width('100%').align(Alignment.TopStart)
        if (this.selecting) {
          Column() {
            QhDivider({ dark: this.dark })
            Row({ space: QhSpacing.sm }) {
              QhButton({
                label: this.deletingIds.length > 0
                  ? QhInteractionRules.trashBatchDeletingLabel
                  : QhInteractionRules.trashBatchDeleteActionTemplate.replace('%d', `${this.selectedCount()}`),
                tone: 'danger',
                dark: this.dark,
                stretch: true,
                isEnabled: this.selectedCount() > 0 && !this.busy,
                onTap: () => { this.deleteTargets = this.selectedTasks(); }
              })
                .layoutWeight(1)
            }
            .width('100%')
            .padding(QhSpacing.sm)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .backgroundColor(qhColors(this.dark).surface)
        }
      }
      .width('100%').height('100%').backgroundColor(qhColors(this.dark).canvas)
      if (this.deleteTargets.length > 0) {
        QhConfirmDialog({
          dark: this.dark,
          page: 'trash',
          title: this.deleteTargets.length === 1
            ? QhInteractionRules.trashDeleteTitle
            : QhInteractionRules.trashBatchDeleteTitleTemplate.replace('%d', `${this.deleteTargets.length}`),
          body: this.deleteTargets.length === 1
            ? QhInteractionRules.trashDeleteBodyTemplate.replace('%s', this.deleteTargets[0].title)
            : QhInteractionRules.trashBatchDeleteBody,
          confirmLabel: QhInteractionRules.trashDeleteAction,
          cancelLabel: '取消',
          onCancel: () => { this.deleteTargets = []; },
          onConfirm: () => { this.purge(this.deleteTargets); }
        })
      }
      if (this.snackbarVisible) {
        QhSnackbar({
          dark: this.dark,
          page: 'trash',
          message: this.snackbarMessage,
          action: this.snackbarAction,
          onAction: () => {
            this.undoPurge(this.snackbarReceipt);
          }
        })
        .margin({ left: QhSpacing.md, right: QhSpacing.md, bottom: this.selecting ? 72 : QhSpacing.md })
      }
    }
    .width('100%').height('100%')
  }
}

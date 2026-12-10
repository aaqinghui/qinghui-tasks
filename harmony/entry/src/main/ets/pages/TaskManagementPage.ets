// Management page for lists, categories, tags and saved filters. Metadata is local-first
// through TaskRepository; delete confirmations count usages so a category or tag cannot
// vanish while tasks still reference it. Android mirror: WorkspaceManagementScreen.kt;
// filter serialization contract: data/TaskFilterLogic.ets.
import { qhAppearance, qhOrder, qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import {
  BoardColumn, BoardColumnsData, DayPlanData, DayPlanItem, OrganizerKind, OrganizerPending, ProjectOrganizerData
} from '../data/OrganizerModels';
import { SyncEngine } from '../data/SyncEngine';
import {
  QhBorder,
  QhRadius,
  QhSpacing,
  QhType,
  QhWeights,
  qhColors,
  qhWithAlpha
} from '../theme/QinghuiTheme';
import { QhTopBar } from '../components/QhNavigation';
import { QhDialog } from '../components/QhFeedback';
import { ManagementEditorSheet } from '../components/ManagementEditorSheet';
import { TaskFilterSheet } from '../components/TaskFilterSheet';
import { QhChip, QhIconButton, QhSwitch, QhTextButton } from '../components/QhPrimitives';
import { QhIcon } from '../components/QhIcon';
import { Task, TaskCategory, TaskProject, TaskTag } from '../data/TaskModels';
import { TaskRepository } from '../data/TaskRepository';
import { QH_DEFAULT_CATEGORY_COLOR } from '../data/ColorPalettes';
import {
  filterCriteriaSummary,
  isValidFilterName,
  normalizeFilterName,
  SavedTaskFilter,
  sanitizeSavedFilters,
  TaskFilterCriteria
} from '../data/TaskFilterLogic';
import {
  CATEGORY_COLORS,
  ManagementSection,
  ProjectTagGroup,
  categoryUsageCount,
  defaultCategoryIcon,
  groupTagsByProject,
  hasDuplicateName,
  nextMetadataId,
  normalizeMetadataName,
  tagUsageCount,
  validCategoryColor
} from '../data/TaskManagementLogic';

@ComponentV2
export struct TaskManagementPage {
  @Provider('qhAppearancePage') appearancePage: string = 'manage';
  @Param dark: boolean = false;
  @Param initialSection: string = '';
  @Param hidden: string[] = [];
  @Event onVisibility: (key: string, visible: boolean) => void = (key: string, visible: boolean) => {};
  @Event onShowFilter: (filter: SavedTaskFilter) => void = (filter: SavedTaskFilter) => {};
  @Event onOpenTemplates: () => void = () => {};
  @Event onClose: () => void = () => {};
  @Local section: string = ManagementSection.lists;
  @Local tasks: Task[] = [];
  @Local projects: TaskProject[] = [];
  @Local categories: TaskCategory[] = [];
  @Local tags: TaskTag[] = [];
  @Local filters: SavedTaskFilter[] = [];
  @Local loading: boolean = true;
  @Local pendingOrganization: OrganizerPending[] = [];
  @Local syncBusy: boolean = false;
  @Local loadError: string = '';
  @Local notice: string = '';
  @Local editorOpen: boolean = false;
  @Local editorTrigger: string = '';
  @Local editorSaving: boolean = false;
  @Local editorIsNew: boolean = true;
  @Local editorName: string = '';
  @Local editorColor: string = CATEGORY_COLORS[0];
  @Local editorIcon: string = defaultCategoryIcon();
  @Local editorProjectId: string = 'inbox';
  @Local editorEntityId: string = '';
  @Local editorError: string = '';
  @Local pendingArchiveId: string = '';
  @Local pendingArchiveName: string = '';
  @Local pendingCategoryId: string = '';
  @Local pendingCategoryName: string = '';
  @Local pendingCategoryUsage: number = 0;
  @Local pendingTagId: string = '';
  @Local pendingTagName: string = '';
  @Local pendingTagUsage: number = 0;
  @Local pendingFilterId: string = '';
  @Local pendingFilterName: string = '';
  @Local filterSheetOpen: boolean = false;
  @Local filterHasActive: boolean = false;
  @Local filterEditing: SavedTaskFilter = new SavedTaskFilter('', '');

  aboutToAppear(): void {
    if (ManagementSection.values().includes(this.initialSection)) { this.section = this.initialSection; }
    this.load();
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.loadError = '';
    try {
      const repository = TaskRepository.shared();
      this.tasks = await repository.getAllTasks();
      this.projects = await repository.getProjects();
      this.categories = await repository.getCategories();
      this.tags = await repository.getTags();
      this.pendingOrganization = await repository.pendingOrganization();
      this.filters = sanitizeSavedFilters(
        await repository.getTaskFilters(),
        this.projects,
        this.categories,
        this.tags
      );
    } catch (error) {
      this.loadError = '清单、筛选器、分类和标签暂时无法读取，请重试。';
    } finally {
      this.loading = false;
    }
  }

  private organizationTitle(item: OrganizerPending): string {
    if (item.kind === OrganizerKind.dayPlan) {
      return `当日计划 · ${item.id}`;
    }
    if (item.kind === OrganizerKind.boardColumns) {
      return `看板列 · ${this.projects.find((project: TaskProject) => project.id === item.id)?.name ?? item.id}`;
    }
    if (item.kind === OrganizerKind.listTemplate) {
      return '模板';
    }
    return item.kind === OrganizerKind.project ? '清单' : '标签';
  }

  private organizationDetails(kind: string, data: Object): string {
    if (kind === OrganizerKind.dayPlan) {
      const plan = data as DayPlanData;
      const names = new Map<string, string>();
      this.tasks.forEach((task: Task) => { names.set(task.id, task.title); });
      return plan.items.length === 0 ? '空计划' : plan.items.map((item: DayPlanItem) =>
        (names.get(item.taskId) ?? '已移除的任务') +
        (item.occurrenceDate === undefined ? '' : `（${item.occurrenceDate}）`)).join(' → ');
    }
    if (kind === OrganizerKind.boardColumns) {
      const columns = (data as BoardColumnsData).columns;
      return columns.length === 0 ? '默认列' : columns.map((column: BoardColumn) => column.name).join(' → ');
    }
    return (data as ProjectOrganizerData).name;
  }

  // Conflict resolution is explicit per queued organizer item: keepLocal rewrites the
  // local copy, otherwise the server copy is adopted. accountGeneration rejects results
  // that land after a session switch, so an old account's queue cannot touch the new one.
  private async retryOrganization(item?: OrganizerPending, keepLocal: boolean = true): Promise<void> {
    if (this.syncBusy) {
      return;
    }
    this.syncBusy = true;
    try {
      if (item !== undefined) {
        const repository = TaskRepository.shared();
        await repository.resolveOrganization(item.kind, item.id, keepLocal, repository.accountGeneration);
      }
      const outcome = await SyncEngine.shared().syncNow();
      this.notice = outcome.message;
    } catch (error) {
      this.notice = '无法确认这个条目，请先重试同步。';
    } finally {
      this.syncBusy = false;
      await this.load();
    }
  }

  @Builder
  organizationQueue() {
    if (this.pendingOrganization.length > 0) {
      Column({ space: QhSpacing.xs }) {
        Row() {
          Text('组织数据同步')
            .layoutWeight(1)
            .fontSize(QhType.titleMediumSize).fontColor(qhColors(this.dark).ink)
          QhTextButton({
            label: '重试同步', dark: this.dark, isEnabled: !this.syncBusy,
            onTap: () => { this.retryOrganization(); }
          })
        }
        .width('100%')
        ForEach(this.pendingOrganization, (item: OrganizerPending) => {
          Column({ space: QhSpacing.xxs }) {
            Text(`${this.organizationTitle(item)} · ${item.remote !== undefined ? '有冲突' : '待同步'}`)
              .fontSize(QhType.labelLargeSize)
              .fontColor(item.remote !== undefined ? qhColors(this.dark).highRed : qhColors(this.dark).mutedStrong)
              .width('100%')
            Text(item.remote !== undefined ?
              `本机：${this.organizationDetails(item.kind, item.data)}` :
              this.organizationDetails(item.kind, item.data))
              .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink).width('100%')
            if (item.remote !== undefined) {
              Text(`服务器：${this.organizationDetails(item.kind, item.remote.entity.data)}`)
                .fontSize(QhType.bodyMediumSize).fontColor(qhColors(this.dark).ink).width('100%')
              Flex({ wrap: FlexWrap.Wrap }) {
                QhTextButton({
                  label: '保留本机', dark: this.dark, isEnabled: !this.syncBusy,
                  onTap: () => { this.retryOrganization(item, true); }
                })
                QhTextButton({
                  label: '采用服务器', dark: this.dark, isEnabled: !this.syncBusy,
                  onTap: () => { this.retryOrganization(item, false); }
                })
              }
              .width('100%')
            } else if (item.error.length > 0) {
              Text(item.error).fontSize(QhType.labelMediumSize).fontColor(qhColors(this.dark).highRed)
              QhTextButton({
                label: '重试此条', dark: this.dark, isEnabled: !this.syncBusy,
                onTap: () => { this.retryOrganization(item); }
              })
            }
          }
          .width('100%')
          .padding(QhSpacing.sm)
          .backgroundColor(qhColors(this.dark).surface)
          .borderRadius(qhRole('manage', 'card').radius)
          .alignItems(HorizontalAlign.Start)
        }, (item: OrganizerPending) => JSON.stringify(item))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  // Each open* call records a trigger id for the shared editor. It is the focus target
  // when the editor closes, so keyboard and TalkBack users return to the control they used.
  private openCreate(): void {
    this.editorTrigger = 'manage-create';
    if (this.section === ManagementSection.filters) {
      this.filterHasActive = false;
      this.filterEditing = new SavedTaskFilter('', '', new TaskFilterCriteria());
      this.filterSheetOpen = true;
      return;
    }
    this.editorIsNew = true;
    this.editorEntityId = '';
    this.editorName = '';
    this.editorError = '';
    this.notice = '';
    if (this.section === ManagementSection.categories) {
      this.editorColor = QH_DEFAULT_CATEGORY_COLOR;
      this.editorIcon = '🏷️';
    }
    if (this.section === ManagementSection.tags) {
      this.editorProjectId = this.projects.find((project: TaskProject) => project.id !== 'inbox')?.id ?? 'inbox';
    }
    this.editorOpen = true;
  }

  private openEditFilter(filter: SavedTaskFilter): void {
    this.section = ManagementSection.filters;
    this.filterHasActive = true;
    this.filterEditing = filter.clone();
    this.filterSheetOpen = true;
  }

  private openEditProject(project: TaskProject): void {
    this.editorTrigger = `manage-project-${project.id}`;
    this.section = ManagementSection.lists;
    this.editorIsNew = false;
    this.editorEntityId = project.id;
    this.editorName = project.name;
    this.editorColor = project.color;
    this.editorError = '';
    this.editorOpen = true;
  }

  private openEditCategory(category: TaskCategory): void {
    this.editorTrigger = `manage-category-${category.id}`;
    this.section = ManagementSection.categories;
    this.editorIsNew = false;
    this.editorEntityId = category.id;
    this.editorName = category.name;
    this.editorColor = validCategoryColor(category.color);
    this.editorIcon = category.icon;
    this.editorError = '';
    this.editorOpen = true;
  }

  private openEditTag(tag: TaskTag): void {
    this.editorTrigger = `manage-tag-${tag.id}`;
    this.section = ManagementSection.tags;
    this.editorIsNew = false;
    this.editorEntityId = tag.id;
    this.editorName = tag.name;
    this.editorProjectId = tag.projectId;
    this.editorError = '';
    this.editorOpen = true;
  }

  private openAddTag(project: TaskProject): void {
    this.editorTrigger = `manage-project-tag-${project.id}`;
    this.section = ManagementSection.tags;
    this.editorIsNew = true;
    this.editorEntityId = '';
    this.editorName = '';
    this.editorProjectId = project.id;
    this.editorError = '';
    this.editorOpen = true;
  }

  private duplicateName(name: string): boolean {
    if (this.section === ManagementSection.lists) {
      return hasDuplicateName(
        this.projects.map((project: TaskProject) => project.name),
        name,
        this.editorEntityId,
        this.projects.map((project: TaskProject) => project.id)
      );
    }
    if (this.section === ManagementSection.categories) {
      return hasDuplicateName(
        this.categories.map((category: TaskCategory) => category.name),
        name,
        this.editorEntityId,
        this.categories.map((category: TaskCategory) => category.id)
      );
    }
    return hasDuplicateName(
      this.tags
        .filter((tag: TaskTag) => tag.projectId === this.editorProjectId)
        .map((tag: TaskTag) => tag.name),
      name,
      this.editorEntityId,
      this.tags
        .filter((tag: TaskTag) => tag.projectId === this.editorProjectId)
        .map((tag: TaskTag) => tag.id)
    );
  }

  private async saveEditor(
    name: string,
    color: string,
    icon: string,
    projectId: string
  ): Promise<void> {
    if (this.editorSaving) { return; }
    const normalized = normalizeMetadataName(name);
    if (normalized.length === 0) {
      this.editorError = '名称不能为空';
      return;
    }
    if (this.duplicateName(normalized)) {
      this.editorError = '已有同名条目，请换一个名称';
      return;
    }
    this.editorError = '';
    this.editorSaving = true;
    try {
      const repository = TaskRepository.shared();
      if (this.section === ManagementSection.lists) {
        if (this.editorIsNew) {
          await repository.upsertProject(new TaskProject(
            nextMetadataId('project'),
            normalized,
            false,
            Date.now()
          ));
          this.notice = `已新建清单「${normalized}」`;
        } else if (!await repository.renameProject(this.editorEntityId, normalized, color)) {
          this.editorError = '收集箱不能重命名';
          return;
        } else {
          this.notice = `已重命名清单「${normalized}」`;
        }
      } else if (this.section === ManagementSection.categories) {
        if (this.editorIsNew) {
          await repository.upsertCategory(new TaskCategory(
            nextMetadataId('category'),
            normalized,
            validCategoryColor(color),
            icon,
            Date.now()
          ));
          this.notice = `已新建分类「${normalized}」`;
        } else {
          const original = this.categories.find((category: TaskCategory) =>
            category.id === this.editorEntityId);
          if (original === undefined) {
            this.editorError = '分类已不存在';
            return;
          }
          await repository.upsertCategory(new TaskCategory(
            original.id,
            normalized,
            validCategoryColor(color),
            icon,
            original.updatedAt
          ));
          this.notice = `已更新分类「${normalized}」`;
        }
      } else if (this.editorIsNew) {
        await repository.upsertTag(new TaskTag(
          nextMetadataId('tag'),
          projectId,
          normalized
        ));
        this.notice = `已新建标签 #${normalized}`;
      } else {
        const original = this.tags.find((tag: TaskTag) => tag.id === this.editorEntityId);
        if (original === undefined) {
          this.editorError = '标签已不存在';
          return;
        }
        await repository.upsertTag(new TaskTag(
          original.id,
          original.projectId,
          normalized,
          original.color
        ));
        this.notice = `已重命名标签 #${normalized}`;
      }
      this.editorOpen = false;
      await this.load();
    } catch (error) {
      this.editorError = '保存失败，请重试';
    } finally { this.editorSaving = false; }
  }

  private async toggleArchive(project: TaskProject): Promise<void> {
    this.pendingArchiveId = '';
    this.pendingArchiveName = '';
    try {
      const archived = !project.archived;
      if (!await TaskRepository.shared().setProjectArchived(project.id, archived)) {
        this.notice = '收集箱不能归档';
        return;
      }
      this.notice = archived
        ? `已归档「${project.name}」，任务仍会保留`
        : `已恢复「${project.name}」`;
      await this.load();
    } catch (error) {
      this.notice = '清单归档状态更新失败，请重试';
    }
  }

  private async deleteCategory(categoryId: string, categoryName: string): Promise<void> {
    this.pendingCategoryId = '';
    this.pendingCategoryName = '';
    this.pendingCategoryUsage = 0;
    try {
      const usage = await TaskRepository.shared().deleteCategory(categoryId);
      if (usage > 0) {
        this.notice = `仍有 ${usage} 个任务使用「${categoryName}」，无法删除`;
        return;
      }
      this.notice = `已删除分类「${categoryName}」`;
      await this.load();
    } catch (error) {
      this.notice = '删除分类失败，请重试';
    }
  }

  private async deleteTag(tagId: string, tagName: string): Promise<void> {
    this.pendingTagId = '';
    this.pendingTagName = '';
    this.pendingTagUsage = 0;
    try {
      const changed = await TaskRepository.shared().deleteTag(tagId);
      this.notice = `已删除标签 #${tagName}，并从 ${changed} 个任务上移除`;
      await this.load();
    } catch (error) {
      this.notice = '删除标签失败，任务未改动';
    }
  }

  private filterSummaryValue(filter: SavedTaskFilter): string {
    return filterCriteriaSummary(filter.criteria, this.projects, this.categories, this.tags);
  }

  private async saveManagedFilter(
    name: string,
    criteria: TaskFilterCriteria
  ): Promise<void> {
    const normalized = normalizeFilterName(name);
    if (!isValidFilterName(normalized)) {
      return;
    }
    try {
      const current = this.filterHasActive
        ? this.filters.find((filter: SavedTaskFilter) => filter.id === this.filterEditing.id)
        : undefined;
      const stored = current === undefined
        ? new SavedTaskFilter(
          `filter_${Date.now()}_${Math.floor(Math.random() * 1000000)}`,
          normalized,
          criteria.clone(),
          1,
          Date.now(),
          false
        )
        : new SavedTaskFilter(
          current.id,
          normalized,
          criteria.clone(),
          current.version + 1,
          Date.now(),
          false
        );
      await TaskRepository.shared().upsertTaskFilter(stored);
      this.filterSheetOpen = false;
      this.notice = this.filterHasActive
        ? `已更新筛选器「${normalized}」`
        : `已新建筛选器「${normalized}」`;
      await this.load();
    } catch (error) {
      this.notice = '筛选器保存失败，请重试';
    }
  }

  private async deleteFilter(filterId: string, filterName: string): Promise<void> {
    this.pendingFilterId = '';
    this.pendingFilterName = '';
    try {
      if (!await TaskRepository.shared().deleteTaskFilter(filterId)) {
        this.notice = '筛选器已不存在';
        return;
      }
      this.filterSheetOpen = false;
      this.notice = `已删除筛选器「${filterName}」`;
      await this.load();
    } catch (error) {
      this.notice = '筛选器删除失败，请重试';
    }
  }

  private currentWritableProjects(): TaskProject[] {
    return this.projects;
  }

  private tagGroups(): ProjectTagGroup[] {
    return groupTagsByProject(this.projects, this.tags);
  }

  @Builder
  newAction() {
    QhTextButton({
      label: '新建', focusId: 'manage-create',
      dark: this.dark,
      onTap: () => {
        this.openCreate();
      }
    })
  }

  @Builder
  sectionHeader() {
    Column() {
      Row({ space: QhSpacing.xs }) {
        Scroll() {
          Row({ space: QhSpacing.xs }) {
            ForEach(ManagementSection.values(), (value: string) => {
              QhChip({
                label: ManagementSection.label(value),
                selected: this.section === value,
                dark: this.dark,
                onTap: () => {
                  this.section = value;
                  this.notice = '';
                }
              })
            }, (value: string) => value)
          }
          .alignItems(VerticalAlign.Center)
        }
        .layoutWeight(1)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .align(Alignment.Start)
      }
      .width('100%')
      .padding({ left: QhSpacing.md, right: QhSpacing.xs, top: QhSpacing.xs, bottom: QhSpacing.xs })
    }
    .width('100%')
    .backgroundColor(qhColors(this.dark).surface)
    .border({ width: { bottom: QhBorder.hairline }, color: qhColors(this.dark).line })
  }

  @Builder
  emptyHint(text: string) {
    Text(text)
      .width('100%')
      .padding(QhSpacing.md)
      .fontSize(QhType.bodyMediumSize)
      .fontColor(qhColors(this.dark).muted)
  }

  @Builder
  projectRow(project: TaskProject) {
    Row({ space: QhSpacing.sm }) {
      Stack({ alignContent: Alignment.Center }) {
        QhIcon({
          name: project.archived ? 'folder_open' : 'list',
          color: project.archived ? qhColors(this.dark).muted : project.color,
          iconSize: 20
        })
      }
      .width(38)
      .height(38)
      .borderRadius(qhRole('manage', 'card').radius)
      .backgroundColor(project.archived
        ? qhColors(this.dark).canvas
        : qhColors(this.dark).primarySoft)
      Column({ space: 2 }) {
        Text(project.id === 'inbox' ? '收集箱' : project.name)
          .width('100%')
          .fontSize(QhType.bodyLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(project.id === 'inbox'
          ? '系统清单 · 不可重命名或归档'
          : (project.archived ? '已归档 · 任务仍保留' : '清单'))
          .width('100%')
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (project.id !== 'inbox') {
        QhTextButton({ focusId: `manage-project-${project.id}`,
          label: '编辑',
          dark: this.dark,
          onTap: () => {
            this.openEditProject(project);
          }
        })
        QhTextButton({
          label: project.archived ? '恢复' : '归档',
          tone: project.archived ? 'default' : 'danger',
          dark: this.dark,
          onTap: () => {
            if (project.archived) {
              this.toggleArchive(project);
            } else {
              this.pendingArchiveId = project.id;
              this.pendingArchiveName = project.name;
            }
          }
        })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 64 })
    .padding({ left: QhSpacing.md, right: QhSpacing.xs, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  listsSection() {
    Column({ space: qhRole('manage', 'card').gap }) {
      ForEach(qhOrder('manage'), (slot: string) => {
        this.projectGroup(slot)
      }, (slot: string) => slot)
    }
    .width('100%')
  }

  @Computed
  get activeProjects(): TaskProject[] {
    return this.projects.filter((project: TaskProject) => !project.archived);
  }

  @Computed
  get archivedProjects(): TaskProject[] {
    return this.projects.filter((project: TaskProject) => project.archived);
  }

  private projectsForSlot(slot: string): TaskProject[] {
    return slot === 'group2' ? this.archivedProjects : this.activeProjects;
  }

  @Builder
  projectGroup(slot: string) {
    Column() {
      Text(slot === 'group1' ? '我的清单' : '已归档')
        .width('100%')
        .fontSize(QhType.titleSmallSize)
        .fontColor(qhColors(this.dark).mutedStrong)
        .padding(qhRole('manage', 'heading').gap)
      ForEach(this.projectsForSlot(slot), (project: TaskProject, index: number) => {
        this.projectRow(project)
        if (index < this.projectsForSlot(slot).length - 1 && qhAppearance('manage').layout('divider') === 'inset') {
          Row()
            .width('100%')
            .height(QhBorder.hairline)
            .backgroundColor(qhColors(this.dark).line)
            .margin({ left: 66 })
        }
      }, (project: TaskProject) => `${project.id}-${project.archived}-${project.updatedAt}`)
      if (this.projectsForSlot(slot).length === 0) {
        this.emptyHint(slot === 'group1' ? '还没有清单' : '没有已归档的清单')
      } else if (slot === 'group1' && this.projectsForSlot(slot).every((project: TaskProject) => project.id === 'inbox')) {
        this.emptyHint('还没有自定义清单，点上方“新建”开始整理。')
      }
    }
    .width('100%')
    .clip(true)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('manage', 'card').radius)
  }

  @Builder
  filterRow(filter: SavedTaskFilter) {
    Row({ space: QhSpacing.sm }) {
      Stack({ alignContent: Alignment.Center }) {
        QhIcon({
          name: 'filter',
          color: qhColors(this.dark).primary,
          iconSize: 20
        })
      }
      .width(38)
      .height(38)
      .borderRadius(qhRole('manage', 'card').radius)
      .backgroundColor(qhColors(this.dark).primarySoft)
      Column({ space: 2 }) {
        Text(filter.name)
          .width('100%')
          .fontSize(QhType.bodyLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.filterSummaryValue(filter))
          .width('100%')
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => { this.onShowFilter(filter); })
      QhIconButton({
        icon: 'edit', label: '编辑筛选器',
        dark: this.dark,
        onTap: () => {
          this.openEditFilter(filter);
        }
      })
      this.visibilityToggle('custom:' + filter.id, filter.name)
      QhIconButton({
        label: '删除筛选器', icon: 'delete', iconColor: qhColors(this.dark).highRed,
        dark: this.dark,
        onTap: () => {
          this.pendingFilterId = filter.id;
          this.pendingFilterName = filter.name;
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 64 })
    .padding({ left: QhSpacing.md, right: QhSpacing.xs, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  visibilityToggle(key: string, title: string) {
    QhSwitch({ checked: !this.hidden.includes(key), dark: this.dark, onCheckedChange: (value: boolean) => { this.onVisibility(key, value); } })
      .accessibilityText(`在侧栏显示${title}`)
  }

  @Builder
  systemRow(key: string, title: string, icon: string, emoji: string = '') {
    Row({ space: QhSpacing.sm }) {
      if (emoji) { Text(emoji) } else { QhIcon({ name: icon, color: qhColors(this.dark).primary }) }
      Text(title).layoutWeight(1).fontColor(qhColors(this.dark).ink)
      this.visibilityToggle(key, title)
    }.width('100%').padding({ left: QhSpacing.md, right: QhSpacing.md }).constraintSize({ minHeight: 48 })
  }

  @Builder
  groupLabel(value: string) {
    Text(value).width('100%').padding(QhSpacing.sm).fontSize(QhType.labelLargeSize).fontColor(qhColors(this.dark).mutedStrong)
  }

  @Builder
  filtersSection() {
    Column() {
      this.groupLabel('自定义筛选器')
      ForEach(this.filters, (filter: SavedTaskFilter, index: number) => {
        this.filterRow(filter)
      }, (filter: SavedTaskFilter) =>
        `${filter.id}-${filter.version}-${filter.updatedAt}-${filter.deleted}`)
      if (this.filters.length === 0) {
        this.emptyHint('还没有自定义筛选器')
      }
      this.groupLabel('系统筛选器')
      this.systemRow('system:all', '所有任务', 'tune')
      this.systemRow('system:inbox', '收集箱', 'inbox')
      this.systemRow('system:today', '今天', 'today')
      this.systemRow('system:upcoming', '未来 7 天', 'event_note')
      ForEach(this.categories, (category: TaskCategory) => {
        this.systemRow('category:' + category.id, category.name, 'filter', category.icon)
      }, (category: TaskCategory) => category.id)
      this.groupLabel('历史记录')
      this.systemRow('system:completed', '已完成', 'completed')
    }
    .width('100%')
    .clip(true)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('manage', 'card').radius)
  }

  @Builder
  categoryRow(category: TaskCategory) {
    Row({ space: QhSpacing.sm }) {
      Stack({ alignContent: Alignment.Center }) {
        Text(category.icon.length > 0 ? category.icon : defaultCategoryIcon())
          .fontSize(21)
      }
      .width(42)
      .height(42)
      .borderRadius(14)
      .backgroundColor(qhWithAlpha(validCategoryColor(category.color), '1F'))
      .border({ width: 2, color: validCategoryColor(category.color) })
      Column({ space: 2 }) {
        Text(category.name)
          .width('100%')
          .fontSize(QhType.bodyLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        Text(categoryUsageCount(this.tasks, category.id) > 0
          ? `${categoryUsageCount(this.tasks, category.id)} 个任务正在使用`
          : '暂无任务引用，可以删除')
          .width('100%')
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      QhTextButton({ focusId: `manage-category-${category.id}`,
        label: '编辑',
        dark: this.dark,
        onTap: () => {
          this.openEditCategory(category);
        }
      })
      QhTextButton({
        label: '删除',
        tone: 'danger',
        dark: this.dark,
        onTap: () => {
          this.pendingCategoryId = category.id;
          this.pendingCategoryName = category.name;
          this.pendingCategoryUsage = categoryUsageCount(this.tasks, category.id);
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 64 })
    .padding({ left: QhSpacing.md, right: QhSpacing.xs, top: QhSpacing.xs, bottom: QhSpacing.xs })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  categoriesSection() {
    Column() {
      ForEach(this.categories, (category: TaskCategory, index: number) => {
        this.categoryRow(category)
        if (index < this.categories.length - 1) {
          Row()
            .width('100%')
            .height(QhBorder.hairline)
            .backgroundColor(qhColors(this.dark).line)
            .margin({ left: 70 })
        }
      }, (category: TaskCategory) => `${category.id}-${category.updatedAt}`)
      if (this.categories.length === 0) {
        this.emptyHint('还没有分类，点上方“新建”添加一个。')
      }
    }
    .width('100%')
    .clip(true)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('manage', 'card').radius)
  }

  @Builder
  tagRow(project: TaskProject, tag: TaskTag) {
    Row({ space: QhSpacing.sm }) {
      Text('#')
        .fontSize(QhType.titleMediumSize)
        .fontWeight(QhWeights.bold)
        .fontColor(qhColors(this.dark).primary)
      Column({ space: 2 }) {
        Text(tag.name)
          .width('100%')
          .fontSize(QhType.bodyLargeSize)
          .fontWeight(QhWeights.medium)
          .fontColor(qhColors(this.dark).ink)
        Text(tagUsageCount(this.tasks, tag.id) > 0
          ? `${tagUsageCount(this.tasks, tag.id)} 个任务正在使用`
          : '暂无任务引用')
          .width('100%')
          .fontSize(QhType.labelMediumSize)
          .fontColor(qhColors(this.dark).muted)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      QhTextButton({ focusId: `manage-tag-${tag.id}`,
        label: '重命名',
        dark: this.dark,
        onTap: () => {
          this.openEditTag(tag);
        }
      })
      QhTextButton({
        label: '删除',
        tone: 'danger',
        dark: this.dark,
        onTap: () => {
          this.pendingTagId = tag.id;
          this.pendingTagName = tag.name;
          this.pendingTagUsage = tagUsageCount(this.tasks, tag.id);
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 58 })
    .padding({ left: QhSpacing.sm, right: QhSpacing.xs })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  tagProjectSection(group: ProjectTagGroup) {
    Column({ space: QhSpacing.xxs }) {
      Row({ space: QhSpacing.xs }) {
        Text(group.project.id === 'inbox' ? '收集箱' : group.project.name)
          .layoutWeight(1)
          .fontSize(QhType.titleSmallSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (group.project.archived) {
          Text('已归档')
            .fontSize(QhType.labelMediumSize)
            .fontColor(qhColors(this.dark).muted)
        }
        QhTextButton({ focusId: `manage-project-tag-${group.project.id}`,
          label: '+ 标签',
          dark: this.dark,
          onTap: () => {
            this.openAddTag(group.project);
          }
        })
      }
      .width('100%')
      .padding({ left: QhSpacing.md, right: QhSpacing.xs, top: QhSpacing.xs })
      if (group.tags.length === 0) {
        Text('这个清单还没有标签')
          .width('100%')
          .padding({ left: QhSpacing.md, right: QhSpacing.md, bottom: QhSpacing.sm })
          .fontSize(QhType.bodySmallSize)
          .fontColor(qhColors(this.dark).muted)
      } else {
        ForEach(group.tags, (tag: TaskTag, index: number) => {
          this.tagRow(group.project, tag)
          if (index < group.tags.length - 1) {
            Row()
              .width('100%')
              .height(QhBorder.hairline)
              .backgroundColor(qhColors(this.dark).line)
              .margin({ left: QhSpacing.xxl })
          }
        }, (tag: TaskTag) => `${tag.projectId}-${tag.id}-${tag.name}`)
      }
    }
    .width('100%')
    .clip(true)
    .backgroundColor(qhColors(this.dark).surface)
    .borderRadius(qhRole('manage', 'card').radius)
  }

  @Builder
  tagsSection() {
    Column({ space: QhSpacing.sm }) {
      ForEach(this.tagGroups(), (group: ProjectTagGroup) => {
        this.tagProjectSection(group)
      }, (group: ProjectTagGroup) => JSON.stringify(group))
    }
    .width('100%')
  }

  @Builder
  confirmations() {
    if (this.pendingArchiveId.length > 0) {
      QhDialog({
        dark: this.dark,
        title: '归档清单？',
        body: `“${this.pendingArchiveName}”会从抽屉隐藏，任务仍会保留，之后可以恢复。`,
        confirmLabel: '归档',
        cancelLabel: '取消',
        onCancel: () => {
          this.pendingArchiveId = '';
          this.pendingArchiveName = '';
        },
        onConfirm: () => {
          if (this.pendingArchiveId.length > 0) {
            this.toggleArchive(new TaskProject(
              this.pendingArchiveId,
              this.pendingArchiveName,
              false,
              0
            ));
          }
        }
      })
    } else if (this.pendingCategoryId.length > 0) {
      QhDialog({
        dark: this.dark,
        title: '删除分类？',
        body: this.pendingCategoryUsage > 0
          ? `还有 ${this.pendingCategoryUsage} 个任务使用“${
            this.pendingCategoryName}”，请先把它们改到其他分类。`
          : `将删除“${this.pendingCategoryName}”。已有任务不会被删除。`,
        confirmLabel: this.pendingCategoryUsage > 0 ? '知道了' : '删除',
        cancelLabel: this.pendingCategoryUsage > 0 ? '' : '取消',
        onCancel: () => {
          this.pendingCategoryId = '';
          this.pendingCategoryName = '';
          this.pendingCategoryUsage = 0;
        },
        onConfirm: () => {
          if (this.pendingCategoryId.length > 0 && this.pendingCategoryUsage === 0) {
            this.deleteCategory(this.pendingCategoryId, this.pendingCategoryName);
          } else {
            this.pendingCategoryId = '';
            this.pendingCategoryName = '';
            this.pendingCategoryUsage = 0;
          }
        }
      })
    } else if (this.pendingTagId.length > 0) {
      QhDialog({
        dark: this.dark,
        title: '删除标签？',
        body: `将从 ${this.pendingTagUsage} 个任务上移除 #${
          this.pendingTagName}，任务本身不会被删除。`,
        confirmLabel: '删除',
        cancelLabel: '取消',
        onCancel: () => {
          this.pendingTagId = '';
          this.pendingTagName = '';
          this.pendingTagUsage = 0;
        },
        onConfirm: () => {
          if (this.pendingTagId.length > 0) {
            this.deleteTag(this.pendingTagId, this.pendingTagName);
          }
        }
      })
    } else if (this.pendingFilterId.length > 0) {
      QhDialog({
        dark: this.dark,
        title: '删除筛选器？',
        body: `将删除“${this.pendingFilterName}”。界面会立即隐藏，删除标记保留供后续同步。`,
        confirmLabel: '删除',
        cancelLabel: '取消',
        onCancel: () => {
          this.pendingFilterId = '';
          this.pendingFilterName = '';
        },
        onConfirm: () => {
          if (this.pendingFilterId.length > 0) {
            this.deleteFilter(this.pendingFilterId, this.pendingFilterName);
          }
        }
      })
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        QhTopBar({
          title: '管理',
          trailingAction: () => { this.newAction(); },
          dark: this.dark,
          showBack: true,
          showSearch: false,
          showMore: false,
          onBack: () => {
            this.onClose();
          }
        })
        this.sectionHeader()
        if (this.loading) {
          Column() {
            Text('正在读取管理数据…')
              .fontSize(QhType.bodyMediumSize)
              .fontColor(qhColors(this.dark).muted)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.loadError.length > 0) {
          Column({ space: QhSpacing.sm }) {
            Text(this.loadError)
              .fontSize(QhType.bodyMediumSize)
              .fontColor(qhColors(this.dark).highRed)
            QhTextButton({
              label: '重试',
              dark: this.dark,
              onTap: () => {
                this.load();
              }
            })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          Scroll() {
            Column({ space: QhSpacing.md }) {
              if (this.notice.length > 0) {
                Text(this.notice)
                  .width('100%')
                  .padding(QhSpacing.sm)
                  .fontSize(QhType.labelLargeSize)
                  .fontColor(qhColors(this.dark).ink)
                  .backgroundColor(qhColors(this.dark).surface)
                  .border({ width: QhBorder.hairline, color: qhColors(this.dark).line })
                  .borderRadius(qhRole('manage', 'card').radius)
              }
              this.organizationQueue()
              if (this.section === ManagementSection.lists) {
                QhTextButton({ label: '清单模板', dark: this.dark, onTap: this.onOpenTemplates })
                this.listsSection()
              } else if (this.section === ManagementSection.filters) {
                this.filtersSection()
              } else if (this.section === ManagementSection.categories) {
                this.categoriesSection()
              } else {
                this.tagsSection()
              }
              Row().height(QhSpacing.xxl)
            }
            .width('100%')
            .constraintSize({ minHeight: '100%' })
            .justifyContent(FlexAlign.Start)
            .padding({
              left: 14,
              right: 14,
              top: QhSpacing.md,
              bottom: QhSpacing.lg
            })
            .alignItems(HorizontalAlign.Start)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .backgroundColor(qhColors(this.dark).canvas)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(qhColors(this.dark).canvas)
      if (this.pendingArchiveId.length > 0 ||
        this.pendingFilterId.length > 0 ||
        this.pendingCategoryId.length > 0 ||
        this.pendingTagId.length > 0) {
        this.confirmations()
      }
      if (this.editorOpen) {
        ManagementEditorSheet({
          dark: this.dark,
          section: this.section,
          isNew: this.editorIsNew,
          initialName: this.editorName,
          initialColor: this.editorColor,
          initialIcon: this.editorIcon,
          initialProjectId: this.editorProjectId,
          projects: this.currentWritableProjects(),
          error: this.editorError, busy: this.editorSaving, returnFocusId: this.editorTrigger,
          onClose: () => {
            if (this.editorSaving) { return; }
            this.editorOpen = false;
            this.editorError = '';
          },
          onSave: (name: string, color: string, icon: string, projectId: string) => {
            this.saveEditor(name, color, icon, projectId);
          }
        })
      }
      if (this.filterSheetOpen) {
        TaskFilterSheet({
          dark: this.dark,
          criteria: this.filterEditing.criteria,
          activeFilter: this.filterEditing,
          hasActiveFilter: this.filterHasActive,
          projects: this.projects,
          categories: this.categories,
          tags: this.tags,
          showApply: false,
          initialName: this.filterEditing.name,
          onClose: () => {
            this.filterSheetOpen = false;
          },
          onApply: (criteria: TaskFilterCriteria) => {
          },
          onSave: (name: string, criteria: TaskFilterCriteria) => {
            this.saveManagedFilter(name, criteria);
          },
          onDelete: () => {
            if (this.filterEditing.id.length > 0) {
              this.deleteFilter(this.filterEditing.id, this.filterEditing.name);
            }
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

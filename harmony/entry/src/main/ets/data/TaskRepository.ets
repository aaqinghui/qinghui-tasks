// Local source of truth for tasks, lists, categories and organizer metadata in qinghui_tasks.db.
// Mirrors app/src/main/java/com/qinghui/tasks/data/TaskRepository.kt: column names, schema
// version steps and conflict fields must stay aligned with the Android client and the Go server
// protocol (docs/API.md, docs/DATA_MODEL.md). Task edits run inside taskTransaction; targeted
// sync acknowledgements use version-CAS UPDATEs outside it. dirty=1 marks a row awaiting sync
// and is cleared only by those compare-and-set acknowledgements (MARK_TASK_SYNCED_SQL in
// SyncCursorLogic.ets and acknowledgeSelfChange in this file).
import { CompletionTarget } from '../interaction/QhInteractionRules';
import { DEFAULT_PROJECT_COLOR, validProjectColor } from './TaskModels';
import { QhControlPolicy } from '../interaction/QhControlPolicy';
import { AppPreferences } from './AppPreferences';
import { parseStoredConflict } from './SyncConflictLogic';
import { withTaskProject } from './TaskEditorLogic';
import { readRestoreIntent, settleRestoredTask, TaskRestoreIntent } from './TaskRestoreLogic';
import { TaskApiJson } from './HttpSyncModels';
import { taskFromApiJson } from './TaskHttpMapper';
import { BoardEdit, BOARD_COMPLETED } from './TaskBoardLogic';
import { withRepeatBoardChange } from './RepeatProjection';
import { util } from '@kit.ArkTS';
import { buildListTemplate, instantiateListTemplate } from './ListTemplateLogic';
import { ScheduleEdit, ScheduleSlot, sameSchedule, withCalendarSchedule } from './CalendarScheduleLogic';
import { repeatOccurrence, RepeatInstanceEditScope, addDaysIso, daysBetweenIso, withRepeatInstanceCompleted, withRepeatInstanceEdits, withRepeatScheduleRestored } from './RepeatProjection';
import { completionVersionMatches } from './TaskCompletionTransition';
import {
  BoardColumn, BoardColumnsData, DayPlanData, DayPlanItem, ListTemplateData, OrganizerBackupEntry, OrganizerChange, OrganizerCommand,
  OrganizerEntity, OrganizerKind, OrganizerPending, ProjectOrganizerData, TagOrganizerData, validOrganizerData
} from './OrganizerModels';
import { OrganizerStore } from './OrganizerStore';
import { AgentOperationRecord, agentOperationValues } from './AgentOperationRecord';
import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { normalizeTaskSortOrder, ProjectFolder, Task, TaskCategory, TaskProject, TaskTag, TaskView, TaskViewData } from './TaskModels';
import {
  cloneTask, withCompleted, withDeleted, withLocalTaskEdit, withTrashPurged, withoutTrashPurge
} from './TaskLogic';
import { TrashLifecycle, TrashPurgeReceipt } from './TrashLifecycle';
import { buildTaskPageViewData } from './TaskViewLogic';
import { publishTaskChanged } from './TaskChangeBus';
import {
  decodeFilterCriteria,
  encodeFilterCriteria,
  isValidFilterName,
  mergeSavedFilters,
  normalizeFilterName,
  SavedTaskFilter,
  TaskFilterCriteria
} from './TaskFilterLogic';
import {
  categoryUsageCount,
  normalizeMetadataName,
  removeTagFromTask,
  nextMetadataId
} from './TaskManagementLogic';
import {
  BackupMergePlan, BackupSnapshot,
  BackupPayload,
  buildBackupMergePlan,
  sanitizeImportedFilter,
  sanitizeImportedTask
} from './TaskBackup';
import { MARK_TASK_SYNCED_SQL, markTaskSyncedBindings } from './SyncCursorLogic';
import {
  planTaskBatch,
  TaskBatchAction,
  TaskBatchResult,
  TaskBatchTarget,
  TaskEditChange,
  undoTaskEdit
} from './TaskBatchLogic';

import { planTaskReorder, sameTaskOrderGroup } from './TaskOrderLogic';

const DATABASE_NAME: string = 'qinghui_tasks.db';
const DATABASE_VERSION: number = 15;
const DEFAULT_PROJECT_ID: string = 'inbox';
const DEFAULT_CATEGORY_ID: string = 'life';

const TASK_COLUMNS: string[] = [
  'id',
  'title',
  'note',
  'project_id',
  'category_id',
  'tag_ids_json',
  'schedule_date',
  'schedule_time',
  'end_date',
  'end_time',
  'deadline_date',
  'timezone',
  'all_day',
  'url',
  'priority',
  'completed',
  'completed_at',
  'pinned',
  'parent_id',
  'checklist_json',
  'reminders_json',
  'repeat_json',
  'kanban_status',
  'sort_order',
  'version',
  'created_at',
  'updated_at',
  'dirty',
  'server_version',
  'server_revision',
  'updated_by',
  'conflict_json',
  'deleted',
  'deleted_at',
  'purged_at',
  'server_deleted',
  'restore_json'
];

export const TASK_EDITOR_CONFLICT = '任务已在别处更新。当前修改尚未保存，请先保留需要的内容，再重新打开编辑。';

export class TaskRepository {
  private static instance: TaskRepository | undefined = undefined;
  private store: relationalStore.RdbStore | undefined = undefined;
  private initializing: Promise<void> | undefined = undefined;
  private generation: number = 0;

  get accountGeneration(): number {
    return this.generation;
  }

  static shared(): TaskRepository {
    if (TaskRepository.instance === undefined) {
      TaskRepository.instance = new TaskRepository();
    }
    return TaskRepository.instance;
  }

  async initialize(context: common.Context): Promise<void> {
    if (this.store !== undefined) {
      return;
    }
    if (this.initializing !== undefined) {
      await this.initializing;
      return;
    }
    this.initializing = this.open(context);
    try {
      await this.initializing;
    } finally {
      this.initializing = undefined;
    }
  }

  private async open(context: common.Context): Promise<void> {
    const store = await relationalStore.getRdbStore(context, {
      name: DATABASE_NAME,
      securityLevel: relationalStore.SecurityLevel.S2
    });
    // Version 0 is a fresh install; any older version runs the additive migrations below.
    if (store.version === 0) {
      await this.createSchema(store);
      store.version = DATABASE_VERSION;
    } else if (store.version < DATABASE_VERSION) {
      await this.upgradeSchema(store);
      store.version = DATABASE_VERSION;
    }
    this.store = store;
  }

  private async createSchema(store: relationalStore.RdbStore): Promise<void> {
    await store.executeSql(
      `CREATE TABLE IF NOT EXISTS projects (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        archived INTEGER NOT NULL DEFAULT 0,
        color TEXT NOT NULL DEFAULT '#5479D4',
        color_custom INTEGER NOT NULL DEFAULT 0,
        sort INTEGER NOT NULL DEFAULT 0,
        folder_id TEXT NOT NULL DEFAULT '',
        updated_at INTEGER NOT NULL
      )`
    );
    await store.executeSql(
      `CREATE TABLE IF NOT EXISTS project_folders (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        icon TEXT NOT NULL DEFAULT '📂',
        parent_id TEXT NOT NULL DEFAULT '',
        sort INTEGER NOT NULL DEFAULT 0,
        collapsed INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL DEFAULT 0
      )`
    );
    await store.executeSql(
      `CREATE TABLE IF NOT EXISTS categories (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        color TEXT NOT NULL,
        icon TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER NOT NULL DEFAULT 0,
        dirty INTEGER NOT NULL DEFAULT 0
      )`
    );
    await store.executeSql(
      `CREATE TABLE IF NOT EXISTS tags (
        id TEXT PRIMARY KEY NOT NULL,
        project_id TEXT NOT NULL,
        name TEXT NOT NULL,
        color TEXT NOT NULL DEFAULT '',
        updated_at INTEGER NOT NULL
      )`
    );
    await store.executeSql(
      `CREATE TABLE IF NOT EXISTS tasks (
        id TEXT PRIMARY KEY NOT NULL,
        title TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        project_id TEXT NOT NULL DEFAULT 'inbox',
        category_id TEXT NOT NULL DEFAULT 'life',
        tag_ids_json TEXT NOT NULL DEFAULT '[]',
        schedule_date TEXT NOT NULL DEFAULT '',
        schedule_time TEXT NOT NULL DEFAULT '',
        end_date TEXT NOT NULL DEFAULT '',
        end_time TEXT NOT NULL DEFAULT '',
        deadline_date TEXT NOT NULL DEFAULT '',
        timezone TEXT NOT NULL DEFAULT '',
        all_day INTEGER NOT NULL DEFAULT -1,
        url TEXT NOT NULL DEFAULT '',
        priority TEXT NOT NULL DEFAULT 'none',
        completed INTEGER NOT NULL DEFAULT 0,
        completed_at INTEGER NOT NULL DEFAULT 0,
        pinned INTEGER NOT NULL DEFAULT 0,
        parent_id TEXT NOT NULL DEFAULT '',
        checklist_json TEXT NOT NULL DEFAULT '',
        reminders_json TEXT NOT NULL DEFAULT '',
        repeat_json TEXT NOT NULL DEFAULT '',
        kanban_status TEXT NOT NULL DEFAULT '',
        sort_order INTEGER NOT NULL DEFAULT 0,
        version INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL,
        dirty INTEGER NOT NULL DEFAULT 1,
        server_version INTEGER NOT NULL DEFAULT 0,
        server_revision INTEGER NOT NULL DEFAULT 0,
        updated_by TEXT NOT NULL DEFAULT '',
        conflict_json TEXT NOT NULL DEFAULT '',
        deleted INTEGER NOT NULL DEFAULT 0,
        deleted_at INTEGER NOT NULL DEFAULT 0,
        purged_at INTEGER NOT NULL DEFAULT 0,
        server_deleted INTEGER NOT NULL DEFAULT 0,
        restore_json TEXT NOT NULL DEFAULT ''
      )`
    );
    await store.executeSql('CREATE INDEX IF NOT EXISTS idx_tasks_deleted ON tasks(deleted)');
    await store.executeSql('CREATE INDEX IF NOT EXISTS idx_tasks_schedule ON tasks(schedule_date)');
    await store.executeSql('CREATE INDEX IF NOT EXISTS idx_tasks_project ON tasks(project_id)');
    await store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_tasks_project_deleted ON tasks(project_id, deleted)'
    );
    await this.createFilterSchema(store);
    await this.createAgentOperations(store);
    await this.taskTransaction(OrganizerStore.create, store);
    const defaultProject = QhControlPolicy.defaultProjects[0];
    await store.executeSql(
      `INSERT OR IGNORE INTO projects (id, name, archived, color, sort, updated_at)
       VALUES (?, ?, 0, ?, ?, ?)`,
      [DEFAULT_PROJECT_ID, defaultProject.name, defaultProject.color, defaultProject.sort, Date.now()]
    );
    for (const category of QhControlPolicy.defaultCategories) {
      await store.executeSql(
        `INSERT OR IGNORE INTO categories (id, name, color, icon, updated_at)
         VALUES (?, ?, ?, ?, ?)`,
        [category.id, category.name, category.color, category.icon, 0]
      );
    }
  }

  private async upgradeSchema(store: relationalStore.RdbStore): Promise<void> {
    // v6+ steps use addColumn and pragma_table_info checks so an interrupted upgrade can retry.
    // The older v2/v4 ALTER TABLE steps are not idempotent; a partial failure there must be
    // repaired before the retry, because the schema version is written only after the upgrade.
    if (store.version < 2) {
      await store.executeSql("ALTER TABLE tasks ADD COLUMN end_time TEXT NOT NULL DEFAULT ''");
      await store.executeSql("ALTER TABLE tasks ADD COLUMN url TEXT NOT NULL DEFAULT ''");
    }
    if (store.version < 3) {
      await this.createFilterSchema(store);
    }
    if (store.version < 4) {
      await store.executeSql('ALTER TABLE tasks ADD COLUMN server_version INTEGER NOT NULL DEFAULT 0');
      await store.executeSql('ALTER TABLE tasks ADD COLUMN server_revision INTEGER NOT NULL DEFAULT 0');
      await store.executeSql("ALTER TABLE tasks ADD COLUMN updated_by TEXT NOT NULL DEFAULT ''");
      await store.executeSql("ALTER TABLE tasks ADD COLUMN conflict_json TEXT NOT NULL DEFAULT ''");
      if (store.version >= 3) {
        await store.executeSql(
          'ALTER TABLE task_filters ADD COLUMN dirty INTEGER NOT NULL DEFAULT 1'
        );
      }
    }
    if (store.version < 6) {
      await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
        await this.addColumn(transaction, 'tasks', 'sort_order',
          'ALTER TABLE tasks ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0');
        await this.addColumn(transaction, 'tasks', 'deadline_date',
          "ALTER TABLE tasks ADD COLUMN deadline_date TEXT NOT NULL DEFAULT ''");
      }, store);
    }
    if (store.version < 7) {
      await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
        await OrganizerStore.create(transaction);
        await this.addColumn(transaction, 'tags', 'color', "ALTER TABLE tags ADD COLUMN color TEXT NOT NULL DEFAULT ''");
      }, store);
    }
    if (store.version < 8) {
      await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
        await this.addColumn(transaction, 'tasks', 'completed_at',
          'ALTER TABLE tasks ADD COLUMN completed_at INTEGER NOT NULL DEFAULT 0');
      }, store);
    }
    if (store.version < 9) {
      await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
        await this.addColumn(transaction, 'tasks', 'deleted_at',
          'ALTER TABLE tasks ADD COLUMN deleted_at INTEGER NOT NULL DEFAULT 0');
        await this.addColumn(transaction, 'tasks', 'server_deleted',
          'ALTER TABLE tasks ADD COLUMN server_deleted INTEGER NOT NULL DEFAULT 0');
        await this.addColumn(transaction, 'tasks', 'restore_json',
          "ALTER TABLE tasks ADD COLUMN restore_json TEXT NOT NULL DEFAULT ''");
        await transaction.execute(
          `UPDATE tasks SET deleted_at = updated_at,
           server_deleted = CASE WHEN server_version > 0 AND dirty = 0 THEN 1 ELSE server_deleted END,
           dirty = CASE WHEN server_version = 0 AND conflict_json = '' THEN 0 ELSE dirty END
           WHERE deleted = 1 AND deleted_at = 0`);
      }, store);
    }
    if (store.version < 10) {
      await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
        await this.addColumn(transaction, 'categories', 'deleted_at', 'ALTER TABLE categories ADD COLUMN deleted_at INTEGER NOT NULL DEFAULT 0');
        await this.addColumn(transaction, 'categories', 'dirty', 'ALTER TABLE categories ADD COLUMN dirty INTEGER NOT NULL DEFAULT 0');
      }, store);
    }
    if (store.version < 11) {
      await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
        await this.addColumn(transaction, 'projects', 'color',
          "ALTER TABLE projects ADD COLUMN color TEXT NOT NULL DEFAULT '#5479D4'");
        await this.addColumn(transaction, 'projects', 'color_custom',
          'ALTER TABLE projects ADD COLUMN color_custom INTEGER NOT NULL DEFAULT 0');
      }, store);
    }
    if (store.version < 12) {
      await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
        await this.addColumn(transaction, 'tasks', 'created_at', 'ALTER TABLE tasks ADD COLUMN created_at INTEGER NOT NULL DEFAULT 0');
        const result = await transaction.querySql("SELECT id, conflict_json FROM tasks WHERE created_at = 0 AND conflict_json <> ''");
        try {
          while (result.goToNextRow()) {
            const id = result.getString(0);
            const remote = parseStoredConflict(result.getString(1))?.serverEntity;
            if (!remote || remote.id !== id || !remote.createdAt) { continue; }
            const time = Date.parse(remote.createdAt);
            if (Number.isFinite(time) && time > 0) {
              await transaction.execute("UPDATE tasks SET created_at = ? WHERE id = ?", [time, id]);
            }
          }
        } finally { result.close(); }
      }, store);
    }
    if (store.version < 13) {
      await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
        await this.addColumn(transaction, 'tasks', 'purged_at',
          'ALTER TABLE tasks ADD COLUMN purged_at INTEGER NOT NULL DEFAULT 0');
      }, store);
    }
    if (store.version < 14) {
      await this.createAgentOperations(store);
    }
    if (store.version < 15) {
      await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
        await this.addColumn(transaction, 'tasks', 'timezone',
          "ALTER TABLE tasks ADD COLUMN timezone TEXT NOT NULL DEFAULT ''");
        await this.addColumn(transaction, 'tasks', 'all_day',
          'ALTER TABLE tasks ADD COLUMN all_day INTEGER NOT NULL DEFAULT -1');
        await this.addColumn(transaction, 'projects', 'sort',
          'ALTER TABLE projects ADD COLUMN sort INTEGER NOT NULL DEFAULT 0');
        await this.addColumn(transaction, 'projects', 'folder_id',
          "ALTER TABLE projects ADD COLUMN folder_id TEXT NOT NULL DEFAULT ''");
      }, store);
      await store.executeSql(
        `CREATE TABLE IF NOT EXISTS project_folders (
          id TEXT PRIMARY KEY NOT NULL,
          name TEXT NOT NULL,
          icon TEXT NOT NULL DEFAULT '📂',
          parent_id TEXT NOT NULL DEFAULT '',
          sort INTEGER NOT NULL DEFAULT 0,
          collapsed INTEGER NOT NULL DEFAULT 0,
          updated_at INTEGER NOT NULL DEFAULT 0
        )`
      );
    }
  }

  private async createAgentOperations(store: relationalStore.RdbStore): Promise<void> {
    await store.executeSql(
      `CREATE TABLE IF NOT EXISTS agent_operations (
        id TEXT PRIMARY KEY NOT NULL,
        tool TEXT NOT NULL,
        status TEXT NOT NULL,
        task_id TEXT NOT NULL DEFAULT '',
        expected_version INTEGER NOT NULL DEFAULT 0,
        intent_json TEXT NOT NULL DEFAULT '',
        result_json TEXT NOT NULL DEFAULT '',
        error TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )`
    );
    await store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_agent_operations_status ON agent_operations(status, updated_at)'
    );
  }

  private async addColumn(
    transaction: relationalStore.Transaction,
    table: string,
    name: string,
    declaration: string
  ): Promise<void> {
    const columns = await transaction.querySql('SELECT 1 FROM pragma_table_info(?) WHERE name = ?', [table, name]);
    let exists = false;
    try {
      exists = columns.goToNextRow();
    } finally {
      columns.close();
    }
    if (!exists) {
      await transaction.execute(declaration);
    }
  }

  private async createFilterSchema(store: relationalStore.RdbStore): Promise<void> {
    await store.executeSql(
      `CREATE TABLE IF NOT EXISTS task_filters (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        criteria_json TEXT NOT NULL DEFAULT '{}',
        version INTEGER NOT NULL DEFAULT 1,
        updated_at INTEGER NOT NULL,
        dirty INTEGER NOT NULL DEFAULT 1,
        deleted INTEGER NOT NULL DEFAULT 0
      )`
    );
    await store.executeSql(
      'CREATE INDEX IF NOT EXISTS idx_task_filters_deleted ON task_filters(deleted)'
    );
  }

  private requireStore(): relationalStore.RdbStore {
    if (this.store === undefined) {
      throw new Error('TaskRepository is not initialized');
    }
    return this.store;
  }

  private notifyChanged(task: Task, reason: string): void {
    const hasReminder = task.scheduleDate.length > 0 &&
      (task.scheduleTime.length > 0 || task.remindersJson.trim().length > 2);
    publishTaskChanged(
      task.id,
      reason,
      hasReminder && !task.completed && !task.deleted
    );
  }

  private toValues(task: Task): relationalStore.ValuesBucket {
    return {
      id: task.id,
      title: task.title,
      note: task.note,
      project_id: task.projectId,
      category_id: task.categoryId,
      tag_ids_json: JSON.stringify(task.tagIds),
      schedule_date: task.scheduleDate,
      schedule_time: task.scheduleTime,
      end_date: task.endDate,
      end_time: task.endTime,
      deadline_date: task.deadlineDate,
      timezone: task.timezone,
      all_day: task.allDay ? 1 : 0,
      url: task.url,
      priority: task.priority,
      completed: task.completed ? 1 : 0,
      completed_at: task.completedAt,
      pinned: task.pinned ? 1 : 0,
      parent_id: task.parentId,
      checklist_json: task.checklistJson,
      reminders_json: task.remindersJson,
      repeat_json: task.repeatJson,
      kanban_status: task.kanbanStatus,
      sort_order: normalizeTaskSortOrder(task.sortOrder),
      version: task.version,
      created_at: task.createdAt,
      updated_at: task.updatedAt,
      dirty: task.dirty ? 1 : 0,
      server_version: task.serverVersion,
      server_revision: task.serverRevision,
      updated_by: task.updatedBy,
      conflict_json: task.conflictJson,
      deleted: task.deleted ? 1 : 0,
      deleted_at: task.deletedAt,
      purged_at: task.purgedAt,
      server_deleted: task.serverDeleted ? 1 : 0,
      restore_json: task.restoreJson
    };
  }

  private fromResultSet(result: relationalStore.ResultSet): Task {
    const task = new Task(
      result.getString(result.getColumnIndex('id')),
      result.getString(result.getColumnIndex('title')),
      result.getString(result.getColumnIndex('note')),
      result.getString(result.getColumnIndex('project_id')),
      result.getString(result.getColumnIndex('category_id')),
      result.getString(result.getColumnIndex('schedule_date')),
      result.getString(result.getColumnIndex('schedule_time')),
      result.getString(result.getColumnIndex('priority'))
    );
    const tagsJson = result.getString(result.getColumnIndex('tag_ids_json'));
    try {
      const decoded = JSON.parse(tagsJson) as string[];
      task.tagIds = Array.isArray(decoded) ? decoded : [];
    } catch (error) {
      task.tagIds = [];
    }
    task.endDate = result.getString(result.getColumnIndex('end_date'));
    task.endTime = result.getString(result.getColumnIndex('end_time'));
    task.deadlineDate = result.getString(result.getColumnIndex('deadline_date'));
    task.timezone = result.getString(result.getColumnIndex('timezone'));
    const allDayRaw = result.getLong(result.getColumnIndex('all_day'));
    task.allDay = allDayRaw >= 0 ? allDayRaw === 1
      : task.scheduleTime.length === 0 && task.endTime.length === 0;
    task.url = result.getString(result.getColumnIndex('url'));
    task.completed = result.getLong(result.getColumnIndex('completed')) === 1;
    task.completedAt = result.getLong(result.getColumnIndex('completed_at'));
    task.pinned = result.getLong(result.getColumnIndex('pinned')) === 1;
    task.parentId = result.getString(result.getColumnIndex('parent_id'));
    task.checklistJson = result.getString(result.getColumnIndex('checklist_json'));
    task.remindersJson = result.getString(result.getColumnIndex('reminders_json'));
    task.repeatJson = result.getString(result.getColumnIndex('repeat_json'));
    task.kanbanStatus = result.getString(result.getColumnIndex('kanban_status'));
    task.sortOrder = normalizeTaskSortOrder(result.getLong(result.getColumnIndex('sort_order')));
    task.version = result.getLong(result.getColumnIndex('version'));
    task.createdAt = result.getLong(result.getColumnIndex('created_at'));
    task.updatedAt = result.getLong(result.getColumnIndex('updated_at'));
    task.dirty = result.getLong(result.getColumnIndex('dirty')) === 1;
    task.serverVersion = result.getLong(result.getColumnIndex('server_version'));
    task.serverRevision = result.getLong(result.getColumnIndex('server_revision'));
    task.updatedBy = result.getString(result.getColumnIndex('updated_by'));
    task.conflictJson = result.getString(result.getColumnIndex('conflict_json'));
    task.deleted = result.getLong(result.getColumnIndex('deleted')) === 1;
    task.deletedAt = result.getLong(result.getColumnIndex('deleted_at'));
    task.purgedAt = result.getLong(result.getColumnIndex('purged_at'));
    task.serverDeleted = result.getLong(result.getColumnIndex('server_deleted')) === 1;
    task.restoreJson = result.getString(result.getColumnIndex('restore_json'));
    return task;
  }

  private readTasks(result: relationalStore.ResultSet): Task[] {
    const tasks: Task[] = [];
    try {
      while (result.goToNextRow()) {
        tasks.push(this.fromResultSet(result));
      }
    } finally {
      result.close();
    }
    return tasks;
  }

  private async queryTasks(sql: string, args: relationalStore.ValueType[] = []): Promise<Task[]> {
    return this.readTasks(await this.requireStore().querySql(sql, args));
  }

  private async taskTransaction<T>(
    work: (transaction: relationalStore.Transaction) => Promise<T>,
    store: relationalStore.RdbStore = this.requireStore()
  ): Promise<T> {
    // IMMEDIATE serializes read-modify-write batches; rollback is best effort because the
    // original error is what the caller must see.
    const transaction = await store.createTransaction({
      transactionType: relationalStore.TransactionType.IMMEDIATE
    });
    try {
      const result = await work(transaction);
      await transaction.commit();
      return result;
    } catch (error) {
      await transaction.rollback().catch(() => {});
      throw error as Error;
    }
  }

  private async transactionTasksById(transaction: relationalStore.Transaction, ids: string[]): Promise<Task[]> {
    const tasks: Task[] = [];
    const uniqueIds = Array.from(new Set<string>(ids));
    const chunkSize = 200;
    for (let start = 0; start < uniqueIds.length; start += chunkSize) {
      const chunk = uniqueIds.slice(start, start + chunkSize);
      const result = await transaction.querySql(
        `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks WHERE deleted = 0
         AND id IN (${chunk.map((): string => '?').join(', ')})`,
        chunk
      );
      this.readTasks(result).forEach((task: Task) => {
        tasks.push(task);
      });
    }
    return tasks;
  }

  // Account switches bump the generation in clearAllLocalAccountData; a stale async write must
  // fail instead of landing in the next account's tables.
  private requireAccount(generation: number): void {
    if (generation !== this.generation) {
      throw new Error('任务所属账号已切换');
    }
  }

  private async writeTaskChanges(transaction: relationalStore.Transaction, changes: TaskEditChange[]): Promise<void> {
    for (const change of changes) {
      const predicates = new relationalStore.RdbPredicates('tasks').equalTo('id', change.after.id);
      if (await transaction.update(this.toValues(change.after), predicates) !== 1) {
        throw new Error('任务已更新，请重试');
      }
    }
  }

  private async targetProjectTags(transaction: relationalStore.Transaction, projectId: string): Promise<Set<string>> {
    const project = await transaction.querySql(
      'SELECT id FROM projects WHERE id = ? AND archived = 0', [projectId]
    );
    try {
      if (!project.goToNextRow()) {
        throw new Error('目标清单已移除或归档');
      }
    } finally {
      project.close();
    }
    const tags = new Set<string>();
    const result = await transaction.querySql('SELECT id FROM tags WHERE project_id = ?', [projectId]);
    try {
      while (result.goToNextRow()) {
        tags.add(result.getString(0));
      }
    } finally {
      result.close();
    }
    return tags;
  }

  async applyTaskBatch(
    targets: TaskBatchTarget[],
    action: TaskBatchAction,
    value: string,
    generation: number,
    confirmedSeriesIds: Set<string>
  ): Promise<TaskBatchResult> {
    const plan = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<TaskBatchResult> => {
      this.requireAccount(generation);
      const tasks = await this.transactionTasksById(transaction, targets.map((target: TaskBatchTarget) =>
        target.entityId));
      const tags = action === TaskBatchAction.move
        ? await this.targetProjectTags(transaction, value)
        : new Set<string>();
      const result = planTaskBatch(targets, tasks, action, value, tags, Date.now(), generation, confirmedSeriesIds);
      this.requireAccount(generation);
      await this.writeTaskChanges(transaction, result.changed);
      return result;
    });
    if (plan.changed.length > 0 && generation === this.generation) {
      publishTaskChanged('', 'batch-edit', plan.requestPermission);
    }
    return plan;
  }

  async reorderTasks(
    projectId: string,
    sourceId: string,
    targetId: string,
    before: boolean,
    generation: number
  ): Promise<TaskBatchResult> {
    const plan = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<TaskBatchResult> => {
      this.requireAccount(generation);
      const tasks = await this.transactionTasksById(transaction, [sourceId, targetId]);
      const source = tasks.find((task: Task) => task.id === sourceId);
      const target = tasks.find((task: Task) => task.id === targetId);
      if (source === undefined || target === undefined || source.projectId !== projectId ||
        !sameTaskOrderGroup(source, target)) {
        throw new Error('任务分组已更新，请重新拖动');
      }
      const group = this.readTasks(await transaction.querySql(
        `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks WHERE deleted = 0
         AND project_id = ? AND parent_id = ? AND pinned = ? AND completed = ?`,
        [source.projectId, source.parentId, source.pinned ? 1 : 0, source.completed ? 1 : 0]
      ));
      const result = new TaskBatchResult(generation, true);
      result.changed = planTaskReorder(group, sourceId, targetId, before, Date.now());
      result.changedCount = result.changed.length;
      this.requireAccount(generation);
      await this.writeTaskChanges(transaction, result.changed);
      return result;
    });
    if (plan.changed.length > 0 && generation === this.generation) {
      publishTaskChanged('', 'task-order', false);
    }
    return plan;
  }

  async undoTaskBatch(batch: TaskBatchResult): Promise<TaskBatchResult> {
    const plan = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<TaskBatchResult> => {
      this.requireAccount(batch.generation);
      const result = new TaskBatchResult(batch.generation, batch.orderOnly);
      const currentTasks = await this.transactionTasksById(
        transaction, batch.changed.map((change: TaskEditChange) => change.after.id)
      );
      const byId = new Map<string, Task>();
      currentTasks.forEach((task: Task) => {
        byId.set(task.id, task);
      });
      const now = Date.now();
      batch.changed.forEach((change: TaskEditChange) => {
        const current = byId.get(change.after.id);
        const restored = current === undefined ? undefined : undoTaskEdit(change, current, now);
        if (current === undefined || restored === undefined) {
          result.skippedCount += change.count;
        } else {
          result.changed.push(new TaskEditChange(current, restored, change.count));
          result.changedCount += change.count;
        }
      });
      if (batch.orderOnly && result.skippedCount > 0) {
        result.skippedCount += result.changedCount;
        result.changedCount = 0;
        result.changed = [];
      }
      this.requireAccount(batch.generation);
      await this.writeTaskChanges(transaction, result.changed);
      return result;
    });
    if (plan.changed.length > 0 && batch.generation === this.generation) {
      publishTaskChanged('', batch.orderOnly ? 'task-order' : 'undo-batch-edit', false);
    }
    return plan;
  }

  async scheduleTask(displayed: Task, slot: ScheduleSlot, generation: number): Promise<ScheduleEdit | undefined> {
    const entityId = displayed.repeatSeriesId || displayed.id;
    const originalDate = displayed.repeatInstanceDate;
    const edit = await this.taskTransaction(async (transaction: relationalStore.Transaction):
      Promise<ScheduleEdit | undefined> => {
      this.requireAccount(generation);
      const before = (await this.transactionTasksById(transaction, [entityId]))[0];
      const current = originalDate.length > 0 && before !== undefined
        ? repeatOccurrence(before, originalDate) : before;
      if (before === undefined || current === undefined || !sameSchedule(displayed, current)) {
        throw new Error('安排时段已变化，请重新选择');
      }
      const moved = withCalendarSchedule(current, slot);
      if (sameSchedule(current, moved)) {
        return undefined;
      }
      const now = Date.now();
      const next = originalDate.length > 0
        ? withRepeatInstanceEdits(before, originalDate, moved, now, RepeatInstanceEditScope.timeSlot) : moved;
      const saved = withLocalTaskEdit(next, before, now);
      await this.writeTaskChanges(transaction, [new TaskEditChange(before, saved)]);
      return new ScheduleEdit(before, saved, originalDate, generation);
    });
    if (edit !== undefined) {
      this.notifyChanged(edit.after, 'calendar-schedule');
    }
    return edit;
  }

  async undoSchedule(edit: ScheduleEdit): Promise<boolean> {
    const restored = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<Task | undefined> => {
      this.requireAccount(edit.generation);
      const stored = (await this.transactionTasksById(transaction, [edit.after.id]))[0];
      if (stored === undefined) {
        return undefined;
      }
      const repeating = edit.originalDate.length > 0;
      const current = repeating ? repeatOccurrence(stored, edit.originalDate) : stored;
      const after = repeating ? repeatOccurrence(edit.after, edit.originalDate) : edit.after;
      if (current === undefined || after === undefined || !sameSchedule(current, after)) {
        return undefined;
      }
      const now = Date.now();
      const next = repeating ? withRepeatScheduleRestored(stored, edit.before, edit.originalDate, now) : cloneTask(stored);
      if (!repeating) {
        next.scheduleDate = edit.before.scheduleDate;
        next.scheduleTime = edit.before.scheduleTime;
        next.endDate = edit.before.endDate;
        next.endTime = edit.before.endTime;
        next.allDay = edit.before.allDay;
      }
      const saved = withLocalTaskEdit(next, stored, now);
      await this.writeTaskChanges(transaction, [new TaskEditChange(stored, saved)]);
      return saved;
    });
    if (restored !== undefined) {
      this.notifyChanged(restored, 'calendar-schedule-undo');
      return true;
    }
    return false;
  }

  async moveBoardTask(displayed: Task, columnId: string, generation: number): Promise<BoardEdit | undefined> {
    const originalDate = displayed.repeatInstanceDate;
    const edit = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<BoardEdit | undefined> => {
      this.requireAccount(generation);
      const before = (await this.transactionTasksById(transaction, [displayed.repeatSeriesId || displayed.id]))[0];
      const current = originalDate.length > 0 && before !== undefined ? repeatOccurrence(before, originalDate) : before;
      if (current === undefined || before === undefined || current.projectId !== displayed.projectId ||
        current.kanbanStatus !== displayed.kanbanStatus || current.completed !== displayed.completed) {
        throw new Error('任务状态已变化，请重新选择');
      }
      const completed = columnId === BOARD_COMPLETED;
      if (current.kanbanStatus === columnId && current.completed === completed) {
        return undefined;
      }
      const now = Date.now();
      const updated = originalDate.length > 0
        ? withRepeatBoardChange(before, originalDate, columnId, completed, now) : withCompleted(current, completed, now);
      if (originalDate.length === 0) {
        updated.kanbanStatus = columnId;
      }
      const saved = withLocalTaskEdit(updated, before, now);
      await this.writeTaskChanges(transaction, [new TaskEditChange(before, saved)]);
      return new BoardEdit(before, saved, originalDate, generation);
    });
    if (edit !== undefined) {
      this.notifyChanged(edit.after, 'board-move');
    }
    return edit;
  }

  async undoBoardMove(edit: BoardEdit): Promise<boolean> {
    const saved = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<Task | undefined> => {
      this.requireAccount(edit.generation);
      const latest = (await this.transactionTasksById(transaction, [edit.after.id]))[0];
      if (latest === undefined) {
        return undefined;
      }
      const repeating = edit.originalDate.length > 0;
      const current = repeating ? repeatOccurrence(latest, edit.originalDate) : latest;
      const after = repeating ? repeatOccurrence(edit.after, edit.originalDate) : edit.after;
      if (current === undefined || after === undefined || current.projectId !== after.projectId ||
        current.kanbanStatus !== after.kanbanStatus || current.completed !== after.completed ||
        current.completedAt !== after.completedAt) {
        return undefined;
      }
      const now = Date.now();
      const next = repeating ? withRepeatBoardChange(latest, edit.originalDate, '', false, now, edit.before) : cloneTask(latest);
      if (!repeating) {
        next.kanbanStatus = edit.before.kanbanStatus;
        next.completed = edit.before.completed;
        next.completedAt = edit.before.completedAt;
      }
      const restored = withLocalTaskEdit(next, latest, now);
      await this.writeTaskChanges(transaction, [new TaskEditChange(latest, restored)]);
      return restored;
    });
    if (saved !== undefined) {
      this.notifyChanged(saved, 'board-undo');
    }
    return saved !== undefined;
  }

  async getAllTasks(includeDeleted: boolean = false): Promise<Task[]> {
    if (includeDeleted) {
      return this.queryTasks(
        `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks ORDER BY updated_at DESC`
      );
    }
    return this.queryTasks(
      `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks WHERE deleted = 0 ORDER BY updated_at DESC`
    );
  }

  async getTask(taskId: string): Promise<Task | undefined> {
    const tasks = await this.queryTasks(
      `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks WHERE id = ? AND deleted = 0 LIMIT 1`,
      [taskId]
    );
    return tasks.length > 0 ? tasks[0] : undefined;
  }

  async getTaskIncludingDeleted(taskId: string): Promise<Task | undefined> {
    const tasks = await this.queryTasks(
      `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks WHERE id = ? LIMIT 1`,
      [taskId]
    );
    return tasks.length > 0 ? tasks[0] : undefined;
  }

  async getDirtySyncTasks(): Promise<Task[]> {
    // Conflicted rows are excluded: they must be resolved explicitly, never pushed over the server.
    return this.queryTasks(
      `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks
       WHERE dirty = 1 AND conflict_json = ''
       ORDER BY updated_at ASC, id ASC`
    );
  }

  async getConflictedTasks(): Promise<Task[]> {
    return this.queryTasks(
      `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks
       WHERE conflict_json <> ''
       ORDER BY updated_at DESC, id ASC`
    );
  }

  async dirtyTaskCount(): Promise<number> {
    const result = await this.requireStore().querySql(
      'SELECT COUNT(*) AS count FROM tasks WHERE dirty = 1'
    );
    try {
      return result.goToNextRow() ? result.getLong(result.getColumnIndex('count')) : 0;
    } finally {
      result.close();
    }
  }

  async saveConflictSnapshot(taskId: string, snapshotJson: string): Promise<void> {
    await this.requireStore().executeSql(
      'UPDATE tasks SET conflict_json = ?, dirty = 1 WHERE id = ?',
      [snapshotJson, taskId]
    );
  }

  async markTaskSynced(
    taskId: string,
    expectedLocalVersion: number,
    serverVersion: number,
    serverRevision: number,
    updatedBy: string,
    serverDeleted: boolean,
    serverPurged: boolean,
    serverPurgeKnown: boolean,
    serverCreatedAt: string | undefined = undefined
  ): Promise<void> {
    const created = Date.parse(serverCreatedAt ?? '');
    const timestamp = Number.isFinite(created) && created > 0 ? created : 0;
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      // Compare-and-set on the local version: if the user edited the task while the push was in
      // flight the acknowledgement is ignored and the row stays dirty.
      await transaction.execute(MARK_TASK_SYNCED_SQL,
        markTaskSyncedBindings(taskId, expectedLocalVersion, serverVersion, serverRevision, updatedBy));
      await transaction.execute(
        `UPDATE tasks SET server_deleted = ?, created_at = CASE WHEN ? > 0 THEN ? ELSE created_at END, restore_json =
         CASE WHEN dirty = 0 AND ? = 0 THEN '' ELSE restore_json END WHERE id = ?`,
        [serverDeleted ? 1 : 0, timestamp, timestamp, serverDeleted ? 1 : 0, taskId]);
      if (serverPurgeKnown) {
        await transaction.execute(
          `UPDATE tasks SET dirty = CASE WHEN (purged_at > 0) != ? THEN 1 ELSE dirty END WHERE id = ?`,
          [serverPurged ? 1 : 0, taskId]);
      }
    });
  }

  async acknowledgeSelfChange(
    taskId: string,
    remoteVersion: number,
    serverRevision: number,
    updatedBy: string,
    serverDeleted: boolean,
    serverPurged: boolean,
    serverPurgeKnown: boolean,
    serverCreatedAt: string | undefined = undefined
  ): Promise<void> {
    const created = Date.parse(serverCreatedAt ?? '');
    const timestamp = Number.isFinite(created) && created > 0 ? created : 0;
    const deleted = serverDeleted ? 1 : 0;
    // Self-echo of a change this device just pushed; advance versions only when the server
    // version is at least our local version, otherwise keep the newer local edit dirty.
    await this.requireStore().executeSql(
      `UPDATE tasks SET
       server_version = MAX(server_version, ?),
       server_revision = MAX(server_revision, ?),
       server_deleted = ?,
       created_at = CASE WHEN ? > 0 THEN ? ELSE created_at END,
       updated_by = ?,
       restore_json = CASE WHEN ? >= version AND ? = 0 THEN '' ELSE restore_json END,
       dirty = CASE WHEN ? >= version AND deleted = ? THEN 0 ELSE dirty END,
       conflict_json = CASE WHEN ? >= version AND deleted = ? THEN '' ELSE conflict_json END,
       version = CASE WHEN ? >= version AND deleted = ? THEN ? ELSE version END
       WHERE id = ?`,
      [Math.max(0, remoteVersion), Math.max(0, serverRevision), deleted, timestamp, timestamp, updatedBy,
        remoteVersion, deleted, remoteVersion, deleted, remoteVersion, deleted,
        remoteVersion, deleted, Math.max(1, remoteVersion), taskId]);
    if (serverPurgeKnown) {
      await this.requireStore().executeSql(
        'UPDATE tasks SET dirty = CASE WHEN (purged_at > 0) != ? THEN 1 ELSE dirty END WHERE id = ?',
        [serverPurged ? 1 : 0, taskId]);
    }
  }

  async pendingRestores(frozenOnly: boolean = false): Promise<Task[]> {
    const tasks = await this.queryTasks(
      `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks WHERE restore_json <> '' ORDER BY updated_at ASC`);
    return frozenOnly ? tasks.filter((task: Task) => task.conflictJson.length === 0 &&
      (readRestoreIntent(task.restoreJson)?.baseVersion ?? 0) > 0) : tasks;
  }

  async observeDeletionForRestore(taskId: string, version: number, revision: number): Promise<boolean> {
    if (version <= 0) {
      return false;
    }
    return this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<boolean> => {
      const stored = (await this.transactionTasksById(transaction, [taskId]))[0];
      const pending = stored === undefined ? undefined : readRestoreIntent(stored.restoreJson);
      if (stored === undefined || pending === undefined || pending.baseVersion > 0 || stored.serverRevision >= revision) {
        return false;
      }
      await transaction.execute(
        'UPDATE tasks SET server_version = ?, server_revision = ?, server_deleted = 1, dirty = 1 WHERE id = ?',
        [version, revision, taskId]);
      return true;
    });
  }

  async prepareRestore(taskId: string): Promise<TaskRestoreIntent | undefined> {
    return this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<TaskRestoreIntent | undefined> => {
      const result = await transaction.querySql(
        'SELECT restore_json, server_version, server_deleted, conflict_json FROM tasks WHERE id = ?', [taskId]);
      let intent: TaskRestoreIntent | undefined = undefined;
      try {
        if (!result.goToNextRow() || result.getString(3).length > 0) {
          return undefined;
        }
        intent = readRestoreIntent(result.getString(0));
        if (intent === undefined || intent.baseVersion > 0) {
          return intent;
        }
        if (result.getLong(2) === 0 || result.getLong(1) <= 0) {
          return undefined;
        }
        intent.baseVersion = result.getLong(1);
      } finally {
        result.close();
      }
      await transaction.execute('UPDATE tasks SET restore_json = ? WHERE id = ?', [JSON.stringify(intent), taskId]);
      return intent;
    });
  }

  async settleRestore(taskId: string, intent: TaskRestoreIntent, entity: TaskApiJson,
    remoteRevision: number, tags: TaskTag[], deviceId: string): Promise<void> {
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      const rows = await transaction.querySql(
        `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks WHERE id = ? AND restore_json = ?`,
        [taskId, JSON.stringify(intent)]);
      const task = this.readTasks(rows)[0];
      if (task === undefined) {
        return;
      }
      const acknowledged = taskFromApiJson(entity, tags, remoteRevision, intent.localVersion === undefined
        ? undefined : task);
      if (acknowledged === undefined || acknowledged.deleted) {
        throw new Error('服务器还原回执中没有有效任务');
      }
      acknowledged.updatedBy = typeof entity.updatedBy === 'string' ? entity.updatedBy : deviceId;
      const settled = settleRestoredTask(task, intent, acknowledged);
      await this.writeTaskChanges(transaction, [new TaskEditChange(task, settled)]);
    });
  }

  async rejectRestoreDestination(taskId: string, intent: TaskRestoreIntent): Promise<void> {
    await this.requireStore().executeSql(
      `UPDATE tasks SET deleted = 1, deleted_at = ?, dirty = 0, restore_json = ''
       WHERE id = ? AND restore_json = ?`,
      [intent.deletedAt || Date.now(), taskId, JSON.stringify(intent)]);
    publishTaskChanged(taskId, 'restore-destination-unavailable', false);
  }

  async confirmRestorePurged(taskId: string, intent: TaskRestoreIntent): Promise<void> {
    const now = Date.now();
    await this.requireStore().executeSql(
      `UPDATE tasks SET deleted = 1, deleted_at = COALESCE(deleted_at, ?), purged_at = ?,
       dirty = 0, restore_json = '' WHERE id = ? AND restore_json = ?`,
      [intent.deletedAt || now, now, taskId, JSON.stringify(intent)]);
    publishTaskChanged(taskId, 'restore-purged', false);
  }

  async applyRemoteTask(task: Task): Promise<void> {
    const values = this.toValues(task);
    const predicates = new relationalStore.RdbPredicates('tasks');
    predicates.equalTo('id', task.id);
    const updated = await this.requireStore().update(values, predicates);
    if (updated === 0) {
      await this.requireStore().insert('tasks', values);
    }
  }

  async applyPulledTask(task: Task, expected: Task | undefined): Promise<boolean> {
    const store = this.requireStore();
    const values = this.toValues(task);
    if (expected === undefined) {
      const row = await store.insert('tasks', values, relationalStore.ConflictResolution.ON_CONFLICT_IGNORE);
      return row > 0;
    }
    // Re-read the pull decision: update only if none of the sync-relevant fields changed since the
    // snapshot, otherwise the caller retries with a fresh snapshot.
    const predicates = new relationalStore.RdbPredicates('tasks')
      .equalTo('id', task.id)
      .equalTo('version', expected.version)
      .equalTo('updated_at', expected.updatedAt)
      .equalTo('dirty', expected.dirty ? 1 : 0)
      .equalTo('server_revision', expected.serverRevision)
      .equalTo('server_version', expected.serverVersion)
      .equalTo('conflict_json', expected.conflictJson);
    return await store.update(values, predicates) === 1;
  }

  async resolveConflictKeepLocal(
    task: Task,
    remoteVersion: number,
    remoteRevision: number,
    remoteDeleted: boolean
  ): Promise<void> {
    const pending = readRestoreIntent(task.restoreJson);
    const intent: TaskRestoreIntent | undefined = remoteDeleted && !task.deleted ? {
      mutationId: util.generateRandomUUID(), projectId: pending?.projectId ?? task.projectId,
      deletedAt: pending?.deletedAt ?? Date.now(), baseVersion: 0
    } : undefined;
    const dirty = remoteDeleted && task.deleted ? 0 : 1;
    await this.requireStore().executeSql(
      `UPDATE tasks SET server_version = MAX(server_version, ?), server_revision = MAX(server_revision, ?),
       server_deleted = ?, restore_json = ?, conflict_json = '', dirty = ?, updated_at = ?,
       version = version + 1 WHERE id = ? AND conflict_json = ?`,
      [remoteVersion, remoteRevision, remoteDeleted ? 1 : 0, intent === undefined ? '' : JSON.stringify(intent), dirty,
        Math.max(Date.now(), task.updatedAt + 1), task.id, task.conflictJson]);
  }

  async resolveConflictUseRemote(task: Task): Promise<void> {
    task.dirty = false;
    task.conflictJson = '';
    await this.applyRemoteTask(task);
  }

  async upsertSyncProject(project: TaskProject, version: number, revision: number, remoteColor: string = ''): Promise<void> {
    const data: ProjectOrganizerData = {
      name: project.name,
      color: validProjectColor(project.color) ? project.color : undefined,
      archived: project.archived
    };
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      const pending = await OrganizerStore.hasPending(transaction, OrganizerKind.project, project.id);
      if (version > 0) {
        await OrganizerStore.applyRemote(transaction, {
          revision: revision,
          entity: { kind: OrganizerKind.project, id: project.id, version: version, modifiedAt: project.updatedAt, data: data }
        });
      } else {
        await transaction.execute(
          `INSERT INTO projects (id, name, archived, updated_at) VALUES (?, ?, ?, ?)
           ON CONFLICT(id) DO UPDATE SET name = excluded.name, updated_at = excluded.updated_at
           WHERE NOT EXISTS (SELECT 1 FROM organizer_entities WHERE kind = 'project' AND id = excluded.id)`,
          [project.id, project.id === DEFAULT_PROJECT_ID ? '收集箱' : project.name, project.archived ? 1 : 0,
            project.updatedAt]);
      }
      // A metadata refresh without an organizer version still preserves an unversioned local colour.
      if (!pending && validProjectColor(remoteColor)) {
        await transaction.execute('UPDATE projects SET color = ? WHERE id = ? AND color_custom = 0',
          [remoteColor, project.id]);
      }
      if (!pending) {
        await transaction.execute('UPDATE projects SET archived = ? WHERE id = ? AND ? <> ?',
          [project.archived ? 1 : 0, project.id, project.id, DEFAULT_PROJECT_ID]);
        await transaction.execute('UPDATE projects SET sort = ?, folder_id = ? WHERE id = ? AND ? <> ?',
          [project.sort, project.folderId, project.id, project.id, DEFAULT_PROJECT_ID]);
      }
    });
  }

  // A receipt may be timestamped later than an intervening local edit. Keep
  // that edit dirty and newer than its own echo, as in Android TaskCategoryStore.
  async acknowledgeCategory(category: TaskCategory, observedAt: number): Promise<void> {
    await this.requireStore().executeSql(
      `UPDATE categories SET
         dirty = CASE WHEN updated_at = ? THEN 0 ELSE dirty END,
         updated_at = CASE WHEN updated_at = ? THEN ? ELSE MAX(updated_at, ? + 1) END,
         deleted_at = CASE WHEN updated_at = ? THEN ?
           WHEN deleted_at > 0 THEN MAX(deleted_at, ? + 1) ELSE 0 END
       WHERE id = ? AND (updated_at = ? OR dirty = 1)`,
      [observedAt, observedAt, category.updatedAt, category.updatedAt, observedAt,
        category.deletedAt, category.updatedAt, category.id, observedAt]);
  }

  async upsertSyncCategory(category: TaskCategory, observedAt: number = -1): Promise<void> {
    // An edit can arrive while the HTTP operation is in flight. Only acknowledge the row we observed.
    await this.requireStore().executeSql(
      `INSERT INTO categories (id, name, color, icon, updated_at, deleted_at, dirty) VALUES (?, ?, ?, ?, ?, ?, 0)
       ON CONFLICT(id) DO UPDATE SET name=excluded.name, color=excluded.color, icon=excluded.icon,
       updated_at=excluded.updated_at, deleted_at=excluded.deleted_at, dirty=0
       WHERE (? >= 0 AND categories.updated_at=?) OR (? < 0 AND categories.dirty=0 AND categories.updated_at <= excluded.updated_at)`,
      [category.id, category.name, category.color, category.icon, category.updatedAt, category.deletedAt, observedAt, observedAt, observedAt]);
  }

  async upsertSyncTag(tag: TaskTag, version: number, revision: number, modifiedAt: number): Promise<void> {
    const data: TagOrganizerData = { projectId: tag.projectId, name: tag.name, color: tag.color || undefined };
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      if (version > 0) {
        await OrganizerStore.applyRemote(transaction, {
          revision: revision,
          entity: { kind: OrganizerKind.tag, id: tag.id, version: version, modifiedAt: modifiedAt, data: data }
        });
      } else {
        await transaction.execute(
          `INSERT INTO tags (id, project_id, name, color, updated_at) VALUES (?, ?, ?, ?, ?)
           ON CONFLICT(id) DO UPDATE SET name = excluded.name, color = excluded.color
           WHERE NOT EXISTS (SELECT 1 FROM organizer_entities WHERE kind = 'tag' AND id = excluded.id)`,
          [tag.id, tag.projectId, tag.name, tag.color, Date.now()]);
      }
    });
  }

  async organizerEntities(kind: string, from: string = '', to: string = ''): Promise<OrganizerEntity[]> {
    return OrganizerStore.read(this.requireStore(), kind, '', from, to);
  }

  async seedBoardMetadata(projectId: string, data: BoardColumnsData): Promise<void> {
    const generation = this.generation;
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      this.requireAccount(generation);
      await OrganizerStore.seedBoardMetadata(transaction, projectId, data);
    });
  }

  async dayPlan(date: string): Promise<DayPlanItem[]> {
    const entities = await OrganizerStore.read(this.requireStore(), OrganizerKind.dayPlan, date);
    return entities.length === 0 ? [] : (entities[0].data as DayPlanData).items;
  }

  async saveDayPlan(date: string, items: DayPlanItem[], initial: DayPlanItem[], generation: number): Promise<void> {
    const data: DayPlanData = { items: items };
    const expected: DayPlanData = { items: initial };
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      this.requireAccount(generation);
      await OrganizerStore.queue(transaction, OrganizerKind.dayPlan, date, data, JSON.stringify(expected));
    });
    publishTaskChanged('', 'day-plan', false);
  }

  async saveListTemplate(projectId: string, name: string, base: string, generation: number): Promise<void> {
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      this.requireAccount(generation);
      if (projectId === DEFAULT_PROJECT_ID) {
        throw new Error('请选择普通清单');
      }
      await this.targetProjectTags(transaction, projectId);
      const source = this.readTasks(await transaction.querySql(
        `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks WHERE project_id = ? AND deleted = 0
         ORDER BY sort_order = 0, sort_order, id LIMIT 501`, [projectId]));
      const template = buildListTemplate(name, base, source, projectId);
      await OrganizerStore.queue(transaction, OrganizerKind.listTemplate, `template-${util.generateRandomUUID()}`, template);
    });
    publishTaskChanged('', 'template-save', false);
  }

  async applyListTemplate(templateId: string, name: string, base: string, generation: number): Promise<TaskProject> {
    const project = new TaskProject(`project-${util.generateRandomUUID()}`, name.trim());
    let hasReminder = false;
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      this.requireAccount(generation);
      const stored = await OrganizerStore.readData(transaction, OrganizerKind.listTemplate, templateId);
      if (stored === undefined) {
        throw new Error('模板已不存在');
      }
      const tasks = instantiateListTemplate(stored as ListTemplateData, project.id, base,
        (): string => `task-${util.generateRandomUUID()}`, Date.now());
      const duplicate = await transaction.querySql('SELECT 1 FROM projects WHERE name = ? COLLATE NOCASE', [project.name]);
      try {
        if (duplicate.goToNextRow()) {
          throw new Error('已有同名清单，请换一个名称');
        }
      } finally {
        duplicate.close();
      }
      const data: ProjectOrganizerData = {
        name: project.name,
        color: validProjectColor(project.color) ? project.color : undefined,
        archived: project.archived
      };
      await OrganizerStore.queue(transaction, OrganizerKind.project, project.id, data);
      for (const task of tasks) {
        await transaction.insert('tasks', this.toValues(task));
        hasReminder ||= task.scheduleDate.length > 0 && (task.scheduleTime.length > 0 || task.remindersJson.length > 0);
      }
    });
    publishTaskChanged('', 'template-apply', hasReminder);
    return project;
  }

  async organizerBackup(kind: string): Promise<OrganizerBackupEntry[]> {
    const entities = await OrganizerStore.read(this.requireStore(), kind);
    return entities.map((entity: OrganizerEntity): OrganizerBackupEntry => ({
      id: entity.id, data: entity.data, updatedAt: entity.modifiedAt
    }));
  }

  async organizationCursor(): Promise<number> {
    return OrganizerStore.cursor(this.requireStore());
  }

  async applyOrganizationPage(changes: OrganizerChange[], cursor: number, generation: number): Promise<number> {
    const count = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<number> => {
      this.requireAccount(generation);
      let applied = 0;
      for (const change of changes) {
        if (await OrganizerStore.applyRemote(transaction, change)) {
          applied += 1;
        }
      }
      await OrganizerStore.advance(transaction, cursor);
      return applied;
    });
    if (count > 0) {
      publishTaskChanged('', 'organizer-pull', false);
    }
    return count;
  }

  async pendingOrganization(): Promise<OrganizerPending[]> {
    return OrganizerStore.pending(this.requireStore());
  }

  async prepareOrganization(kind: string, id: string, generation: number): Promise<OrganizerCommand | undefined> {
    return this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<OrganizerCommand | undefined> => {
      this.requireAccount(generation);
      return OrganizerStore.prepare(transaction, kind, id);
    });
  }

  async settleOrganization(
    command: OrganizerCommand,
    change: OrganizerChange | undefined,
    conflict: boolean,
    error: string,
    generation: number
  ): Promise<void> {
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      this.requireAccount(generation);
      await OrganizerStore.settle(transaction, command, change, conflict, error);
    });
    publishTaskChanged('', 'organizer-push', false);
  }

  async resolveOrganization(kind: string, id: string, keepLocal: boolean, generation: number): Promise<void> {
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      this.requireAccount(generation);
      await OrganizerStore.resolve(transaction, kind, id, keepLocal);
    });
    publishTaskChanged('', 'organizer-resolve', false);
  }

  async clearAllLocalAccountData(requireSynced: boolean = false): Promise<boolean> {
    const now = Date.now();
    const cleared = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<boolean> => {
      if (requireSynced) {
        const pending = await transaction.querySql(
          `SELECT 1 WHERE EXISTS (SELECT 1 FROM tasks WHERE dirty = 1 OR conflict_json <> '')
           OR EXISTS (SELECT 1 FROM organizer_entities WHERE mutation_id <> '')
           OR EXISTS (SELECT 1 FROM categories WHERE dirty = 1)
           OR EXISTS (SELECT 1 FROM task_filters WHERE dirty = 1)`
        );
        try {
          if (pending.goToNextRow()) { return false; }
        } finally {
          pending.close();
        }
      }
      // Bump the generation before deleting so transactions already in flight fail requireAccount.
      this.generation += 1;
      await transaction.execute('DELETE FROM organizer_entities');
      await transaction.execute('DELETE FROM organizer_cursor');
      await transaction.execute('DELETE FROM agent_operations');
      await transaction.execute('DELETE FROM task_filters');
      await transaction.execute('DELETE FROM tasks');
      await transaction.execute('DELETE FROM tags');
      await transaction.execute('DELETE FROM categories');
      await transaction.execute('DELETE FROM projects');
      await transaction.execute('DELETE FROM project_folders');
      if (QhControlPolicy.stateReseedDefaultsAfterClear) {
        const defaultProject = QhControlPolicy.defaultProjects[0];
        await transaction.execute(
          `INSERT INTO projects (id, name, archived, color, sort, updated_at)
           VALUES (?, ?, 0, ?, ?, ?)`,
          [DEFAULT_PROJECT_ID, defaultProject.name, defaultProject.color, defaultProject.sort, now]
        );
        for (const category of QhControlPolicy.defaultCategories) {
          await transaction.execute(
            `INSERT INTO categories (id, name, color, icon, updated_at)
             VALUES (?, ?, ?, ?, ?)`,
            [category.id, category.name, category.color, category.icon, 0]
          );
        }
      }
      return true;
    });
    if (cleared) {
      if (QhControlPolicy.stateClearTaskScopedPreferences) {
        await AppPreferences.shared().clearTaskScopedState();
      }
      publishTaskChanged('', 'account-data-cleared', false);
    }
    return cleared;
  }

  async backupSnapshot(): Promise<BackupSnapshot> {
    const generation = this.generation;
    const snapshot = new BackupSnapshot(await this.getAllTasks(true), await this.getCategories(), await this.getProjects(),
      await this.getTags(), await this.getTaskFilters(true), await this.organizerBackup(OrganizerKind.dayPlan),
      await this.organizerBackup(OrganizerKind.listTemplate), await this.organizerBackup(OrganizerKind.boardColumns),
      await this.getProjectFolders(),
      (await this.organizerBackup(OrganizerKind.tag)).filter((entry: OrganizerBackupEntry): boolean => {
        const data = entry.data as TagOrganizerData;
        return data.deleted === true;
      }));
    this.requireAccount(generation);
    return snapshot;
  }

  async mergeBackup(payload: BackupPayload, updates: Task[] = [], expected?: Task[], generation: number = this.generation): Promise<BackupMergePlan> {
    this.requireAccount(generation);
    const allTasks = await this.getAllTasks(true);
    const originals = new Map<string, Task>();
    for (const task of expected ?? []) { originals.set(task.id, task); }
    if (expected !== undefined) {
      const newlyCreated = new Set<string>(allTasks.filter((task: Task) => !originals.has(task.id)).map((task: Task) => task.id));
      if (payload.tasks.some((task: Task) => newlyCreated.has(task.id))) { throw new Error('同步期间本机新增了同标识任务，请重试'); }
    }
    const storedCategories = await this.getCategories();
    const storedProjects = await this.getProjects();
    const storedTags = await this.getTags();
    const storedFilters = await this.getTaskFilters(true);
    const storedFolders = await this.getProjectFolders();
    const plan = buildBackupMergePlan(
      payload,
      allTasks.map((task: Task) => task.id),
      storedCategories.map((category: TaskCategory) => category.id),
      storedProjects.map((project: TaskProject) => project.id),
      storedTags.map((tag: TaskTag) => tag.id),
      storedFilters.map((filter: SavedTaskFilter) => filter.id),
      storedFolders.map((folder: ProjectFolder) => folder.id)
    );
    const importProjects = plan.projects.map((project) =>
      new TaskProject(project.id, project.name, project.archived, project.updatedAt, project.color,
        project.sort, project.folderId));
    const availableProjects = storedProjects.concat(importProjects);
    const availableCategories = storedCategories.concat(plan.categories);
    const availableTags = storedTags.concat(plan.tags);
    const availableTaskIds = allTasks.map((task: Task) => task.id)
      .concat(plan.tasks.map((task: Task) => task.id));
    const now = Date.now();
    // Merge is all-or-nothing: imported rows are requeued for sync inside the same transaction,
    // and local edits made since the snapshot abort instead of being overwritten.
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      this.requireAccount(generation);
      for (let index = 0; index < plan.projectFolders.length; index += 1) {
        const folder = plan.projectFolders[index];
        await transaction.execute(
          `INSERT OR IGNORE INTO project_folders (id, name, icon, parent_id, sort, collapsed, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?)`,
          [folder.id, folder.name, folder.icon, folder.parentId, folder.sort, folder.collapsed ? 1 : 0, folder.updatedAt]
        );
      }
      for (const folder of payload.projectFolders) {
        const local = storedFolders.find((item: ProjectFolder) => item.id === folder.id);
        if (local !== undefined && folder.updatedAt > local.updatedAt) {
          await transaction.execute(
            `UPDATE project_folders SET name = ?, icon = ?, parent_id = ?, sort = ?, collapsed = ?, updated_at = ?
             WHERE id = ? AND updated_at < ?`,
            [folder.name, folder.icon, folder.parentId, folder.sort, folder.collapsed ? 1 : 0, folder.updatedAt,
              folder.id, folder.updatedAt]
          );
        }
      }
      for (let index = 0; index < plan.projects.length; index += 1) {
        const project = plan.projects[index];
        await transaction.execute(
          `INSERT OR IGNORE INTO projects (id, name, archived, updated_at, color, color_custom, sort, folder_id)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
          [
            project.id,
            project.name,
            project.archived ? 1 : 0,
            project.updatedAt > 0 ? project.updatedAt : now,
            validProjectColor(project.color) ? project.color : DEFAULT_PROJECT_COLOR,
            validProjectColor(project.color) ? 1 : 0,
            project.sort,
            project.folderId
          ]
        );
        const data: ProjectOrganizerData = {
          name: project.name,
          color: validProjectColor(project.color) ? project.color : undefined,
          archived: project.archived
        };
        if (project.id !== DEFAULT_PROJECT_ID && validOrganizerData(OrganizerKind.project, project.id, data)) {
          await OrganizerStore.queue(transaction, OrganizerKind.project, project.id, data, undefined, true);
        }
      }
      for (const project of payload.projects) {
        const local = storedProjects.find((item: TaskProject) => item.id === project.id);
        if (local === undefined || project.id === DEFAULT_PROJECT_ID || project.updatedAt <= local.updatedAt) {
          continue;
        }
        await transaction.execute(
          `UPDATE projects SET name = ?, archived = ?, updated_at = ?, color = ?, color_custom = ?, sort = ?, folder_id = ?
           WHERE id = ? AND updated_at < ?`,
          [
            project.name,
            project.archived ? 1 : 0,
            project.updatedAt,
            validProjectColor(project.color) ? project.color : DEFAULT_PROJECT_COLOR,
            validProjectColor(project.color) ? 1 : 0,
            project.sort,
            project.folderId,
            project.id,
            project.updatedAt
          ]
        );
      }
      for (let index = 0; index < plan.categories.length; index += 1) {
        const category = plan.categories[index];
        await transaction.execute(
          `INSERT OR IGNORE INTO categories (id, name, color, icon, updated_at)
           VALUES (?, ?, ?, ?, ?)`,
          [
            category.id,
            category.name,
            category.color,
            category.icon,
            category.updatedAt > 0 ? category.updatedAt : now
          ]
        );
      }
      for (let index = 0; index < plan.tags.length; index += 1) {
        const tag = plan.tags[index];
        await transaction.execute(
          `INSERT OR IGNORE INTO tags (id, project_id, name, color, updated_at)
           VALUES (?, ?, ?, ?, ?)`,
          [tag.id, tag.projectId, tag.name, tag.color, now]
        );
        const data: TagOrganizerData = { projectId: tag.projectId, name: tag.name, color: tag.color || undefined };
        if (availableProjects.some((project: TaskProject) => project.id === tag.projectId) &&
          validOrganizerData(OrganizerKind.tag, tag.id, data)) {
          await OrganizerStore.queue(transaction, OrganizerKind.tag, tag.id, data, undefined, true);
        }
      }
      for (const tombstone of payload.tagTombstones) {
        const data = tombstone.data as TagOrganizerData;
        if (data.deleted !== true) {
          continue;
        }
        await transaction.execute('DELETE FROM tags WHERE id = ?', [tombstone.id]);
        if (validOrganizerData(OrganizerKind.tag, tombstone.id, data)) {
          await OrganizerStore.queue(transaction, OrganizerKind.tag, tombstone.id, data, undefined, true);
        }
      }
      for (let index = 0; index < plan.taskFilters.length; index += 1) {
        const filter = sanitizeImportedFilter(
          plan.taskFilters[index],
          availableProjects,
          availableCategories,
          availableTags,
          now
        );
        await transaction.execute(
          `INSERT OR IGNORE INTO task_filters (
             id, name, criteria_json, version, updated_at, dirty, deleted
           )
           VALUES (?, ?, ?, ?, ?, 1, ?)`,
          [
            filter.id,
            filter.name,
            encodeFilterCriteria(filter.criteria),
            filter.version,
            filter.updatedAt,
            filter.deleted ? 1 : 0
          ]
        );
      }
      for (let index = 0; index < plan.tasks.length; index += 1) {
        const task = sanitizeImportedTask(
          plan.tasks[index],
          availableProjects.map((project: TaskProject) => project.id),
          availableCategories.map((category: TaskCategory) => category.id),
          availableTags.map((tag: TaskTag) => tag.id),
          availableTaskIds,
          now
        );
        await transaction.insert('tasks', this.toValues(task));
      }
      for (const updated of updates) {
        const original = originals.get(updated.id);
        const current = this.readTasks(await transaction.querySql(`SELECT ${TASK_COLUMNS.join(', ')} FROM tasks WHERE id = ?`, [updated.id]))[0];
        if (!original || !current || original.version !== current.version || original.updatedAt !== current.updatedAt || current.conflictJson) {
          throw new Error('本机任务已更新或存在冲突，请处理后重试');
        }
        const task = cloneTask(updated);
        task.version = current.version + 1;
        task.serverVersion = current.serverVersion;
        task.serverRevision = current.serverRevision;
        task.serverDeleted = current.serverDeleted;
        task.updatedBy = current.updatedBy;
        task.dirty = true;
        await transaction.update(this.toValues(task), new relationalStore.RdbPredicates('tasks').equalTo('id', task.id));
      }
      for (const entry of payload.dayPlans) {
        await OrganizerStore.queue(transaction, OrganizerKind.dayPlan, entry.id, entry.data, undefined, true);
      }
      for (const entry of payload.listTemplates) {
        await OrganizerStore.queue(transaction, OrganizerKind.listTemplate, entry.id, entry.data, undefined, true);
      }
      for (const entry of payload.boardColumns) {
        if (availableProjects.some((project: TaskProject) => project.id === entry.id)) {
          await OrganizerStore.queue(transaction, OrganizerKind.boardColumns, entry.id, entry.data, undefined, true);
        }
      }
    });
    const requestPermission = plan.tasks.some((task: Task) =>
      !task.deleted && !task.completed && task.scheduleDate.length > 0 &&
      (task.scheduleTime.length > 0 || task.remindersJson.trim().length > 2));
    publishTaskChanged('', 'backup-import', requestPermission);
    return plan;
  }

  private fromFilterResultSet(result: relationalStore.ResultSet): SavedTaskFilter {
    return new SavedTaskFilter(
      result.getString(result.getColumnIndex('id')),
      result.getString(result.getColumnIndex('name')),
      decodeFilterCriteria(result.getString(result.getColumnIndex('criteria_json'))),
      result.getLong(result.getColumnIndex('version')),
      result.getLong(result.getColumnIndex('updated_at')),
      result.getLong(result.getColumnIndex('deleted')) === 1
    );
  }

  async getTaskFilters(includeDeleted: boolean = false): Promise<SavedTaskFilter[]> {
    const where = includeDeleted ? '' : ' WHERE deleted = 0';
    const result = await this.requireStore().querySql(
      `SELECT id, name, criteria_json, version, updated_at, deleted
       FROM task_filters${where}
       ORDER BY name COLLATE NOCASE ASC, id ASC`
    );
    const filters: SavedTaskFilter[] = [];
    try {
      while (result.goToNextRow()) {
        filters.push(this.fromFilterResultSet(result));
      }
    } finally {
      result.close();
    }
    return filters;
  }

  async getDirtyTaskFilters(): Promise<SavedTaskFilter[]> {
    const result = await this.requireStore().querySql(
      `SELECT id, name, criteria_json, version, updated_at, deleted
       FROM task_filters WHERE dirty = 1
       ORDER BY name COLLATE NOCASE ASC, id ASC`
    );
    const filters: SavedTaskFilter[] = [];
    try {
      while (result.goToNextRow()) {
        filters.push(this.fromFilterResultSet(result));
      }
    } finally {
      result.close();
    }
    return filters;
  }

  async upsertTaskFilter(
    filter: SavedTaskFilter,
    markDirty: boolean = true
  ): Promise<SavedTaskFilter> {
    const name = normalizeFilterName(filter.name);
    if (!isValidFilterName(name)) {
      throw new Error('Invalid task filter name');
    }
    const stored = new SavedTaskFilter(
      filter.id,
      name,
      filter.criteria.clone(),
      Math.max(1, filter.version),
      filter.updatedAt > 0 ? filter.updatedAt : Date.now(),
      filter.deleted
    );
    // A local edit can land after mergeTaskFilters reads the row. Recheck the
    // winner inside SQLite before replacing content or clearing its dirty bit.
    await this.requireStore().executeSql(
      `INSERT INTO task_filters (
         id, name, criteria_json, version, updated_at, dirty, deleted
       )
       VALUES (?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT(id) DO UPDATE SET
       name = excluded.name,
       criteria_json = excluded.criteria_json,
       version = excluded.version,
       updated_at = excluded.updated_at,
       dirty = excluded.dirty,
       deleted = excluded.deleted
       WHERE excluded.dirty = 1 OR excluded.updated_at > task_filters.updated_at
          OR (excluded.updated_at = task_filters.updated_at AND excluded.version >= task_filters.version)`,
      [
        stored.id,
        stored.name,
        encodeFilterCriteria(stored.criteria),
        stored.version,
        stored.updatedAt,
        markDirty ? 1 : 0,
        stored.deleted ? 1 : 0
      ]
    );
    return stored;
  }

  async deleteTaskFilter(filterId: string): Promise<boolean> {
    const filters = await this.getTaskFilters(true);
    const current = filters.find((filter: SavedTaskFilter) => filter.id === filterId);
    if (current === undefined) {
      return false;
    }
    const tombstone = current.clone();
    tombstone.deleted = true;
    tombstone.version = current.version + 1;
    tombstone.updatedAt = Date.now();
    await this.upsertTaskFilter(tombstone);
    return true;
  }

  async mergeTaskFilters(remote: SavedTaskFilter[]): Promise<SavedTaskFilter[]> {
    const local = await this.getTaskFilters(true);
    const merged = mergeSavedFilters(local, remote);
    for (let remoteIndex = 0; remoteIndex < remote.length; remoteIndex += 1) {
      const candidate = remote[remoteIndex];
      const current = local.find((filter: SavedTaskFilter) => filter.id === candidate.id);
      const candidateWins = current === undefined ||
        candidate.updatedAt > current.updatedAt ||
        (candidate.updatedAt === current.updatedAt && candidate.version >= current.version);
      if (candidateWins) {
        await this.upsertTaskFilter(candidate, false);
      }
    }
    return merged.filter((filter: SavedTaskFilter) => !filter.deleted);
  }

  async getTaskView(view: TaskView, today: string): Promise<TaskViewData> {
    return buildTaskPageViewData(await this.getAllTasks(), view, today);
  }

  async insertTask(task: Task): Promise<void> {
    await this.requireStore().insert('tasks', this.toValues(task));
    this.notifyChanged(task, 'insert');
  }

  async updateTask(task: Task): Promise<void> {
    const predicates = new relationalStore.RdbPredicates('tasks');
    predicates.equalTo('id', task.id);
    await this.requireStore().update(this.toValues(task), predicates);
    this.notifyChanged(task, 'update');
  }

  async getAgentOperation(operationId: string): Promise<AgentOperationRecord | undefined> {
    const result = await this.requireStore().querySql(
      `SELECT id, tool, status, task_id, expected_version, intent_json, result_json, error, created_at, updated_at
       FROM agent_operations WHERE id = ?`,
      [operationId]
    );
    try {
      if (!result.goToNextRow()) {
        return undefined;
      }
      const record = new AgentOperationRecord(
        result.getString(result.getColumnIndex('id')),
        result.getString(result.getColumnIndex('tool')),
        result.getString(result.getColumnIndex('status')),
        result.getLong(result.getColumnIndex('created_at')),
        result.getLong(result.getColumnIndex('updated_at'))
      );
      record.taskId = result.getString(result.getColumnIndex('task_id'));
      record.expectedVersion = result.getLong(result.getColumnIndex('expected_version'));
      record.intentJson = result.getString(result.getColumnIndex('intent_json'));
      record.resultJson = result.getString(result.getColumnIndex('result_json'));
      record.error = result.getString(result.getColumnIndex('error'));
      return record;
    } finally {
      result.close();
    }
  }

  async putAgentOperation(record: AgentOperationRecord): Promise<void> {
    await this.requireStore().insert(
      'agent_operations',
      agentOperationValues(record),
      relationalStore.ConflictResolution.ON_CONFLICT_REPLACE
    );
  }

  async insertAgentTask(task: Task): Promise<Task> {
    const saved = withLocalTaskEdit(task, task);
    saved.version = 1;
    if (saved.createdAt === 0) {
      saved.createdAt = Date.now();
    }
    await this.insertTask(saved);
    return saved;
  }

  async updateAgentTask(task: Task, expectedVersion: number): Promise<Task | undefined> {
    const generation = this.generation;
    const updated = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<Task | undefined> => {
      this.requireAccount(generation);
      const current = (await this.transactionTasksById(transaction, [task.id]))[0];
      if (current === undefined || current.deleted || current.version !== expectedVersion) {
        return undefined;
      }
      const next = withLocalTaskEdit(task, current);
      next.version = current.version + 1;
      await this.writeTaskChanges(transaction, [new TaskEditChange(current, next)]);
      return next;
    });
    if (updated !== undefined) {
      this.notifyChanged(updated, 'agent-update');
    }
    return updated;
  }

  async deleteAgentTask(taskId: string, expectedVersion: number): Promise<Task | undefined> {
    const generation = this.generation;
    const updated = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<Task | undefined> => {
      this.requireAccount(generation);
      const current = (await this.transactionTasksById(transaction, [taskId]))[0];
      if (current === undefined || current.deleted || current.version !== expectedVersion) {
        return undefined;
      }
      const tombstone = withDeleted(current);
      await this.writeTaskChanges(transaction, [new TaskEditChange(current, tombstone)]);
      return tombstone;
    });
    if (updated !== undefined) {
      this.notifyChanged(updated, 'agent-delete');
    }
    return updated;
  }

  getBoardColumnsSync(): Map<string, BoardColumn[]> {
    const result = this.requireStore().querySqlSync(
      'SELECT id, data_json FROM organizer_entities WHERE kind = ?', [OrganizerKind.boardColumns]);
    const columns = new Map<string, BoardColumn[]>();
    try {
      while (result.goToNextRow()) {
        const id = result.getString(0);
        const data = JSON.parse(result.getString(1)) as BoardColumnsData;
        columns.set(id, data.columns ?? []);
      }
    } finally {
      result.close();
    }
    return columns;
  }

  getAgentTasksSync(includeDeleted: boolean): Task[] {
    const sql = `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks` +
      (includeDeleted ? '' : ' WHERE deleted = 0') +
      ` ORDER BY completed ASC, pinned DESC,
        CASE WHEN schedule_date = '' AND end_date = '' THEN 1 ELSE 0 END,
        CASE WHEN schedule_date = '' THEN end_date ELSE schedule_date END ASC,
        CASE WHEN schedule_time = '' THEN end_time ELSE schedule_time END ASC,
        created_at DESC`;
    return this.readTasks(this.requireStore().querySqlSync(sql));
  }

  getAgentTaskSync(taskId: string): Task | undefined {
    const tasks = this.readTasks(this.requireStore().querySqlSync(
      `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks WHERE id = ?`, [taskId]
    ));
    return tasks.length > 0 ? tasks[0] : undefined;
  }

  getAgentProjectsSync(): TaskProject[] {
    const result = this.requireStore().querySqlSync(
      'SELECT id, name, archived, updated_at, color FROM projects ORDER BY archived ASC, name ASC'
    );
    const items: TaskProject[] = [];
    try {
      while (result.goToNextRow()) {
        items.push(new TaskProject(
          result.getString(result.getColumnIndex('id')),
          result.getString(result.getColumnIndex('name')),
          result.getLong(result.getColumnIndex('archived')) === 1,
          result.getLong(result.getColumnIndex('updated_at')),
          result.getString(result.getColumnIndex('color'))
        ));
      }
    } finally {
      result.close();
    }
    return items;
  }

  getAgentCategoriesSync(): TaskCategory[] {
    const result = this.requireStore().querySqlSync(
      'SELECT id, name, color, icon, updated_at, deleted_at, dirty FROM categories WHERE deleted_at = 0 ORDER BY name, id'
    );
    const items: TaskCategory[] = [];
    try {
      while (result.goToNextRow()) {
        const category = new TaskCategory(
          result.getString(result.getColumnIndex('id')),
          result.getString(result.getColumnIndex('name')),
          result.getString(result.getColumnIndex('color')),
          result.getString(result.getColumnIndex('icon')),
          result.getLong(result.getColumnIndex('updated_at'))
        );
        category.deletedAt = result.getLong(result.getColumnIndex('deleted_at'));
        category.dirty = result.getLong(result.getColumnIndex('dirty')) !== 0;
        items.push(category);
      }
    } finally {
      result.close();
    }
    return items;
  }

  getAgentTagsSync(): TaskTag[] {
    const result = this.requireStore().querySqlSync(
      'SELECT id, project_id, name, color, updated_at FROM tags ORDER BY name ASC'
    );
    const items: TaskTag[] = [];
    try {
      while (result.goToNextRow()) {
        items.push(new TaskTag(
          result.getString(result.getColumnIndex('id')),
          result.getString(result.getColumnIndex('project_id')),
          result.getString(result.getColumnIndex('name')),
          result.getString(result.getColumnIndex('color'))
        ));
      }
    } finally {
      result.close();
    }
    return items;
  }

  getAgentTagVersionsSync(): Map<string, number> {
    const versions = new Map<string, number>();
    const result = this.requireStore().querySqlSync('SELECT id, updated_at FROM tags');
    try {
      while (result.goToNextRow()) {
        versions.set(result.getString(0), Math.max(1, result.getLong(1)));
      }
    } finally {
      result.close();
    }
    return versions;
  }

  getAgentFiltersSync(): SavedTaskFilter[] {
    const result = this.requireStore().querySqlSync(
      `SELECT id, name, criteria_json, version, updated_at, deleted
       FROM task_filters WHERE deleted = 0
       ORDER BY name COLLATE NOCASE ASC, id ASC`
    );
    const filters: SavedTaskFilter[] = [];
    try {
      while (result.goToNextRow()) {
        filters.push(this.fromFilterResultSet(result));
      }
    } finally {
      result.close();
    }
    return filters;
  }

  /** Local metadata writes from the Agent tool bridge (synchronous, same tables as the UI). */
  upsertAgentProjectSync(project: TaskProject): void {
    const store = this.requireStore();
    store.beginTransaction();
    try {
      const existing = store.querySqlSync(
        'SELECT version FROM organizer_entities WHERE kind = ? AND id = ?',
        [OrganizerKind.project, project.id]
      );
      let version = 0;
      try {
        if (existing.goToNextRow()) {
          version = existing.getLong(0);
        }
      } finally {
        existing.close();
      }
      const now = Date.now();
      const data: ProjectOrganizerData = {
        name: project.name,
        color: validProjectColor(project.color) ? project.color : undefined,
        archived: project.archived
      };
      store.insertSync('organizer_entities', {
        kind: OrganizerKind.project,
        id: project.id,
        data_json: JSON.stringify(data),
        version: version,
        modified_at: now,
        mutation_id: util.generateRandomUUID(),
        flight_json: '',
        remote_json: '',
        error_text: ''
      }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      const row = store.querySqlSync(
        'SELECT color, color_custom, sort, folder_id, updated_at FROM projects WHERE id = ?', [project.id]);
      let exists = false;
      let currentColor = '';
      let custom = 0;
      let sort = 0;
      let folderId = '';
      let currentUpdatedAt = 0;
      try {
        if (row.goToNextRow()) {
          exists = true;
          currentColor = row.getString(0);
          custom = row.getLong(1);
          sort = row.getLong(2);
          folderId = row.getString(3);
          currentUpdatedAt = row.getLong(4);
        }
      } finally {
        row.close();
      }
      const projectNow = exists ? Math.max(now, currentUpdatedAt + 1) : now;
      if (!exists) {
        const maxSort = store.querySqlSync('SELECT MAX(sort) AS sort FROM projects');
        try {
          if (maxSort.goToNextRow()) {
            sort = maxSort.getLong(maxSort.getColumnIndex('sort')) + 10;
          }
        } finally {
          maxSort.close();
        }
      }
      const nextColor = validProjectColor(project.color) ? project.color : currentColor;
      const colorChanged = exists && nextColor.length > 0 && nextColor !== currentColor;
      if (exists) {
        const predicates = new relationalStore.RdbPredicates('projects');
        predicates.equalTo('id', project.id);
        store.updateSync({
          name: project.name,
          archived: project.archived ? 1 : 0,
          color: nextColor.length > 0 ? nextColor : DEFAULT_PROJECT_COLOR,
          color_custom: colorChanged ? 1 : custom,
          updated_at: projectNow
        }, predicates);
      } else {
        store.insertSync('projects', {
          id: project.id,
          name: project.name,
          archived: project.archived ? 1 : 0,
          color: nextColor.length > 0 ? nextColor : DEFAULT_PROJECT_COLOR,
          color_custom: 1,
          sort: sort,
          folder_id: folderId,
          updated_at: projectNow
        }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
      store.commit();
    } catch (error) {
      store.rollBack();
      throw error as Error;
    }
    publishTaskChanged('', 'project-edit', false);
  }

  upsertAgentCategorySync(category: TaskCategory): void {
    const store = this.requireStore();
    store.beginTransaction();
    try {
      const existing = store.querySqlSync('SELECT updated_at FROM categories WHERE id = ?', [category.id]);
      let currentUpdatedAt = 0;
      try {
        if (existing.goToNextRow()) {
          currentUpdatedAt = existing.getLong(0);
        }
      } finally {
        existing.close();
      }
      store.insertSync('categories', {
        id: category.id,
        name: category.name,
        color: category.color,
        icon: category.icon,
        updated_at: Math.max(category.updatedAt > 0 ? category.updatedAt : Date.now(), currentUpdatedAt + 1),
        deleted_at: 0,
        dirty: 1
      }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      store.commit();
    } catch (error) {
      store.rollBack();
      throw error as Error;
    }
    publishTaskChanged('', 'category-edit', false);
  }

  deleteAgentCategorySync(categoryId: string): number {
    const usage = categoryUsageCount(this.getAgentTasksSync(false), categoryId);
    if (usage > 0) {
      return usage;
    }
    const now = Date.now();
    const store = this.requireStore();
    const predicates = new relationalStore.RdbPredicates('categories');
    predicates.equalTo('id', categoryId);
    store.updateSync({ deleted_at: now, updated_at: now, dirty: 1 }, predicates);
    publishTaskChanged('', 'category-delete', false);
    return 0;
  }

  upsertAgentTagSync(tag: TaskTag): void {
    const store = this.requireStore();
    store.beginTransaction();
    try {
      const current = store.querySqlSync('SELECT project_id FROM tags WHERE id = ?', [tag.id]);
      let exists = false;
      let projectId = '';
      try {
        if (current.goToNextRow()) {
          exists = true;
          projectId = current.getString(0);
        }
      } finally {
        current.close();
      }
      if (exists && projectId !== tag.projectId) {
        throw new Error('无法更改标签所属清单');
      }
      const versionRow = store.querySqlSync(
        'SELECT version FROM organizer_entities WHERE kind = ? AND id = ?',
        [OrganizerKind.tag, tag.id]
      );
      let version = 0;
      try {
        if (versionRow.goToNextRow()) {
          version = versionRow.getLong(0);
        }
      } finally {
        versionRow.close();
      }
      const now = Date.now();
      const data: TagOrganizerData = {
        projectId: tag.projectId,
        name: tag.name,
        color: tag.color.length > 0 ? tag.color : undefined
      };
      store.insertSync('organizer_entities', {
        kind: OrganizerKind.tag,
        id: tag.id,
        data_json: JSON.stringify(data),
        version: version,
        modified_at: now,
        mutation_id: util.generateRandomUUID(),
        flight_json: '',
        remote_json: '',
        error_text: ''
      }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      const tagRow = store.querySqlSync('SELECT updated_at FROM tags WHERE id = ?', [tag.id]);
      let currentUpdatedAt = 0;
      try {
        if (tagRow.goToNextRow()) {
          currentUpdatedAt = tagRow.getLong(0);
        }
      } finally {
        tagRow.close();
      }
      const tagNow = Math.max(now, currentUpdatedAt + 1);
      if (exists) {
        const predicates = new relationalStore.RdbPredicates('tags');
        predicates.equalTo('id', tag.id);
        store.updateSync({ name: tag.name, color: tag.color, updated_at: tagNow }, predicates);
      } else {
        store.insertSync('tags', {
          id: tag.id,
          project_id: tag.projectId,
          name: tag.name,
          color: tag.color,
          updated_at: tagNow
        }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      }
      store.commit();
    } catch (error) {
      store.rollBack();
      throw error as Error;
    }
    publishTaskChanged('', 'tag-edit', false);
  }

  deleteAgentTagSync(tagId: string): number {
    const store = this.requireStore();
    const tasks = this.getAgentTasksSync(false);
    const changed: Task[] = [];
    const now = Date.now();
    tasks.forEach((task: Task) => {
      const result = removeTagFromTask(task, tagId, now);
      if (result.changed) {
        changed.push(result.task);
      }
    });
    store.beginTransaction();
    try {
      const tagResult = store.querySqlSync(
        'SELECT project_id, name, color FROM tags WHERE id = ?', [tagId]);
      let tagData: TagOrganizerData | undefined = undefined;
      try {
        if (tagResult.goToNextRow()) {
          tagData = {
            projectId: tagResult.getString(0),
            name: tagResult.getString(1),
            color: tagResult.getString(2) || undefined,
            deleted: true
          };
        }
      } finally {
        tagResult.close();
      }
      if (tagData === undefined) {
        throw new Error('标签已不存在');
      }
      const versionRow = store.querySqlSync(
        'SELECT version FROM organizer_entities WHERE kind = ? AND id = ?',
        [OrganizerKind.tag, tagId]
      );
      let version = 0;
      try {
        if (versionRow.goToNextRow()) {
          version = versionRow.getLong(0);
        }
      } finally {
        versionRow.close();
      }
      store.insertSync('organizer_entities', {
        kind: OrganizerKind.tag,
        id: tagId,
        data_json: JSON.stringify(tagData),
        version: version,
        modified_at: now,
        mutation_id: util.generateRandomUUID(),
        flight_json: '',
        remote_json: '',
        error_text: ''
      }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      const tagPredicates = new relationalStore.RdbPredicates('tags');
      tagPredicates.equalTo('id', tagId);
      store.deleteSync(tagPredicates);
      changed.forEach((task: Task) => {
        const predicates = new relationalStore.RdbPredicates('tasks');
        predicates.equalTo('id', task.id);
        store.updateSync(this.toValues(task), predicates);
      });
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('Failed to delete tag and clean task references');
    }
    changed.forEach((task: Task) => {
      this.notifyChanged(task, 'tag-delete');
    });
    publishTaskChanged('', 'tag-edit', false);
    return changed.length;
  }

  upsertAgentFilterSync(filter: SavedTaskFilter): void {
    const name = normalizeFilterName(filter.name);
    if (!isValidFilterName(name)) {
      throw new Error('Invalid task filter name');
    }
    this.requireStore().insertSync('task_filters', {
      id: filter.id,
      name: name,
      criteria_json: encodeFilterCriteria(filter.criteria),
      version: Math.max(1, filter.version),
      updated_at: filter.updatedAt > 0 ? filter.updatedAt : Date.now(),
      dirty: 1,
      deleted: filter.deleted ? 1 : 0
    }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
    publishTaskChanged('', 'filter-edit', false);
  }

  deleteAgentFilterSync(filterId: string): boolean {
    const filters = this.getAgentFiltersSync();
    const current = filters.find((filter: SavedTaskFilter) => filter.id === filterId);
    if (current === undefined) {
      return false;
    }
    const tombstone = current.clone();
    tombstone.deleted = true;
    tombstone.version = current.version + 1;
    tombstone.updatedAt = Date.now();
    this.upsertAgentFilterSync(tombstone);
    return true;
  }

  getAgentOperationSync(operationId: string): AgentOperationRecord | undefined {
    const result = this.requireStore().querySqlSync(
      `SELECT id, tool, status, task_id, expected_version, intent_json, result_json, error, created_at, updated_at
       FROM agent_operations WHERE id = ?`, [operationId]
    );
    try {
      if (!result.goToNextRow()) {
        return undefined;
      }
      const record = new AgentOperationRecord(
        result.getString(result.getColumnIndex('id')),
        result.getString(result.getColumnIndex('tool')),
        result.getString(result.getColumnIndex('status')),
        result.getLong(result.getColumnIndex('created_at')),
        result.getLong(result.getColumnIndex('updated_at'))
      );
      record.taskId = result.getString(result.getColumnIndex('task_id'));
      record.expectedVersion = result.getLong(result.getColumnIndex('expected_version'));
      record.intentJson = result.getString(result.getColumnIndex('intent_json'));
      record.resultJson = result.getString(result.getColumnIndex('result_json'));
      record.error = result.getString(result.getColumnIndex('error'));
      return record;
    } finally {
      result.close();
    }
  }

  putAgentOperationSync(record: AgentOperationRecord): void {
    this.requireStore().insertSync(
      'agent_operations', agentOperationValues(record), relationalStore.ConflictResolution.ON_CONFLICT_REPLACE
    );
  }

  insertAgentTaskSync(task: Task): Task {
    const saved = withLocalTaskEdit(task, task);
    saved.version = 1;
    if (saved.createdAt === 0) {
      saved.createdAt = Date.now();
    }
    this.requireStore().insertSync('tasks', this.toValues(saved));
    this.notifyChanged(saved, 'agent-insert');
    return saved;
  }

  updateAgentTaskSync(task: Task, expectedVersion: number): Task | undefined {
    const store = this.requireStore();
    store.beginTransaction();
    try {
      const current = this.getAgentTaskSync(task.id);
      if (current === undefined || current.deleted || current.version !== expectedVersion) {
        store.rollBack();
        return undefined;
      }
      const next = withLocalTaskEdit(task, current);
      next.version = current.version + 1;
      const predicates = new relationalStore.RdbPredicates('tasks');
      predicates.equalTo('id', task.id);
      if (store.updateSync(this.toValues(next), predicates) !== 1) {
        store.rollBack();
        return undefined;
      }
      store.commit();
      this.notifyChanged(next, 'agent-update');
      return next;
    } catch (error) {
      store.rollBack();
      throw error as Error;
    }
  }

  deleteAgentTaskSync(taskId: string, expectedVersion: number): Task | undefined {
    const store = this.requireStore();
    store.beginTransaction();
    try {
      const current = this.getAgentTaskSync(taskId);
      if (current === undefined || current.deleted || current.version !== expectedVersion) {
        store.rollBack();
        return undefined;
      }
      const tombstone = withDeleted(current);
      const predicates = new relationalStore.RdbPredicates('tasks');
      predicates.equalTo('id', taskId);
      if (store.updateSync(this.toValues(tombstone), predicates) !== 1) {
        store.rollBack();
        return undefined;
      }
      store.commit();
      this.notifyChanged(tombstone, 'agent-delete');
      return tombstone;
    } catch (error) {
      store.rollBack();
      throw error as Error;
    }
  }

  restoreAgentTaskSync(taskId: string, expectedVersion: number): Task | undefined {
    const store = this.requireStore();
    store.beginTransaction();
    try {
      const task = this.getAgentTaskSync(taskId);
      if (task === undefined || !task.deleted || task.purgedAt > 0 || task.title.trim().length === 0) {
        store.rollBack();
        return undefined;
      }
      if (task.version !== expectedVersion) {
        store.rollBack();
        return undefined;
      }
      const projects = this.getAgentProjectsSync();
      const projectId = projects.some((project: TaskProject) =>
        project.id === task.projectId && !project.archived) ? task.projectId : 'inbox';
      const allowedTags = new Set<string>();
      this.getAgentTagsSync().forEach((tag: TaskTag) => {
        if (tag.projectId === projectId) {
          allowedTags.add(tag.id);
        }
      });
      const active = withTaskProject(task, projectId, allowedTags);
      const next = withLocalTaskEdit(active, task);
      next.deleted = false;
      next.deletedAt = 0;
      next.purgedAt = 0;
      // Restoring a server-deleted row needs a restore intent so the next push uses op=restore
      // instead of resurrecting the row with a plain upsert.
      const snapshot = parseStoredConflict(task.conflictJson);
      if (snapshot !== undefined && typeof snapshot.serverEntity.deletedAt === 'string' &&
        snapshot.serverEntity.deletedAt.length > 0 && (snapshot.serverEntity.version ?? 0) > 0) {
        next.serverDeleted = true;
        next.serverVersion = snapshot.serverEntity.version ?? 0;
        next.serverRevision = Math.max(next.serverRevision, snapshot.revision);
        next.conflictJson = '';
      }
      if (next.serverVersion > 0 && readRestoreIntent(task.restoreJson) === undefined) {
        const intent: TaskRestoreIntent = {
          mutationId: util.generateRandomUUID(), projectId: projectId, baseVersion: 0, deletedAt: task.deletedAt,
          localVersion: task.serverDeleted && !task.dirty && task.conflictJson.length === 0 ? next.version : undefined
        };
        next.restoreJson = JSON.stringify(intent);
      }
      const predicates = new relationalStore.RdbPredicates('tasks');
      predicates.equalTo('id', taskId);
      if (store.updateSync(this.toValues(next), predicates) !== 1) {
        store.rollBack();
        return undefined;
      }
      store.commit();
      this.notifyChanged(next, 'agent-restore');
      return next;
    } catch (error) {
      store.rollBack();
      throw error as Error;
    }
  }

  purgeAgentTaskSync(taskId: string, expectedVersion: number): Task | undefined {
    const store = this.requireStore();
    store.beginTransaction();
    try {
      const current = this.getAgentTaskSync(taskId);
      if (current === undefined || !current.deleted || current.purgedAt > 0 ||
        current.version !== expectedVersion) {
        store.rollBack();
        return undefined;
      }
      const next = withTrashPurged(current, Date.now());
      const predicates = new relationalStore.RdbPredicates('tasks');
      predicates.equalTo('id', taskId);
      if (store.updateSync(this.toValues(next), predicates) !== 1) {
        store.rollBack();
        return undefined;
      }
      store.commit();
      this.notifyChanged(next, 'agent-purge');
      return next;
    } catch (error) {
      store.rollBack();
      throw error as Error;
    }
  }

  async saveTask(task: Task, isNew: boolean, draftTags: TaskTag[] = []): Promise<Task> {
    if (isNew) {
      const saved = withLocalTaskEdit(task, task);
      saved.version = Math.max(1, task.version);
      saved.sortOrder = 0;
      if (saved.createdAt === 0) { saved.createdAt = Date.now(); }
      const selected = draftTags.filter((tag: TaskTag) =>
        tag.projectId === saved.projectId && saved.tagIds.includes(tag.id));
      if (selected.length === 0) {
        await this.insertTask(saved);
      } else {
        // Resolve draft-only labels and insert the new task as one transaction.
        const generation = this.generation;
        await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
          this.requireAccount(generation);
          await this.targetProjectTags(transaction, saved.projectId);
          const realIds = new Map<string, string>();
          for (const tag of selected) {
            const name = normalizeMetadataName(tag.name.trim().slice(0, 40));
            if (!name) { throw new Error('请输入标签名称'); }
            const stored = (await this.tagByName(transaction, saved.projectId, name)) ??
              await this.insertNamedTag(transaction, saved.projectId, name);
            realIds.set(tag.id, stored.id);
          }
          saved.tagIds = Array.from(new Set<string>(saved.tagIds.map((id: string) => realIds.get(id) ?? id)));
          this.requireAccount(generation);
          await transaction.insert('tasks', this.toValues(saved));
        });
        this.notifyChanged(saved, 'insert');
      }
      return saved;
    }
    const generation = this.generation;
    const saved = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<Task> => {
      this.requireAccount(generation);
      const current = (await this.transactionTasksById(transaction, [task.id]))[0];
      if (current === undefined || current.deleted || current.version !== task.version ||
        current.conflictJson !== task.conflictJson) {
        throw new Error(TASK_EDITOR_CONFLICT);
      }
      const next = withLocalTaskEdit(task, current);
      // Sync bookkeeping columns are owned by the repository, not by the editor draft.
      next.serverVersion = current.serverVersion;
      next.serverRevision = current.serverRevision;
      next.serverDeleted = current.serverDeleted;
      next.restoreJson = current.restoreJson;
      next.updatedBy = current.updatedBy;
      await this.writeTaskChanges(transaction, [new TaskEditChange(current, next)]);
      return next;
    });
    this.notifyChanged(saved, 'update');
    return saved;
  }

  async setTaskCompleted(taskId: string, completed: boolean): Promise<Task | undefined> {
    return this.setCompletionForTarget(new CompletionTarget(taskId, ''), completed, this.generation);
  }

  async setCompletionForTarget(target: CompletionTarget, completed: boolean, generation: number,
    expectedVersion?: number): Promise<Task | undefined> {
    const updated = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<Task | undefined> => {
      this.requireAccount(generation);
      const root = (await this.transactionTasksById(transaction, [target.id]))[0];
      if (root === undefined || (expectedVersion !== undefined && !completionVersionMatches(expectedVersion, root.version))) {
        return undefined;
      }
      const repeating = target.occurrenceDate.length > 0;
      const selected = repeating ? repeatOccurrence(root, target.occurrenceDate) : root;
      if (selected === undefined || selected.completed === completed) { return undefined; }
      const next = repeating
        ? withLocalTaskEdit(withRepeatInstanceCompleted(root, target.occurrenceDate, completed), root)
        : withCompleted(root, completed);
      await this.writeTaskChanges(transaction, [new TaskEditChange(root, next)]);
      return next;
    });
    if (updated !== undefined) { this.notifyChanged(updated, 'update'); }
    return updated;
  }

  async postponeTask(displayed: Task, scheduleDate: string, generation: number): Promise<boolean> {
    const originalDate = displayed.repeatInstanceDate;
    const saved = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<Task | undefined> => {
      this.requireAccount(generation);
      const before = (await this.transactionTasksById(transaction, [displayed.repeatSeriesId || displayed.id]))[0];
      if (before === undefined || before.deleted) { return undefined; }
      const current = originalDate.length > 0 ? repeatOccurrence(before, originalDate) : before;
      if (current === undefined || current.completed || current.scheduleDate.length === 0 ||
        current.scheduleDate >= scheduleDate || !sameSchedule(displayed, current)) {
        return undefined;
      }
      const updated = cloneTask(current);
      const shift = daysBetweenIso(current.scheduleDate, scheduleDate);
      updated.scheduleDate = scheduleDate;
      if (updated.endDate.length > 0) {
        const end = addDaysIso(updated.endDate, shift);
        updated.endDate = end < scheduleDate ? scheduleDate : end;
      }
      const now = Date.now();
      // A projected occurrence has no row of its own: write only its exception on the series.
      const next = originalDate.length > 0
        ? withRepeatInstanceEdits(before, originalDate, updated, now, RepeatInstanceEditScope.timeSlot) : updated;
      const result = withLocalTaskEdit(next, before, now);
      await this.writeTaskChanges(transaction, [new TaskEditChange(before, result)]);
      return result;
    });
    if (saved === undefined) { return false; }
    this.notifyChanged(saved, 'postpone');
    return true;
  }

  async softDeleteTask(taskId: string): Promise<boolean> {
    const generation = this.generation;
    const updated = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<Task | undefined> => {
      this.requireAccount(generation);
      const task = (await this.transactionTasksById(transaction, [taskId]))[0];
      if (task === undefined) {
        return undefined;
      }
      const tombstone = withDeleted(task);
      if ((readRestoreIntent(tombstone.restoreJson)?.baseVersion ?? 0) === 0) {
        tombstone.restoreJson = '';
      }
      // A never-synced or already-deleted row needs no tombstone push; keep it out of the outbox.
      if (tombstone.restoreJson.length === 0 && (tombstone.serverVersion === 0 || tombstone.serverDeleted)) {
        tombstone.dirty = false;
      }
      await this.writeTaskChanges(transaction, [new TaskEditChange(task, tombstone)]);
      return tombstone;
    });
    if (updated !== undefined) {
      this.notifyChanged(updated, 'delete');
    }
    return updated !== undefined;
  }

  async recentDeleted(): Promise<Task[]> {
    return this.queryTasks(
      `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks
       WHERE deleted = 1 AND purged_at = 0 ORDER BY deleted_at DESC, id ASC`);
  }

  async purgeExpiredTrash(retentionDays: number, notify: boolean = true, now: number = Date.now()): Promise<number> {
    const cutoff = TrashLifecycle.retentionCutoff(now, retentionDays);
    if (cutoff === undefined) {
      return 0;
    }
    const generation = this.generation;
    const purged = await this.taskTransaction(async (transaction: relationalStore.Transaction):
      Promise<Task[]> => {
      this.requireAccount(generation);
      const result = await transaction.querySql(
        `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks
         WHERE deleted = 1 AND purged_at = 0
           AND (CASE WHEN deleted_at > 0 THEN deleted_at ELSE updated_at END) <= ?
         ORDER BY updated_at ASC, id ASC`,
        [cutoff]
      );
      const tasks = this.readTasks(result);
      const changes = tasks.map((task: Task): TaskEditChange =>
        new TaskEditChange(task, withTrashPurged(task, now)));
      if (changes.length > 0) {
        await this.writeTaskChanges(transaction, changes);
      }
      return changes.map((change: TaskEditChange) => change.after);
    });
    if (notify && purged.length > 0) {
      this.notifyChanged(purged[purged.length - 1], 'update');
    }
    return purged.length;
  }

  private async trashTasksById(transaction: relationalStore.Transaction, ids: string[],
    alreadyPurged: boolean): Promise<Task[]> {
    const tasks: Task[] = [];
    for (let start = 0; start < ids.length; start += 200) {
      const chunk = ids.slice(start, start + 200);
      const values = await transaction.querySql(
        `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks
         WHERE id IN (${chunk.map((_id: string) => '?').join(', ')})
           AND deleted = 1 AND purged_at ${alreadyPurged ? '> 0' : '= 0'}`,
        chunk
      );
      const rows = this.readTasks(values);
      for (const row of rows) {
        tasks.push(row);
      }
    }
    return tasks;
  }

  async purgeFromTrashMany(taskIds: string[], generation: number): Promise<TrashPurgeReceipt> {
    const ids = Array.from(new Set(taskIds.filter((id: string) => id.length > 0)));
    if (ids.length === 0) {
      return new TrashPurgeReceipt(generation, []);
    }
    const now = Date.now();
    const purged = await this.taskTransaction(async (transaction: relationalStore.Transaction):
      Promise<Task[]> => {
      this.requireAccount(generation);
      const tasks = await this.trashTasksById(transaction, ids, false);
      const changes = tasks.map((task: Task): TaskEditChange =>
        new TaskEditChange(task, withTrashPurged(task, now)));
      if (changes.length > 0) {
        await this.writeTaskChanges(transaction, changes);
      }
      return changes.map((change: TaskEditChange) => change.after);
    });
    if (purged.length > 0) {
      this.notifyChanged(purged[purged.length - 1], 'update');
    }
    return new TrashPurgeReceipt(generation, purged);
  }

  async clearTrashPurgeMany(receipt: TrashPurgeReceipt): Promise<Task[]> {
    const expected = new Map<string, Task>();
    receipt.rows.forEach((task: Task) => { expected.set(task.id, task); });
    if (expected.size === 0) {
      return [];
    }
    const now = Date.now();
    const restored = await this.taskTransaction(async (transaction: relationalStore.Transaction):
      Promise<Task[]> => {
      this.requireAccount(receipt.generation);
      const tasks = await this.trashTasksById(transaction, Array.from(expected.keys()), true);
      const changes: TaskEditChange[] = [];
      for (const task of tasks) {
        const purged = expected.get(task.id);
        if (purged !== undefined && TrashLifecycle.matchesPurgeReceipt(task, purged)) {
          changes.push(new TaskEditChange(task, withoutTrashPurge(task, now)));
        }
      }
      if (changes.length > 0) {
        await this.writeTaskChanges(transaction, changes);
      }
      return changes.map((change: TaskEditChange) => change.after);
    });
    if (restored.length > 0) {
      this.notifyChanged(restored[restored.length - 1], 'update');
    }
    return restored;
  }

  async restoreTask(taskId: string, projectId: string, generation: number): Promise<boolean> {
    const restored = await this.taskTransaction(async (transaction: relationalStore.Transaction):
      Promise<Task | undefined> => {
      this.requireAccount(generation);
      const values = await transaction.querySql(
        `SELECT ${TASK_COLUMNS.join(', ')} FROM tasks WHERE id = ? AND deleted = 1 AND purged_at = 0`, [taskId]);
      const task = this.readTasks(values)[0];
      if (task === undefined || task.title.trim().length === 0) {
        return undefined;
      }
      const tags = await this.targetProjectTags(transaction, projectId);
      const active = withTaskProject(task, projectId, tags);
      const next = withLocalTaskEdit(active, task);
      next.deleted = false;
      next.deletedAt = 0;
      next.purgedAt = 0;
      // Restoring a server-deleted row needs a restore intent so the next push uses op=restore
      // instead of resurrecting the row with a plain upsert.
      const snapshot = parseStoredConflict(task.conflictJson);
      if (snapshot !== undefined && typeof snapshot.serverEntity.deletedAt === 'string' &&
        snapshot.serverEntity.deletedAt.length > 0 && (snapshot.serverEntity.version ?? 0) > 0) {
        next.serverDeleted = true;
        next.serverVersion = snapshot.serverEntity.version ?? 0;
        next.serverRevision = Math.max(next.serverRevision, snapshot.revision);
        next.conflictJson = '';
      }
      if (next.serverVersion > 0 && readRestoreIntent(task.restoreJson) === undefined) {
        const intent: TaskRestoreIntent = {
          mutationId: util.generateRandomUUID(), projectId: projectId, baseVersion: 0, deletedAt: task.deletedAt,
          localVersion: task.serverDeleted && !task.dirty && task.conflictJson.length === 0 ? next.version : undefined
        };
        next.restoreJson = JSON.stringify(intent);
      }
      await this.writeTaskChanges(transaction, [new TaskEditChange(task, next)]);
      return next;
    });
    if (restored !== undefined) {
      this.notifyChanged(restored, 'restore');
    }
    return restored !== undefined;
  }

  async getProjects(): Promise<TaskProject[]> {
    const result = await this.requireStore().querySql(
      'SELECT id, name, archived, updated_at, color, sort, folder_id FROM projects ORDER BY archived ASC, sort ASC, name ASC'
    );
    const items: TaskProject[] = [];
    try {
      while (result.goToNextRow()) {
        items.push(new TaskProject(
          result.getString(result.getColumnIndex('id')),
          result.getString(result.getColumnIndex('name')),
          result.getLong(result.getColumnIndex('archived')) === 1,
          result.getLong(result.getColumnIndex('updated_at')),
          result.getString(result.getColumnIndex('color')),
          result.getLong(result.getColumnIndex('sort')),
          result.getString(result.getColumnIndex('folder_id'))
        ));
      }
    } finally {
      result.close();
    }
    return items;
  }

  async upsertSyncFolders(folders: ProjectFolder[]): Promise<void> {
    if (folders.length === 0) {
      return;
    }
    const generation = this.generation;
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      this.requireAccount(generation);
      for (let index = 0; index < folders.length; index += 1) {
        const folder = folders[index];
        await transaction.execute(
          `INSERT INTO project_folders (id, name, icon, parent_id, sort, collapsed, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?)
           ON CONFLICT(id) DO UPDATE SET name = excluded.name, icon = excluded.icon,
           parent_id = excluded.parent_id, sort = excluded.sort, collapsed = excluded.collapsed,
           updated_at = excluded.updated_at`,
          [folder.id, folder.name, folder.icon, folder.parentId, folder.sort, folder.collapsed ? 1 : 0,
            folder.updatedAt]);
      }
    });
  }

  async getProjectFolders(): Promise<ProjectFolder[]> {
    const result = await this.requireStore().querySql(
      'SELECT id, name, icon, parent_id, sort, collapsed, updated_at FROM project_folders ORDER BY sort ASC, name ASC'
    );
    const items: ProjectFolder[] = [];
    try {
      while (result.goToNextRow()) {
        items.push(new ProjectFolder(
          result.getString(result.getColumnIndex('id')),
          result.getString(result.getColumnIndex('name')),
          result.getString(result.getColumnIndex('icon')),
          result.getString(result.getColumnIndex('parent_id')),
          result.getLong(result.getColumnIndex('sort')),
          result.getLong(result.getColumnIndex('collapsed')) === 1,
          result.getLong(result.getColumnIndex('updated_at'))
        ));
      }
    } finally {
      result.close();
    }
    return items;
  }

  async dirtyCategoryCount(): Promise<number> {
    const result = await this.requireStore().querySql(
      'SELECT COUNT(*) AS count FROM categories WHERE dirty = 1'
    );
    try {
      return result.goToNextRow() ? result.getLong(result.getColumnIndex('count')) : 0;
    } finally {
      result.close();
    }
  }

  async dirtyTaskFilterCount(): Promise<number> {
    const result = await this.requireStore().querySql(
      'SELECT COUNT(*) AS count FROM task_filters WHERE dirty = 1'
    );
    try {
      return result.goToNextRow() ? result.getLong(result.getColumnIndex('count')) : 0;
    } finally {
      result.close();
    }
  }

  async upsertProject(project: TaskProject): Promise<void> {
    const data: ProjectOrganizerData = {
      name: project.name,
      color: validProjectColor(project.color) ? project.color : undefined,
      archived: project.archived
    };
    const generation = this.generation;
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      this.requireAccount(generation);
      await OrganizerStore.queue(transaction, OrganizerKind.project, project.id, data);
    });
    publishTaskChanged('', 'project-edit', false);
  }

  async renameProject(projectId: string, name: string, color?: string): Promise<boolean> {
    const normalized = normalizeMetadataName(name);
    if (projectId === DEFAULT_PROJECT_ID || (normalized.length === 0 || normalized.length > 120) ||
      (color !== undefined && !validProjectColor(color))) { return false; }
    const generation = this.generation;
    const saved = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<boolean> => {
      this.requireAccount(generation);
      const existing = await transaction.querySql('SELECT color, archived FROM projects WHERE id = ?', [projectId]);
      let currentColor: string = '';
      let currentArchived: boolean = false;
      try {
        if (!existing.goToNextRow()) { return false; }
        currentColor = existing.getString(0);
        currentArchived = existing.getLong(1) === 1;
      } finally { existing.close(); }
      const nextColor = color !== undefined ? color : currentColor;
      const data: ProjectOrganizerData = {
        name: normalized,
        color: validProjectColor(nextColor) ? nextColor : undefined,
        archived: currentArchived
      };
      await OrganizerStore.queue(transaction, OrganizerKind.project, projectId, data);
      if (color !== undefined && color !== currentColor) {
        await transaction.execute('UPDATE projects SET color = ?, color_custom = 1, updated_at = ? WHERE id = ?',
          [color, Date.now(), projectId]);
      }
      return true;
    });
    if (saved) { publishTaskChanged('', 'project-edit', false); }
    return saved;
  }

  async setProjectArchived(projectId: string, archived: boolean): Promise<boolean> {
    if (projectId === DEFAULT_PROJECT_ID) {
      return false;
    }
    const project = (await this.getProjects())
      .find((item: TaskProject) => item.id === projectId);
    if (project === undefined) {
      return false;
    }
    const generation = this.generation;
    const saved = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<boolean> => {
      this.requireAccount(generation);
      const updatedAt = Date.now();
      const data: ProjectOrganizerData = {
        name: project.name,
        color: validProjectColor(project.color) ? project.color : undefined,
        archived: archived
      };
      await OrganizerStore.queue(transaction, OrganizerKind.project, projectId, data);
      await transaction.execute(
        'UPDATE projects SET archived = ?, updated_at = ? WHERE id = ?',
        [archived ? 1 : 0, updatedAt, projectId]);
      return true;
    });
    if (!saved) { return false; }
    publishTaskChanged('', 'project-archive', false);
    return true;
  }

  async getCategories(includeDeleted: boolean = false): Promise<TaskCategory[]> {
    const result = await this.requireStore().querySql(
      'SELECT id, name, color, icon, updated_at, deleted_at, dirty FROM categories WHERE (? = 1 OR deleted_at = 0) ORDER BY name, id',
      [includeDeleted ? 1 : 0]
    );
    const items: TaskCategory[] = [];
    try {
      while (result.goToNextRow()) {
        const category = new TaskCategory(
          result.getString(result.getColumnIndex('id')),
          result.getString(result.getColumnIndex('name')),
          result.getString(result.getColumnIndex('color')),
          result.getString(result.getColumnIndex('icon')),
          result.getLong(result.getColumnIndex('updated_at'))
        );
        category.deletedAt = result.getLong(5);
        category.dirty = result.getLong(6) !== 0;
        items.push(category);
      }
    } finally {
      result.close();
    }
    return items;
  }

  async upsertCategory(category: TaskCategory): Promise<void> {
    const updatedAt = Date.now();
    category.updatedAt = updatedAt;
    await this.requireStore().executeSql(
      `INSERT INTO categories (id, name, color, icon, updated_at, deleted_at, dirty)
       VALUES (?, ?, ?, ?, ?, 0, 1)
       ON CONFLICT(id) DO UPDATE SET
       name = excluded.name,
       color = excluded.color,
       icon = excluded.icon,
       updated_at = excluded.updated_at, deleted_at=0, dirty=1`,
      [category.id, category.name, category.color, category.icon, updatedAt]
    );
  }

  async deleteCategory(categoryId: string): Promise<number> {
    const usage = categoryUsageCount(await this.getAllTasks(), categoryId);
    if (usage > 0) {
      return usage;
    }
    const now = Date.now();
    await this.requireStore().executeSql('UPDATE categories SET deleted_at=?, updated_at=?, dirty=1 WHERE id=? AND deleted_at=0', [now, now, categoryId]);
    return 0;
  }

  async getTags(): Promise<TaskTag[]> {
    const result = await this.requireStore().querySql(
      'SELECT id, project_id, name, color FROM tags ORDER BY name ASC'
    );
    const items: TaskTag[] = [];
    try {
      while (result.goToNextRow()) {
        items.push(new TaskTag(
          result.getString(result.getColumnIndex('id')),
          result.getString(result.getColumnIndex('project_id')),
          result.getString(result.getColumnIndex('name')),
          result.getString(result.getColumnIndex('color'))
        ));
      }
    } finally {
      result.close();
    }
    return items;
  }

  private async tagByName(transaction: relationalStore.Transaction, projectId: string, name: string): Promise<TaskTag | undefined> {
    const rows = await transaction.querySql(
      'SELECT id, name, color FROM tags WHERE project_id = ? AND name = ? COLLATE NOCASE LIMIT 1',
      [projectId, name]
    );
    try {
      return rows.goToNextRow() ? new TaskTag(rows.getString(0), projectId, rows.getString(1), rows.getString(2)) : undefined;
    } finally { rows.close(); }
  }

  private async insertNamedTag(transaction: relationalStore.Transaction, projectId: string, name: string): Promise<TaskTag> {
    const result = new TaskTag(nextMetadataId('tag'), projectId, name);
    const data: TagOrganizerData = { projectId: projectId, name: name };
    await OrganizerStore.queue(transaction, OrganizerKind.tag, result.id, data);
    return result;
  }

  async findOrCreateTag(projectId: string, rawName: string, generation: number = this.generation): Promise<TaskTag> {
    const name = normalizeMetadataName(rawName.trim().slice(0, 40));
    if (!name) { throw new Error('请输入标签名称'); }
    let created = false;
    const tag = await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<TaskTag> => {
      this.requireAccount(generation);
      await this.targetProjectTags(transaction, projectId);
      const existing = await this.tagByName(transaction, projectId, name);
      if (existing !== undefined) { return existing; }
      const result = await this.insertNamedTag(transaction, projectId, name);
      created = true;
      return result;
    });
    if (created) { publishTaskChanged('', 'tag-edit', false); }
    return tag;
  }

  async upsertTag(tag: TaskTag): Promise<void> {
    const data: TagOrganizerData = { projectId: tag.projectId, name: tag.name, color: tag.color || undefined };
    const generation = this.generation;
    await this.taskTransaction(async (transaction: relationalStore.Transaction): Promise<void> => {
      this.requireAccount(generation);
      await this.targetProjectTags(transaction, tag.projectId);
      const result = await transaction.querySql('SELECT project_id FROM tags WHERE id = ?', [tag.id]);
      try {
        if (result.goToNextRow() && result.getString(0) !== tag.projectId) {
          throw new Error('无法更改标签所属清单');
        }
      } finally {
        result.close();
      }
      await OrganizerStore.queue(transaction, OrganizerKind.tag, tag.id, data);
    });
    publishTaskChanged('', 'tag-edit', false);
  }

  async deleteTag(tagId: string): Promise<number> {
    const store = this.requireStore();
    const tasks = await this.getAllTasks();
    const changed: Task[] = [];
    const now = Date.now();
    tasks.forEach((task: Task) => {
      const result = removeTagFromTask(task, tagId, now);
      if (result.changed) {
        changed.push(result.task);
      }
    });

    store.beginTransaction();
    try {
      const tagResult = await store.querySql('SELECT project_id, name, color FROM tags WHERE id = ?', [tagId]);
      let tagData: TagOrganizerData | undefined = undefined;
      try {
        if (tagResult.goToNextRow()) {
          tagData = {
            projectId: tagResult.getString(0),
            name: tagResult.getString(1),
            color: tagResult.getString(2) || undefined,
            deleted: true
          };
        }
      } finally {
        tagResult.close();
      }
      const tagPredicates = new relationalStore.RdbPredicates('tags');
      tagPredicates.equalTo('id', tagId);
      await store.delete(tagPredicates);
      if (tagData === undefined) {
        throw new Error('标签已不存在');
      }
      const organizerPredicates = new relationalStore.RdbPredicates('organizer_entities');
      organizerPredicates.equalTo('kind', OrganizerKind.tag);
      organizerPredicates.equalTo('id', tagId);
      const organizerResult = await store.query(organizerPredicates);
      try {
        if (organizerResult.goToNextRow() && organizerResult.getString(
          organizerResult.getColumnIndex('flight_json')).length > 0) {
          throw new Error('标签正在同步，请稍后重试');
        }
      } finally {
        organizerResult.close();
      }
      const organizerRows = await store.querySql(
        'SELECT version, modified_at FROM organizer_entities WHERE kind = ? AND id = ?',
        [OrganizerKind.tag, tagId]
      );
      let version = 0;
      let modifiedAt = Date.now();
      try {
        if (organizerRows.goToNextRow()) {
          version = organizerRows.getLong(0);
          modifiedAt = Math.max(Date.now(), organizerRows.getLong(1) + 1);
        }
      } finally {
        organizerRows.close();
      }
      await store.executeSql(
        `INSERT INTO organizer_entities (kind, id, data_json, version, modified_at, mutation_id, flight_json, remote_json, error_text)
         VALUES (?, ?, ?, ?, ?, ?, '', '', '')
         ON CONFLICT(kind, id) DO UPDATE SET data_json = excluded.data_json, version = excluded.version,
         modified_at = excluded.modified_at, mutation_id = excluded.mutation_id,
         flight_json = '', remote_json = '', error_text = ''`,
        [OrganizerKind.tag, tagId, JSON.stringify(tagData), version, modifiedAt, util.generateRandomUUID()]
      );
      for (let index = 0; index < changed.length; index += 1) {
        const predicates = new relationalStore.RdbPredicates('tasks');
        predicates.equalTo('id', changed[index].id);
        await store.update(this.toValues(changed[index]), predicates);
      }
      store.commit();
    } catch (error) {
      store.rollBack();
      throw new Error('Failed to delete tag and clean task references');
    }

    changed.forEach((task: Task) => {
      this.notifyChanged(task, 'tag-delete');
    });
    return changed.length;
  }
}

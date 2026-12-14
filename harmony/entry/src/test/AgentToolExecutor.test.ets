// Locks the Agent tool contract for Harmony: result shapes, approval gating, operation
// idempotency, read-only external events, and batch partial success.
// Keep this suite aligned with Android's AgentToolExecutorTest.kt when tool semantics change.
import { describe, expect, it } from '@ohos/hypium';
import {
  AgentApproval,
  AgentBatchTarget,
  AgentChecklistItem,
  AgentExternalEvent,
  AgentOperation,
  AgentOperationStatus,
  AgentTask,
  AgentToolResult,
  CategoryCreateInput,
  CategoryDeleteInput,
  FilterCreateInput,
  FilterDeleteInput,
  MetadataListInput,
  ProjectCreateInput,
  ProjectUpdateInput,
  TagCreateInput,
  TagDeleteInput,
  TaskBatchMoveInput,
  TaskBatchRescheduleInput,
  TaskCompleteInput,
  TaskCreateInput,
  TaskDeleteInput,
  TaskGetInput,
  TaskListInput,
  TaskMoveInput,
  TaskPatch,
  TaskPurgeInput,
  TaskRestoreInput,
  TaskUpdateInput
} from '../main/ets/agent/AgentToolModels';
import { AgentToolExecutor } from '../main/ets/agent/AgentToolExecutor';
import { InMemoryAgentToolStore } from './InMemoryAgentToolStore';

class FilterCriteriaTest {
  projectId: string = '全部';
  categoryId: string = '全部';
  tagId: string = '全部';
  priority: string = '全部';
  dateScope: string = 'All';
  includeCompleted: boolean = false;
}

interface LunarRepeatJson {
  enabled: boolean;
  type: string;
  lunarMonth: number;
  lunarDay: number;
  lunarLeap: boolean;
}

function createInput(projectId: string = 'work', categoryId: string | null = 'work'): TaskCreateInput {
  const input = new TaskCreateInput();
  input.title = '交周报';
  input.projectId = projectId;
  input.categoryId = categoryId;
  input.priority = 'high';
  input.dueDate = '2026-12-08';
  input.dueTime = '15:00';
  return input;
}

function create(
  executor: AgentToolExecutor,
  operationId: string = 'create-1',
  input: TaskCreateInput = createInput()
): AgentToolResult {
  return executor.execute('task_create', input, operationId, AgentApproval.previewConfirmed);
}

function taskFrom(result: AgentToolResult): AgentTask {
  expect(result.ok).assertTrue();
  if (result.task === null) {
    throw new Error('missing task');
  }
  return result.task;
}

function externalEvent(
  id: string,
  title: string,
  startDate: string,
  startTime: string = '',
  sourceName: string = '飞书'
): AgentExternalEvent {
  const event = new AgentExternalEvent(`external::${id}`, title, startDate, startDate);
  event.startTime = startTime;
  event.endTime = startTime;
  event.sourceName = sourceName;
  event.calendarName = '项目日历';
  return event;
}

function externalStore(events: AgentExternalEvent[]): InMemoryAgentToolStore {
  return new InMemoryAgentToolStore(
    [],
    [],
    [],
    [],
    new Map<string, AgentTask>(),
    new Map<string, AgentOperation>(),
    1,
    () => Date.now(),
    events
  );
}

export default function agentToolExecutorTest() {
  describe('AgentToolExecutor', () => {
    it('metadataListReturnsProjects', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const result = executor.execute('metadata_list', new MetadataListInput());
      expect(result.ok).assertTrue();
      if (result.metadata === null) {
        throw new Error('missing metadata');
      }
      expect(result.metadata.projects.length).assertEqual(2);
      expect(result.metadata.categories.length).assertEqual(2);
    });

    it('createUsesStartTimeAsDefaultReminder', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const task = taskFrom(create(executor));
      expect(task.projectId).assertEqual('work');
      expect(task.categoryId).assertEqual('work');
      expect(task.reminderTimes[0]).assertEqual('15:00');
      expect(store.tasks.size).assertEqual(1);
      expect(store.operations.get('create-1')?.status).assertEqual(AgentOperationStatus.done);
    });

    it('createWithSameOperationIdDoesNotDuplicate', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const first = taskFrom(create(executor));
      const second = taskFrom(create(executor));
      expect(first.id).assertEqual(second.id);
      expect(create(executor).replayed).assertTrue();
      expect(store.tasks.size).assertEqual(1);
    });

    it('createRejectsUnknownProjectWithCandidates', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const result = create(executor, 'create-2', createInput('missing'));
      expect(result.ok).assertFalse();
      expect(result.code).assertEqual('PROJECT_NOT_FOUND');
      if (result.details === null) {
        throw new Error('missing details');
      }
      expect(result.details.projects.length).assertEqual(2);
    });

    it('createRejectsUnknownCategory', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const result = create(executor, 'create-3', createInput('work', 'missing'));
      expect(result.ok).assertFalse();
      expect(result.code).assertEqual('CATEGORY_NOT_FOUND');
    });

    it('createRequiresPreviewConfirmation', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const result = executor.execute('task_create', createInput(), 'create-4', AgentApproval.none);
      expect(result.ok).assertFalse();
      expect(result.code).assertEqual('APPROVAL_REQUIRED');
    });

    it('requiresExplicitConfirmationBeforeMetadataValidation', 0, () => {
      const executor = new AgentToolExecutor(new InMemoryAgentToolStore());
      const preview = AgentApproval.previewConfirmed;
      expect(executor.execute('project_update', new ProjectUpdateInput(), 'p', preview).code).assertEqual('APPROVAL_REQUIRED');
      expect(executor.execute('tag_delete', new TagDeleteInput(), 't', preview).code).assertEqual('APPROVAL_REQUIRED');
      expect(executor.execute('category_delete', new CategoryDeleteInput(), 'c', preview).code).assertEqual('APPROVAL_REQUIRED');
      expect(executor.execute('filter_delete', new FilterDeleteInput(), 'f', preview).code).assertEqual('APPROVAL_REQUIRED');
    });

    it('updateRequiresCurrentVersion', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const created = taskFrom(create(executor));
      const input = new TaskUpdateInput();
      input.taskId = created.id;
      input.expectedVersion = 99;
      input.patch.setTitle('新标题');
      const result = executor.execute('task_update', input, 'update-1', AgentApproval.previewConfirmed);
      expect(result.ok).assertFalse();
      expect(result.code).assertEqual('VERSION_CONFLICT');
    });

    it('updateAppliesPatchAndIncrementsVersion', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const created = taskFrom(create(executor));
      const patch = new TaskPatch();
      patch.setTitle('新标题');
      patch.setNote('备注');
      const input = new TaskUpdateInput();
      input.taskId = created.id;
      input.expectedVersion = 1;
      input.patch = patch;
      const result = executor.execute('task_update', input, 'update-2', AgentApproval.previewConfirmed);
      expect(result.ok).assertTrue();
      if (result.task === null) {
        throw new Error('missing task');
      }
      expect(result.task.title).assertEqual('新标题');
      expect(result.task.note).assertEqual('备注');
      expect(result.task.version).assertEqual(2);
    });

    it('completeReconcilesWhenAlreadyCompleted', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const created = taskFrom(create(executor));
      const stored = store.tasks.get(created.id);
      if (stored === undefined) {
        throw new Error('task missing');
      }
      stored.completed = true;
      stored.status = 'completed';
      stored.version += 1;
      store.tasks.set(created.id, stored);
      const input = new TaskCompleteInput();
      input.taskId = created.id;
      input.completed = true;
      input.expectedVersion = 2;
      const result = executor.execute('task_complete', input, 'complete-1', AgentApproval.explicitConfirmed);
      expect(result.ok).assertTrue();
      expect(result.reconciled).assertTrue();
    });

    it('deleteReplayReportsAlreadyDeleted', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const created = taskFrom(create(executor));
      const input = new TaskDeleteInput();
      input.taskId = created.id;
      input.expectedVersion = 1;
      const first = executor.execute('task_delete', input, 'delete-1', AgentApproval.explicitConfirmed);
      expect(first.ok).assertTrue();
      expect(first.alreadyDeleted).assertFalse();
      const second = executor.execute('task_delete', input, 'delete-1', AgentApproval.explicitConfirmed);
      expect(second.ok).assertTrue();
      expect(second.alreadyDeleted).assertTrue();
    });

    it('taskListReportsTruncation', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      create(executor, 'create-a', createInput());
      create(executor, 'create-b', createInput());
      create(executor, 'create-c', createInput());
      const input = new TaskListInput();
      input.limit = 2;
      const result = executor.execute('task_list', input);
      expect(result.ok).assertTrue();
      if (result.tasks === null) {
        throw new Error('missing tasks');
      }
      expect(result.tasks.length).assertEqual(2);
      expect(result.truncated).assertTrue();
    });

    it('createPersistsChecklistParentKanbanAndSortOrder', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const parent = taskFrom(create(executor, 'create-parent', createInput()));
      const input = createInput();
      input.parentId = parent.id;
      input.checklistItems = [
        new AgentChecklistItem('', '准备材料'),
        new AgentChecklistItem('custom-1', '发送邮件', true)
      ];
      input.kanbanStatus = '  doing  ';
      input.sortOrder = 42;
      const task = taskFrom(create(executor, 'create-child', input));
      expect(task.parentId === parent.id).assertTrue();
      expect(task.kanbanStatus).assertEqual('doing');
      expect(task.sortOrder).assertEqual(42);
      expect(task.checklistItems.length).assertEqual(2);
      expect(task.checklistItems[0].id.length > 0).assertTrue();
      expect(task.checklistItems[0].title).assertEqual('准备材料');
      expect(task.checklistItems[0].completed).assertFalse();
      expect(task.checklistItems[1].id).assertEqual('custom-1');
      expect(task.checklistItems[1].completed).assertTrue();
    });

    it('updateReplacesAndClearsChecklistItems', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const input = createInput();
      input.checklistItems = [new AgentChecklistItem('', '第一项')];
      const created = taskFrom(create(executor, 'create-checklist', input));
      const replace = new TaskUpdateInput();
      replace.taskId = created.id;
      replace.expectedVersion = 1;
      replace.patch.checklistItems = [
        new AgentChecklistItem('', '第二项'),
        new AgentChecklistItem('', '第三项', true)
      ];
      replace.patch.mark('checklistItems');
      const replaced = executor.execute('task_update', replace, 'update-checklist', AgentApproval.previewConfirmed);
      expect(replaced.ok).assertTrue();
      if (replaced.task === null) {
        throw new Error('missing task');
      }
      expect(replaced.task.checklistItems.length).assertEqual(2);

      const clear = new TaskUpdateInput();
      clear.taskId = created.id;
      clear.expectedVersion = 2;
      clear.patch.checklistItems = [];
      clear.patch.mark('checklistItems');
      const cleared = executor.execute('task_update', clear, 'update-checklist-clear', AgentApproval.previewConfirmed);
      expect(cleared.ok).assertTrue();
      if (cleared.task === null) {
        throw new Error('missing task');
      }
      expect(cleared.task.checklistItems.length).assertEqual(0);
    });

    it('checklistValidationRejectsDuplicatesLimitsAndBlankTitles', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const duplicate = createInput();
      duplicate.checklistItems = [
        new AgentChecklistItem('same', '一'),
        new AgentChecklistItem('same', '二')
      ];
      const duplicateResult = create(executor, 'create-duplicate', duplicate);
      expect(duplicateResult.ok).assertFalse();
      expect(duplicateResult.code).assertEqual('INVALID_ARGUMENT');

      const tooMany = createInput();
      for (let index = 0; index < 101; index += 1) {
        tooMany.checklistItems.push(new AgentChecklistItem('', `项${index}`));
      }
      const tooManyResult = create(executor, 'create-too-many', tooMany);
      expect(tooManyResult.ok).assertFalse();
      expect(tooManyResult.code).assertEqual('INVALID_ARGUMENT');

      const blank = createInput();
      blank.checklistItems = [new AgentChecklistItem('', '   ')];
      const blankResult = create(executor, 'create-blank', blank);
      expect(blankResult.ok).assertFalse();
      expect(blankResult.code).assertEqual('INVALID_ARGUMENT');

      const long = createInput();
      long.checklistItems = [new AgentChecklistItem('', '长'.repeat(501))];
      const longResult = create(executor, 'create-long', long);
      expect(longResult.ok).assertFalse();
      expect(longResult.code).assertEqual('INVALID_ARGUMENT');
    });

    it('parentMustExistAndRejectCycles', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const missingInput = createInput();
      missingInput.parentId = 'task_missing';
      const missing = create(executor, 'create-missing-parent', missingInput);
      expect(missing.ok).assertFalse();
      expect(missing.code).assertEqual('PARENT_NOT_FOUND');

      const first = taskFrom(create(executor, 'create-a', createInput()));
      const second = taskFrom(create(executor, 'create-b', createInput()));

      const selfPatch = new TaskUpdateInput();
      selfPatch.taskId = first.id;
      selfPatch.expectedVersion = 1;
      selfPatch.patch.parentId = first.id;
      selfPatch.patch.mark('parentId');
      const selfResult = executor.execute('task_update', selfPatch, 'update-self-parent', AgentApproval.previewConfirmed);
      expect(selfResult.ok).assertFalse();
      expect(selfResult.code).assertEqual('INVALID_ARGUMENT');

      const link = new TaskUpdateInput();
      link.taskId = second.id;
      link.expectedVersion = 1;
      link.patch.parentId = first.id;
      link.patch.mark('parentId');
      const linked = executor.execute('task_update', link, 'update-link-second', AgentApproval.previewConfirmed);
      expect(linked.ok).assertTrue();

      const cycle = new TaskUpdateInput();
      cycle.taskId = first.id;
      cycle.expectedVersion = 1;
      cycle.patch.parentId = second.id;
      cycle.patch.mark('parentId');
      const cycleResult = executor.execute('task_update', cycle, 'update-cycle', AgentApproval.previewConfirmed);
      expect(cycleResult.ok).assertFalse();
      expect(cycleResult.code).assertEqual('INVALID_ARGUMENT');
      expect(cycleResult.message.includes('循环')).assertTrue();
    });

    it('kanbanStatusAndSortOrderValidation', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const created = taskFrom(create(executor));

      const tooLong = new TaskUpdateInput();
      tooLong.taskId = created.id;
      tooLong.expectedVersion = 1;
      tooLong.patch.kanbanStatus = 'x'.repeat(65);
      tooLong.patch.mark('kanbanStatus');
      const tooLongResult = executor.execute('task_update', tooLong, 'update-kanban-long', AgentApproval.previewConfirmed);
      expect(tooLongResult.ok).assertFalse();
      expect(tooLongResult.code).assertEqual('INVALID_ARGUMENT');

      const unknown = new TaskUpdateInput();
      unknown.taskId = created.id;
      unknown.expectedVersion = 1;
      unknown.patch.kanbanStatus = 'missing-column';
      unknown.patch.mark('kanbanStatus');
      const unknownResult = executor.execute('task_update', unknown, 'update-kanban-unknown', AgentApproval.previewConfirmed);
      expect(unknownResult.ok).assertFalse();
      expect(unknownResult.code).assertEqual('INVALID_ARGUMENT');

      const negative = new TaskUpdateInput();
      negative.taskId = created.id;
      negative.expectedVersion = 1;
      negative.patch.sortOrder = -1;
      negative.patch.mark('sortOrder');
      const negativeResult = executor.execute('task_update', negative, 'update-sort-negative', AgentApproval.previewConfirmed);
      expect(negativeResult.ok).assertFalse();
      expect(negativeResult.code).assertEqual('INVALID_ARGUMENT');

      const applied = new TaskUpdateInput();
      applied.taskId = created.id;
      applied.expectedVersion = 1;
      applied.patch.kanbanStatus = 'done';
      applied.patch.mark('kanbanStatus');
      applied.patch.sortOrder = 7;
      applied.patch.mark('sortOrder');
      const appliedResult = executor.execute('task_update', applied, 'update-kanban-sort', AgentApproval.previewConfirmed);
      expect(appliedResult.ok).assertTrue();
      if (appliedResult.task === null) {
        throw new Error('missing task');
      }
      expect(appliedResult.task.kanbanStatus).assertEqual('done');
      expect(appliedResult.task.sortOrder).assertEqual(7);

      const clear = new TaskUpdateInput();
      clear.taskId = created.id;
      clear.expectedVersion = 2;
      clear.patch.kanbanStatus = '';
      clear.patch.mark('kanbanStatus');
      const clearedResult = executor.execute('task_update', clear, 'update-kanban-clear', AgentApproval.previewConfirmed);
      expect(clearedResult.ok).assertTrue();
      if (clearedResult.task === null) {
        throw new Error('missing task');
      }
      expect(clearedResult.task.kanbanStatus).assertEqual('');
    });

    it('taskListSearchesChecklistUrlTagsProjectAndKanban', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const input = createInput();
      input.title = '普通标题';
      input.url = 'https://example.com/report';
      input.checklistItems = [new AgentChecklistItem('', '检查发票')];
      input.tagNames = ['紧急'];
      input.kanbanStatus = 'review';
      expect(create(executor, 'create-search', input).ok).assertTrue();

      const count = (query: string): number => {
        const listInput = new TaskListInput();
        listInput.query = query;
        const result = executor.execute('task_list', listInput);
        expect(result.ok).assertTrue();
        return result.tasks === null ? 0 : result.tasks.length;
      };
      expect(count('发票')).assertEqual(1);
      expect(count('report')).assertEqual(1);
      expect(count('紧急')).assertEqual(1);
      expect(count('review')).assertEqual(1);
      expect(count('工作')).assertEqual(1);
    });

    it('lunarRepeatValidationMatchesAndroid', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const matching: LunarRepeatJson = {
        enabled: true,
        type: 'yearly_lunar',
        lunarMonth: 11,
        lunarDay: 5,
        lunarLeap: false
      };
      const input = createInput();
      input.dueDate = '2026-12-13';
      input.repeat = matching as Object;
      expect(create(executor, 'create-lunar-valid', input).ok).assertTrue();

      const mismatched: LunarRepeatJson = {
        enabled: true,
        type: 'yearly_lunar',
        lunarMonth: 11,
        lunarDay: 6,
        lunarLeap: false
      };
      const bad = createInput();
      bad.dueDate = '2026-12-13';
      bad.repeat = mismatched as Object;
      const badResult = create(executor, 'create-lunar-bad', bad);
      expect(badResult.ok).assertFalse();
      expect(badResult.message.includes('不一致')).assertTrue();

      const missingDate = createInput();
      missingDate.dueDate = null;
      missingDate.repeat = matching as Object;
      const missingResult = create(executor, 'create-lunar-missing', missingDate);
      expect(missingResult.ok).assertFalse();
      expect(missingResult.message.includes('任务日期')).assertTrue();
    });
    it('timeFieldsFollowScheduleAndTimezone', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const input = createInput();
      input.dueDate = '2026-12-08';
      input.dueTime = null;
      input.allDay = null;
      input.timezone = 'Asia/Tokyo';
      const created = taskFrom(create(executor, 'create-time', input));
      expect(created.timezone).assertEqual('Asia/Tokyo');
      expect(created.allDay).assertTrue();

      const update = new TaskUpdateInput();
      update.taskId = created.id;
      update.expectedVersion = created.version;
      update.patch.dueTime = '09:30';
      update.patch.mark('dueTime');
      const updated = taskFrom(
        executor.execute('task_update', update, 'update-time', AgentApproval.previewConfirmed)
      );
      expect(updated.timezone).assertEqual('Asia/Tokyo');
      expect(updated.allDay).assertFalse();
      expect(updated.dueTime).assertEqual('09:30');
    });

    it('rejectsInvalidTimezone', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const input = createInput();
      input.timezone = 'Mars/Base';
      const result = create(executor, 'create-bad-time', input);
      expect(result.ok).assertFalse();
      expect(result.message.includes('时区')).assertTrue();
    });

    it('trashListRestoreAndPurge', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const created = taskFrom(create(executor, 'trash-create'));

      const remove = new TaskDeleteInput();
      remove.taskId = created.id;
      remove.expectedVersion = created.version;
      const removed = executor.execute('task_delete', remove, 'trash-delete', AgentApproval.explicitConfirmed);
      expect(removed.ok).assertTrue();

      const list = new TaskListInput();
      list.status = 'deleted';
      const trash = executor.execute('task_list', list);
      expect(trash.tasks?.length).assertEqual(1);

      const restore = new TaskRestoreInput();
      restore.taskId = created.id;
      restore.expectedVersion = 2;
      const restored = executor.execute('task_restore', restore, 'trash-restore', AgentApproval.explicitConfirmed);
      expect(restored.ok).assertTrue();
      expect(restored.task?.deleted).assertFalse();

      const removeAgain = new TaskDeleteInput();
      removeAgain.taskId = created.id;
      removeAgain.expectedVersion = 3;
      expect(executor.execute('task_delete', removeAgain, 'trash-delete-2', AgentApproval.explicitConfirmed).ok)
        .assertTrue();

      const purge = new TaskPurgeInput();
      purge.taskId = created.id;
      purge.expectedVersion = 4;
      const purged = executor.execute('task_purge', purge, 'trash-purge', AgentApproval.explicitConfirmed);
      expect(purged.ok).assertTrue();
      expect(purged.purged).assertTrue();
      const empty = executor.execute('task_list', list);
      expect(empty.tasks?.length).assertEqual(0);
    });

    it('batchRescheduleAllowsPartialSuccess', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);
      const first = taskFrom(create(executor, 'batch-a'));
      const second = taskFrom(create(executor, 'batch-b'));

      const update = new TaskUpdateInput();
      update.taskId = second.id;
      update.expectedVersion = second.version;
      update.patch.title = '已改';
      update.patch.mark('title');
      expect(executor.execute('task_update', update, 'batch-bump', AgentApproval.previewConfirmed).ok)
        .assertTrue();

      const batch = new TaskBatchRescheduleInput();
      batch.dueDate = '2026-12-20';
      batch.hasDueTime = true;
      batch.dueTime = '09:00';
      const stale = new AgentBatchTarget();
      stale.taskId = second.id;
      stale.expectedVersion = first.version;
      const fresh = new AgentBatchTarget();
      fresh.taskId = first.id;
      fresh.expectedVersion = first.version;
      batch.tasks = [fresh, stale];
      const result = executor.execute('task_batch_reschedule', batch, 'batch-run', AgentApproval.explicitConfirmed);
      expect(result.ok).assertTrue();
      expect(result.updated.length).assertEqual(1);
      expect(result.failed.length).assertEqual(1);
      expect(result.failed[0].code).assertEqual('VERSION_CONFLICT');
    });

    it('metadataCrudRejectsUnsafeDeletes', 0, () => {
      const store = new InMemoryAgentToolStore();
      const executor = new AgentToolExecutor(store);

      const project = new ProjectCreateInput();
      project.name = '新清单';
      project.color = '#112233';
      const projectResult = executor.execute('project_create', project, 'project-create',
        AgentApproval.previewConfirmed);
      expect(projectResult.ok).assertTrue();
      expect(projectResult.project?.name).assertEqual('新清单');

      const category = new CategoryCreateInput();
      category.name = '新分类';
      category.color = '#334455';
      category.icon = '📚';
      const categoryResult = executor.execute('category_create', category, 'category-create',
        AgentApproval.previewConfirmed);
      expect(categoryResult.ok).assertTrue();
      if (categoryResult.category === null) {
        throw new Error('missing category');
      }

      const inUseTask = createInput();
      inUseTask.title = '使用分类';
      inUseTask.categoryId = categoryResult.category.id;
      taskFrom(create(executor, 'category-use', inUseTask));
      const removeCategory = new CategoryDeleteInput();
      removeCategory.categoryId = categoryResult.category.id;
      removeCategory.expectedVersion = categoryResult.category.version;
      const blocked = executor.execute('category_delete', removeCategory, 'category-delete',
        AgentApproval.explicitConfirmed);
      expect(blocked.ok).assertFalse();
      expect(blocked.code).assertEqual('CATEGORY_IN_USE');

      const tag = new TagCreateInput();
      tag.projectId = 'work';
      tag.name = '紧急';
      tag.color = '#AA0000';
      const tagResult = executor.execute('tag_create', tag, 'tag-create', AgentApproval.previewConfirmed);
      expect(tagResult.ok).assertTrue();
      if (tagResult.tag === null) {
        throw new Error('missing tag');
      }
      const tagged = createInput();
      tagged.title = '带标签';
      tagged.tagNames = ['紧急'];
      taskFrom(create(executor, 'tag-task', tagged));
      const removeTag = new TagDeleteInput();
      removeTag.tagId = tagResult.tag.id;
      removeTag.expectedVersion = tagResult.tag.version;
      expect(executor.execute('tag_delete', removeTag, 'tag-delete', AgentApproval.explicitConfirmed).ok)
        .assertTrue();
      expect(store.tasks.values().next().value?.tagNames.indexOf('紧急')).assertEqual(-1);

      const filter = new FilterCreateInput();
      filter.name = '本周高优';
      const criteria = new FilterCriteriaTest();
      criteria.priority = 'high';
      criteria.dateScope = 'Next7Days';
      filter.criteria = criteria;
      const filterResult = executor.execute('filter_create', filter, 'filter-create',
        AgentApproval.previewConfirmed);
      expect(filterResult.ok).assertTrue();
      if (filterResult.filter === null) {
        throw new Error('missing filter');
      }
      const removeFilter = new FilterDeleteInput();
      removeFilter.filterId = filterResult.filter.id;
      removeFilter.expectedVersion = filterResult.filter.version;
      expect(executor.execute('filter_delete', removeFilter, 'filter-delete',
        AgentApproval.explicitConfirmed).ok).assertTrue();
      expect(store.metadata().filters.length).assertEqual(0);
    });

    it('taskListReturnsSeparateExternalEvents', 0, () => {
      const own = new AgentTask('task_own', '交周报');
      own.projectId = 'work';
      own.dueDate = '2026-12-09';
      const store = new InMemoryAgentToolStore(
        [],
        [],
        [],
        [],
        new Map<string, AgentTask>([['task_own', own]]),
        new Map<string, AgentOperation>(),
        1,
        () => Date.now(),
        [
          externalEvent('evt_feishu_1', '飞书评审', '2026-12-10', '14:00'),
          externalEvent('evt_ics_1', '外部培训', '2026-12-12', '', '团队 ICS'),
        ]
      );
      const executor = new AgentToolExecutor(store);
      const input = new TaskListInput();
      input.from = '2026-12-01';
      input.to = '2026-12-31';
      const result = executor.execute('task_list', input);
      expect(result.ok).assertTrue();
      if (result.tasks === null || result.externalEvents === null || result.external === null) {
        throw new Error('missing task list result');
      }
      expect(result.tasks.length).assertEqual(1);
      expect(result.externalEvents.length).assertEqual(2);
      expect(result.externalEvents[0].title).assertEqual('飞书评审');
      expect(result.externalEvents[0].sourceName).assertEqual('飞书');
      expect(result.externalEvents[0].readOnly).assertTrue();
      expect(result.external.status).assertEqual('ok');
      expect(result.external.readOnly).assertTrue();
      expect(result.external.from).assertEqual('2026-12-01');
      expect(result.external.to).assertEqual('2026-12-31');
    });

    it('taskListFiltersExternalEvents', 0, () => {
      const own = new AgentTask('task_own', '交周报');
      own.projectId = 'work';
      own.dueDate = '2026-12-09';
      const store = new InMemoryAgentToolStore(
        [],
        [],
        [],
        [],
        new Map<string, AgentTask>([['task_own', own]]),
        new Map<string, AgentOperation>(),
        1,
        () => Date.now(),
        [
          externalEvent('evt_1', '飞书评审', '2026-12-10', '', '飞书'),
          externalEvent('evt_2', '外部培训', '2026-12-12', '', '团队 ICS'),
        ]
      );
      const executor = new AgentToolExecutor(store);
      const keyword = new TaskListInput();
      keyword.from = '2026-12-01';
      keyword.to = '2026-12-31';
      keyword.query = '飞书';
      const keywordResult = executor.execute('task_list', keyword);
      expect(keywordResult.ok).assertTrue();
      if (keywordResult.tasks === null || keywordResult.externalEvents === null) {
        throw new Error('missing task list result');
      }
      expect(keywordResult.tasks.length).assertEqual(0);
      expect(keywordResult.externalEvents.length).assertEqual(1);

      const open = new TaskListInput();
      open.from = '2026-12-01';
      open.to = '2026-12-31';
      open.status = 'open';
      const openResult = executor.execute('task_list', open);
      expect(openResult.ok).assertTrue();
      if (openResult.externalEvents === null || openResult.external === null) {
        throw new Error('missing task list result');
      }
      expect(openResult.externalEvents.length).assertEqual(0);
      expect(openResult.external.status).assertEqual('not_included');

      const project = new TaskListInput();
      project.from = '2026-12-01';
      project.to = '2026-12-31';
      project.projectId = 'work';
      const projectResult = executor.execute('task_list', project);
      expect(projectResult.ok).assertTrue();
      if (projectResult.tasks === null || projectResult.externalEvents === null) {
        throw new Error('missing task list result');
      }
      expect(projectResult.tasks.length).assertEqual(1);
      expect(projectResult.externalEvents.length).assertEqual(0);
    });

    it('taskGetReturnsExternalEventEnvelope', 0, () => {
      const executor = new AgentToolExecutor(externalStore([
        externalEvent('evt_1', '飞书评审', '2026-12-10', '14:00'),
      ]));
      const input = new TaskGetInput();
      input.taskId = 'external::evt_1';
      const result = executor.execute('task_get', input);
      expect(result.ok).assertTrue();
      if (result.externalEvent === null) {
        throw new Error('missing external event');
      }
      expect(result.externalEvent.title).assertEqual('飞书评审');
      expect(result.externalEvent.readOnly).assertTrue();
      expect(result.task === null).assertTrue();
    });

    it('writeToolsRejectExternalEventIds', 0, () => {
      const executor = new AgentToolExecutor(externalStore([
        externalEvent('evt_1', '飞书评审', '2026-12-10', '14:00'),
      ]));
      const update = new TaskUpdateInput();
      update.taskId = 'external::evt_1';
      update.expectedVersion = 1;
      const patch = new TaskPatch();
      patch.setTitle('改名');
      update.patch = patch;
      const updateResult = executor.execute(
        'task_update', update, 'external-update', AgentApproval.previewConfirmed);
      expect(updateResult.ok).assertFalse();
      expect(updateResult.code).assertEqual('READ_ONLY_EXTERNAL_EVENT');

      const move = new TaskMoveInput();
      move.taskId = 'external::evt_1';
      move.projectId = 'inbox';
      move.expectedVersion = 1;
      const moveResult = executor.execute(
        'task_move', move, 'external-move', AgentApproval.explicitConfirmed);
      expect(moveResult.ok).assertFalse();
      expect(moveResult.code).assertEqual('READ_ONLY_EXTERNAL_EVENT');

      const complete = new TaskCompleteInput();
      complete.taskId = 'external::evt_1';
      complete.expectedVersion = 1;
      complete.completed = true;
      const completeResult = executor.execute(
        'task_complete', complete, 'external-complete', AgentApproval.explicitConfirmed);
      expect(completeResult.ok).assertFalse();
      expect(completeResult.code).assertEqual('READ_ONLY_EXTERNAL_EVENT');

      const batch = new TaskBatchRescheduleInput();
      const target = new AgentBatchTarget();
      target.taskId = 'external::evt_1';
      target.expectedVersion = 1;
      batch.tasks = [target];
      batch.dueDate = '2026-12-20';
      const batchResult = executor.execute(
        'task_batch_reschedule', batch, 'external-batch', AgentApproval.explicitConfirmed);
      expect(batchResult.ok).assertFalse();
      expect(batchResult.code).assertEqual('READ_ONLY_EXTERNAL_EVENT');

      const createParent = new TaskCreateInput();
      createParent.title = '子任务';
      createParent.parentId = 'external::evt_1';
      const createParentResult = executor.execute('task_create', createParent, '', AgentApproval.none);
      expect(createParentResult.ok).assertFalse();
      expect(createParentResult.code).assertEqual('READ_ONLY_EXTERNAL_EVENT');

      const updateParent = new TaskUpdateInput();
      updateParent.taskId = 'task_own';
      updateParent.expectedVersion = 1;
      const parentPatch = new TaskPatch();
      parentPatch.parentId = 'external::evt_1';
      parentPatch.mark('parentId');
      updateParent.patch = parentPatch;
      const updateParentResult = executor.execute('task_update', updateParent, '', AgentApproval.none);
      expect(updateParentResult.ok).assertFalse();
      expect(updateParentResult.code).assertEqual('READ_ONLY_EXTERNAL_EVENT');
    });
  });
}

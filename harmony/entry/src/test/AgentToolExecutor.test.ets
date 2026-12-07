import { describe, expect, it } from '@ohos/hypium';
import {
  AgentApproval,
  AgentOperationStatus,
  AgentTask,
  AgentToolResult,
  MetadataListInput,
  TaskCompleteInput,
  TaskCreateInput,
  TaskDeleteInput,
  TaskListInput,
  TaskPatch,
  TaskUpdateInput
} from '../main/ets/agent/AgentToolModels';
import { AgentToolExecutor } from '../main/ets/agent/AgentToolExecutor';
import { InMemoryAgentToolStore } from './InMemoryAgentToolStore';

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
  });
}

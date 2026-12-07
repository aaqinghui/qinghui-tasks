import {
  AgentMetadataSnapshot,
  AgentMutation,
  AgentOperation,
  AgentTask,
  AgentTaskPage,
  AgentTaskQuery
} from './AgentToolModels';

export interface AgentToolStore {
  metadata(): AgentMetadataSnapshot;

  listTasks(query: AgentTaskQuery): AgentTaskPage;

  getTask(id: string, includeDeleted: boolean): AgentTask | undefined;

  createTask(task: AgentTask): AgentMutation;

  updateTask(task: AgentTask, expectedVersion: number): AgentMutation;

  deleteTask(taskId: string, expectedVersion: number): AgentMutation | undefined;

  getOperation(operationId: string): AgentOperation | undefined;

  putOperation(operation: AgentOperation): void;
}

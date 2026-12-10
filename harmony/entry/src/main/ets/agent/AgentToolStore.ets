import {
  AgentCategory,
  AgentExternalEvent,
  AgentExternalEventSnapshot,
  AgentFilter,
  AgentMetadataSnapshot,
  AgentMutation,
  AgentOperation,
  AgentProject,
  AgentTag,
  AgentTask,
  AgentTaskPage,
  AgentTaskQuery
} from './AgentToolModels';

export interface AgentToolStore {
  metadata(): AgentMetadataSnapshot;

  listTasks(query: AgentTaskQuery): AgentTaskPage;

  externalSnapshot(): AgentExternalEventSnapshot;

  getExternalEvent(id: string): AgentExternalEvent | undefined;

  getTask(id: string, includeDeleted: boolean): AgentTask | undefined;

  createTask(task: AgentTask): AgentMutation;

  updateTask(task: AgentTask, expectedVersion: number): AgentMutation;

  deleteTask(taskId: string, expectedVersion: number): AgentMutation | undefined;

  restoreTask(taskId: string, expectedVersion: number): AgentMutation;

  purgeTask(taskId: string, expectedVersion: number): AgentMutation;

  createProject(project: AgentProject): AgentProject;

  updateProject(project: AgentProject, expectedVersion: number): AgentProject;

  createCategory(category: AgentCategory): AgentCategory;

  updateCategory(category: AgentCategory, expectedVersion: number): AgentCategory;

  deleteCategory(categoryId: string, expectedVersion: number): number;

  createTag(tag: AgentTag): AgentTag;

  updateTag(tag: AgentTag, expectedVersion: number): AgentTag;

  deleteTag(tagId: string, expectedVersion: number): number;

  createFilter(filter: AgentFilter): AgentFilter;

  updateFilter(filter: AgentFilter, expectedVersion: number): AgentFilter;

  deleteFilter(filterId: string, expectedVersion: number): number;

  getOperation(operationId: string): AgentOperation | undefined;

  putOperation(operation: AgentOperation): void;
}

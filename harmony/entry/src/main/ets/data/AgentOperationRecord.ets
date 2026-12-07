import { relationalStore } from '@kit.ArkData';

export class AgentOperationRecord {
  id: string;
  tool: string;
  status: string;
  taskId: string = '';
  expectedVersion: number = 0;
  intentJson: string = '';
  resultJson: string = '';
  error: string = '';
  createdAt: number = 0;
  updatedAt: number = 0;

  constructor(id: string, tool: string, status: string, createdAt: number, updatedAt: number) {
    this.id = id;
    this.tool = tool;
    this.status = status;
    this.createdAt = createdAt;
    this.updatedAt = updatedAt;
  }

  static pending(id: string, tool: string, updatedAt: number): AgentOperationRecord {
    return new AgentOperationRecord(id, tool, 'PENDING', updatedAt, updatedAt);
  }

  static done(id: string, tool: string, createdAt: number, updatedAt: number): AgentOperationRecord {
    return new AgentOperationRecord(id, tool, 'DONE', createdAt, updatedAt);
  }
}

export function agentOperationValues(record: AgentOperationRecord): relationalStore.ValuesBucket {
  const values: relationalStore.ValuesBucket = {
    'id': record.id,
    'tool': record.tool,
    'status': record.status,
    'task_id': record.taskId,
    'expected_version': record.expectedVersion,
    'intent_json': record.intentJson,
    'result_json': record.resultJson,
    'error': record.error,
    'created_at': record.createdAt,
    'updated_at': record.updatedAt
  };
  return values;
}

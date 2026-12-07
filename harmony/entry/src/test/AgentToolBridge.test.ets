import { describe, expect, it } from '@ohos/hypium';
import { AgentApproval } from '../main/ets/agent/AgentToolModels';
import { AgentToolExecutor } from '../main/ets/agent/AgentToolExecutor';
import { executeToolJson } from '../main/ets/agent/AgentToolBridge';
import { InMemoryAgentToolStore } from './InMemoryAgentToolStore';

interface BridgeTaskJson {
  id?: string;
  title?: string;
  projectId?: string;
}

interface BridgeDataJson {
  task?: BridgeTaskJson;
  replayed?: boolean;
}

interface BridgeResultJson {
  ok?: boolean;
  code?: string;
  data?: BridgeDataJson;
}

const CREATE_JSON = '{"title":"桥任务","projectId":"work","categoryId":"work","dueDate":"2026-12-08","dueTime":"15:00"}';

export default function agentToolBridgeTest() {
  describe('AgentToolBridge', () => {
    it('createsTaskThroughJsonBridge', 0, () => {
      const executor = new AgentToolExecutor(new InMemoryAgentToolStore());
      const raw = executeToolJson(executor, 'task_create', CREATE_JSON, 'bridge-1', AgentApproval.previewConfirmed);
      const result = JSON.parse(raw) as BridgeResultJson;
      expect(result.ok).assertTrue();
      if (result.data === undefined || result.data.task === undefined) {
        throw new Error('missing task data');
      }
      expect(result.data.task.title).assertEqual('桥任务');
      expect(result.data.task.projectId).assertEqual('work');
    });

    it('replaysSameOperationThroughJsonBridge', 0, () => {
      const executor = new AgentToolExecutor(new InMemoryAgentToolStore());
      const first = JSON.parse(executeToolJson(
        executor, 'task_create', CREATE_JSON, 'bridge-1', AgentApproval.previewConfirmed
      )) as BridgeResultJson;
      const second = JSON.parse(executeToolJson(
        executor, 'task_create', CREATE_JSON, 'bridge-1', AgentApproval.previewConfirmed
      )) as BridgeResultJson;
      if (first.data === undefined || first.data.task === undefined ||
        second.data === undefined || second.data.task === undefined) {
        throw new Error('missing task data');
      }
      expect(first.data.task.id).assertEqual(second.data.task.id);
      expect(second.data.replayed).assertTrue();
    });

    it('rejectsWriteWithoutApproval', 0, () => {
      const executor = new AgentToolExecutor(new InMemoryAgentToolStore());
      const raw = executeToolJson(executor, 'task_create', CREATE_JSON, 'bridge-2', AgentApproval.none);
      const result = JSON.parse(raw) as BridgeResultJson;
      expect(result.ok).assertFalse();
      expect(result.code).assertEqual('APPROVAL_REQUIRED');
    });

    it('rejectsUnknownProject', 0, () => {
      const executor = new AgentToolExecutor(new InMemoryAgentToolStore());
      const raw = executeToolJson(
        executor,
        'task_create',
        '{"title":"桥任务","projectId":"missing"}',
        'bridge-3',
        AgentApproval.previewConfirmed
      );
      const result = JSON.parse(raw) as BridgeResultJson;
      expect(result.ok).assertFalse();
      expect(result.code).assertEqual('PROJECT_NOT_FOUND');
    });
  });
}

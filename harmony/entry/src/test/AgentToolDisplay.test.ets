import { describe, expect, it } from '@ohos/hypium';
import { AgentChatMessage, AgentToolCallView } from '../main/ets/components/AgentMessageContent';

export default function agentToolDisplayTest() {
  describe('AgentToolDisplay', () => {
    it('refreshesTheSameMessageWhenOnlyTheCallChanges', 0, () => {
      const call = new AgentToolCallView('id', 'task_create', 'pending', '', '', '', '', false, undefined);
      const message = new AgentChatMessage('same', false, '', '', 0, [call]);
      const pending = message.toolRenderKey('id');
      expect(call.awaitsApproval('id')).assertTrue();
      expect(call.awaitsApproval('other')).assertFalse();
      expect(message.toolRenderKey('') !== pending).assertTrue();
      call.inputSummary = 'preview';
      expect(message.toolRenderKey('id') !== pending).assertTrue();
      call.inputSummary = '';
      call.status = 'running';
      expect(call.statusLabel()).assertEqual('执行中');
      call.status = 'done';
      expect(call.statusLabel()).assertEqual('已完成');
      expect(message.toolRenderKey('id') !== pending).assertTrue();
      for (const state of ['done', 'failed', 'rejected', 'cancelled']) {
        call.status = state;
        expect(call.awaitsApproval('id')).assertFalse();
      }
      call.name = 'task_list';
      call.status = 'pending';
      expect(call.awaitsApproval('id')).assertFalse();
      expect(call.statusLabel()).assertEqual('执行中');
    });
  });
}

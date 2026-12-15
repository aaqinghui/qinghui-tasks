import { describe, expect, it } from '@ohos/hypium';
import { AgentConversationViewport, AgentReadingAnchor } from '../main/ets/agent/AgentConversationViewport';

export default function agentConversationViewportTest() {
  describe('AgentConversationViewport', () => {
    it('subtracts stable bottom chrome once from the raw keyboard height', 0, () => {
      expect(AgentConversationViewport.keyboardInset(420, 24, 64)).assertEqual(332);
      expect(AgentConversationViewport.keyboardInset(88, 24, 64)).assertEqual(0);
      expect(AgentConversationViewport.keyboardInset(0, 24, 64)).assertEqual(0);
      expect(AgentConversationViewport.keyboardInset(300, -1, -1)).assertEqual(300);
    });

    it('detects overflow from either visible edge without marking short chats as overflowing', 0, () => {
      expect(AgentConversationViewport.contentOverflows(0, 5, 10)).assertTrue();
      expect(AgentConversationViewport.contentOverflows(6, 10, 10)).assertTrue();
      expect(AgentConversationViewport.contentOverflows(0, 10, 10)).assertFalse();
      expect(AgentConversationViewport.contentOverflows(0, 0, -1)).assertFalse();
      expect(AgentConversationViewport.contentOverflows(0, 10, 10, 24)).assertTrue();
    });

    it('tracks a historical message by id and restores its scroll offset after reordering', 0, () => {
      const anchor = new AgentReadingAnchor();
      anchor.capture(2, 'message-3', -24);
      expect(anchor.hasAnchor()).assertTrue();
      expect(anchor.offsetY()).assertEqual(-24);
      expect(anchor.extraOffsetVp()).assertEqual(24);
      expect(anchor.resolveIndex(['message-1', 'message-2', 'message-0', 'message-3'])).assertEqual(3);
      anchor.clear();
      expect(anchor.hasAnchor()).assertFalse();
      expect(anchor.resolveIndex(['message-1'])).assertEqual(-1);
    });
  });
}

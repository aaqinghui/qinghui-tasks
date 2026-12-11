import { describe, expect, it } from '@ohos/hypium';
import { AgentKeyboardSession } from '../main/ets/agent/AgentKeyboardSession';

export default function agentKeyboardSessionTest() {
  describe('AgentKeyboardSession', () => {
    it('ownsOnlyTheAssistantComposer', 0, () => {
      const state = new AgentKeyboardSession();
      expect(state.onHeightChanged(800, true, true)).assertTrue();
      expect(state.assistantOwned()).assertTrue();
      expect(state.composerOwned()).assertTrue();
      expect(state.heightPx()).assertEqual(800);

      const menu = new AgentKeyboardSession();
      menu.onHeightChanged(700, true, false);
      expect(menu.assistantOwned()).assertTrue();
      expect(menu.composerOwned()).assertFalse();
    });

    it('claimsComposerFocusAfterWillShow', 0, () => {
      const state = new AgentKeyboardSession();
      state.onWillShow(true, false);
      state.onHeightChanged(640, true, false);
      expect(state.composerOwned()).assertFalse();
      expect(state.claimComposer(true, true)).assertTrue();
      expect(state.composerOwned()).assertTrue();
    });

    it('startsANewSessionWhenKeyboardReopensDuringDismissal', 0, () => {
      const state = new AgentKeyboardSession();
      state.onHeightChanged(720, true, true);
      const firstId = state.sessionId();
      state.onWillHide();
      expect(state.hiding()).assertTrue();
      expect(state.onHeightChanged(680, true, true)).assertTrue();
      expect(state.sessionId() > firstId).assertTrue();
      expect(state.hiding()).assertFalse();
      expect(state.composerOwned()).assertTrue();
    });

    it('doesNotEndUntilDidHide', 0, () => {
      const state = new AgentKeyboardSession();
      state.onHeightChanged(760, true, true);
      state.onWillHide();
      state.onHeightChanged(0, true, true);
      expect(state.visible()).assertTrue();
      expect(state.hiding()).assertTrue();
      expect(state.composerOwned()).assertTrue();
      expect(state.heightPx()).assertEqual(760);
      expect(state.consumeDidHide()).assertTrue();
      expect(state.visible()).assertFalse();
      expect(state.hiding()).assertFalse();
      expect(state.assistantOwned()).assertFalse();
      expect(state.composerOwned()).assertFalse();
      expect(state.heightPx()).assertEqual(0);
    });

    it('keepsAssistantOwnershipWhenOpeningASubpageDuringDismissal', 0, () => {
      const state = new AgentKeyboardSession();
      state.onHeightChanged(780, true, true);
      state.onWillHide();
      expect(state.assistantOwned()).assertTrue();
      expect(state.hiding()).assertTrue();
      expect(state.composerOwned()).assertTrue();
    });

    it('ignoresDidHideFromTheReplacedClosingSession', 0, () => {
      const state = new AgentKeyboardSession();
      state.onHeightChanged(740, true, true);
      state.onWillHide();
      state.onHeightChanged(700, true, true);
      expect(state.consumeDidHide()).assertFalse();
      expect(state.visible()).assertTrue();
      expect(state.composerOwned()).assertTrue();
      state.onWillHide();
      expect(state.consumeDidHide()).assertTrue();
      expect(state.visible()).assertFalse();
    });

    it('ignoresOldDidHideThatArrivesAfterTheNewSessionStartsHiding', 0, () => {
      const state = new AgentKeyboardSession();
      state.onHeightChanged(740, true, true);
      state.onWillHide();
      state.onHeightChanged(700, true, true);
      state.onWillHide();
      expect(state.consumeDidHide()).assertFalse();
      expect(state.visible()).assertTrue();
      expect(state.consumeDidHide()).assertTrue();
      expect(state.visible()).assertFalse();
    });

    it('doesNotClaimComposerWhileItIsBlurred', 0, () => {
      const state = new AgentKeyboardSession();
      state.onWillShow(true, false);
      expect(state.claimComposer(true, false)).assertFalse();
      expect(state.composerOwned()).assertFalse();
      expect(state.onWillShow(true, true)).assertTrue();
      expect(state.composerOwned()).assertTrue();
      expect(state.onWillShow(true, false)).assertTrue();
      expect(state.composerOwned()).assertFalse();
    });

    it('replacesTheClosingSessionWhenAChildPageKeyboardStarts', 0, () => {
      const state = new AgentKeyboardSession();
      state.onHeightChanged(780, true, true);
      state.onWillHide();
      expect(state.onWillShow(false, false)).assertTrue();
      expect(state.hiding()).assertFalse();
      expect(state.assistantOwned()).assertFalse();
      expect(state.composerOwned()).assertFalse();
    });
  });
}

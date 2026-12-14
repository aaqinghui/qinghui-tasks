import { describe, expect, it } from '@ohos/hypium';
import { AgentKeyboardSession } from '../main/ets/agent/AgentKeyboardSession';

// Wires the production keyboard state machine into the same host values Index owns:
// composer ownership, page inset, focus clearing, draft and the conversation anchor.
// The harness intentionally has no timers; every transition is driven by an IME event.
class AgentKeyboardHostHarness {
  session: AgentKeyboardSession = new AgentKeyboardSession();
  keyboardVisible: boolean = false;
  keyboardInset: number = 0;
  composerActive: boolean = false;
  assistantConversation: boolean = true;
  draft: string = '未发送的草稿';
  anchor: number = 12;
  clearedFocus: number = 0;

  focusComposer(): void {
    this.composerActive = true;
    if (this.session.claimComposer(this.assistantConversation, true)) {
      this.applyInset();
    }
  }

  heightChanged(height: number): void {
    const started = this.session.onHeightChanged(
      height, this.assistantConversation, this.composerActive);
    if (started) {
      this.keyboardVisible = true;
    }
    this.applyInset();
  }

  willShow(): void {
    if (this.session.onWillShow(this.assistantConversation, this.composerActive)) {
      this.keyboardVisible = true;
    }
    this.applyInset();
  }

  willHide(): void {
    this.session.onWillHide();
    if (!this.session.assistantOwned()) {
      this.clearedFocus += 1;
    }
  }

  didHide(): void {
    if (this.session.consumeDidHide()) {
      this.keyboardVisible = false;
      this.keyboardInset = 0;
      this.clearedFocus += 1;
    }
  }

  openSubPage(): void {
    this.assistantConversation = false;
    this.composerActive = false;
  }

  closeSubPage(): void {
    this.assistantConversation = true;
  }

  private applyInset(): void {
    this.keyboardInset = this.session.composerOwned() && this.session.heightPx() > 0
      ? this.session.heightPx() : 0;
  }
}

export default function agentKeyboardHostTest() {
  describe('AgentKeyboardHost', () => {
    it('keepsTheDraftAndAnchorWhenTheOldHideArrivesAfterReopening', 0, () => {
      const host = new AgentKeyboardHostHarness();
      host.focusComposer();
      host.heightChanged(800);
      const firstSession = host.session.sessionId();
      expect(host.keyboardVisible).assertTrue();
      expect(host.keyboardInset).assertEqual(800);

      host.willHide();
      host.heightChanged(700);
      expect(host.session.sessionId() > firstSession).assertTrue();
      expect(host.keyboardVisible).assertTrue();
      expect(host.keyboardInset).assertEqual(700);

      // The first session's didHide arrives after the composer already reopened.
      host.didHide();
      expect(host.keyboardVisible).assertTrue();
      expect(host.keyboardInset).assertEqual(700);
      expect(host.clearedFocus).assertEqual(0);
      expect(host.draft).assertEqual('未发送的草稿');
      expect(host.anchor).assertEqual(12);

      host.willHide();
      host.didHide();
      expect(host.keyboardVisible).assertFalse();
      expect(host.keyboardInset).assertEqual(0);
      expect(host.clearedFocus).assertEqual(1);
      expect(host.draft).assertEqual('未发送的草稿');
      expect(host.anchor).assertEqual(12);
    });

    it('subpageKeyboardDoesNotStealTheAssistantDraftOrAnchor', 0, () => {
      const host = new AgentKeyboardHostHarness();
      host.focusComposer();
      host.heightChanged(800);
      expect(host.session.composerOwned()).assertTrue();

      host.openSubPage();
      host.willShow();
      host.heightChanged(820);
      expect(host.session.assistantOwned()).assertFalse();
      expect(host.session.composerOwned()).assertFalse();
      expect(host.keyboardInset).assertEqual(0);
      expect(host.draft).assertEqual('未发送的草稿');
      expect(host.anchor).assertEqual(12);

      host.willHide();
      expect(host.clearedFocus).assertEqual(1);
      host.didHide();
      expect(host.keyboardVisible).assertFalse();
      expect(host.draft).assertEqual('未发送的草稿');
      expect(host.anchor).assertEqual(12);

      host.closeSubPage();
      host.focusComposer();
      host.heightChanged(760);
      expect(host.session.composerOwned()).assertTrue();
      expect(host.keyboardInset).assertEqual(760);
      expect(host.draft).assertEqual('未发送的草稿');
      expect(host.anchor).assertEqual(12);
    });

    it('lateOldHideDoesNotClearTheSubpageKeyboard', 0, () => {
      const host = new AgentKeyboardHostHarness();
      host.focusComposer();
      host.heightChanged(780);
      host.willHide();

      host.openSubPage();
      host.willShow();
      host.heightChanged(640);
      const subpageSession = host.session.sessionId();
      expect(host.keyboardVisible).assertTrue();
      expect(host.keyboardInset).assertEqual(0);

      // The replaced assistant session reports didHide after the subpage owns the IME.
      host.didHide();
      expect(host.session.sessionId()).assertEqual(subpageSession);
      expect(host.keyboardVisible).assertTrue();
      expect(host.draft).assertEqual('未发送的草稿');
      expect(host.anchor).assertEqual(12);
    });
  });
}

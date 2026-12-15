import { describe, expect, it } from '@ohos/hypium';
import { AgentKeyboardSession } from '../main/ets/agent/AgentKeyboardSession';

// Wires the production keyboard state machine into the same host values Index owns:
// composer ownership, session height, focus clearing and keyboard visibility. The harness has
// no timers; every transition is driven by an IME event. Draft and scroll anchors live in
// AgentPage composition state, so their verification requires a device.
class AgentKeyboardHostHarness {
  session: AgentKeyboardSession = new AgentKeyboardSession();
  keyboardVisible: boolean = false;
  composerActive: boolean = false;
  assistantConversation: boolean = true;
  clearedFocus: number = 0;
  layoutHeightPx: number = 0;
  layoutTargetPx: number = 0;
  bottomBarMounted: boolean = true;

  focusComposer(): void {
    this.composerActive = true;
    this.session.claimComposer(this.assistantConversation, true);
  }

  heightChanged(height: number): void {
    this.session.onHeightChanged(
      height, this.assistantConversation, this.composerActive);
    this.layoutTargetPx = Math.max(0, height);
    this.layoutHeightPx = this.layoutTargetPx;
    if (height > 0) {
      this.keyboardVisible = true;
    }
  }

  willShow(): void {
    this.session.onWillShow(this.assistantConversation, this.composerActive);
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
      // Production starts the close spring here and clears focus separately;
      // didHide itself must not jump the layout height to zero.
      if (this.layoutTargetPx !== 0) {
        this.layoutTargetPx = 0;
      }
      this.composerActive = false;
      this.clearedFocus += 1;
    }
  }

  finishLayoutAnimation(): void {
    this.layoutHeightPx = this.layoutTargetPx;
  }

  composerHeightProp(): number {
    const ownsLayout = this.session.composerOwned() ||
      (this.assistantConversation && (
        this.composerActive || this.layoutTargetPx > 0 || this.layoutHeightPx > 0));
    return ownsLayout ? this.layoutHeightPx : 0;
  }

  openSubPage(): void {
    this.assistantConversation = false;
    this.composerActive = false;
    this.bottomBarMounted = false;
  }

  closeSubPage(): void {
    this.assistantConversation = true;
    this.bottomBarMounted = true;
  }


}

export default function agentKeyboardHostTest() {
  describe('AgentKeyboardHost', () => {
    it('clearsFocusWhenDismissedBeforeTheFirstHeight', 0, () => {
      const host = new AgentKeyboardHostHarness();
      host.focusComposer();
      host.willShow();
      host.willHide();
      host.didHide();
      expect(host.clearedFocus).assertEqual(1);
      expect(host.keyboardVisible).assertFalse();
    });

    it('doesNotRemoveBottomBarForFocusOrWillShowAlone', 0, () => {
      const host = new AgentKeyboardHostHarness();
      host.focusComposer();
      host.willShow();
      expect(host.keyboardVisible).assertFalse();
      host.heightChanged(640);
      expect(host.keyboardVisible).assertTrue();
      host.willHide();
      host.heightChanged(0);
      expect(host.keyboardVisible).assertTrue();
      host.didHide();
      expect(host.keyboardVisible).assertFalse();
    });

    it('keepsTheKeyboardSessionWhenTheOldHideArrivesAfterReopening', 0, () => {
      const host = new AgentKeyboardHostHarness();
      host.focusComposer();
      host.heightChanged(800);
      const firstSession = host.session.sessionId();
      expect(host.session.composerOwned()).assertTrue();
      expect(host.keyboardVisible).assertTrue();

      host.willHide();
      host.heightChanged(700);
      expect(host.session.sessionId() > firstSession).assertTrue();
      expect(host.session.heightPx()).assertEqual(700);
      expect(host.keyboardVisible).assertTrue();

      // The first session's didHide arrives after the composer already reopened.
      host.didHide();
      expect(host.keyboardVisible).assertTrue();
      expect(host.session.assistantOwned()).assertTrue();
      expect(host.session.composerOwned()).assertTrue();
      expect(host.clearedFocus).assertEqual(0);

      host.willHide();
      host.didHide();
      expect(host.keyboardVisible).assertFalse();
      expect(host.clearedFocus).assertEqual(1);
    });

    it('subpageKeyboardDoesNotStealTheAssistantComposer', 0, () => {
      const host = new AgentKeyboardHostHarness();
      host.focusComposer();
      host.heightChanged(800);
      expect(host.session.composerOwned()).assertTrue();

      host.openSubPage();
      host.willShow();
      host.heightChanged(820);
      expect(host.session.assistantOwned()).assertFalse();
      expect(host.session.composerOwned()).assertFalse();

      host.willHide();
      expect(host.clearedFocus).assertEqual(1);
      host.didHide();
      expect(host.keyboardVisible).assertFalse();

      host.closeSubPage();
      host.focusComposer();
      host.heightChanged(760);
      expect(host.session.assistantOwned()).assertTrue();
      expect(host.session.composerOwned()).assertTrue();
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

      // The replaced assistant session reports didHide after the subpage owns the IME.
      host.didHide();
      expect(host.session.sessionId()).assertEqual(subpageSession);
      expect(host.keyboardVisible).assertTrue();
      expect(host.session.composerOwned()).assertFalse();
    });

    it('keepsTheBottomBarStableWhileTheConversationConsumesOneImmediateInset', 0, () => {
      const host = new AgentKeyboardHostHarness();
      host.focusComposer();
      host.willShow();
      host.heightChanged(420);
      expect(host.bottomBarMounted).assertTrue();
      expect(host.layoutHeightPx).assertEqual(420);

      host.willHide();
      host.heightChanged(0);
      expect(host.layoutHeightPx).assertEqual(0);
      expect(host.session.visible()).assertTrue();
      expect(host.keyboardVisible).assertTrue();
      expect(host.clearedFocus).assertEqual(0);

      host.didHide();
      expect(host.bottomBarMounted).assertTrue();
      expect(host.keyboardVisible).assertFalse();
      expect(host.clearedFocus).assertEqual(1);
    });

    it('keepsTheClosingInsetUntilItsAnimationFinishes', 0, () => {
      const host = new AgentKeyboardHostHarness();
      host.focusComposer();
      host.heightChanged(420);
      host.willHide();
      host.didHide();

      expect(host.layoutTargetPx).assertEqual(0);
      expect(host.layoutHeightPx).assertEqual(420);
      expect(host.composerHeightProp()).assertEqual(420);

      host.finishLayoutAnimation();
      expect(host.layoutHeightPx).assertEqual(0);
      expect(host.composerHeightProp()).assertEqual(0);
    });
  });
}

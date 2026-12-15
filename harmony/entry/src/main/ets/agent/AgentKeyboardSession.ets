// Pure IME ownership state for the assistant shell. The negative height emitted at
// the start of dismissal does not end a session; didHide or the shell fallback does.
// The assistant shell consumes one internal inset from raw keyboard height;
// height here is session evidence only and never drives layout directly.
export class AgentKeyboardSession {
  private id: number = 0;
  private isVisible: boolean = false;
  private isHiding: boolean = false;
  private assistantOwnedValue: boolean = false;
  private composerOwnedValue: boolean = false;
  private heightPxValue: number = 0;
  private pendingStaleDidHides: number = 0;

  sessionId(): number {
    return this.id;
  }

  visible(): boolean {
    return this.isVisible;
  }

  hiding(): boolean {
    return this.isHiding;
  }

  assistantOwned(): boolean {
    return this.assistantOwnedValue;
  }

  composerOwned(): boolean {
    return this.composerOwnedValue;
  }

  heightPx(): number {
    return this.heightPxValue;
  }

  onWillShow(assistantConversation: boolean, composerActive: boolean): boolean {
    return this.begin(assistantConversation, composerActive);
  }

  // Positive height during dismissal means the user reopened the IME before the
  // negative event completed. It is a new session and must cancel the old fallback.
  onHeightChanged(heightPx: number, assistantConversation: boolean, composerActive: boolean): boolean {
    const nextHeight = Math.max(0, heightPx);
    const started = nextHeight > 0 && (!this.isVisible || this.isHiding)
      ? this.begin(assistantConversation, composerActive) : false;
    if (nextHeight > 0) {
      this.heightPxValue = nextHeight;
      this.isVisible = true;
    } else if (!this.isVisible) {
      this.heightPxValue = 0;
    }
    return started;
  }

  claimComposer(assistantConversation: boolean, composerActive: boolean): boolean {
    if (!this.isVisible || !this.assistantOwnedValue || !assistantConversation || !composerActive ||
      this.composerOwnedValue) {
      return false;
    }
    this.composerOwnedValue = true;
    return true;
  }

  onWillHide(): void {
    if (this.isVisible) {
      this.isHiding = true;
    }
  }

  consumeDidHide(): boolean {
    if (!this.isVisible) {
      return false;
    }
    if (this.pendingStaleDidHides > 0) {
      this.pendingStaleDidHides -= 1;
      return false;
    }
    this.forceDidHide();
    return true;
  }

  forceDidHide(): void {
    this.isVisible = false;
    this.isHiding = false;
    this.assistantOwnedValue = false;
    this.composerOwnedValue = false;
    this.heightPxValue = 0;
    this.pendingStaleDidHides = 0;
  }

  private begin(assistantConversation: boolean, composerActive: boolean): boolean {
    if (this.isVisible && !this.isHiding) {
      const nextComposerOwned = assistantConversation && composerActive;
      if (this.assistantOwnedValue === assistantConversation &&
        this.composerOwnedValue === nextComposerOwned) {
        return false;
      }
      if (this.assistantOwnedValue !== assistantConversation) {
        this.id += 1;
      }
      this.assistantOwnedValue = assistantConversation;
      this.composerOwnedValue = nextComposerOwned;
      if (nextComposerOwned) {
        this.composerOwnedValue = true;
      }
      return true;
    }
    const restartingDuringHide = this.isVisible && this.isHiding;
    this.id += 1;
    this.isVisible = true;
    this.isHiding = false;
    this.assistantOwnedValue = assistantConversation;
    this.composerOwnedValue = assistantConversation && composerActive;
    this.heightPxValue = 0;
    if (restartingDuringHide) {
      this.pendingStaleDidHides += 1;
    }
    return true;
  }
}

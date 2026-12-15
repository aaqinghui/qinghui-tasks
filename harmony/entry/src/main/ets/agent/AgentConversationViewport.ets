// Pure geometry rules for the HarmonyOS conversation viewport. The window owns IME
// raw height; the chat surface consumes it once after subtracting stable chrome.
export class AgentConversationViewport {
  static keyboardInset(
    rawKeyboardHeightVp: number,
    bottomSafeInsetVp: number,
    bottomChromeHeightVp: number,
  ): number {
    return Math.max(
      0,
      Math.max(0, rawKeyboardHeightVp) -
        Math.max(0, bottomSafeInsetVp) -
        Math.max(0, bottomChromeHeightVp),
    );
  }

  static contentOverflows(
    startIndex: number,
    endIndex: number,
    lastIndex: number,
    scrollOffsetVp: number = 0,
  ): boolean {
    if (lastIndex < 0) {
      return false;
    }
    return scrollOffsetVp > 0.5 || startIndex > 0 || endIndex < lastIndex;
  }
}

export class AgentReadingAnchor {
  private indexValue: number = -1;
  private idValue: string = '';
  private offsetValue: number = 0;

  clear(): void {
    this.indexValue = -1;
    this.idValue = '';
    this.offsetValue = 0;
  }

  capture(index: number, messageId: string, offsetVp: number): void {
    if (index < 0) {
      return;
    }
    this.indexValue = index;
    this.idValue = messageId;
    this.offsetValue = offsetVp;
  }

  hasAnchor(): boolean {
    return this.indexValue >= 0;
  }

  offsetY(): number {
    return this.offsetValue;
  }

  extraOffsetVp(): number {
    return -this.offsetValue;
  }

  resolveIndex(messageIds: string[]): number {
    if (this.indexValue < 0) {
      return -1;
    }
    if (this.idValue.length > 0) {
      return messageIds.indexOf(this.idValue);
    }
    return this.indexValue < messageIds.length ? this.indexValue : -1;
  }
}

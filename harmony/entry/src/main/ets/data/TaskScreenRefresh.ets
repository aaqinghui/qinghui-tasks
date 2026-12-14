// One local read at a time, with a trailing read for changes during IO.
// All callers await the same drain before continuing with undo or navigation.
// See docs/USER_SYSTEM.md §3 and Android TaskScreenRefresh.kt.
export class TaskScreenRefresh {
  private pending: Promise<void> | undefined = undefined;
  private dirty: boolean = false;

  refresh(current: () => number, read: (valid: () => boolean) => Promise<void>): Promise<void> {
    this.dirty = true;
    if (this.pending === undefined) {
      // Defer entry so even a synchronous notification inside read sees pending.
      this.pending = Promise.resolve().then(() => this.drain(current, read));
    }
    return this.pending;
  }

  private async drain(current: () => number, read: (valid: () => boolean) => Promise<void>): Promise<void> {
    try {
      while (this.dirty) {
        this.dirty = false;
        const generation = current();
        const valid = (): boolean => !this.dirty && generation === current();
        try {
          await read(valid);
        } catch (error) {
          // A superseded failure must not discard a queued refresh.
          if (valid()) { throw error as Error; }
        }
      }
    } finally {
      this.pending = undefined;
    }
  }
}

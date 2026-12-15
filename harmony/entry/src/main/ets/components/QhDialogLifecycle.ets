// A native dialog can take time to mount. Keep one owner until the platform
// acknowledges its disappearance, including a close requested while mounting.
export enum QhDialogResult {
  Opened,
  Busy,
  Cancelled,
  Failed
}

type CloseNativeDialog = (id: number) => Promise<void>;
type OpenNativeDialog = (onDidDisappear: () => void) => Promise<number>;

class DialogAttempt {
  id: number = -1;
  closeRequested: boolean = false;
  closeInFlight: boolean = false;
  readonly closeNative: CloseNativeDialog;

  constructor(closeNative: CloseNativeDialog) {
    this.closeNative = closeNative;
  }
}

export class QhDialogLifecycle {
  private active: DialogAttempt | undefined = undefined;

  isActive(): boolean { return this.active !== undefined; }

  async show(open: OpenNativeDialog, close: CloseNativeDialog, onClosed: () => void): Promise<QhDialogResult> {
    if (this.active !== undefined) { return QhDialogResult.Busy; }
    const attempt = new DialogAttempt(close);
    this.active = attempt;
    const finish = (notifyClosed: boolean): void => {
      if (this.active === attempt) {
        this.active = undefined;
        if (notifyClosed) { onClosed(); }
      }
    };
    try {
      attempt.id = await open(() => { finish(true); });
    } catch (_) {
      finish(attempt.closeRequested);
      return attempt.closeRequested ? QhDialogResult.Cancelled : QhDialogResult.Failed;
    }
    if (this.active !== attempt) { return QhDialogResult.Cancelled; }
    if (attempt.closeRequested) {
      this.closeMounted(attempt);
      return QhDialogResult.Cancelled;
    }
    return QhDialogResult.Opened;
  }

  close(): void {
    const attempt = this.active;
    if (attempt === undefined) { return; }
    attempt.closeRequested = true;
    this.closeMounted(attempt);
  }

  private closeMounted(attempt: DialogAttempt): void {
    if (attempt.id < 0 || attempt.closeInFlight) { return; }
    attempt.closeInFlight = true;
    attempt.closeNative(attempt.id).catch(() => {
      // A failed close must not release ownership of a still-visible dialog.
      attempt.closeInFlight = false;
      console.warn('QH native dialog close failed');
    });
  }
}

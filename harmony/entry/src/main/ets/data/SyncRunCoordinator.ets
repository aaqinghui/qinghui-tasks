import { SyncOutcome } from './HttpSyncModels';

export class SyncRunCoordinator {
  private running: Promise<SyncOutcome> | undefined = undefined;

  run(start: () => Promise<SyncOutcome>): Promise<SyncOutcome> {
    if (this.running !== undefined) {
      return this.running;
    }
    const running = start();
    this.running = running;
    const clear = (): void => {
      if (this.running === running) {
        this.running = undefined;
      }
    };
    running.then(clear, clear);
    return running;
  }

  isRunning(): boolean {
    return this.running !== undefined;
  }
}

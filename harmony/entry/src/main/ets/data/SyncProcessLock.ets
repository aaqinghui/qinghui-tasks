import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';

const LOCK_FILE_NAME: string = 'qinghui_http_sync.lock';
const LOCK_BUSY_CODE: number = 13900034;

export class SyncProcessLease {
  acquired: boolean;
  busy: boolean;
  file: fileIo.File | undefined;

  constructor(
    acquired: boolean = false,
    busy: boolean = false,
    file: fileIo.File | undefined = undefined
  ) {
    this.acquired = acquired;
    this.busy = busy;
    this.file = file;
  }

  release(): void {
    const file = this.file;
    this.file = undefined;
    this.acquired = false;
    if (file === undefined) {
      return;
    }
    try {
      file.unlock();
    } catch (error) {
    }
    try {
      fileIo.closeSync(file);
    } catch (error) {
    }
  }
}

function errorCode(error: Object): number {
  const businessError = error as BusinessError;
  return typeof businessError.code === 'number' ? businessError.code : -1;
}

export class SyncProcessLock {
  private static instance: SyncProcessLock | undefined = undefined;

  static shared(): SyncProcessLock {
    if (SyncProcessLock.instance === undefined) {
      SyncProcessLock.instance = new SyncProcessLock();
    }
    return SyncProcessLock.instance;
  }

  async tryAcquire(context: common.Context): Promise<SyncProcessLease> {
    const path = `${context.filesDir}/${LOCK_FILE_NAME}`;
    const file = await fileIo.open(
      path,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE
    );
    try {
      file.tryLock(true);
      return new SyncProcessLease(true, false, file);
    } catch (error) {
      try {
        fileIo.closeSync(file);
      } catch (closeError) {
      }
      if (errorCode(error) === LOCK_BUSY_CODE) {
        return new SyncProcessLease(false, true);
      }
      throw new Error(`Unable to lock sync state file (${errorCode(error)})`);
    }
  }
}

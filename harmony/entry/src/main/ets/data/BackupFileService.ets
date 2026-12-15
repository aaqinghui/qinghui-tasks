import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { BackupLimits } from './TaskBackup';

export class BackupFileStatus {
  static readonly success: string = 'success';
  static readonly cancelled: string = 'cancelled';
  static readonly failure: string = 'failure';
}

export class BackupFileResult {
  status: string;
  message: string;
  text: string;
  bytes: number;
  fileName: string;

  constructor(
    status: string,
    message: string,
    text: string = '',
    bytes: number = 0,
    fileName: string = ''
  ) {
    this.status = status;
    this.message = message;
    this.text = text;
    this.bytes = bytes;
    this.fileName = fileName;
  }
}

function fileNameFromUri(uri: string): string {
  const parts = uri.split('/');
  const name = parts.length > 0 ? parts[parts.length - 1] : '';
  try {
    return decodeURIComponent(name);
  } catch (error) {
    return name;
  }
}

function cancelledError(error: BusinessError): boolean {
  const message = error.message.toLowerCase();
  return message.indexOf('cancel') >= 0 || error.message.indexOf('取消') >= 0;
}

export async function exportBackupFile(
  context: common.UIAbilityContext,
  json: string,
  suggestedName: string
): Promise<BackupFileResult> {
  try {
    const bytes = util.TextEncoder.create('utf-8').encodeInto(json);
    if (bytes.length > BackupLimits.maxBytes) {
      return new BackupFileResult(BackupFileStatus.failure, '备份文件将超过 25 MB，未写入备份。');
    }
    const documentPicker = new picker.DocumentViewPicker(context);
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [suggestedName];
    options.fileSuffixChoices = ['清辉清单备份|.json'];
    const uris = await documentPicker.save(options);
    if (uris.length === 0) {
      return new BackupFileResult(BackupFileStatus.cancelled, '已取消导出备份。');
    }
    const file = fileIo.openSync(
      uris[0],
      fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC
    );
    try {
      if (fileIo.writeSync(file.fd, bytes.buffer, { length: bytes.length }) !== bytes.length) {
        return new BackupFileResult(BackupFileStatus.failure, '备份文件未完整写入。');
      }
    } finally {
      fileIo.closeSync(file);
    }
    return new BackupFileResult(
      BackupFileStatus.success,
      '备份已导出',
      '',
      bytes.length,
      fileNameFromUri(uris[0])
    );
  } catch (error) {
    const businessError = error as BusinessError;
    if (cancelledError(businessError)) {
      return new BackupFileResult(BackupFileStatus.cancelled, '已取消导出备份。');
    }
    return new BackupFileResult(
      BackupFileStatus.failure,
      '无法导出备份，请确认文件选择器可用后重试。'
    );
  }
}

export async function selectBackupFile(
  context: common.UIAbilityContext
): Promise<BackupFileResult> {
  try {
    const documentPicker = new picker.DocumentViewPicker(context);
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['清辉清单备份|.json'];
    const uris = await documentPicker.select(options);
    if (uris.length === 0) {
      return new BackupFileResult(BackupFileStatus.cancelled, '已取消导入备份。');
    }
    const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY);
    let size = 0;
    try {
      size = fileIo.statSync(file.fd).size;
      if (size > BackupLimits.maxBytes) {
        return new BackupFileResult(
          BackupFileStatus.failure,
          '备份文件超过 25 MB，已停止读取。'
        );
      }
      const buffer = new ArrayBuffer(size);
      const read = fileIo.readSync(file.fd, buffer, { offset: 0, length: size });
      const text = util.TextDecoder.create('utf-8')
        .decodeToString(new Uint8Array(buffer, 0, read));
      return new BackupFileResult(
        BackupFileStatus.success,
        '已读取备份文件',
        text,
        size,
        fileNameFromUri(uris[0])
      );
    } finally {
      fileIo.closeSync(file);
    }
  } catch (error) {
    const businessError = error as BusinessError;
    if (cancelledError(businessError)) {
      return new BackupFileResult(BackupFileStatus.cancelled, '已取消导入备份。');
    }
    return new BackupFileResult(
      BackupFileStatus.failure,
      '无法读取所选备份文件，请确认文件完整后重试。'
    );
  }
}

import { http } from '@kit.NetworkKit';
import { TaskRepository } from './TaskRepository';
import { BackupLimits, decodeTaskBackup } from './TaskBackup';
import { planRemoteBackup } from './RemoteBackupMerge';
import { remoteBytes, S3Config, s3Request } from './RemoteStoreTransport';

export async function exchangeS3(config: S3Config, checkOnly: boolean): Promise<string> {
  const repository = TaskRepository.shared();
  const generation = repository.accountGeneration;
  const object = await s3Request(config, http.RequestMethod.GET);
  const missing = object.status === 404 && (!object.body.trim() || /<Code>\s*NoSuchKey\s*<\/Code>/.test(object.body));
  if (!missing && object.status !== 200) { throw new Error(`读取 S3 失败（HTTP ${object.status}）`); }
  if (!missing && !object.body.trim()) { throw new Error('远端对象为空，无法识别备份'); }
  if (checkOnly) { return missing ? '已连接，对象尚未创建' : `连接成功，${decodeTaskBackup(object.body).counts()}`; }
  if (!missing && !object.etag) { throw new Error('存储服务未提供 ETag，无法确认远端版本'); }
  const local = await repository.backupSnapshot();
  const plan = planRemoteBackup(local, missing ? '' : object.body);
  const payload = decodeTaskBackup(plan.text, remoteBytes(plan.text).length);
  if (repository.accountGeneration !== generation) { throw new Error('账号已切换，请重新打开'); }
  if (plan.writeRemote) {
    if (remoteBytes(plan.text).length > BackupLimits.maxBytes) { throw new Error('备份超出大小限制'); }
    const put = await s3Request(config, http.RequestMethod.PUT, plan.text, missing ? '' : object.etag);
    if ([409, 412].includes(put.status)) { throw new Error('另一台设备刚更新了备份，请重新同步'); }
    if (put.status < 200 || put.status >= 300) { throw new Error(`写入 S3 失败（HTTP ${put.status}）`); }
  }
  if (!missing) { await repository.mergeBackup(payload, plan.updatedLocal, local.tasks, generation); }
  return `同步完成，备份中有 ${payload.tasks.length} 条任务`;
}

import { http } from '@kit.NetworkKit';
import { common } from '@kit.AbilityKit';
import { TaskRepository } from './TaskRepository';
import { BackupLimits, decodeTaskBackup } from './TaskBackup';
import { planRemoteBackup } from './RemoteBackupMerge';
import { remoteBytes, S3Config, s3Request } from './RemoteStoreTransport';
import { SyncProcessLease, SyncProcessLock } from './SyncProcessLock';

let s3Queue: Promise<void> = Promise.resolve();

/** Serializes manual and automatic S3 runs with the same cross-process lock as HTTP sync. */
export async function runS3Exclusive(
  context: common.Context,
  config: S3Config,
  checkOnly: boolean
): Promise<string> {
  const previous = s3Queue;
  let release: () => void = () => {};
  s3Queue = new Promise<void>((resolve: () => void) => { release = resolve; });
  await previous;
  try {
    return await runS3Locked(context, config, checkOnly);
  } finally {
    release();
  }
}

async function runS3Locked(
  context: common.Context,
  config: S3Config,
  checkOnly: boolean
): Promise<string> {
  let lease: SyncProcessLease;
  try {
    lease = await SyncProcessLock.shared().tryAcquire(context);
  } catch (error) {
    throw new Error('无法建立同步互斥锁，本次同步已停止；本机任务未受影响。');
  }
  if (!lease.acquired) {
    throw new Error(lease.busy ? '同步已在另一进程中执行，请稍后重试。' : '同步互斥状态不可用，请稍后重试。');
  }
  try {
    return await exchangeS3(config, checkOnly);
  } finally {
    lease.release();
  }
}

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

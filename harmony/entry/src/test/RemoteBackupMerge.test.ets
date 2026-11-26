import { describe, expect, it } from '@ohos/hypium';
import { BackupSnapshot, decodeTaskBackup, encodeTaskBackup } from '../main/ets/data/TaskBackup';
import { JsonRow, planRemoteBackup } from '../main/ets/data/RemoteBackupMerge';
import { Task } from '../main/ets/data/TaskModels';

function snapshot(title: string, time: number): BackupSnapshot {
  const task = new Task('item', title);
  task.updatedAt = time;
  return new BackupSnapshot([task], [], [], [], []);
}

export default function remoteBackupMergeTest() {
  describe('RemoteBackupMerge', () => {
    it('preservesForeignFieldsWhenUpdatingRemoteTask', 0, () => {
      const raw = JSON.parse(encodeTaskBackup(snapshot('原有', 100))) as JsonRow;
      const tasks = raw['tasks'] as JsonRow[];
      tasks[0]['remoteExtra'] = 'preserve';
      raw['otherPlatform'] = 'retain';
      const plan = planRemoteBackup(snapshot('本机修改', 200), JSON.stringify(raw));
      expect(plan.writeRemote).assertTrue();
      const result = JSON.parse(plan.text) as JsonRow;
      expect((result['tasks'] as JsonRow[])[0]['remoteExtra']).assertEqual('preserve');
      expect(result['otherPlatform']).assertEqual('retain');
      expect(decodeTaskBackup(plan.text).tasks[0].title).assertEqual('本机修改');
    });
    it('importsNewerRemoteAndKeepsExistingRemoteObject', 0, () => {
      const plan = planRemoteBackup(snapshot('本机', 100), encodeTaskBackup(snapshot('远端', 200)));
      expect(plan.writeRemote).assertFalse();
      expect(plan.updatedLocal.length).assertEqual(1);
      expect(plan.updatedLocal[0].title).assertEqual('远端');
    });
    it('stopsWhenSameTimestampHasDifferentContents', 0, () => {
      let conflict = false;
      try { planRemoteBackup(snapshot('一', 200), encodeTaskBackup(snapshot('二', 200))); }
      catch (_) { conflict = true; }
      expect(conflict).assertTrue();
    });
    it('retainsIndependentRowsAndCarriesDeletion', 0, () => {
      const local = snapshot('已删', 200);
      local.tasks[0].deleted = true;
      local.tasks[0].deletedAt = 200;
      const remote = snapshot('之前', 100);
      remote.tasks.push(new Task('second', '另一条'));
      const result = decodeTaskBackup(planRemoteBackup(local, encodeTaskBackup(remote)).text);
      expect(result.tasks.length).assertEqual(2);
      expect(result.tasks[0].deleted).assertTrue();
    });
  });
}

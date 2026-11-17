import { describe, expect, it } from '@ohos/hypium';
import {
  ConflictSnapshot,
  TaskApiJson
} from '../main/ets/data/HttpSyncModels';
import {
  conflictDifferences,
  conflictResolvedTask,
  parseStoredConflict,
  RemoteApplyDecision,
  remoteApplyDecision,
  remoteReplacementTask,
  serializeConflict
} from '../main/ets/data/SyncConflictLogic';
import { Task, TaskTag } from '../main/ets/data/TaskModels';

function localTask(): Task {
  const task = new Task(
    'task-conflict',
    '本机标题',
    '本机备注',
    'inbox',
    'life',
    '2030-01-15',
    '09:00',
    'high'
  );
  task.version = 2;
  task.serverVersion = 1;
  task.serverRevision = 10;
  task.dirty = true;
  task.updatedAt = 1700000000000;
  return task;
}

function remoteDto(version: number = 2): TaskApiJson {
  return {
    id: 'task-conflict',
    title: '远端标题',
    note: '远端备注',
    projectId: 'inbox',
    categoryId: 'life',
    priority: 'medium',
    dueDate: '2030-01-16',
    dueTime: '10:00',
    completed: false,
    version: version,
    updatedAt: '2030-01-14T10:00:00.000Z',
    updatedBy: 'other_device'
  };
}

export default function syncConflictLogicTest() {
  describe('SyncConflictLogic', () => {
    it('classifiesPullApplyConflictAndSelfAck', 0, () => {
      const local = localTask();
      expect(remoteApplyDecision(local, remoteDto(2), 11, 'harmony_device'))
        .assertEqual(RemoteApplyDecision.conflict);
      const clean = localTask();
      clean.dirty = false;
      expect(remoteApplyDecision(clean, remoteDto(2), 11, 'harmony_device'))
        .assertEqual(RemoteApplyDecision.apply);
      expect(remoteApplyDecision(clean, remoteDto(2), 9, 'harmony_device'))
        .assertEqual(RemoteApplyDecision.ignore);
      const own = remoteDto(2);
      own.updatedBy = 'harmony_device';
      expect(remoteApplyDecision(local, own, 11, 'harmony_device'))
        .assertEqual(RemoteApplyDecision.acknowledge);
    });

    it('serializesAndParsesConflictSnapshot', 0, () => {
      const snapshot = new ConflictSnapshot(45, remoteDto(4));
      const restored = parseStoredConflict(serializeConflict(snapshot));
      expect(restored === undefined).assertFalse();
      expect(restored === undefined ? 0 : restored.revision).assertEqual(45);
      expect(restored === undefined ? 0 : restored.serverEntity.version).assertEqual(4);
      expect(parseStoredConflict('{bad') === undefined).assertTrue();
    });

    it('keepsLocalWhileAdoptingRemoteBaseVersion', 0, () => {
      const task = localTask();
      const snapshot = new ConflictSnapshot(51, remoteDto(4));
      const resolved = conflictResolvedTask(task, snapshot);
      expect(resolved.serverVersion).assertEqual(4);
      expect(resolved.serverRevision).assertEqual(51);
      expect(resolved.version).assertEqual(3);
      expect(resolved.dirty).assertTrue();
      expect(resolved.conflictJson.length).assertEqual(0);
    });

    it('adoptsRemoteVersionCleanly', 0, () => {
      const task = localTask();
      const tags: TaskTag[] = [];
      const remote = remoteReplacementTask(
        task,
        new ConflictSnapshot(52, remoteDto(5)),
        tags
      );
      expect(remote === undefined).assertFalse();
      const value = remote as Task;
      expect(value.title).assertEqual('远端标题');
      expect(value.serverVersion).assertEqual(5);
      expect(value.serverRevision).assertEqual(52);
      expect(value.dirty).assertFalse();
      expect(value.conflictJson.length).assertEqual(0);
    });

    it('showsFieldDifferencesForActionableConflictUi', 0, () => {
      const rows = conflictDifferences(
        localTask(),
        new ConflictSnapshot(53, remoteDto(6)),
        []
      );
      expect(rows.length > 0).assertTrue();
      expect(rows.some((row) => row.label === '标题')).assertTrue();
      expect(rows.some((row) => row.label === '日期')).assertTrue();
    });
  });
}

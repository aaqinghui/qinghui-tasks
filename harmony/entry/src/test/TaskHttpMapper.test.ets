import { describe, expect, it } from '@ohos/hypium';
import {
  ChecklistItem,
  encodeChecklistItems,
  encodeReminderTimes
} from '../main/ets/data/TaskJson';
import { Task, TaskPriority, TaskTag } from '../main/ets/data/TaskModels';
import { SavedTaskFilter, TaskFilterCriteria, TaskFilterDateScope } from '../main/ets/data/TaskFilterLogic';
import {
  filterFromRemote,
  filterToRemote,
  remoteProject,
  remoteTagList,
  taskApiHasPurgedAt,
  taskFromApiJson,
  taskToApiJson
} from '../main/ets/data/TaskHttpMapper';
import {
  MetadataProjectJson,
  SavedFilterJson,
  TaskApiJson
} from '../main/ets/data/HttpSyncModels';

function fullTask(): Task {
  const item = new Task(
    'task-sync-1',
    '同步全字段',
    '备注与链接都要保留',
    'project-work',
    'category-work',
    '2030-01-15',
    '09:30',
    TaskPriority.high
  );
  item.tagIds = ['tag-contract'];
  item.endDate = '2030-01-16';
  item.endTime = '18:00';
  item.url = 'https://example.com/contract';
  item.completed = true;
  item.pinned = true;
  item.parentId = 'task-parent';
  item.checklistJson = encodeChecklistItems([
    new ChecklistItem('check-1', '核对字段', true),
    new ChecklistItem('check-2', '核对冲突', false)
  ]);
  item.remindersJson = encodeReminderTimes(['08:45', '09:00']);
  item.repeatJson = JSON.stringify({
    enabled: true,
    type: 'weekly',
    interval: 2,
    weekDays: [1, 3],
    endType: 'count',
    endCount: 6,
    excludeDates: ['2030-01-16']
  });
  item.kanbanStatus = 'doing';
  item.sortOrder = 2048;
  item.version = 5;
  item.serverVersion = 3;
  item.serverRevision = 41;
  item.createdAt = 1850000000000;
  item.updatedAt = 1893456000000;
  item.updatedBy = 'harmony_device';
  item.dirty = true;
  return item;
}

export default function taskHttpMapperTest() {
  describe('TaskHttpMapper', () => {
    it('roundTripsEveryTaskField', 0, () => {
      const task = fullTask();
      const tags: TaskTag[] = [
        new TaskTag('tag-contract', 'project-work', '合同标签')
      ];
      const dto = taskToApiJson(task, tags, 'harmony_device');
      expect(dto.sortOrder).assertEqual(2048);
      expect(dto.sortOrderExplicit).assertTrue();
      expect(dto.dueDate).assertEqual('2030-01-15');
      expect(dto.dueTime).assertEqual('09:30');
      expect(dto.endDate).assertEqual('2030-01-16');
      expect(dto.endTime).assertEqual('18:00');
      expect(dto.url).assertEqual('https://example.com/contract');
      expect(dto.tagNames === undefined ? '' : dto.tagNames[0]).assertEqual('合同标签');
      expect(dto.reminderTimes === undefined ? -1 : dto.reminderTimes.length).assertEqual(2);
      expect(dto.checklistItems === undefined ? -1 : dto.checklistItems.length).assertEqual(2);
      expect(dto.repeat === null || dto.repeat === undefined).assertFalse();

      const restored = taskFromApiJson(dto, tags, 44);
      expect(restored === undefined).assertFalse();
      const value = restored as Task;
      expect(value.createdAt).assertEqual(task.createdAt);
      expect(value.id).assertEqual(task.id);
      expect(value.title).assertEqual(task.title);
      expect(value.note).assertEqual(task.note);
      expect(value.projectId).assertEqual(task.projectId);
      expect(value.categoryId).assertEqual(task.categoryId);
      expect(value.scheduleDate).assertEqual(task.scheduleDate);
      expect(value.scheduleTime).assertEqual(task.scheduleTime);
      expect(value.endDate).assertEqual(task.endDate);
      expect(value.endTime).assertEqual(task.endTime);
      expect(value.url).assertEqual(task.url);
      expect(value.completed).assertTrue();
      expect(value.pinned).assertTrue();
      expect(value.parentId).assertEqual(task.parentId);
      expect(value.kanbanStatus).assertEqual(task.kanbanStatus);
      expect(value.tagIds.join(',')).assertEqual('tag-contract');
      expect(value.remindersJson).assertEqual(task.remindersJson);
      expect(value.checklistJson).assertEqual(task.checklistJson);
      expect(value.repeatJson).assertEqual(task.repeatJson);
      expect(value.version).assertEqual(5);
      expect(value.serverVersion).assertEqual(5);
      expect(value.serverRevision).assertEqual(44);
      expect(value.updatedBy).assertEqual('harmony_device');
      expect(value.dirty).assertFalse();
    });

    it('distinguishes absent and cleared deadlines', 0, () => {
      const task = fullTask();
      task.deadlineDate = '2030-01-17';
      const absent: TaskApiJson = { id: task.id, title: task.title };
      expect((taskFromApiJson(absent, [], 9, task) as Task).deadlineDate).assertEqual(task.deadlineDate);
      expect(taskToApiJson(task, [], 'device').deadlineDate).assertEqual(task.deadlineDate);
      absent.deadlineDate = null;
      const cleared = taskFromApiJson(absent, [], 10, task) as Task;
      expect(cleared.deadlineDate).assertEqual('');
      expect(taskToApiJson(cleared, [], 'device').deadlineDate === null).assertTrue();
    });

    it('preservesPulledOrderAndSendsIntentForZero', 0, () => {
      const task = fullTask();
      const unchanged: TaskApiJson = { id: task.id, title: task.title, projectId: task.projectId };
      const restored = taskFromApiJson(unchanged, [], 9, task) as Task;
      expect(restored.sortOrder).assertEqual(2048);
      unchanged.sortOrder = 0;
      const cleared = taskFromApiJson(unchanged, [], 10, task) as Task;
      const dto = taskToApiJson(cleared, [], 'harmony_device');
      expect(dto.sortOrder).assertEqual(0);
      expect(dto.sortOrderExplicit).assertTrue();
      unchanged.sortOrder = Number.MAX_SAFE_INTEGER;
      expect((taskFromApiJson(unchanged, [], 11, task) as Task).sortOrder).assertEqual(Number.MAX_SAFE_INTEGER);
      unchanged.sortOrder = Number.MAX_SAFE_INTEGER + 1;
      expect((taskFromApiJson(unchanged, [], 12, task) as Task).sortOrder).assertEqual(0);
    });

    it('preservesDeletedTombstone', 0, () => {
      const task = fullTask();
      task.deleted = true;
      const dto = taskToApiJson(task, [], 'harmony_device');
      expect(dto.deletedAt === null).assertFalse();
      const restored = taskFromApiJson(dto, [], 45);
      expect(restored === undefined ? false : restored.deleted).assertTrue();
    });

    it('handlesMalformedRemoteTaskWithoutThrowing', 0, () => {
      const dto: TaskApiJson = {
        id: 'broken-task',
        title: '   '
      };
      expect(taskFromApiJson(dto, [], 9) === undefined).assertTrue();
      const valid = taskFromApiJson({ id: 'task', title: '保留标题' }, [], 9);
      expect(valid === undefined ? '' : valid.title).assertEqual('保留标题');
    });

    it('resolvesTagNamesAndRetainsRemoteTagMetadata', 0, () => {
      const dto: TaskApiJson = {
        id: 'task-tag',
        title: '标签',
        tagIds: ['tag-remote'],
        tagNames: ['远端标签']
      };
      const restored = taskFromApiJson(dto, [], 10);
      expect(restored === undefined ? -1 : restored.tagIds.length).assertEqual(2);
      const projects: MetadataProjectJson[] = [{
        id: 'project-work',
        name: '工作',
        tags: [{ id: 'tag-remote', name: '远端标签', color: '#123456' }]
      }];
      const tags = remoteTagList(projects, []);
      expect(tags.length).assertEqual(1);
      expect(tags[0].projectId).assertEqual('project-work');
    });

    it('roundTripsFiltersAndTombstone', 0, () => {
      const filter = new SavedTaskFilter(
        'filter-1',
        '本周重点',
        new TaskFilterCriteria('project-work', 'category-work', 'tag-1', 'high', TaskFilterDateScope.today),
        3,
        1700000003000,
        true
      );
      const remote = filterToRemote(filter);
      expect(remote.deleted).assertTrue();
      expect(remote.version).assertEqual(3);
      const restored = filterFromRemote(remote);
      expect(restored === undefined ? '' : restored.name).assertEqual('本周重点');
      expect(restored === undefined ? '' : restored.criteria.projectId).assertEqual('project-work');
      expect(restored === undefined ? false : restored.deleted).assertTrue();
      const malformed: SavedFilterJson = { id: '', name: '' };
      expect(filterFromRemote(malformed) === undefined).assertTrue();
    });

    it('keepsProjectColorAndArchiveFromMetadata', 0, () => {
      const project = remoteProject({
        id: 'project-color',
        name: '自定义清单',
        color: '#123456',
        archived: true,
        modifiedAt: 1700000000000,
        version: 4
      });
      expect(project === undefined ? '' : project.color).assertEqual('#123456');
      expect(project === undefined ? false : project.archived).assertTrue();
      expect(project === undefined ? -1 : project.updatedAt).assertEqual(1700000000000);
      expect(remoteProject({ id: '', name: '无效' }) === undefined).assertTrue();
    });

    it('keepsTimezoneAllDayAndCancelledStatus', 0, () => {
      const task = fullTask();
      task.timezone = 'America/New_York';
      task.allDay = false;
      const dto = taskToApiJson(task, [], 'harmony_device');
      expect(dto.timezone).assertEqual('America/New_York');
      expect(dto.allDay).assertFalse();
      const restored = taskFromApiJson(dto, [], 7) as Task;
      expect(restored.timezone).assertEqual('America/New_York');
      expect(restored.allDay).assertFalse();

      const cancelled: TaskApiJson = { id: 'cancelled-1', title: '放弃任务', status: 'cancelled', completed: false };
      const pulled = taskFromApiJson(cancelled, [], 8) as Task;
      expect(pulled.completed).assertFalse();
      expect(pulled.kanbanStatus).assertEqual('abandoned');
      expect(taskToApiJson(pulled, [], 'harmony_device').status).assertEqual('cancelled');

      const completed: TaskApiJson = { id: 'done-1', title: '完成任务', status: 'completed', completed: true };
      const finished = taskFromApiJson(completed, [], 9) as Task;
      expect(finished.completed).assertTrue();
      expect(finished.kanbanStatus).assertEqual('');
      expect(taskToApiJson(finished, [], 'harmony_device').status).assertEqual('completed');
    });

    it('mapsProjectSortAndFolderId', 0, () => {
      const project = remoteProject({
        id: 'project-work', name: '工作清单', archived: false, modifiedAt: 1700000000000,
        color: '#123456', sort: 7, folderId: 'folder-1'
      });
      expect(project === undefined ? -1 : project.sort).assertEqual(7);
      expect(project === undefined ? '' : project.folderId).assertEqual('folder-1');
    });

    it('roundTripsTheSecondTrashRemovalTimestamp', 0, () => {
      const task = fullTask();
      task.deleted = true;
      task.deletedAt = 1796000000000;
      task.purgedAt = 1796000001000;
      const dto = taskToApiJson(task, [], 'harmony_device');
      const restored = taskFromApiJson(dto, [], 45) as Task;
      expect(restored.deleted).assertTrue();
      expect(restored.deletedAt).assertEqual(task.deletedAt);
      expect(restored.purgedAt).assertEqual(task.purgedAt);
    });

    it('distinguishes an older server without purge state', 0, () => {
      expect(taskApiHasPurgedAt({ id: 'old-server', title: '旧服务端' })).assertFalse();
      expect(taskApiHasPurgedAt({ id: 'server', title: '服务端', purgedAt: null })).assertTrue();
      expect(taskApiHasPurgedAt({
        id: 'purged',
        title: '回收站',
        deletedAt: '2026-11-30T00:00:00Z',
        purgedAt: '2026-11-30T00:01:00Z'
      })).assertTrue();
    });
  });
}

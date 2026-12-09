import { describe, expect, it } from '@ohos/hypium';
import {
  BackupLimits,
  BackupPayload,
  BackupProject,
  BackupSnapshot,
  buildBackupMergePlan,
  decodeTaskBackup,
  encodeTaskBackup,
  sanitizeImportedFilter,
  sanitizeImportedTask
} from '../main/ets/data/TaskBackup';
import {
  SavedTaskFilter,
  TaskFilterCriteria,
  TaskFilterDateScope
} from '../main/ets/data/TaskFilterLogic';
import {
  Task,
  TaskCategory,
  ProjectFolder,
  TaskPriority,
  TaskProject,
  TaskTag
} from '../main/ets/data/TaskModels';

function sampleTask(id: string = 'task-1'): Task {
  const task = new Task(
    id,
    '整理备份',
    '描述与网页链接',
    'project-work',
    'work',
    '2026-11-18',
    '09:30',
    TaskPriority.high
  );
  task.tagIds = ['tag-a', 'tag-b'];
  task.endDate = '2026-11-19';
  task.endTime = '18:00';
  task.deadlineDate = '2026-11-21';
  task.url = 'https://example.com/task';
  task.checklistJson = '[{"id":"one","title":"核对字段","completed":true}]';
  task.remindersJson = JSON.stringify(['08:30', '08:45']);
  task.repeatJson = '{"enabled":true,"type":"daily","interval":1,' +
    '"excludeDates":["2026-11-20"],"instances":{"2026-11-18":' +
    '{"completed":true,"title":"本次已完成"}}}';
  task.kanbanStatus = 'doing';
  task.sortOrder = 2048;
  task.timezone = 'Asia/Tokyo';
  task.allDay = false;
  task.completed = true;
  task.pinned = true;
  task.parentId = 'parent-task';
  task.version = 7;
  task.createdAt = 1730000000000;
  task.updatedAt = 1763439000000;
  task.dirty = true;
  task.deleted = false;
  return task;
}

function sampleSnapshot(): BackupSnapshot {
  const task = sampleTask();
  const parent = new Task('parent-task', '父任务');
  parent.updatedAt = 1763438900000;
  const filter = new SavedTaskFilter(
    'filter-work',
    '工作筛选',
    new TaskFilterCriteria(
      'project-work',
      'work',
      'tag-a',
      TaskPriority.high,
      TaskFilterDateScope.today,
      true
    ),
    3,
    1763439000000,
    false
  );
  return new BackupSnapshot(
    [parent, task],
    [
      new TaskCategory('work', '工作', '#E74C3C', '🎯', 1763439000000),
      new TaskCategory('life', '生活', '#27AE60', '☘️', 1763438000000)
    ],
    [
      new TaskProject('inbox', '收集箱', false, 1763437000000),
      new TaskProject('project-work', '工作清单', false, 1763438000000, '#E26D68', 2, 'folder-a')
    ],
    [
      new TaskTag('tag-a', 'project-work', '交付'),
      new TaskTag('tag-b', 'project-work', '复盘')
    ],
    [filter],
    [],
    [],
    [],
    [new ProjectFolder('folder-a', '工作文件夹', '📁', '', 1, false, 1763436000000)]
  );
}

function minimalBackup(): string {
  return '{"format":"qinghui.tasks.backup","version":1,' +
    '"exportedAt":"2026-11-17T00:00:00.000Z",' +
    '"tasks":[{"id":"legacy","title":"旧备份任务"}],' +
    '"categories":[{"id":"legacy-category"}],' +
    '"projects":[{"id":"legacy-project"}]}';
}

export default function taskBackupTest() {
  describe('TaskBackup', () => {
    it('roundTripsTaskFieldsAndMetadata', 0, () => {
      const json = encodeTaskBackup(sampleSnapshot(), '2026-11-17T12:00:00.000Z');
      const payload = decodeTaskBackup(json);
      expect(payload.exportedAt).assertEqual('2026-11-17T12:00:00.000Z');
      expect(payload.tasks.length).assertEqual(2);
      const task = payload.tasks.find((item: Task) => item.id === 'task-1') as Task;
      expect(task.createdAt).assertEqual(1730000000000);
      expect(task.title).assertEqual('整理备份');
      expect(task.note).assertEqual('描述与网页链接');
      expect(task.scheduleDate).assertEqual('2026-11-18');
      expect(task.scheduleTime).assertEqual('09:30');
      expect(task.endDate).assertEqual('2026-11-19');
      expect(task.endTime).assertEqual('18:00');
      expect(task.deadlineDate).assertEqual('2026-11-21');
      expect(task.url).assertEqual('https://example.com/task');
      expect(task.priority).assertEqual(TaskPriority.high);
      expect(task.completed).assertTrue();
      expect(task.pinned).assertTrue();
      expect(task.deleted).assertFalse();
      expect(task.parentId).assertEqual('parent-task');
      expect(task.tagIds.join(',')).assertEqual('tag-a,tag-b');
      expect(task.checklistJson.indexOf('核对字段') >= 0).assertTrue();
      expect(task.remindersJson.indexOf('08:30') >= 0).assertTrue();
      expect(task.repeatJson.indexOf('excludeDates') >= 0).assertTrue();
      expect(task.kanbanStatus).assertEqual('doing');
      expect(task.sortOrder).assertEqual(2048);
      expect(/"sortOrder"\s*:\s*2048/.test(json)).assertTrue();
      expect(payload.projects.length).assertEqual(2);
      expect(payload.projects.find((p) => p.id === 'project-work')?.color).assertEqual('#E26D68');
      expect(payload.categories.length).assertEqual(2);
      expect(payload.tags.length).assertEqual(2);
      expect(payload.taskFilters[0].criteria.projectId).assertEqual('project-work');
      expect(payload.taskFilters[0].criteria.includeCompleted).assertTrue();
    });

    it('usesDefaultsForOldOrMissingFields', 0, () => {
      const payload = decodeTaskBackup(minimalBackup());
      const task = payload.tasks[0];
      expect(task.projectId).assertEqual('inbox');
      expect(task.categoryId).assertEqual('life');
      expect(task.priority).assertEqual(TaskPriority.none);
      expect(task.completed).assertFalse();
      expect(task.deleted).assertFalse();
      expect(task.version).assertEqual(1);
      expect(task.note).assertEqual('');
      expect(task.sortOrder).assertEqual(0);
      expect(payload.categories[0].name).assertEqual('legacy-category');
      expect(payload.projects[0].name).assertEqual('legacy-project');
      expect(payload.projects[0].color).assertEqual('');
      expect(payload.taskFilters.length).assertEqual(0);
    });

    it('readsLegacySortAndPrefersExplicitModernZero', 0, () => {
      const base = minimalBackup();
      const legacy = base.replace('"id":"legacy"', '"id":"legacy","sort":1024');
      expect(decodeTaskBackup(legacy).tasks[0].sortOrder).assertEqual(1024);
      const both = legacy.replace('"sort":1024', '"sort":1024,"sortOrder":0');
      expect(decodeTaskBackup(both).tasks[0].sortOrder).assertEqual(0);
      const invalid = legacy.replace('"sort":1024', '"sort":9007199254740992');
      expect(decodeTaskBackup(invalid).tasks[0].sortOrder).assertEqual(0);
    });

    it('rejectsInvalidJsonVersionsTypesAndEmptyTitles', 0, () => {
      expect(() => decodeTaskBackup('{bad')).assertThrowError('备份文件不是有效 JSON');
      expect(() => decodeTaskBackup(
        '{"format":"qinghui.tasks.backup","version":2,"tasks":[],"categories":[],"projects":[]}'
      )).assertThrowError('暂不支持此备份版本');
      expect(() => decodeTaskBackup(
        '{"format":"qinghui.tasks.backup","version":1,' +
        '"tasks":[{"id":"typed","title":"任务","dueDate":42}],' +
        '"categories":[],"projects":[]}'
      )).assertThrowError('第 1 条任务的 dueDate 字段类型错误');
      expect(() => decodeTaskBackup(
        '{"format":"qinghui.tasks.backup","version":1,' +
        '"tasks":[{"id":"empty","title":"   "}],' +
        '"categories":[],"projects":[]}'
      )).assertThrowError('任务 empty 缺少标题');
    });

    it('rejectsDuplicateIdsAndOversizedFiles', 0, () => {
      expect(() => decodeTaskBackup(
        '{"format":"qinghui.tasks.backup","version":1,' +
        '"tasks":[{"id":"same","title":"A"},{"id":"same","title":"B"}],' +
        '"categories":[],"projects":[]}'
      )).assertThrowError('备份中存在重复的任务 ID');
      expect(() => decodeTaskBackup('{}', BackupLimits.maxBytes + 1))
        .assertThrowError('备份文件超过 25 MB');
    });

    it('mergesOnlyMissingIdsAndCountsSkips', 0, () => {
      const payload = decodeTaskBackup(
        encodeTaskBackup(sampleSnapshot(), '2026-11-17T12:00:00.000Z')
      );
      const plan = buildBackupMergePlan(
        payload,
        ['task-1'],
        ['work'],
        ['inbox', 'project-work'],
        ['tag-a'],
        ['filter-work']
      );
      expect(plan.tasks.length).assertEqual(1);
      expect(plan.tasks[0].id).assertEqual('parent-task');
      expect(plan.skippedTasks).assertEqual(1);
      expect(plan.categories.length).assertEqual(1);
      expect(plan.categories[0].id).assertEqual('life');
      expect(plan.skippedCategories).assertEqual(1);
      expect(plan.projects.length).assertEqual(0);
      expect(plan.skippedProjects).assertEqual(2);
      expect(plan.tags.length).assertEqual(1);
      expect(plan.tags[0].id).assertEqual('tag-b');
      expect(plan.skippedTags).assertEqual(1);
      expect(plan.taskFilters.length).assertEqual(0);
      expect(plan.skippedFilters).assertEqual(1);
    });

    it('keepsTaskBackupFreeOfExternalCalendarData', 0, () => {
      const json = encodeTaskBackup(sampleSnapshot(), '2026-11-17T12:00:00.000Z');
      expect(json.indexOf('externalSubscriptions')).assertEqual(-1);
      expect(json.indexOf('externalEvents')).assertEqual(-1);
      expect(json.indexOf('qinghui_external_calendar')).assertEqual(-1);
    });

    it('sanitizesReferencesAndDirtyStateAfterImport', 0, () => {
      const task = sampleTask('imported');
      task.projectId = 'missing-project';
      task.categoryId = 'missing-category';
      task.tagIds = ['tag-a', 'missing-tag'];
      task.parentId = 'missing-parent';
      task.serverVersion = 9;
      task.serverRevision = 12;
      task.conflictJson = '{"remote":true}';
      const normalized = sanitizeImportedTask(
        task,
        ['inbox', 'project-work'],
        ['life', 'work'],
        ['tag-a'],
        ['imported'],
        1763500000000
      );
      expect(normalized.projectId).assertEqual('inbox');
      expect(normalized.categoryId).assertEqual('life');
      expect(normalized.tagIds.join(',')).assertEqual('tag-a');
      expect(normalized.parentId).assertEqual('');
      expect(normalized.serverVersion).assertEqual(0);
      expect(normalized.serverRevision).assertEqual(0);
      expect(normalized.conflictJson).assertEqual('');
      expect(normalized.dirty).assertTrue();
    });

    it('keepsFilterMetadataReferencesConsistent', 0, () => {
      const projects = [new TaskProject('inbox', '收集箱'), new TaskProject('p1', '项目')];
      const categories = [new TaskCategory('life', '生活', '#27AE60', ''), new TaskCategory('c1', '分类', '#000000', '')];
      const tags = [new TaskTag('t1', 'p1', '标签')];
      const valid = new SavedTaskFilter(
        'f1',
        '有效',
        new TaskFilterCriteria('p1', 'c1', 't1', 'all', TaskFilterDateScope.all, false)
      );
      const invalid = new SavedTaskFilter(
        'f2',
        '回退',
        new TaskFilterCriteria('missing', 'missing', 'missing', 'all', TaskFilterDateScope.all, false)
      );
      const sanitizedValid = sanitizeImportedFilter(valid, projects, categories, tags, 1000);
      const sanitizedInvalid = sanitizeImportedFilter(invalid, projects, categories, tags, 1000);
      expect(sanitizedValid.criteria.projectId).assertEqual('p1');
      expect(sanitizedValid.criteria.categoryId).assertEqual('c1');
      expect(sanitizedValid.criteria.tagId).assertEqual('t1');
      expect(sanitizedInvalid.criteria.projectId).assertEqual('all');
      expect(sanitizedInvalid.criteria.categoryId).assertEqual('all');
      expect(sanitizedInvalid.criteria.tagId).assertEqual('all');
    });

    it('preservesProjectFoldersAndTaskTimezone', 0, () => {
      const json = encodeTaskBackup(sampleSnapshot(), '2026-11-17T12:00:00.000Z');
      const payload = decodeTaskBackup(json);
      const task = payload.tasks.find((item: Task) => item.id === 'task-1') as Task;
      expect(task.timezone).assertEqual('Asia/Tokyo');
      expect(task.allDay).assertFalse();
      const project = payload.projects.find((item: BackupProject) => item.id === 'project-work');
      expect(project === undefined ? -1 : project.sort).assertEqual(2);
      expect(project === undefined ? '' : project.folderId).assertEqual('folder-a');
      expect(payload.projectFolders.length).assertEqual(1);
      expect(payload.projectFolders[0].name).assertEqual('工作文件夹');

      const plan = buildBackupMergePlan(payload, [], [], [], [], [], []);
      expect(plan.projectFolders.length).assertEqual(1);
      const plannedProject = plan.projects.find((item: BackupProject) => item.id === 'project-work');
      expect(plannedProject === undefined ? -1 : plannedProject.sort).assertEqual(2);
      expect(plannedProject === undefined ? '' : plannedProject.folderId).assertEqual('folder-a');
      const skipped = buildBackupMergePlan(payload, [], [], [], [], [], ['folder-a']);
      expect(skipped.projectFolders.length).assertEqual(0);
      expect(skipped.skippedFolders).assertEqual(1);
    });

    it('neverWritesCredentialFieldsToBackup', 0, () => {
      const json = encodeTaskBackup(sampleSnapshot(), '2026-11-17T12:00:00.000Z');
      expect(json.indexOf('accessToken')).assertEqual(-1);
      expect(json.indexOf('authorization')).assertEqual(-1);
      expect(json.indexOf('password')).assertEqual(-1);
      expect(json.indexOf('secretAccessKey')).assertEqual(-1);
      expect(json.indexOf('sessionToken')).assertEqual(-1);
    });
  });
}

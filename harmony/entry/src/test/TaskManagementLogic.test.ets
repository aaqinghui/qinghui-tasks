import { describe, expect, it } from '@ohos/hypium';
import {
  Task,
  TaskCategory,
  TaskProject,
  TaskTag
} from '../main/ets/data/TaskModels';
import {
  categoryUsageCount,
  groupTagsByProject,
  hasDuplicateName,
  normalizeMetadataName,
  projectCanArchive,
  projectCanRename,
  removeTagFromTask,
  tagUsageCount,
  taskReferencesTag
} from '../main/ets/data/TaskManagementLogic';

function task(id: string, categoryId: string = 'life'): Task {
  const item = new Task(id, id, '', 'inbox', categoryId, '2026-11-18', '');
  item.version = 3;
  item.dirty = false;
  return item;
}

class TestRepeatInstance {
  tagIds: string[] = [];
}

class TestRepeatConfig {
  enabled: boolean = true;
  type: string = 'daily';
  instances: Record<string, TestRepeatInstance> = {};
}

export default function taskManagementLogicTest() {
  describe('TaskManagementLogic', () => {
    it('protectsInboxFromRenameAndArchive', 0, () => {
      const inbox = new TaskProject('inbox', '收集箱');
      const project = new TaskProject('project-a', '工作');
      expect(projectCanRename(inbox)).assertFalse();
      expect(projectCanArchive(inbox)).assertFalse();
      expect(projectCanRename(project)).assertTrue();
      expect(projectCanArchive(project)).assertTrue();
    });

    it('countsCategoryReferencesAndIgnoresDeletedTasks', 0, () => {
      const first = task('first', 'work');
      const second = task('second', 'work');
      const deleted = task('deleted', 'work');
      deleted.deleted = true;
      expect(categoryUsageCount([first, second, deleted], 'work')).assertEqual(2);
      expect(categoryUsageCount([first, second, deleted], 'life')).assertEqual(0);
    });

    it('cleansBaseAndRepeatInstanceTagReferences', 0, () => {
      const item = task('repeat');
      item.tagIds = ['tag-a', 'tag-b'];
      const config = new TestRepeatConfig();
      const instance = new TestRepeatInstance();
      instance.tagIds = ['tag-a', 'tag-c'];
      config.instances['2026-11-18'] = instance;
      item.repeatJson = JSON.stringify(config);
      expect(taskReferencesTag(item, 'tag-a')).assertTrue();
      expect(tagUsageCount([item], 'tag-a')).assertEqual(1);
      const result = removeTagFromTask(item, 'tag-a', 5000);
      expect(result.changed).assertTrue();
      expect(result.task.tagIds.join(',')).assertEqual('tag-b');
      expect(result.task.version).assertEqual(4);
      expect(result.task.updatedAt).assertEqual(5000);
      expect(result.task.dirty).assertTrue();
      expect(result.task.deleted).assertFalse();
      expect(result.task.repeatJson.indexOf('tag-a') < 0).assertTrue();
      expect(taskReferencesTag(result.task, 'tag-a')).assertFalse();
    });

    it('leavesUnrelatedTasksUntouched', 0, () => {
      const item = task('plain');
      item.tagIds = ['tag-b'];
      const result = removeTagFromTask(item, 'tag-a', 5000);
      expect(result.changed).assertFalse();
      expect(result.task.version).assertEqual(3);
      expect(result.task.dirty).assertFalse();
    });

    it('normalizesAndDetectsDuplicateMetadataNames', 0, () => {
      expect(normalizeMetadataName('  工作   清单  ')).assertEqual('工作 清单');
      expect(hasDuplicateName(['工作', '生活'], ' 工作 ')).assertTrue();
      expect(hasDuplicateName(['工作', '生活'], '生活', 'life', ['work', 'life'])).assertFalse();
      expect(hasDuplicateName(['工作', '生活'], '学习')).assertFalse();
    });

    it('groupsTagsByProjectWithInboxFirst', 0, () => {
      const projects = [
        new TaskProject('project-z', '工作'),
        new TaskProject('inbox', '收集箱'),
        new TaskProject('project-a', '生活')
      ];
      const tags = [
        new TaskTag('tag-z', 'project-z', '回复'),
        new TaskTag('tag-a', 'project-a', '家庭'),
        new TaskTag('tag-i', 'inbox', '稍后')
      ];
      const groups = groupTagsByProject(projects, tags);
      expect(groups[0].project.id).assertEqual('inbox');
      expect(groups[0].tags[0].name).assertEqual('稍后');
      expect(groups.some((group) =>
        group.project.id === 'project-a' && group.tags[0].name === '家庭')).assertTrue();
      expect(groups.some((group) =>
        group.project.id === 'project-z' && group.tags[0].name === '回复')).assertTrue();
    });

    it('supportsCategoryColorAndIconPayloadShape', 0, () => {
      const category = new TaskCategory(
        'category-a',
        '学习',
        '#0F7C83',
        '📖',
        100
      );
      expect(category.color).assertEqual('#0F7C83');
      expect(category.icon).assertEqual('📖');
    });
  });
}

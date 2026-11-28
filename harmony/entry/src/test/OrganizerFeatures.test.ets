import { describe, expect, it } from '@ohos/hypium';
import { BackupSnapshot, decodeTaskBackup, encodeTaskBackup } from '../main/ets/data/TaskBackup';
import {
  calendarSearchDates, CurrentTaskSearchScope, filterTaskListsAndTags, projectCalendarSearchTasks,
  matchTaskText, searchAllLists, searchExternalCalendarEvents
} from '../main/ets/data/GlobalSearchLogic';
import { CalendarViewMode } from '../main/ets/data/CalendarViewLogic';
import { ExternalCalendarEvent, ExternalEventWindow } from '../main/ets/data/ExternalCalendarModels';
import { buildListTemplate, defaultTemplateDate, instantiateListTemplate } from '../main/ets/data/ListTemplateLogic';
import { DayPlanData, ListTemplateData, BoardColumnsData, OrganizerEntity, OrganizerKind } from '../main/ets/data/OrganizerModels';
import { withRepeatBoardChange, repeatOccurrence } from '../main/ets/data/RepeatProjection';
import { buildBoardGroups, BOARD_COMPLETED } from '../main/ets/data/TaskBoardLogic';
import { decodeChecklistItems } from '../main/ets/data/TaskJson';
import { taskFromApiJson, taskToApiJson } from '../main/ets/data/TaskHttpMapper';
import { Task, TaskProject, TaskTag } from '../main/ets/data/TaskModels';

export default function organizerFeaturesTest() {
  describe('OrganizerFeatures', () => {
    it('searches tasks lists and tags independently, skipping deleted tasks', 0, () => {
      const work = new TaskProject('work', '出差清单');
      const active = new Task('a', '出差订票', '', work.id);
      const deleted = new Task('d', '出差已删除', '', work.id);
      deleted.deleted = true;
      const result = searchAllLists([active, deleted], [work],
        [new TaskTag('one', work.id, '出差'), new TaskTag('gone', 'missing', '出差')], '　出差 ');
      expect(result.count()).assertEqual(3);
      expect(result.tasks[0].projectId).assertEqual(work.id);
      expect(result.tags[0].id).assertEqual('one');
    });

    it('matches task metadata in search while keeping results tied to their list', 0, () => {
      const work = new TaskProject('work', '工作清单');
      const other = new TaskProject('other', '其他清单');
      const target = new Task('task', '普通任务', '', work.id);
      target.url = 'https://example.invalid/qhxurlunique';
      target.checklistJson = '[{"id":"hidden-check-id","title":"qhxcheckunique","completed":false}]';
      target.tagIds = ['shared-tag', 'foreign-tag'];
      target.kanbanStatus = 'work__custom-column';
      const elsewhere = new Task('other-task', '另一普通任务', '', other.id);
      elsewhere.tagIds = ['shared-tag'];
      elsewhere.kanbanStatus = 'custom-column';
      const defaults = new Task('defaults', '默认列任务', '', other.id);
      defaults.kanbanStatus = 'doing';
      const configuredDefaults = new Task('configured-default', '有自定义列的默认任务', '', work.id);
      configuredDefaults.kanbanStatus = 'short_term';
      const unassigned = new Task('unassigned', '无状态任务', '', other.id);
      const tags = [
        new TaskTag('shared-tag', work.id, 'qhxtagunique'),
        new TaskTag('foreign-tag', other.id, '外部标签词'),
        new TaskTag('shared-tag', other.id, '另一标签'),
      ];
      const columns: BoardColumnsData = {
        columns: [{ id: 'custom-column', name: 'qhxstatusunique', color: '', icon: '', sort: 0, isFixed: false }]
      };
      const layout: OrganizerEntity = {
        kind: OrganizerKind.boardColumns, id: work.id, version: 1, modifiedAt: 1, data: columns
      };
      const tasks = [target, elsewhere, defaults, configuredDefaults, unassigned];
      const projects = [work, other];
      for (const query of ['qhxurlunique', 'qhxcheckunique', 'qhxtagunique', 'qhxstatusunique']) {
        expect(searchAllLists(tasks, projects, tags, `  ${query.toUpperCase()}  `, [layout]).tasks
          .map((task: Task) => task.id).join(',')).assertEqual('task');
        expect(matchTaskText(tasks, query, tags, [layout]).map((task: Task) => task.id).join(',')).assertEqual('task');
      }
      for (const query of ['hidden-check-id', 'custom-column', '外部标签词']) {
        expect(searchAllLists(tasks, projects, tags, query, [layout]).tasks.length).assertEqual(0);
      }
      expect(searchAllLists(tasks, projects, tags, '进行中', [layout]).tasks[0].id).assertEqual('defaults');
      expect(searchAllLists(tasks, projects, tags, '短期', [layout]).tasks[0].id).assertEqual('configured-default');
      expect(matchTaskText(tasks, '默认（进行中）', tags, [layout])[0].id).assertEqual('unassigned');
      expect(searchAllLists(tasks, projects, tags, 'qhxtagunique', [layout]).tags[0].projectId).assertEqual(work.id);
    });

    it('orders global search tasks by completion then newest update', 0, () => {
      const newer = new Task('new', '共同词', '', 'work');
      newer.updatedAt = 2;
      const older = new Task('old', '共同词', '', 'work', 'life', '2026-11-26');
      older.updatedAt = 1;
      const completed = new Task('done', '共同词', '', 'work', 'life', '2026-11-25');
      completed.completed = true;
      completed.updatedAt = 3;
      const completedOlder = new Task('done-old', '共同词', '', 'work', 'life', '2026-11-24');
      completedOlder.completed = true;
      completedOlder.updatedAt = 1;
      const ids = searchAllLists([older, completedOlder, completed, newer], [], [], '共同词').tasks
        .map((task: Task) => task.id).join(',');
      expect(ids).assertEqual('new,old,done,done-old');
    });

    it('keeps the opening calendar date and filters for scoped search', 0, () => {
      const crossDay = new Task('cross', '青竹跨日任务', '', 'work', 'life', '2026-11-26');
      crossDay.endDate = '2026-11-27';
      crossDay.tagIds = ['field'];
      const future = new Task('future', '青竹以后完成', '', 'work', 'life', '2026-12-08');
      future.tagIds = ['field'];
      const elsewhere = new Task('other', '青竹另一清单', '', 'inbox', 'life', '2026-11-27');
      elsewhere.tagIds = ['field'];
      const done = new Task('done', '青竹已完成', '', 'work', 'life', '2026-11-27');
      done.tagIds = ['field'];
      done.completed = true;
      const dates = calendarSearchDates(CalendarViewMode.month, '2026-11-27', '2026-11', '2026-11-27');
      const scope = new CurrentTaskSearchScope((tasks: Task[]): Task[] =>
        projectCalendarSearchTasks(filterTaskListsAndTags(tasks, 'work', 'field'), dates, 'life', true));
      const tasks = [crossDay, future, elsewhere, done];
      const current = scope.match(scope.project(tasks, [], []), ' 青竹 ');
      expect(current.map((task: Task) => task.id).join(',')).assertEqual('cross');
      expect(searchAllLists(tasks, [], [], ' 青竹以后 ').tasks[0].id).assertEqual('future');
      const week = calendarSearchDates(CalendarViewMode.week, '2026-11-26', '2026-11', '');
      expect(week[0]).assertEqual('2026-11-23');
      expect(week[week.length - 1]).assertEqual('2026-11-29');
    });

    it('matches a read-only calendar event by title, calendar and source inside the date window', 0, () => {
      const event = new ExternalCalendarEvent();
      event.title = '合成例会';
      event.calendarName = '发布日历';
      event.sourceName = '本地订阅';
      event.startDate = '2026-11-25';
      event.endDate = '2026-11-26';
      const window = new ExternalEventWindow('2026-11-26', '2026-11-26');
      expect(searchExternalCalendarEvents([event], window, ' 例会 ').length).assertEqual(1);
      expect(searchExternalCalendarEvents([event], window, '发布').length).assertEqual(1);
      expect(searchExternalCalendarEvents([event], window, '订阅').length).assertEqual(1);
      expect(searchExternalCalendarEvents([event], new ExternalEventWindow('2026-11-27', '2026-11-27'),
        '例会').length).assertEqual(0);
    });

    it('copies parent child tasks, checklist titles and relative days with new IDs on each apply', 0, () => {
      const parent = new Task('parent', '出差准备', '备注', 'work', 'life', '2026-11-23', '09:00');
      parent.endDate = '2026-11-24';
      parent.endTime = '12:00';
      parent.deadlineDate = '2026-11-27';
      parent.checklistJson = '[{"id":"old","title":"打印","completed":true}]';
      parent.remindersJson = '["08:45"]';
      parent.completed = true;
      const child = new Task('child', '打印确认', '', 'work');
      child.parentId = parent.id;
      expect(defaultTemplateDate([child, parent], 'work', '2026-11-26')).assertEqual('2026-11-23');
      const template = buildListTemplate('模板', '2026-11-24', [child, parent], 'work');
      expect(template.items[0].startOffsetDays).assertEqual(-1);
      expect(template.items[1].parentKey).assertEqual(template.items[0].key);
      let sequence = 0;
      const allocate = (): string => { sequence += 1; return `new-${sequence}`; };
      const first = instantiateListTemplate(template, 'first', '2026-12-01', allocate, 1000);
      const second = instantiateListTemplate(template, 'second', '2026-12-01', allocate, 1001);
      expect(first[0].scheduleDate).assertEqual('2026-11-30');
      expect(first[0].endDate).assertEqual('2026-12-01');
      expect(first[0].deadlineDate).assertEqual('2026-12-04');
      expect(first[1].parentId).assertEqual(first[0].id);
      expect(first[0].completed).assertFalse();
      expect(second[0].id === first[0].id).assertFalse();
      const check = decodeChecklistItems(first[0].checklistJson)[0];
      expect(check.id === 'old').assertFalse();
      expect(check.completed).assertFalse();
      expect(check.title).assertEqual('打印');
    });

    it('uses custom column sort and real completion, preserving the old timestamp on repeat undo', 0, () => {
      const source: BoardColumnsData = {
        columns: [
          { id: 'waiting', name: '待回复', color: '#4772FA', icon: '', sort: 20, isFixed: false },
          { id: 'doing', name: '进行中', color: '#7EB5C4', icon: '', sort: 10, isFixed: true }
        ]
      };
      const task = new Task('a', '旧归档');
      task.kanbanStatus = 'waiting';
      task.completed = true;
      const groups = buildBoardGroups([task], source.columns);
      expect(groups[1].column.id).assertEqual('doing');
      expect(groups[2].column.name).assertEqual('待回复');
      expect(groups[3].column.id).assertEqual(BOARD_COMPLETED);
      expect(groups[3].tasks[0].id).assertEqual(task.id);

      const series = new Task('series', '固定日程', '', 'inbox', 'life', '2026-11-26');
      series.repeatJson = '{"enabled":true,"type":"daily"}';
      const done = withRepeatBoardChange(series, '2026-11-26', BOARD_COMPLETED, true, 1000);
      const moved = withRepeatBoardChange(done, '2026-11-26', 'waiting', false, 2000);
      const restored = withRepeatBoardChange(moved, '2026-11-26', '', false, 3000, done);
      const occurrence = repeatOccurrence(restored, '2026-11-26') as Task;
      expect(occurrence.completed).assertTrue();
      expect(occurrence.completedAt).assertEqual(1000);
    });

    it('keeps unrecognized board columns read-only until their metadata arrives', 0, () => {
      const task = taskFromApiJson({
        id: 'task', title: '原始列', projectId: 'work', kanbanColumnId: 'work__waiting__for_review'
      }, [], 1) as Task;
      expect(task.kanbanStatus).assertEqual('waiting__for_review');
      expect(taskToApiJson(task, [], 'synthetic-device').kanbanColumnId).assertEqual('waiting__for_review');
      const unloaded = buildBoardGroups([task], []);
      expect(unloaded[0].tasks.length).assertEqual(0);
      expect(unloaded[unloaded.length - 1].sourceOnly).assertTrue();
      expect(unloaded[unloaded.length - 1].column.id).assertEqual(task.kanbanStatus);
      const loaded = buildBoardGroups([task], [{
        id: 'waiting__for_review', name: '等待审核', color: '', icon: '', sort: 5, isFixed: false
      }]);
      expect(loaded[1].column.name).assertEqual('等待审核');
      expect(loaded[1].sourceOnly).assertFalse();
      expect(loaded[1].tasks[0].id).assertEqual(task.id);
    });

    it('round trips organization and actual completion in JSON backup', 0, () => {
      const task = new Task('t', '检查备份');
      task.completed = true;
      task.completedAt = 1795647600000;
      const plan: DayPlanData = { items: [{ taskId: task.id }] };
      const template: ListTemplateData = { name: '备份模板', items: [{ key: 't1', title: '事项' }] };
      const reset: BoardColumnsData = { columns: [] };
      const snapshot = new BackupSnapshot([task], [], [], [], [],
        [{ id: '2026-11-26', data: plan }], [{ id: 'template-a', data: template }],
        [{ id: 'inbox', data: reset }]);
      const encoded = encodeTaskBackup(snapshot);
      const root = JSON.parse(encoded) as Record<string, Object>;
      expect((root['organizer'] as Object[]).length).assertEqual(3);
      const imported = decodeTaskBackup(encoded);
      expect((imported.dayPlans[0].data as DayPlanData).items[0].taskId).assertEqual(task.id);
      expect((imported.listTemplates[0].data as ListTemplateData).name).assertEqual(template.name);
      expect((imported.boardColumns[0].data as BoardColumnsData).columns.length).assertEqual(0);
      expect(imported.tasks[0].completedAt).assertEqual(task.completedAt);
    });
  });
}

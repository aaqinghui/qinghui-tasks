import { describe, expect, it } from '@ohos/hypium';
import { Task, TaskView, TaskViewData } from '../main/ets/data/TaskModels';
import { applyTaskListSort, compareTaskOrder, concreteProjectId, planTaskReorder, TaskSortMode } from
  '../main/ets/data/TaskOrderLogic';
import { TaskEditChange } from '../main/ets/data/TaskBatchLogic';

function orderedTask(id: string, order: number = 0): Task {
  const task = new Task(id, id);
  task.sortOrder = order;
  return task;
}

function ids(tasks: Task[]): string {
  return tasks.map((task: Task) => task.id).join(',');
}

function afterDrop(tasks: Task[], changes: TaskEditChange[]): Task[] {
  return tasks.map((task: Task) => changes.find((change: TaskEditChange) => change.after.id === task.id)?.after ?? task)
    .sort(compareTaskOrder);
}

export default function taskOrderLogicTest() {
  describe('TaskOrderLogic', () => {
    it('keepsShortSortSummariesAndFullChoiceLabelsAligned', 0, () => {
      const summaries = TaskSortMode.values().map((mode: string) => TaskSortMode.summaryLabel(mode));
      expect(summaries.join(',')).assertEqual('日期,优先级,创建时间,标题,手动');
      expect(TaskSortMode.labels().join(',')).assertEqual('日期,优先级,创建时间,标题,手动排序');
    });

    it('sortsByCreationOrChineseTitleKeepingPinnedAndParentRows', 0, () => {
      const older = orderedTask('old'); older.title = '北京'; older.createdAt = 100;
      const newer = orderedTask('new'); newer.title = '上海'; newer.createdAt = 200;
      const child = orderedTask('child'); child.title = '安'; child.parentId = 'new'; child.createdAt = 300;
      const legacy = orderedTask('unknown'); legacy.title = '深圳'; legacy.updatedAt = 900;
      const pinned = orderedTask('pinned'); pinned.title = '重庆'; pinned.pinned = true;
      const data = new TaskViewData(); data.current = [legacy, newer, child, older, pinned];
      applyTaskListSort(data, TaskSortMode.created);
      expect(ids(data.current)).assertEqual('pinned,new,child,old,unknown');
      applyTaskListSort(data, TaskSortMode.title);
      expect(ids(data.current)).assertEqual('pinned,old,new,child,unknown');
    });

    it('matchesSharedOrderVectorAndUsesUtf16Ties', 0, () => {
      const vector = [orderedTask('a', 2048), orderedTask('b'), orderedTask('c', 1024)];
      expect(ids(vector.sort(compareTaskOrder))).assertEqual('c,a,b');
      const ties = [
        orderedTask('a', 8), orderedTask('A', 8), orderedTask('😀', 8), orderedTask('\uE000', 8),
        orderedTask('é'), orderedTask('e'), orderedTask('legacy', -2)
      ];
      expect(ids(ties.sort(compareTaskOrder))).assertEqual('legacy,A,a,😀,\uE000,e,é');
    });

    it('sorts children and recurrence with workspace context excluded by the current filter', 0, () => {
      const parent = orderedTask('parent'); parent.createdAt = 80;
      const child = orderedTask('child'); child.parentId = parent.id; child.createdAt = 300;
      const series = orderedTask('series'); series.pinned = true;
      const occurrence = orderedTask('occurrence'); occurrence.repeatSeriesId = series.id;
      const independent = orderedTask('independent'); independent.createdAt = 120;
      const data = new TaskViewData(); data.current = [child, independent, occurrence];

      applyTaskListSort(data, TaskSortMode.created, [parent, child, series, independent]);

      expect(ids(data.current)).assertEqual('occurrence,independent,child');
    });

    it('keepsPinParentAndCompletionGroups', 0, () => {
      const data = new TaskViewData();
      const pinned = orderedTask('pinned');
      pinned.pinned = true;
      const parent = orderedTask('parent', 2048);
      const zero = orderedTask('zero');
      const childEarly = orderedTask('sorted-child', 1);
      childEarly.parentId = parent.id;
      const childLate = orderedTask('unsorted-child');
      childLate.parentId = parent.id;
      const done = orderedTask('done', 1);
      done.completed = true;
      done.parentId = parent.id;
      data.current = [zero, parent, pinned, childLate, childEarly];
      data.completed = [done];
      applyTaskListSort(data, TaskSortMode.manual);
      expect(ids(data.current)).assertEqual('pinned,parent,sorted-child,unsorted-child,zero');
      expect(ids(data.completed)).assertEqual('done');
      expect(data.taskDepths.get(childEarly.id)).assertEqual(1);
      expect(data.reorderableIds.has(pinned.id)).assertFalse();
      expect(data.reorderableIds.has(childEarly.id)).assertTrue();
      expect(planTaskReorder(data.current, childEarly.id, zero.id, false, 100).length).assertEqual(0);
      expect(concreteProjectId(TaskView.inboxView())).assertEqual('inbox');
      expect(concreteProjectId(TaskView.todayView())).assertEqual('');
    });

    it('placesCrossGroupChildrenInTheirOwnSectionAndKeepsParentIds', 0, () => {
      const data = new TaskViewData();
      const a = orderedTask('a', 1024);
      const parent = orderedTask('p', 2048);
      const pinnedChild = orderedTask('c');
      pinnedChild.parentId = parent.id;
      pinnedChild.pinned = true;
      const completedChild = orderedTask('done');
      completedChild.parentId = parent.id;
      completedChild.completed = true;
      data.current = [parent, pinnedChild, a];
      data.completed = [completedChild];

      applyTaskListSort(data, TaskSortMode.manual);

      expect(ids(data.current)).assertEqual('c,a,p');
      expect(ids(data.completed)).assertEqual('done');
      expect(data.taskDepths.has(pinnedChild.id)).assertFalse();
      expect(data.taskDepths.has(completedChild.id)).assertFalse();
      expect(pinnedChild.parentId).assertEqual('p');
      expect(completedChild.parentId).assertEqual('p');
    });

    it('updatesOnlyDraggedTaskWhenSpaceExists', 0, () => {
      const tasks = [orderedTask('a', 1024), orderedTask('b', 3072), orderedTask('c')];
      const changes = planTaskReorder(tasks, 'c', 'b', true, 100);
      expect(changes.length).assertEqual(1);
      expect(changes[0].after.id).assertEqual('c');
      expect(changes[0].after.sortOrder).assertEqual(2048);
      expect(changes[0].after.version).assertEqual(2);
      expect(changes[0].after.dirty).assertTrue();
      expect(ids(afterDrop(tasks, changes))).assertEqual('a,c,b');
      expect(planTaskReorder(tasks, 'b', 'a', false, 100).length).assertEqual(0);
    });

    it('compactsExhaustedGapsOrUnrankedTailWithoutWritingOtherGroups', 0, () => {
      const tasks = [orderedTask('a', 1024), orderedTask('b', 1025), orderedTask('c'), orderedTask('d')];
      const pinned = orderedTask('p');
      pinned.pinned = true;
      const changes = planTaskReorder(tasks.concat([pinned]), 'd', 'b', true, 100);
      expect(changes.some((change: TaskEditChange) => change.after.id === 'p' || change.after.id === 'a'))
        .assertFalse();
      expect(ids(afterDrop(tasks, changes))).assertEqual('a,d,b,c');

      const zeros = [orderedTask('a'), orderedTask('b'), orderedTask('c')];
      const first = planTaskReorder(zeros, 'a', 'c', false, 100);
      expect(ids(afterDrop(zeros, first))).assertEqual('b,c,a');
      expect(first[2].after.sortOrder).assertEqual(3072);
    });

    it('keepsNewValuesSafeNearIntegerLimit', 0, () => {
      const nearLimit = [orderedTask('first', Number.MAX_SAFE_INTEGER - 1), orderedTask('second')];
      const third = orderedTask('third');
      const atLimit = planTaskReorder(nearLimit.concat([third]), 'third', 'first', false, 100);
      expect(atLimit[0].after.sortOrder).assertEqual(Number.MAX_SAFE_INTEGER);
      const exhausted = [orderedTask('first', Number.MAX_SAFE_INTEGER), orderedTask('second'), third];
      const compacted = planTaskReorder(exhausted, 'third', 'first', false, 100);
      expect(compacted.every((change: TaskEditChange) =>
        change.after.sortOrder > 0 && Number.isSafeInteger(change.after.sortOrder))).assertTrue();
      expect(ids(afterDrop(exhausted, compacted))).assertEqual('first,third,second');
    });
  });
}

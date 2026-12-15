// Runs the shared behavior vectors (design/parity/behavior-vectors.json) against the
// Harmony implementation. Android runs the same vectors; a failing case means one platform
// diverged from the shared contract.
import { describe, expect, it } from '@ohos/hypium';
import { Task, TaskPriority, TaskView, TaskViewData } from '../main/ets/data/TaskModels';
import { buildTaskViewData } from '../main/ets/data/TaskLogic';
import {
  addDaysIso,
  repeatOccurrences
} from '../main/ets/data/RepeatProjection';
import { matrixQuadrant, projectMatrixOccurrences } from '../main/ets/data/CalendarMatrixLogic';
import {
  calendarAgendaDateLabel,
  todayDisplay
} from '../main/ets/data/CalendarViewLogic';
import { parseQuickAdd } from '../main/ets/data/QuickAddParser';
import { TaskFilterCriteria, matchesTaskFilter } from '../main/ets/data/TaskFilterLogic';
import { applyTaskListSort, TaskSortMode } from '../main/ets/data/TaskOrderLogic';
import {
  BEHAVIOR_FIXTURE_JSON,
  BEHAVIOR_SOURCE_PATH,
  BEHAVIOR_VECTORS_JSON
} from './generated/BehaviorVectorsData';

interface QuickAddExpected {
  title: string;
  dueDate: string | null;
  reminderTime: string | null;
  priority: string;
  tagNames: string[];
  projectName: string | null;
  advanceIgnored?: boolean;
}

interface QuickAddVector {
  id: string;
  input: string;
  baseDate?: string;
  expected: QuickAddExpected;
}

interface RepeatVectorTask {
  id: string;
  title: string;
  dueDate: string;
  dueTime?: string;
  repeat: Object;
}

interface RepeatExpected {
  occurrenceDates: string[];
  instanceDates: string[];
  titles?: string[];
  completedDates: string[];
}

interface RepeatWindow {
  start: string;
  end: string;
}

interface RepeatVector {
  id: string;
  task: RepeatVectorTask;
  window: RepeatWindow;
  expected: RepeatExpected;
}

interface MatrixVector {
  id: string;
  referenceDate: string;
  priority: string;
  dueOffsetDays: number | null;
  completed: boolean;
  repeat?: Object;
  expectedQuadrant: string;
}

interface ViewExpected {
  overdue?: number;
  active?: number;
  completed?: number;
  ImportantUrgent?: number;
  ImportantNotUrgent?: number;
  NotImportantUrgent?: number;
  NotImportantNotUrgent?: number;
}

interface ViewVector {
  id: string;
  fixture: string;
  screen: string;
  baseDate: string;
  expected: ViewExpected;
}

interface DateLabelVector {
  id: string;
  function: string;
  date: string;
  baseDate?: string;
  expected: string;
}

interface FilterTaskVector {
  projectId?: string;
  categoryId?: string;
  tagIds?: string[];
  priority?: string;
  completed?: boolean;
  deleted?: boolean;
  scheduleDate?: string;
  endDate?: string;
  kanbanStatus?: string;
}

interface FilterCriteriaVector {
  projectId?: string;
  categoryId?: string;
  tagId?: string;
  priority?: string;
  dateScope?: string;
  includeCompleted?: boolean;
}

interface FilterVector {
  id: string;
  today: string;
  task: FilterTaskVector;
  criteria: FilterCriteriaVector;
  expected: boolean;
}

interface SortingTaskVector {
  id: string;
  title: string;
  dueDate?: string;
  dueTime?: string;
  endDate?: string;
  priority?: string;
  pinned?: boolean;
  createdAt?: number;
  completed?: boolean;
}

interface SortingVector {
  id: string;
  mode: string;
  tasks: SortingTaskVector[];
  expectedIds: string[];
}

interface PullVectorId {
  id: string;
}

interface BehaviorVectorsFile {
  version: number;
  baseDate: string;
  quickAdd: QuickAddVector[];
  repeat: RepeatVector[];
  matrix: MatrixVector[];
  views: ViewVector[];
  dateLabels: DateLabelVector[];
  filters: FilterVector[];
  sorting: SortingVector[];
  syncPull: PullVectorId[];
}

interface FixtureTask {
  id: string;
  title: string;
  note?: string;
  projectId?: string;
  categoryId?: string;
  dueOffsetDays?: number | null;
  time?: string;
  priority?: string;
  completed?: boolean;
}

interface FixtureFile {
  tasks: FixtureTask[];
  screens: Record<string, string[]>;
}

interface QuickAddActual {
  title: string;
  dueDate: string | null;
  reminderTime: string | null;
  priority: string;
  tagNames: string[];
  projectName: string | null;
  advanceIgnored: boolean;
}

class MatrixCounts {
  ImportantUrgent: number = 0;
  ImportantNotUrgent: number = 0;
  NotImportantUrgent: number = 0;
  NotImportantNotUrgent: number = 0;
}

const ROOT: BehaviorVectorsFile = JSON.parse(BEHAVIOR_VECTORS_JSON) as BehaviorVectorsFile;
const FIXTURE: FixtureFile = JSON.parse(BEHAVIOR_FIXTURE_JSON) as FixtureFile;

function nullable(value: string): string | null {
  return value.length === 0 ? null : value;
}

function matrixWireName(value: string): string {
  if (value === 'importantUrgent') {
    return 'ImportantUrgent';
  }
  if (value === 'importantNotUrgent') {
    return 'ImportantNotUrgent';
  }
  if (value === 'notImportantUrgent') {
    return 'NotImportantUrgent';
  }
  return 'NotImportantNotUrgent';
}

function matrixTask(
  id: string,
  referenceDate: string,
  offset: number | null,
  priority: string,
  completed: boolean
): Task {
  const task = new Task(
    id,
    id,
    '',
    'inbox',
    'life',
    offset === null ? '' : addDaysIso(referenceDate, offset),
    '',
    priority
  );
  task.completed = completed;
  return task;
}

function fixtureTasks(vector: ViewVector): Task[] {
  const tasksById: Record<string, FixtureTask> = {};
  FIXTURE.tasks.forEach((item: FixtureTask) => {
    tasksById[item.id] = item;
  });
  const ids = FIXTURE.screens[vector.screen];
  return ids.map((id: string): Task => {
    const item = tasksById[id];
    const offset = item.dueOffsetDays === undefined ? null : item.dueOffsetDays;
    const task = new Task(
      item.id,
      item.title,
      item.note === undefined ? '' : item.note,
      item.projectId === undefined ? 'inbox' : item.projectId,
      item.categoryId === undefined ? 'life' : item.categoryId,
      offset === null ? '' : addDaysIso(vector.baseDate, offset),
      item.time === undefined ? '' : item.time,
      item.priority === undefined ? TaskPriority.none : item.priority
    );
    task.completed = item.completed === true;
    return task;
  });
}

function actualQuickAdd(vector: QuickAddVector): QuickAddActual {
  const parsed = parseQuickAdd(
    vector.input,
    vector.baseDate === undefined ? ROOT.baseDate : vector.baseDate
  );
  return {
    title: parsed.title,
    dueDate: nullable(parsed.dueDate),
    reminderTime: nullable(parsed.reminderTime),
    priority: parsed.priority,
    tagNames: parsed.tagNames,
    projectName: nullable(parsed.projectName),
    advanceIgnored: parsed.advanceIgnored
  };
}

function missingIds(expected: string[], actual: string[]): string[] {
  return expected.filter((id: string) => actual.indexOf(id) < 0);
}

function extraIds(expected: string[], actual: string[]): string[] {
  return actual.filter((id: string) => expected.indexOf(id) < 0);
}

function incrementMatrixCount(counts: MatrixCounts, name: string): void {
  if (name === 'ImportantUrgent') {
    counts.ImportantUrgent += 1;
  } else if (name === 'ImportantNotUrgent') {
    counts.ImportantNotUrgent += 1;
  } else if (name === 'NotImportantUrgent') {
    counts.NotImportantUrgent += 1;
  } else {
    counts.NotImportantNotUrgent += 1;
  }
}

export default function behaviorVectorsTest() {
  describe('BehaviorVectors', () => {
    it('loadsStableSharedVectorInventory', 0, () => {
      expect(BEHAVIOR_SOURCE_PATH).assertEqual('design/parity/behavior-vectors.json');
      expect(ROOT.version).assertEqual(1);
      expect(ROOT.quickAdd.length).assertEqual(34);
      expect(ROOT.repeat.length).assertEqual(6);
      expect(ROOT.matrix.length).assertEqual(6);
      expect(ROOT.views.length).assertEqual(2);
      expect(ROOT.dateLabels.length).assertEqual(6);
      expect(ROOT.filters.length).assertEqual(13);
      expect(ROOT.sorting.length).assertEqual(7);
      const ids: string[] = [];
      ROOT.quickAdd.map((item: QuickAddVector) => item.id).forEach((id: string) => ids.push(id));
      ROOT.repeat.map((item: RepeatVector) => item.id).forEach((id: string) => ids.push(id));
      ROOT.matrix.map((item: MatrixVector) => item.id).forEach((id: string) => ids.push(id));
      ROOT.views.map((item: ViewVector) => item.id).forEach((id: string) => ids.push(id));
      ROOT.dateLabels.map((item: DateLabelVector) => item.id).forEach((id: string) => ids.push(id));
      ROOT.filters.map((item: FilterVector) => item.id).forEach((id: string) => ids.push(id));
      ROOT.sorting.map((item: SortingVector) => item.id).forEach((id: string) => ids.push(id));
      ROOT.syncPull.forEach((item: PullVectorId) => { ids.push(item.id); });
      expect(ids.length).assertEqual(86);
      expect(new Set<string>(ids).size).assertEqual(86);
    });

    it('matchesQuickAddVectorsThroughProductionParser', 0, () => {
      ROOT.quickAdd.forEach((vector: QuickAddVector) => {
        const actual = actualQuickAdd(vector);
        const expected = vector.expected;
        expect(actual.title).assertEqual(expected.title);
        expect(actual.dueDate).assertEqual(expected.dueDate);
        expect(actual.reminderTime).assertEqual(expected.reminderTime);
        expect(actual.priority).assertEqual(expected.priority);
        expect(actual.tagNames.join('\u0001')).assertEqual(expected.tagNames.join('\u0001'));
        expect(actual.projectName).assertEqual(expected.projectName);
        expect(actual.advanceIgnored).assertEqual(expected.advanceIgnored === true);
      });
    });

    it('matchesRepeatVectorsThroughProductionProjection', 0, () => {
      ROOT.repeat.forEach((vector: RepeatVector) => {
        const item = vector.task;
        const task = new Task(
          item.id,
          item.title,
          '',
          'inbox',
          'life',
          item.dueDate,
          item.dueTime === undefined ? '' : item.dueTime,
          TaskPriority.none
        );
        task.repeatJson = JSON.stringify(item.repeat);
        const occurrences = repeatOccurrences(
          task,
          vector.window.start,
          vector.window.end
        );
        const expected = vector.expected;
        expect(occurrences.map((value: Task) => value.scheduleDate).join('\u0001'))
          .assertEqual(expected.occurrenceDates.join('\u0001'));
        expect(occurrences.map((value: Task) => value.repeatInstanceDate).join('\u0001'))
          .assertEqual(expected.instanceDates.join('\u0001'));
        expect(occurrences.filter((value: Task) => value.completed)
          .map((value: Task) => value.repeatInstanceDate).join('\u0001'))
          .assertEqual(expected.completedDates.join('\u0001'));
        if (expected.titles !== undefined) {
          expect(occurrences.map((value: Task) => value.title).join('\u0001'))
            .assertEqual(expected.titles.join('\u0001'));
        }
      });
    });

    it('matchesMatrixVectorsAndUrgencyBoundary', 0, () => {
      ROOT.matrix.forEach((vector: MatrixVector) => {
        const task = matrixTask(
          vector.id,
          vector.referenceDate,
          vector.dueOffsetDays,
          vector.priority,
          vector.completed
        );
        if (vector.repeat !== undefined) { task.repeatJson = JSON.stringify(vector.repeat); }
        const candidate = vector.repeat === undefined ? task : projectMatrixOccurrences([task], vector.referenceDate)[0];
        expect(matrixWireName(matrixQuadrant(candidate, vector.referenceDate)))
          .assertEqual(vector.expectedQuadrant);
      });
      const boundary = ROOT.matrix.find((vector: MatrixVector) =>
        vector.id === 'matrix-urgency-boundary-day-4');
      expect(boundary === undefined).assertFalse();
      expect(boundary === undefined ? '' : boundary.expectedQuadrant)
        .assertEqual('NotImportantNotUrgent');
    });

    it('matchesFixtureViewCountsThroughProductionFunctions', 0, () => {
      ROOT.views.forEach((vector: ViewVector) => {
        const tasks = fixtureTasks(vector);
        const expected = vector.expected;
        if (vector.screen === 'today') {
          const view = buildTaskViewData(
            tasks,
            TaskView.todayView(),
            vector.baseDate
          );
          expect(view.overdue.length).assertEqual(expected.overdue);
          expect(view.current.length).assertEqual(expected.active);
          expect(view.completed.length).assertEqual(expected.completed);
        } else {
          const counts = new MatrixCounts();
          tasks.forEach((task: Task) => {
            incrementMatrixCount(
              counts,
              matrixWireName(matrixQuadrant(task, vector.baseDate))
            );
          });
          expect(counts.ImportantUrgent).assertEqual(expected.ImportantUrgent);
          expect(counts.ImportantNotUrgent).assertEqual(expected.ImportantNotUrgent);
          expect(counts.NotImportantUrgent).assertEqual(expected.NotImportantUrgent);
          expect(counts.NotImportantNotUrgent).assertEqual(expected.NotImportantNotUrgent);
        }
      });
    });

    it('matchesDateLabelsThroughProductionFormatting', 0, () => {
      ROOT.dateLabels.forEach((vector: DateLabelVector) => {
        const label = vector.function === 'calendarAgendaDateLabel'
          ? calendarAgendaDateLabel(
            vector.date,
            vector.baseDate === undefined ? ROOT.baseDate : vector.baseDate
          )
          : todayDisplay(vector.date);
        expect(label).assertEqual(vector.expected);
      });
    });

    it('matchesFilterVectorsThroughProductionCriteria', 0, () => {
      ROOT.filters.forEach((vector: FilterVector) => {
        const item = vector.task;
        const task = new Task(
          vector.id,
          vector.id,
          '',
          item.projectId === undefined ? 'inbox' : item.projectId,
          item.categoryId === undefined ? 'life' : item.categoryId,
          item.scheduleDate === undefined ? '' : item.scheduleDate,
          '',
          item.priority === undefined ? TaskPriority.none : item.priority
        );
        task.endDate = item.endDate === undefined ? '' : item.endDate;
        task.tagIds = item.tagIds === undefined ? [] : item.tagIds;
        task.completed = item.completed === true;
        task.deleted = item.deleted === true;
        task.kanbanStatus = item.kanbanStatus === undefined ? '' : item.kanbanStatus;
        const criteriaJson = vector.criteria;
        const criteria = new TaskFilterCriteria(
          criteriaJson.projectId === undefined ? 'all' : criteriaJson.projectId,
          criteriaJson.categoryId === undefined ? 'all' : criteriaJson.categoryId,
          criteriaJson.tagId === undefined ? 'all' : criteriaJson.tagId,
          criteriaJson.priority === undefined ? 'all' : criteriaJson.priority,
          criteriaJson.dateScope === undefined ? 'All' : criteriaJson.dateScope,
          criteriaJson.includeCompleted === true
        );
        expect(matchesTaskFilter(task, criteria, vector.today)).assertEqual(vector.expected);
      });
    });

    it('matchesSortingVectorsThroughProductionOrdering', 0, () => {
      ROOT.sorting.forEach((vector: SortingVector) => {
        const tasks = vector.tasks.map((item: SortingTaskVector): Task => {
          const task = new Task(
            item.id,
            item.title,
            '',
            'inbox',
            'life',
            item.dueDate === undefined ? '' : item.dueDate,
            item.dueTime === undefined ? '' : item.dueTime,
            item.priority === undefined ? TaskPriority.none : item.priority
          );
          task.endDate = item.endDate === undefined ? '' : item.endDate;
          task.createdAt = item.createdAt === undefined ? 0 : item.createdAt;
          task.pinned = item.pinned === true;
          task.completed = item.completed === true;
          return task;
        });
        const data = new TaskViewData();
        data.current = tasks;
        const mode = vector.mode === 'Priority'
          ? TaskSortMode.priority
          : (vector.mode === 'Title'
            ? TaskSortMode.title
            : (vector.mode === 'Created' ? TaskSortMode.created : TaskSortMode.date));
        applyTaskListSort(data, mode, tasks);
        expect(data.current.map((task: Task) => task.id).join('\u0001'))
          .assertEqual(vector.expectedIds.join('\u0001'));
      });
    });

    it('provesParserConsumesSharedInput', 0, () => {
      const mutated: BehaviorVectorsFile =
        JSON.parse(BEHAVIOR_VECTORS_JSON) as BehaviorVectorsFile;
      const vector = mutated.quickAdd[0];
      vector.input = `${vector.input} 已变体`;
      const parsed = parseQuickAdd(
        vector.input,
        vector.baseDate === undefined ? mutated.baseDate : vector.baseDate
      );
      expect(parsed.title).assertEqual(`${ROOT.quickAdd[0].expected.title} 已变体`);
    });

    it('detectsMissingExtraAndWrongComparatorFields', 0, () => {
      const expectedIds = ROOT.quickAdd.map((item: QuickAddVector) => item.id);
      const missing = expectedIds.slice(1);
      expect(missingIds(expectedIds, missing).length).assertEqual(1);
      const extra = expectedIds.slice();
      extra.push('quick-add-extra-vector');
      expect(extraIds(expectedIds, extra).length).assertEqual(1);
      const actual = actualQuickAdd(ROOT.quickAdd[0]);
      actual.title = '故意错误的标题';
      expect(actual.title === ROOT.quickAdd[0].expected.title).assertFalse();
    });
  });
}

#!/usr/bin/env node

import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import {
  copyFileSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync
} from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const SCRIPT_DIR = path.dirname(fileURLToPath(import.meta.url));
const HARMONY_ROOT = path.resolve(SCRIPT_DIR, '..');
const REPO_ROOT = path.resolve(HARMONY_ROOT, '..');
const SHARED_VECTORS = path.join(REPO_ROOT, 'design/parity/behavior-vectors.json');
const SHARED_FIXTURE = path.join(REPO_ROOT, 'design/parity/fixtures.json');
const DATA_DIR = path.join(HARMONY_ROOT, 'entry/src/main/ets/data');
const EVIDENCE_PATH = path.join(REPO_ROOT, 'docs/harmony/evidence/behavior-vectors.json');
const ADAPTER_PATH = path.join(
  HARMONY_ROOT,
  'entry/src/test/generated/BehaviorVectorsData.ets'
);
const PRODUCTION_MODULES = [
  'TaskModels',
  'TaskLogic',
  'RepeatProjection',
  'CalendarMatrixLogic',
  'CalendarViewLogic',
  'QuickAddParser'
];

function sha256(text) {
  return createHash('sha256').update(text).digest('hex');
}

function rewriteRelativeImports(filePath) {
  const source = readFileSync(filePath, 'utf8');
  const rewritten = source.replace(
    /from '\.\/([A-Za-z0-9_]+)'/g,
    "from './$1.ts'"
  );
  writeFileSync(filePath, rewritten);
}

function buildRunner(runnerPath) {
  const source = `
import { readFileSync } from 'node:fs';
import { Task, TaskPriority, TaskView } from './data/TaskModels.ts';
import { buildTaskViewData } from './data/TaskLogic.ts';
import { repeatOccurrences } from './data/RepeatProjection.ts';
import { matrixQuadrant } from './data/CalendarMatrixLogic.ts';
import { calendarAgendaDateLabel, todayDisplay } from './data/CalendarViewLogic.ts';
import { parseQuickAdd } from './data/QuickAddParser.ts';

const root = JSON.parse(readFileSync(process.env.QH_BEHAVIOR_VECTORS_PATH, 'utf8'));

function nullable(value) {
  return value.length === 0 ? null : value;
}

function matrixWireName(value) {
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

function fixtureTasks(vector) {
  const fixture = JSON.parse(readFileSync(
    process.env.QH_REPO_ROOT + '/' + vector.fixture,
    'utf8'
  ));
  const taskById = {};
  fixture.tasks.forEach((item) => {
    taskById[item.id] = item;
  });
  return fixture.screens[vector.screen].map((id) => {
    const item = taskById[id];
    const task = new Task(
      item.id,
      item.title,
      item.note || '',
      item.projectId || 'inbox',
      item.categoryId || 'life',
      item.dueOffsetDays === null || item.dueOffsetDays === undefined
        ? ''
        : new Date(Date.UTC(
          Number(vector.baseDate.substring(0, 4)),
          Number(vector.baseDate.substring(5, 7)) - 1,
          Number(vector.baseDate.substring(8, 10)) + item.dueOffsetDays
        )).toISOString().substring(0, 10),
      item.time || '',
      item.priority || TaskPriority.none
    );
    task.completed = item.completed === true;
    return task;
  });
}

const results = {
  quickAdd: root.quickAdd.map((vector) => {
    const parsed = parseQuickAdd(
      vector.input,
      vector.baseDate || root.baseDate
    );
    return {
      id: vector.id,
      actual: {
        title: parsed.title,
        dueDate: nullable(parsed.dueDate),
        reminderTime: nullable(parsed.reminderTime),
        priority: parsed.priority,
        tagNames: parsed.tagNames,
        projectName: nullable(parsed.projectName)
      }
    };
  }),
  repeat: root.repeat.map((vector) => {
    const item = vector.task;
    const task = new Task(
      item.id,
      item.title,
      '',
      'inbox',
      'life',
      item.dueDate,
      item.dueTime || '',
      TaskPriority.none
    );
    task.repeatJson = JSON.stringify(item.repeat);
    const occurrences = repeatOccurrences(
      task,
      vector.window.start,
      vector.window.end
    );
    return {
      id: vector.id,
      actual: {
        occurrenceDates: occurrences.map((occurrence) => occurrence.scheduleDate),
        instanceDates: occurrences.map((occurrence) => occurrence.repeatInstanceDate),
        titles: occurrences.map((occurrence) => occurrence.title),
        completedDates: occurrences
          .filter((occurrence) => occurrence.completed)
          .map((occurrence) => occurrence.repeatInstanceDate)
      }
    };
  }),
  matrix: root.matrix.map((vector) => {
    const task = new Task(
      vector.id,
      vector.id,
      '',
      'inbox',
      'life',
      vector.dueOffsetDays === null
        ? ''
        : new Date(Date.UTC(
          Number(vector.referenceDate.substring(0, 4)),
          Number(vector.referenceDate.substring(5, 7)) - 1,
          Number(vector.referenceDate.substring(8, 10)) + vector.dueOffsetDays
        )).toISOString().substring(0, 10),
      '',
      vector.priority
    );
    task.completed = vector.completed === true;
    return {
      id: vector.id,
      actual: {
        quadrant: matrixWireName(matrixQuadrant(task, vector.referenceDate))
      }
    };
  }),
  views: root.views.map((vector) => {
    const tasks = fixtureTasks(vector);
    let actual;
    if (vector.screen === 'today') {
      const view = buildTaskViewData(tasks, TaskView.todayView(), vector.baseDate);
      actual = {
        overdue: view.overdue.length,
        active: view.current.length,
        completed: view.completed.length
      };
    } else {
      actual = {
        ImportantUrgent: 0,
        ImportantNotUrgent: 0,
        NotImportantUrgent: 0,
        NotImportantNotUrgent: 0
      };
      tasks.forEach((task) => {
        actual[matrixWireName(matrixQuadrant(task, vector.baseDate))] += 1;
      });
    }
    return { id: vector.id, actual };
  }),
  dateLabels: root.dateLabels.map((vector) => {
    let label;
    if (vector.function === 'calendarAgendaDateLabel') {
      label = calendarAgendaDateLabel(vector.date, vector.baseDate);
    } else {
      label = todayDisplay(vector.date);
    }
    return { id: vector.id, actual: { label } };
  })
};

process.stdout.write(JSON.stringify({
  version: root.version,
  source: 'harmony-production-node-exporter',
  results
}, null, 2) + '\\n');
`;
  writeFileSync(runnerPath, source);
}

function writeAdapter(vectorsText) {
  const fixtureText = readFileSync(SHARED_FIXTURE, 'utf8');
  const adapter = `// Generated by harmony/scripts/export-behavior-vectors.mjs. Do not edit.
export const BEHAVIOR_SOURCE_PATH: string = 'design/parity/behavior-vectors.json';
export const BEHAVIOR_SOURCE_SHA256: string = '${sha256(vectorsText)}';
export const BEHAVIOR_VECTORS_JSON: string = ${JSON.stringify(vectorsText)};
export const BEHAVIOR_FIXTURE_PATH: string = 'design/parity/fixtures.json';
export const BEHAVIOR_FIXTURE_JSON: string = ${JSON.stringify(fixtureText)};
`;
  mkdirSync(path.dirname(ADAPTER_PATH), { recursive: true });
  writeFileSync(ADAPTER_PATH, adapter);
}

const tempRoot = mkdtempSync(path.join(tmpdir(), 'qh-behavior-vectors-'));
try {
  const tempData = path.join(tempRoot, 'data');
  mkdirSync(tempData);
  for (const moduleName of PRODUCTION_MODULES) {
    const target = path.join(tempData, `${moduleName}.ts`);
    copyFileSync(path.join(DATA_DIR, `${moduleName}.ets`), target);
    rewriteRelativeImports(target);
  }

  const runnerPath = path.join(tempRoot, 'runner.ts');
  buildRunner(runnerPath);
  const execution = spawnSync(
    process.execPath,
    ['--experimental-strip-types', '--no-warnings', runnerPath],
    {
      cwd: tempRoot,
      env: {
        ...process.env,
        QH_BEHAVIOR_VECTORS_PATH: SHARED_VECTORS,
        QH_REPO_ROOT: REPO_ROOT
      },
      encoding: 'utf8'
    }
  );
  if (execution.status !== 0) {
    process.stderr.write(execution.stderr || 'behavior vector exporter failed\n');
    process.exit(execution.status || 1);
  }

  mkdirSync(path.dirname(EVIDENCE_PATH), { recursive: true });
  writeFileSync(EVIDENCE_PATH, execution.stdout);
  writeAdapter(readFileSync(SHARED_VECTORS, 'utf8'));
  process.stdout.write(`Wrote ${path.relative(REPO_ROOT, EVIDENCE_PATH)}\n`);
  process.stdout.write(`Wrote ${path.relative(REPO_ROOT, ADAPTER_PATH)}\n`);
} finally {
  rmSync(tempRoot, { recursive: true, force: true });
}

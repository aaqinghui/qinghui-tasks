import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/data/sync/sync_pull_validation.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/local_date.dart';
import 'package:qinghui_tasks/domain/services/matrix.dart';
import 'package:qinghui_tasks/domain/services/quick_add_parser.dart';
import 'package:qinghui_tasks/domain/services/recurrence.dart';
import 'package:qinghui_tasks/domain/services/task_day_logic.dart';
import 'package:qinghui_tasks/domain/services/task_filter.dart';
import 'package:qinghui_tasks/domain/services/task_ordering.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';

void main() {
  final vectors =
      jsonDecode(File('design/parity/behavior-vectors.json').readAsStringSync())
          as Map<String, dynamic>;

  test('quickAdd vectors match the shared parser contract', () {
    for (final raw in vectors['quickAdd'] as List) {
      final vector = Map<String, dynamic>.from(raw as Map);
      final expected = Map<String, dynamic>.from(vector['expected'] as Map);
      final result = QuickAddParser.parse(
        vector['input'] as String,
        today: DateTime.parse(vector['baseDate'] as String),
      );
      final id = vector['id'];
      expect(result.title, expected['title'], reason: '$id title');
      expect(
        result.dueDate == null ? null : isoDate(result.dueDate!),
        expected['dueDate'],
        reason: '$id dueDate',
      );
      expect(
        result.reminderTimeMinutes == null
            ? null
            : formatWallTime(result.reminderTimeMinutes!),
        expected['reminderTime'],
        reason: '$id reminderTime',
      );
      expect(
        result.priority?.wireValue ?? TaskPriority.none.wireValue,
        expected['priority'],
        reason: '$id priority',
      );
      expect(result.labels, expected['tagNames'], reason: '$id tagNames');
      expect(
        result.projectName,
        expected['projectName'],
        reason: '$id project',
      );
      if (expected['advanceIgnored'] == true) {
        expect(result.advanceIgnored, isTrue, reason: '$id advanceIgnored');
      }
    }
  });

  test('repeat vectors match projection and instance identity', () {
    for (final raw in vectors['repeat'] as List) {
      final vector = Map<String, dynamic>.from(raw as Map);
      final taskJson = Map<String, dynamic>.from(vector['task'] as Map);
      final window = Map<String, dynamic>.from(vector['window'] as Map);
      final expected = Map<String, dynamic>.from(vector['expected'] as Map);
      final repeat = Map<String, dynamic>.from(taskJson['repeat'] as Map);
      final anchor = parseIsoDate(taskJson['dueDate'] as String)!;
      final task = Task(
        id: taskJson['id'] as String,
        title: taskJson['title'] as String,
        dueDate: anchor,
        repeatKind: TaskRepeatKind.fromWire(repeat['type'] as String?),
        repeatInterval: repeat['interval'] is num
            ? (repeat['interval'] as num).toInt()
            : 1,
        repeatConfig: repeat,
        createdAt: anchor,
        updatedAt: anchor,
      );
      final projected = RecurrenceProjector.projectRange(
        [task],
        start: DateTime.parse(window['start'] as String),
        end: DateTime.parse(window['end'] as String),
      );
      final id = vector['id'];
      expect(
        projected.map((item) => isoDate(item.dueDate!)).toList(),
        expected['occurrenceDates'],
        reason: '$id occurrenceDates',
      );
      expect(
        projected.map((item) => item.occurrenceDate).toList(),
        expected['instanceDates'],
        reason: '$id instanceDates',
      );
      expect(
        projected
            .where((item) => item.completed)
            .map((item) => item.occurrenceDate)
            .toList(),
        expected['completedDates'],
        reason: '$id completedDates',
      );
      if (expected['titles'] is List) {
        expect(
          projected.map((item) => item.title).toList(),
          expected['titles'],
          reason: '$id titles',
        );
      }
    }
  });

  test('matrix vectors match quadrant classification and next occurrence', () {
    for (final raw in vectors['matrix'] as List) {
      final vector = Map<String, dynamic>.from(raw as Map);
      final reference = DateTime.parse(vector['referenceDate'] as String);
      final offset = vector['dueOffsetDays'];
      final dueDate = offset is num
          ? addCalendarDays(reference, offset.toInt())
          : null;
      final completed = vector['completed'] == true;
      final repeatRaw = vector['repeat'];
      final repeat = repeatRaw is Map
          ? Map<String, dynamic>.from(repeatRaw)
          : const <String, dynamic>{};
      final task = Task(
        id: vector['id'] as String,
        title: vector['id'] as String,
        dueDate: dueDate,
        status: completed ? TaskStatus.completed : TaskStatus.open,
        priority: TaskPriority.fromWire(vector['priority'] as String?),
        repeatKind: repeat.isEmpty
            ? TaskRepeatKind.none
            : TaskRepeatKind.fromWire(repeat['type'] as String?),
        repeatInterval: repeat['interval'] is num
            ? (repeat['interval'] as num).toInt()
            : 1,
        repeatConfig: repeat,
        createdAt: reference,
        updatedAt: reference,
      );
      final effective = repeat.isEmpty
          ? task
          : matrixDisplayTask(task, reference);
      final id = vector['id'];
      expect(effective, isNotNull, reason: '$id should display');
      final quadrant = matrixQuadrant(effective!, reference);
      final expected = switch (vector['expectedQuadrant']) {
        'ImportantUrgent' => MatrixQuadrant.importantUrgent,
        'ImportantNotUrgent' => MatrixQuadrant.importantNotUrgent,
        'NotImportantUrgent' => MatrixQuadrant.notImportantUrgent,
        'NotImportantNotUrgent' => MatrixQuadrant.notImportantNotUrgent,
        final value => throw StateError('Unknown quadrant $value'),
      };
      expect(quadrant, expected, reason: id);
    }
  });

  test('views vectors match fixture counts', () {
    final fixture =
        jsonDecode(File('design/parity/fixtures.json').readAsStringSync())
            as Map<String, dynamic>;
    for (final raw in vectors['views'] as List) {
      final vector = Map<String, dynamic>.from(raw as Map);
      final baseDate = DateTime.parse(vector['baseDate'] as String);
      final tasks = _tasksFromFixture(fixture, baseDate);
      final expected = Map<String, dynamic>.from(vector['expected'] as Map);
      final id = vector['id'];
      if (vector['screen'] == 'today') {
        final todayOccurrences = RecurrenceProjector.projectRange(
          tasks,
          start: baseDate,
          end: baseDate,
          maxPerTask: 500,
        ).where((task) => task.status != TaskStatus.cancelled).toList();
        expect(
          TaskDayLogic.overdueOccurrences(tasks, baseDate).length,
          expected['overdue'],
          reason: '$id overdue',
        );
        expect(
          todayOccurrences.where((task) => task.isOpen).length,
          expected['active'],
          reason: '$id active',
        );
        expect(
          todayOccurrences.where((task) => task.completed).length,
          expected['completed'],
          reason: '$id completed',
        );
      } else if (vector['screen'] == 'matrix') {
        final screenIds = {
          ...(fixture['screens']?['matrix'] as List? ?? const [])
              .whereType<String>(),
        };
        final counts = <String, int>{};
        for (final task in tasks.where((task) => screenIds.contains(task.id))) {
          final key = switch (matrixQuadrant(task, baseDate)) {
            MatrixQuadrant.importantUrgent => 'ImportantUrgent',
            MatrixQuadrant.importantNotUrgent => 'ImportantNotUrgent',
            MatrixQuadrant.notImportantUrgent => 'NotImportantUrgent',
            MatrixQuadrant.notImportantNotUrgent => 'NotImportantNotUrgent',
          };
          counts[key] = (counts[key] ?? 0) + 1;
        }
        expect(counts, expected, reason: id);
      }
    }
  });

  test('date label vectors match shared labels', () {
    for (final raw in vectors['dateLabels'] as List) {
      final vector = Map<String, dynamic>.from(raw as Map);
      final date = DateTime.parse(vector['date'] as String);
      final label = switch (vector['function']) {
        'calendarAgendaDateLabel' => calendarAgendaDateLabel(
          date,
          DateTime.parse(vector['baseDate'] as String),
        ),
        'todayDisplay' => todayDisplayLabel(date),
        final value => throw StateError('Unknown function $value'),
      };
      expect(label, vector['expected'], reason: vector['id'] as String);
    }
  });

  test('filter vectors match the shared criteria projector', () {
    for (final raw in vectors['filters'] as List) {
      final vector = Map<String, dynamic>.from(raw as Map);
      final taskJson = Map<String, dynamic>.from(vector['task'] as Map);
      final today = DateTime.parse(vector['today'] as String);
      final task = _taskFromFilterJson(taskJson, today);
      final criteria = TaskFilterCriteria.fromJson(
        Map<String, dynamic>.from(vector['criteria'] as Map),
      );
      final projected = TaskFilterProjector.project(
        [task],
        criteria,
        today: today,
      );
      expect(
        projected.isNotEmpty,
        vector['expected'],
        reason: vector['id'] as String,
      );
    }
  });

  test('sorting vectors match shared ordering', () {
    for (final raw in vectors['sorting'] as List) {
      final vector = Map<String, dynamic>.from(raw as Map);
      final tasks = <Task>[];
      for (final item in vector['tasks'] as List) {
        final json = Map<String, dynamic>.from(item as Map);
        final createdAt = json['createdAt'] is num
            ? DateTime.fromMillisecondsSinceEpoch(
                (json['createdAt'] as num).toInt(),
              )
            : DateTime(2026, 11, 17);
        tasks.add(
          Task(
            id: json['id'] as String,
            title: json['title'] as String,
            dueDate: _optionalDate(json['dueDate']),
            dueTimeMinutes: _optionalTime(json['dueTime']),
            endDate: _optionalDate(json['endDate']),
            priority: TaskPriority.fromWire(json['priority'] as String?),
            pinned: json['pinned'] == true,
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        );
      }
      final mode = switch (vector['mode']) {
        'Date' => TaskSortMode.date,
        'Priority' => TaskSortMode.priority,
        'Title' => TaskSortMode.title,
        'Created' => TaskSortMode.created,
        final value => throw StateError('Unknown sort mode $value'),
      };
      final sorted = sortTasks(tasks, mode: mode);
      expect(
        sorted.map((task) => task.id).toList(),
        vector['expectedIds'],
        reason: vector['id'] as String,
      );
    }
  });

  test('syncPull vectors validate complete ordered pages', () {
    for (final raw in vectors['syncPull'] as List) {
      final vector = Map<String, dynamic>.from(raw as Map);
      expect(
        validTaskPullPage(vector['page'], (vector['since'] as num).toInt()),
        vector['expected'],
        reason: vector['id'] as String,
      );
    }
  });
}

List<Task> _tasksFromFixture(Map<String, dynamic> fixture, DateTime baseDate) {
  return [
    for (final raw in fixture['tasks'] as List)
      _taskFromFixture(Map<String, dynamic>.from(raw as Map), baseDate),
  ];
}

Task _taskFromFixture(Map<String, dynamic> json, DateTime baseDate) {
  final offset = json['dueOffsetDays'];
  final dueDate = offset is num
      ? addCalendarDays(baseDate, offset.toInt())
      : null;
  final time = _optionalTime(json['time']);
  final repeat = json['repeat'] is Map
      ? Map<String, dynamic>.from(json['repeat'] as Map)
      : const <String, dynamic>{};
  final completed = json['completed'] == true;
  return Task(
    id: json['id'] as String,
    title: json['title'] as String,
    note: json['note'] as String? ?? '',
    projectId: json['projectId'] as String? ?? 'inbox',
    categoryId: json['categoryId'] as String? ?? 'life',
    status: completed ? TaskStatus.completed : TaskStatus.open,
    priority: TaskPriority.fromWire(json['priority'] as String?),
    dueDate: dueDate,
    dueTimeMinutes: time,
    repeatKind: repeat.isEmpty
        ? TaskRepeatKind.none
        : TaskRepeatKind.fromWire(repeat['type'] as String?),
    repeatInterval: repeat['interval'] is num
        ? (repeat['interval'] as num).toInt()
        : 1,
    repeatConfig: repeat,
    labels: (json['tagIds'] as List? ?? const []).whereType<String>().toList(),
    createdAt: baseDate,
    updatedAt: baseDate,
  );
}

Task _taskFromFilterJson(Map<String, dynamic> json, DateTime today) {
  final schedule = _optionalDate(json['scheduleDate']);
  final end = _optionalDate(json['endDate']);
  final completed = json['completed'] == true;
  final abandoned = json['kanbanStatus'] == 'abandoned';
  return Task(
    id: 'vector-task',
    title: 'vector-task',
    projectId: json['projectId'] as String? ?? 'inbox',
    categoryId: json['categoryId'] as String? ?? 'life',
    status: abandoned
        ? TaskStatus.cancelled
        : completed
        ? TaskStatus.completed
        : TaskStatus.open,
    priority: TaskPriority.fromWire(json['priority'] as String?),
    dueDate: schedule,
    endDate: end,
    deletedAt: json['deleted'] == true ? today : null,
    labels: (json['tagIds'] as List? ?? const []).whereType<String>().toList(),
    createdAt: today,
    updatedAt: today,
  );
}

DateTime? _optionalDate(Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  return parseIsoDate(value);
}

int? _optionalTime(Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  final parts = value.split(':');
  if (parts.length != 2) return null;
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/agent.dart';
import 'package:qinghui_tasks/domain/services/agent_card_builder.dart';

void main() {
  test('builds task collection with tasks and read-only external events', () {
    final card = buildAgentCardFromToolResult(
      name: 'task_list',
      arguments: {'status': 'all'},
      result: {
        'tasks': [
          {
            'id': 'task-1',
            'title': '交周报',
            'dueDate': '2026-12-25',
            'dueTime': '15:00',
            'projectId': 'inbox',
            'tagNames': ['工作'],
            'checklistItems': [
              {'completed': false},
              {'completed': true},
            ],
          },
        ],
        'externalEvents': [
          {
            'id': 'external::event-1',
            'title': '团队会议',
            'startDate': '2026-12-25',
            'startTime': '10:00',
            'calendarName': '工作日历',
            'allDay': false,
          },
        ],
        'external': {'reason': '缓存完整'},
        'truncated': true,
      },
    );

    expect(card, isNotNull);
    expect(card!.kind, 'task_collection');
    expect(card.truncated, isTrue);
    expect(card.tasks.single.taskId, 'task-1');
    expect(card.tasks.single.checklistOpen, 1);
    expect(card.tasks.single.tags, ['工作']);
    expect(card.externalEvents.single.title, '团队会议');
    expect(card.externalEvents.single.calendarName, '工作日历');
    expect(card.facts.single.label, '外部日程');

    final restored = AgentCardView.fromJson(card.toJson());
    expect(restored, isNotNull);
    expect(restored!.kind, 'task_collection');
    expect(restored.tasks.single.taskId, 'task-1');
    expect(restored.externalEvents.single.title, '团队会议');
  });

  test('builds task, batch, metadata and organizer cards', () {
    final taskCard = buildAgentCardFromToolResult(
      name: 'task_create',
      arguments: const {},
      result: {
        'task': {'id': 'task-2', 'title': '整理书桌'},
      },
    );
    expect(taskCard!.kind, 'task_result');
    expect(taskCard.tasks.single.title, '整理书桌');

    final batch = buildAgentCardFromToolResult(
      name: 'task_batch_move',
      arguments: const {},
      result: {
        'updated': [
          {'id': 'task-2', 'title': '整理书桌'},
        ],
        'failed': [
          {'taskId': 'task-3', 'message': '任务已变化'},
        ],
      },
    );
    expect(batch!.kind, 'batch_result');
    expect(batch.tasks.single.taskId, 'task-2');
    expect(batch.failures.single.message, '任务已变化');

    final metadata = buildAgentCardFromToolResult(
      name: 'metadata_list',
      arguments: const {},
      result: {
        'metadata': {
          'projects': [
            {'id': 'inbox'},
          ],
          'categories': [
            {'id': 'life'},
          ],
          'tags': const [],
          'filters': const [],
        },
      },
    );
    expect(metadata!.kind, 'summary');
    expect(metadata.facts.map((fact) => fact.value), [
      '1 个',
      '1 个',
      '0 个',
      '0 个',
    ]);

    final organizer = buildAgentCardFromToolResult(
      name: 'project_update',
      arguments: const {},
      result: {
        'project': {'id': 'inbox', 'name': '工作'},
      },
    );
    expect(organizer!.kind, 'summary');
    expect(organizer.facts.last.value, '已保存');
    expect(
      buildAgentCardFromToolResult(
        name: 'current_time',
        arguments: const {},
        result: const {},
      ),
      isNull,
    );
  });

  test('rejects unknown card versions and unknown kinds', () {
    expect(
      AgentCardView.fromJson({
        'version': 99,
        'kind': 'task_collection',
        'title': '任务',
      }),
      isNull,
    );
    expect(
      AgentCardView.fromJson({'version': 1, 'kind': 'html', 'title': '任务'}),
      isNull,
    );
  });

  test('bounds persisted task cards at the default query limit', () {
    final card = buildAgentCardFromToolResult(
      name: 'task_list',
      arguments: const {},
      result: {
        'tasks': [
          for (var index = 0; index < 101; index++)
            {'id': 'task-$index', 'title': '任务 $index'},
        ],
        'externalEvents': const [],
      },
    );

    expect(card!.tasks, hasLength(100));
    expect(card.truncated, isTrue);
  });

  test(
    'completed preset produces a week-specific title and completion time',
    () {
      final card = buildAgentCardFromToolResult(
        name: 'task_list',
        arguments: const {
          'status': 'completed',
          'completedPreset': 'this_week',
        },
        result: {
          'tasks': [
            {
              'id': 'task-week',
              'title': '本周完成',
              'completed': true,
              'completedAt': '2026-12-22T02:00:00.000Z',
            },
          ],
          'externalEvents': const [],
        },
      );

      expect(card!.title, '本周已完成任务');
      expect(card.tasks.single.completedAt, '2026-12-22T02:00:00.000Z');
    },
  );
}

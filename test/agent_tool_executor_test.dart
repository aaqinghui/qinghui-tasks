import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/application/agent_tool_executor.dart';
import 'package:qinghui_tasks/application/agent_tool_gate.dart';
import 'package:qinghui_tasks/data/database/qh_database.dart';
import 'package:qinghui_tasks/data/repositories/external_calendar_repository.dart';
import 'package:qinghui_tasks/data/repositories/task_repository.dart';
import 'package:qinghui_tasks/domain/models/agent.dart';
import 'package:qinghui_tasks/domain/models/external_event.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/models/task_draft.dart';
import 'package:qinghui_tasks/domain/services/system_timezone.dart';
import 'package:qinghui_tasks/platform/agent_credentials.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('17 AI checklist IDs fit MySQL and stay stable across a replay', () {
    final db = QhDatabase.inMemory();
    addTearDown(db.close);
    final repo = TaskRepository(db);
    final executor = AgentToolExecutor(
      repository: repo,
      externalCalendars: ExternalCalendarRepository(db),
    );
    final task = repo.createTask(const TaskDraft(title: '行程'));
    void edit() => executor.execute(
      name: 'task_update',
      operationId: 'update-steps',
      arguments: {
        'taskId': task.id,
        'expectedVersion': task.version,
        'patch': {
          'checklistItems': [
            {'title': '同名'},
            {'title': '同名'},
          ],
        },
      },
    );
    edit();
    final items = repo.findById(task.id)!.checklistItems;
    expect(items, hasLength(2));
    expect(items.map((i) => i.id).toSet(), hasLength(2));
    expect(items.every((item) => item.id.length <= 64), isTrue);
    edit();
    expect(repo.findById(task.id)!.checklistItems.first.id, items.first.id);
  });

  test('agent writes Markdown source intact and searches displayed text', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final executor = AgentToolExecutor(
      repository: repository,
      externalCalendars: ExternalCalendarRepository(database),
    );
    const note = '  ## 日程\r\n\r\n明天**开会**  \r\n';
    final result = executor.execute(
      name: 'task_create',
      arguments: const {'title': '出差', 'note': note},
      operationId: 'md-create',
    );
    final id = (result['task'] as Map)['id'] as String;
    final task = repository.findById(id)!;
    expect(task.title, '出差');
    expect(task.note, note);
    final matches = executor.execute(
      name: 'task_list',
      arguments: const {'query': '明天开会'},
      operationId: 'md-search',
    );
    expect(matches['tasks'], hasLength(1));
    executor.execute(
      name: 'task_update',
      arguments: {
        'taskId': id,
        'expectedVersion': task.version,
        'patch': const {'note': '    code\n'},
      },
      operationId: 'md-update',
    );
    expect(repository.findById(id)!.note, '    code\n');
  });

  test('declares the frozen 30-tool catalog with eight read tools', () {
    expect(AgentToolCatalog.tools, hasLength(30));
    expect(AgentToolCatalog.names, hasLength(30));
    expect(AgentToolCatalog.writeNames, hasLength(22));
    expect(
      AgentToolCatalog.tools
          .where((tool) => !tool.write)
          .map((tool) => tool.name),
      [
        'current_time',
        'metadata_list',
        'task_list',
        'task_get',
        'matrix_rules_get',
        'matrix_analyze',
        'matrix_explain',
        'matrix_rules_preview',
      ],
    );
  });

  test('task_list filters completedAt separately from due dates', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final external = ExternalCalendarRepository(database);
    final executor = AgentToolExecutor(
      repository: repository,
      externalCalendars: external,
      clock: () => DateTime(2026, 12, 25, 10),
    );

    Task completedTask(String title, DateTime dueDate, DateTime? completedAt) {
      final created = repository.createTask(
        TaskDraft(title: title, dueDate: dueDate),
      );
      return repository.saveTask(
        created.copyWith(
          status: completedAt == null ? TaskStatus.open : TaskStatus.completed,
          completedAt: completedAt,
        ),
      );
    }

    final thisWeek = completedTask(
      '本周完成',
      DateTime(2026, 12, 20),
      DateTime.utc(2026, 12, 22, 2),
    );
    final lastWeek = completedTask(
      '上周完成',
      DateTime(2026, 12, 22),
      DateTime.utc(2026, 12, 10, 2),
    );
    final occurrence = repository.createTask(
      const TaskDraft(
        title: '重复任务本周完成',
        repeatKind: TaskRepeatKind.daily,
        repeatInterval: 1,
      ),
    );
    repository.setOccurrenceCompleted(occurrence.id, '2026-12-23', true);

    final thisWeekResult = executor.execute(
      name: 'task_list',
      arguments: const {'status': 'completed', 'completedPreset': 'this_week'},
      operationId: 'completed-this-week',
    );
    final thisWeekTasks = (thisWeekResult['tasks'] as List)
        .cast<Map>()
        .map((task) => task['title'])
        .toList();
    expect(thisWeekTasks, containsAll(['本周完成', '重复任务本周完成']));
    expect(thisWeekTasks, isNot(contains('上周完成')));
    expect(thisWeekResult['externalEvents'], isEmpty);
    final completed = (thisWeekResult['tasks'] as List).cast<Map>().firstWhere(
      (task) => task['title'] == '本周完成',
    );
    expect(completed['completedAt'], isNotEmpty);
    final recurring = (thisWeekResult['tasks'] as List).cast<Map>().firstWhere(
      (task) => task['title'] == '重复任务本周完成',
    );
    expect(recurring['completedOccurrenceDates'], contains('2026-12-23'));

    final dueDateResult = executor.execute(
      name: 'task_list',
      arguments: const {
        'status': 'completed',
        'from': '2026-12-22',
        'to': '2026-12-22',
      },
      operationId: 'completed-by-due-date',
    );
    expect(
      (dueDateResult['tasks'] as List).cast<Map>().map((task) => task['title']),
      contains('上周完成'),
    );

    expect(
      () => executor.execute(
        name: 'task_list',
        arguments: const {'status': 'all', 'completedPreset': 'this_week'},
        operationId: 'invalid-completed-status',
      ),
      throwsA(
        isA<AgentToolException>().having(
          (error) => error.code,
          'code',
          'INVALID_ARGUMENT',
        ),
      ),
    );
    expect(thisWeek.id, isNotEmpty);
    expect(lastWeek.id, isNotEmpty);
  });

  test('executes all task and metadata tools through the operation ledger', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final external = ExternalCalendarRepository(database);
    final executor = AgentToolExecutor(
      repository: repository,
      externalCalendars: external,
      clock: () => DateTime(2026, 12, 19, 10, 30),
    );

    final now = executor.execute(
      name: 'current_time',
      arguments: const {},
      operationId: 'read-time',
    );
    expect(now['weekday'], '周六');
    expect(now['time'], '10:30');

    final metadata = executor.execute(
      name: 'metadata_list',
      arguments: const {},
      operationId: 'read-metadata',
    );
    expect((metadata['metadata'] as Map)['projects'], isNotEmpty);
    executor.execute(
      name: 'tag_create',
      arguments: const {'projectId': 'inbox', 'name': '助手', 'color': '#00AA88'},
      operationId: 'inbox-tag-1',
    );

    final created = executor.execute(
      name: 'task_create',
      arguments: const {
        'title': '助手创建任务',
        'projectId': 'inbox',
        'categoryId': 'work',
        'dueDate': '2026-12-20',
        'dueTime': '09:00',
        'priority': 'high',
        'checklistItems': [
          {'id': 'step-a', 'title': '准备材料'},
        ],
        'tagNames': ['助手'],
      },
      operationId: 'task-create-1',
    );
    final createdTask = Map<String, dynamic>.from(created['task'] as Map);
    final taskId = createdTask['id'] as String;
    expect(repository.listActive(), hasLength(1));
    expect(createdTask['reminderTimes'], ['09:00']);
    expect(createdTask['checklistItems'], hasLength(1));

    final replay = executor.execute(
      name: 'task_create',
      arguments: const {
        'title': '助手创建任务',
        'projectId': 'inbox',
        'categoryId': 'work',
        'dueDate': '2026-12-20',
        'dueTime': '09:00',
        'priority': 'high',
        'checklistItems': [
          {'id': 'step-a', 'title': '准备材料'},
        ],
        'tagNames': ['助手'],
      },
      operationId: 'task-create-1',
    );
    expect(Map<String, dynamic>.from(replay['task'] as Map)['id'], taskId);
    expect(repository.listActive(), hasLength(1));
    expect(
      () => executor.execute(
        name: 'task_create',
        arguments: const {'title': '不同参数'},
        operationId: 'task-create-1',
      ),
      throwsA(
        isA<AgentToolException>().having(
          (error) => error.code,
          'code',
          'OPERATION_REUSED',
        ),
      ),
    );

    expect(
      () => executor.execute(
        name: 'task_update',
        arguments: {
          'taskId': taskId,
          'expectedVersion': 99,
          'patch': const {'title': '冲突'},
        },
        operationId: 'task-update-conflict',
      ),
      throwsA(
        isA<AgentToolException>().having(
          (error) => error.code,
          'code',
          'VERSION_CONFLICT',
        ),
      ),
    );
    final updated = executor.execute(
      name: 'task_update',
      arguments: {
        'taskId': taskId,
        'expectedVersion': 1,
        'patch': const {
          'title': '助手修改任务',
          'priority': 'medium',
          'kanbanStatus': 'short_term',
        },
      },
      operationId: 'task-update-1',
    );
    expect((updated['task'] as Map)['title'], '助手修改任务');
    expect((updated['task'] as Map)['version'], 2);

    final fetched = executor.execute(
      name: 'task_get',
      arguments: {'taskId': taskId},
      operationId: 'get-task',
    );
    expect((fetched['task'] as Map)['title'], '助手修改任务');

    final completed = executor.execute(
      name: 'task_complete',
      arguments: {'taskId': taskId, 'expectedVersion': 2, 'completed': true},
      operationId: 'complete-1',
    );
    expect((completed['task'] as Map)['completed'], isTrue);

    final projectResult = executor.execute(
      name: 'project_create',
      arguments: const {'name': '助手清单', 'color': '#123456'},
      operationId: 'project-create-1',
    );
    final projectId = projectResult['projectId'] as String;
    final moved = executor.execute(
      name: 'task_move',
      arguments: {
        'taskId': taskId,
        'expectedVersion': 3,
        'projectId': projectId,
      },
      operationId: 'move-1',
    );
    expect((moved['task'] as Map)['projectId'], projectId);
    executor.execute(
      name: 'project_update',
      arguments: {
        'projectId': projectId,
        'expectedVersion': 1,
        'patch': const {'name': '已改名清单'},
      },
      operationId: 'project-update-1',
    );

    final deleted = executor.execute(
      name: 'task_delete',
      arguments: {'taskId': taskId, 'expectedVersion': 4},
      operationId: 'delete-1',
    );
    expect((deleted['task'] as Map)['deleted'], isTrue);
    final restored = executor.execute(
      name: 'task_restore',
      arguments: {'taskId': taskId, 'expectedVersion': 5},
      operationId: 'restore-1',
    );
    expect((restored['task'] as Map)['deleted'], isFalse);
    executor.execute(
      name: 'task_delete',
      arguments: {'taskId': taskId, 'expectedVersion': 6},
      operationId: 'delete-2',
    );
    final purged = executor.execute(
      name: 'task_purge',
      arguments: {'taskId': taskId, 'expectedVersion': 7},
      operationId: 'purge-1',
    );
    expect((purged['task'] as Map)['purgedAt'], isNotNull);

    final batchIds = <String>[];
    for (var index = 0; index < 2; index++) {
      final result = executor.execute(
        name: 'task_create',
        arguments: {'title': '批量任务 $index'},
        operationId: 'batch-create-$index',
      );
      batchIds.add((result['task'] as Map)['id'] as String);
    }
    final batch = executor.execute(
      name: 'task_batch_reschedule',
      arguments: {
        'tasks': [
          {'taskId': batchIds[0], 'expectedVersion': 1},
          {'taskId': batchIds[1], 'expectedVersion': 99},
        ],
        'dueDate': '2026-12-25',
        'dueTime': '08:00',
      },
      operationId: 'batch-reschedule-1',
    );
    expect(batch['updated'], hasLength(1));
    expect(batch['failed'], hasLength(1));

    final batchMove = executor.execute(
      name: 'task_batch_move',
      arguments: {
        'tasks': [
          {'taskId': batchIds[0], 'expectedVersion': 2},
        ],
        'projectId': projectId,
      },
      operationId: 'batch-move-1',
    );
    expect(batchMove['updated'], hasLength(1));

    final category = executor.execute(
      name: 'category_create',
      arguments: const {'name': '助手分类', 'color': '#AA5500', 'icon': '🤖'},
      operationId: 'category-create-1',
    );
    final categoryId = category['categoryId'] as String;
    executor.execute(
      name: 'category_update',
      arguments: {
        'categoryId': categoryId,
        'expectedVersion': 1,
        'patch': const {'name': '助手分类二', 'icon': '🧭'},
      },
      operationId: 'category-update-1',
    );
    final deletedCategory = executor.execute(
      name: 'category_delete',
      arguments: {'categoryId': categoryId, 'expectedVersion': 2},
      operationId: 'category-delete-1',
    );
    expect(deletedCategory['deleted'], isTrue);

    final projectTask = executor.execute(
      name: 'task_create',
      arguments: {'title': '带标签任务', 'projectId': projectId},
      operationId: 'tagged-task-1',
    );
    final taggedId = (projectTask['task'] as Map)['id'] as String;
    final tag = executor.execute(
      name: 'tag_create',
      arguments: {'projectId': projectId, 'name': '机器人', 'color': '#00AA88'},
      operationId: 'tag-create-1',
    );
    final tagId = tag['tagId'] as String;
    final tagged = repository.saveTask(
      repository
          .findById(taggedId)!
          .copyWith(labels: [tagId], updatedAt: DateTime.now()),
    );
    executor.execute(
      name: 'tag_update',
      arguments: {
        'tagId': tagId,
        'expectedVersion': 1,
        'patch': const {'name': '自动标签', 'color': '#0088FF'},
      },
      operationId: 'tag-update-1',
    );
    executor.execute(
      name: 'tag_delete',
      arguments: {'tagId': tagId, 'expectedVersion': 2},
      operationId: 'tag-delete-1',
    );
    expect(repository.findById(tagged.id)!.labels, isEmpty);

    final filter = executor.execute(
      name: 'filter_create',
      arguments: const {
        'name': '助手筛选器',
        'criteria': {'priority': 'high', 'dateScope': 'next7Days'},
      },
      operationId: 'filter-create-1',
    );
    final filterId = filter['filterId'] as String;
    executor.execute(
      name: 'filter_update',
      arguments: {
        'filterId': filterId,
        'expectedVersion': 1,
        'patch': const {
          'name': '助手筛选器二',
          'criteria': {'priority': 'medium'},
        },
      },
      operationId: 'filter-update-1',
    );
    final deletedFilter = executor.execute(
      name: 'filter_delete',
      arguments: {'filterId': filterId, 'expectedVersion': 2},
      operationId: 'filter-delete-1',
    );
    expect(deletedFilter['deleted'], isTrue);

    final archived = executor.execute(
      name: 'project_update',
      arguments: {
        'projectId': projectId,
        'expectedVersion': 2,
        'patch': const {'archived': true},
      },
      operationId: 'project-update-2',
    );
    expect((archived['project'] as Map)['archived'], isTrue);
  });

  test('merges read-only external events without allowing writes', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final external = ExternalCalendarRepository(database);
    external.replaceCache(
      subscriptions: const [
        ExternalCalendarSubscription(
          id: 'sub-1',
          kind: 'ics',
          name: '团队日历',
          color: '#5479D4',
          enabled: true,
        ),
      ],
      events: [
        ExternalEvent(
          id: 'event-1',
          subscriptionId: 'sub-1',
          calendarName: '团队日历',
          title: '设计评审',
          startDate: DateTime(2026, 12, 20),
          endDate: DateTime(2026, 12, 20),
          startTimeMinutes: 14 * 60,
          endTimeMinutes: 15 * 60,
          allDay: false,
        ),
      ],
      coverageFrom: DateTime(2026, 12, 1),
      coverageTo: DateTime(2027, 1, 1),
    );
    final executor = AgentToolExecutor(
      repository: repository,
      externalCalendars: external,
      clock: () => DateTime(2026, 12, 19, 10),
    );
    final list = executor.execute(
      name: 'task_list',
      arguments: const {
        'from': '2026-12-19',
        'to': '2026-12-21',
        'status': 'all',
      },
      operationId: 'list-external',
    );
    final events = list['externalEvents'] as List;
    expect(events.single['id'], 'external::event-1');
    expect(events.single['readOnly'], isTrue);
    expect((list['external'] as Map)['status'], 'ok');
    expect(list['warnings'], isEmpty);
    expect((list['external'] as Map).containsKey('warnings'), isFalse);

    final event = executor.execute(
      name: 'task_get',
      arguments: const {'taskId': 'external::event-1'},
      operationId: 'get-external',
    );
    expect((event['externalEvent'] as Map)['title'], '设计评审');
    expect(
      () => executor.execute(
        name: 'task_move',
        arguments: const {
          'taskId': 'external::event-1',
          'expectedVersion': 1,
          'projectId': 'inbox',
        },
        operationId: 'write-external',
      ),
      throwsA(
        isA<AgentToolException>().having(
          (error) => error.code,
          'code',
          'READ_ONLY_EXTERNAL_EVENT',
        ),
      ),
    );
  });

  test(
    'requires one-time approval for write tools and honors disabled tools',
    () {
      final gate = AgentToolGate();
      var writes = 0;
      Map<String, dynamic> invoke() {
        writes++;
        return {'id': 'task-1'};
      }

      final disabled = gate.call(
        enabledTools: const {'metadata_list'},
        name: 'task_create',
        arguments: const {},
        operationId: 'op-1',
        invoke: invoke,
      );
      expect(disabled['code'], 'TOOL_DISABLED');

      final needsApproval = gate.call(
        enabledTools: AgentToolCatalog.names,
        name: 'task_create',
        arguments: const {},
        operationId: 'op-1',
        invoke: invoke,
      );
      expect(needsApproval['code'], 'APPROVAL_REQUIRED');
      expect(writes, 0);

      gate.approve('op-1', name: 'task_create', arguments: const {});
      final allowed = gate.call(
        enabledTools: AgentToolCatalog.names,
        name: 'task_create',
        arguments: const {},
        operationId: 'op-1',
        invoke: invoke,
      );
      expect(allowed['ok'], isTrue);
      expect(writes, 1);

      final replayWithoutApproval = gate.call(
        enabledTools: AgentToolCatalog.names,
        name: 'task_create',
        arguments: const {},
        operationId: 'op-1',
        invoke: invoke,
      );
      expect(replayWithoutApproval['code'], 'APPROVAL_REQUIRED');
      expect(writes, 1);
    },
  );

  test(
    'persists workspace-scoped conversations and uses memory credentials',
    () async {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      repository.saveAgentConversation(
        id: 'conversation-1',
        workspaceKey: 'workspace-a',
        title: '发布计划',
        snapshotJson: '{"messages":[]}',
        updatedAt: 100,
      );
      expect(
        repository.listAgentConversations('workspace-a').single.title,
        '发布计划',
      );
      expect(repository.listAgentConversations('workspace-b'), isEmpty);
      repository.saveAgentConversation(
        id: 'conversation-1',
        workspaceKey: 'workspace-b',
        title: '另一个工作区',
        snapshotJson: '{"messages":[{"id":"u","role":"user","text":"b"}]}',
        updatedAt: 200,
      );
      expect(
        repository.listAgentConversations('workspace-a').single.title,
        '发布计划',
      );
      expect(
        repository.listAgentConversations('workspace-b').single.title,
        '另一个工作区',
      );
      repository.renameAgentConversation(
        id: 'conversation-1',
        workspaceKey: 'workspace-a',
        title: '发布复盘',
      );
      expect(
        repository
            .findAgentConversation(
              'conversation-1',
              workspaceKey: 'workspace-a',
            )!
            .title,
        '发布复盘',
      );
      repository.saveAgentConversation(
        id: 'conversation-1',
        workspaceKey: 'workspace-a',
        title: '新会话',
        snapshotJson: '{"messages":[{"id":"u2","role":"user","text":"继续"}]}',
        updatedAt: 300,
      );
      expect(
        repository
            .findAgentConversation(
              'conversation-1',
              workspaceKey: 'workspace-a',
            )!
            .title,
        '发布复盘',
      );
      expect(
        repository
            .findAgentConversation(
              'conversation-1',
              workspaceKey: 'workspace-b',
            )!
            .title,
        '另一个工作区',
      );
      repository.deleteAgentConversation(
        id: 'conversation-1',
        workspaceKey: 'workspace-a',
      );
      expect(repository.listAgentConversations('workspace-a'), isEmpty);
      expect(
        repository.listAgentConversations('workspace-b').single.title,
        '另一个工作区',
      );

      final credentials = MemoryAgentCredentialStore();
      await credentials.write('agent.apiKey.custom', 'secret-value');
      expect(await credentials.read('agent.apiKey.custom'), 'secret-value');
      await credentials.delete('agent.apiKey.custom');
      expect(await credentials.read('agent.apiKey.custom'), isNull);
    },
  );

  test('handles all-day, reminders and full repeat rules on task tools', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final executor = AgentToolExecutor(
      repository: TaskRepository(database),
      externalCalendars: ExternalCalendarRepository(database),
      clock: () => DateTime(2026, 12, 19, 9),
    );

    final allDay = executor.execute(
      name: 'task_create',
      arguments: const {
        'title': '全天整理',
        'dueDate': '2026-12-20',
        'dueTime': '09:00',
        'allDay': true,
      },
      operationId: 'all-day-create',
    );
    expect((allDay['task'] as Map)['allDay'], isTrue);
    expect((allDay['task'] as Map)['dueTime'], '');
    expect((allDay['task'] as Map)['reminderTimes'], isEmpty);

    final explicitNoReminder = executor.execute(
      name: 'task_create',
      arguments: const {
        'title': '不额外提醒',
        'dueDate': '2026-12-20',
        'dueTime': '11:00',
        'reminderTimes': <String>[],
      },
      operationId: 'no-reminder-create',
    );
    expect((explicitNoReminder['task'] as Map)['reminderTimes'], isEmpty);
    expect((explicitNoReminder['task'] as Map)['allDay'], isFalse);

    expect(
      () => executor.execute(
        name: 'task_create',
        arguments: const {'title': '错误的全天标记', 'allDay': false},
        operationId: 'invalid-all-day-create',
      ),
      throwsA(
        isA<AgentToolException>().having(
          (error) => error.code,
          'code',
          'UNSUPPORTED_FIELD',
        ),
      ),
    );

    final created = executor.execute(
      name: 'task_create',
      arguments: const {
        'title': '间隔复习',
        'dueDate': '2026-12-20',
        'dueTime': '10:00',
        'repeat': {'enabled': true, 'type': 'ebbinghaus', 'endType': 'never'},
      },
      operationId: 'repeat-create',
    );
    final repeatTask = Map<String, dynamic>.from(created['task'] as Map);
    expect((repeatTask['repeat'] as Map)['type'], 'ebbinghaus');
    expect((repeatTask['repeat'] as Map)['interval'], 15);
    expect((repeatTask['repeat'] as Map)['ebbinghausPattern'], [
      1,
      2,
      4,
      7,
      15,
    ]);
    expect(repeatTask['version'], 1);

    final updated = executor.execute(
      name: 'task_update',
      arguments: {
        'taskId': repeatTask['id'],
        'expectedVersion': 1,
        'patch': const {
          'dueTime': '10:30',
          'timezone': 'Asia/Shanghai',
          'reminderTimes': ['08:00', '10:30', '08:00'],
          'checklistItems': [
            {'title': '回忆概念', 'completed': false},
            {'title': '做例题', 'completed': true},
          ],
          'repeat': {
            'enabled': true,
            'type': 'weekly',
            'interval': 2,
            'until': '2026-12-31',
            'weekDays': [1, 3],
            'endType': 'date',
            'endDate': '2026-12-31',
          },
        },
      },
      operationId: 'repeat-update',
    );
    final updatedTask = Map<String, dynamic>.from(updated['task'] as Map);
    final updatedRepeat = updatedTask['repeat'] as Map;
    expect(updatedRepeat['type'], 'weekly');
    expect(updatedRepeat['interval'], 2);
    expect(updatedRepeat['until'], '2026-12-31');
    expect(updatedRepeat['weekDays'], [1, 3]);
    expect(updatedTask['reminderTimes'], ['08:00', '10:30']);
    expect(updatedTask['checklistItems'], hasLength(2));
    expect(updatedTask['allDay'], isFalse);
    expect(updatedTask['timezone'], 'Asia/Shanghai');

    final disabled = executor.execute(
      name: 'task_update',
      arguments: {
        'taskId': repeatTask['id'],
        'expectedVersion': 2,
        'patch': const {
          'repeat': {'enabled': false},
        },
      },
      operationId: 'repeat-disable',
    );
    final disabledRepeat = (disabled['task'] as Map)['repeat'] as Map;
    expect(disabledRepeat['enabled'], isFalse);
    expect(disabledRepeat['type'], 'none');
    expect(disabledRepeat['interval'], 1);
    expect(disabledRepeat['until'], '');
  });

  test(
    'resolves project tags and enforces move, patch and lifecycle guards',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      final executor = AgentToolExecutor(
        repository: repository,
        externalCalendars: ExternalCalendarRepository(database),
        clock: () => DateTime(2026, 12, 19, 9),
      );
      final projectA =
          executor.execute(
                name: 'project_create',
                arguments: const {'name': '项目 A'},
                operationId: 'project-a',
              )['projectId']
              as String;
      final projectB =
          executor.execute(
                name: 'project_create',
                arguments: const {'name': '项目 B'},
                operationId: 'project-b',
              )['projectId']
              as String;
      executor.execute(
        name: 'tag_create',
        arguments: {'projectId': projectA, 'name': '工作标签'},
        operationId: 'tag-a',
      );
      executor.execute(
        name: 'tag_create',
        arguments: {'projectId': projectB, 'name': '生活标签'},
        operationId: 'tag-b',
      );
      expect(
        () => executor.execute(
          name: 'task_create',
          arguments: {
            'title': '未知标签',
            'projectId': projectA,
            'tagNames': ['不存在'],
          },
          operationId: 'unknown-tag',
        ),
        throwsA(
          isA<AgentToolException>().having(
            (error) => error.code,
            'code',
            'TAG_NOT_FOUND',
          ),
        ),
      );
      final created = executor.execute(
        name: 'task_create',
        arguments: {
          'title': '可移动任务',
          'projectId': projectA,
          'tagNames': ['工作标签'],
        },
        operationId: 'tagged-task',
      );
      final taskId = (created['task'] as Map)['id'] as String;
      expect((created['task'] as Map)['tagNames'], ['工作标签']);
      final patched = executor.execute(
        name: 'task_update',
        arguments: {
          'taskId': taskId,
          'expectedVersion': 1,
          'patch': const {'kanbanStatus': 'doing', 'sortOrder': 8},
        },
        operationId: 'patch-order',
      );
      expect((patched['task'] as Map)['version'], 2);
      final reconciled = executor.execute(
        name: 'task_update',
        arguments: {
          'taskId': taskId,
          'expectedVersion': 999,
          'patch': const {'kanbanStatus': 'doing', 'sortOrder': 8},
        },
        operationId: 'patch-reconciled',
      );
      expect(reconciled['replayed'], isTrue);
      expect(
        () => executor.execute(
          name: 'task_update',
          arguments: {
            'taskId': taskId,
            'expectedVersion': 999,
            'patch': const {'title': '冲突修改'},
          },
          operationId: 'patch-conflict',
        ),
        throwsA(
          isA<AgentToolException>().having(
            (error) => error.code,
            'code',
            'VERSION_CONFLICT',
          ),
        ),
      );
      final moved = executor.execute(
        name: 'task_move',
        arguments: {
          'taskId': taskId,
          'expectedVersion': 2,
          'projectId': projectB,
        },
        operationId: 'move-project',
      );
      expect((moved['task'] as Map)['projectId'], projectB);
      expect((moved['task'] as Map)['tagNames'], isEmpty);
      expect((moved['task'] as Map)['kanbanColumnId'], '');
      expect((moved['task'] as Map)['sortOrder'], 0);
      final moveReplay = executor.execute(
        name: 'task_move',
        arguments: {
          'taskId': taskId,
          'expectedVersion': 999,
          'projectId': projectB,
        },
        operationId: 'move-reconciled',
      );
      expect(moveReplay['replayed'], isTrue);

      final completed = executor.execute(
        name: 'task_complete',
        arguments: {'taskId': taskId, 'expectedVersion': 3, 'completed': true},
        operationId: 'complete-task',
      );
      expect((completed['task'] as Map)['completed'], isTrue);
      final completeReplay = executor.execute(
        name: 'task_complete',
        arguments: {
          'taskId': taskId,
          'expectedVersion': 999,
          'completed': true,
        },
        operationId: 'complete-reconciled',
      );
      expect(completeReplay['replayed'], isTrue);
      final deleted = executor.execute(
        name: 'task_delete',
        arguments: {'taskId': taskId, 'expectedVersion': 4},
        operationId: 'delete-task',
      );
      expect((deleted['task'] as Map)['deleted'], isTrue);
      final deleteReplay = executor.execute(
        name: 'task_delete',
        arguments: {'taskId': taskId, 'expectedVersion': 999},
        operationId: 'delete-reconciled',
      );
      expect(deleteReplay['replayed'], isTrue);
      final purged = executor.execute(
        name: 'task_purge',
        arguments: {'taskId': taskId, 'expectedVersion': 5},
        operationId: 'purge-task',
      );
      expect((purged['task'] as Map)['purgedAt'], isNotNull);
      expect(
        () => executor.execute(
          name: 'task_restore',
          arguments: {'taskId': taskId, 'expectedVersion': 6},
          operationId: 'restore-purged',
        ),
        throwsA(
          isA<AgentToolException>().having(
            (error) => error.code,
            'code',
            'INVALID_ARGUMENT',
          ),
        ),
      );
      final fresh = executor.execute(
        name: 'task_create',
        arguments: const {'title': '活动任务'},
        operationId: 'fresh-task',
      );
      expect(
        () => executor.execute(
          name: 'task_purge',
          arguments: {
            'taskId': (fresh['task'] as Map)['id'],
            'expectedVersion': 1,
          },
          operationId: 'purge-active',
        ),
        throwsA(
          isA<AgentToolException>().having(
            (error) => error.code,
            'code',
            'INVALID_ARGUMENT',
          ),
        ),
      );
    },
  );

  test('validates batch targets before partial execution', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final executor = AgentToolExecutor(
      repository: TaskRepository(database),
      externalCalendars: ExternalCalendarRepository(database),
    );
    expect(
      () => executor.execute(
        name: 'task_batch_reschedule',
        arguments: const {
          'tasks': ['not-an-object'],
          'dueDate': '2026-12-20',
        },
        operationId: 'bad-batch',
      ),
      throwsA(
        isA<AgentToolException>().having(
          (error) => error.code,
          'code',
          'INVALID_ARGUMENT',
        ),
      ),
    );
    expect(
      () => executor.execute(
        name: 'task_batch_move',
        arguments: const {
          'tasks': [
            {'taskId': 'external::event-1', 'expectedVersion': 1},
          ],
          'projectId': 'inbox',
        },
        operationId: 'external-batch',
      ),
      throwsA(
        isA<AgentToolException>().having(
          (error) => error.code,
          'code',
          'READ_ONLY_EXTERNAL_EVENT',
        ),
      ),
    );
  });

  test('rejects invalid IANA timezones before writing the queue', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final repository = TaskRepository(database);
    final executor = AgentToolExecutor(
      repository: repository,
      externalCalendars: ExternalCalendarRepository(database),
    );
    expect(
      () => executor.execute(
        name: 'task_create',
        arguments: const {'title': '不存在时区', 'timezone': 'Invalid/Place'},
        operationId: 'invalid-zone',
      ),
      throwsA(
        isA<AgentToolException>().having(
          (error) => error.code,
          'code',
          'INVALID_ARGUMENT',
        ),
      ),
    );
    expect(repository.pendingMutations(), isEmpty);
  });

  test('approval binds tool, normalized arguments and write-space scope', () {
    final gate = AgentToolGate();
    const scope = AgentApprovalScope(
      dataSpaceKey: 'workspace-a',
      writerGeneration: 2,
    );
    gate.approve(
      'op-bound',
      name: 'task_update',
      arguments: const {
        'taskId': 'task-1',
        'expectedVersion': 3,
        'patch': {'title': '已确认'},
      },
      scope: scope,
    );
    expect(
      gate.call(
        enabledTools: AgentToolCatalog.names,
        name: 'task_update',
        arguments: const {
          'patch': {'title': '已确认'},
          'expectedVersion': 3,
          'taskId': 'task-1',
        },
        operationId: 'op-bound',
        invoke: () => {'id': 'task-1'},
        scope: scope,
      )['ok'],
      isTrue,
    );

    gate.approve(
      'op-mismatch',
      name: 'task_update',
      arguments: const {
        'taskId': 'task-1',
        'expectedVersion': 3,
        'patch': {'title': '已确认'},
      },
      scope: scope,
    );
    final mismatch = gate.call(
      enabledTools: AgentToolCatalog.names,
      name: 'task_update',
      arguments: const {
        'taskId': 'task-1',
        'expectedVersion': 3,
        'patch': {'title': '被篡改'},
      },
      operationId: 'op-mismatch',
      invoke: () => {'id': 'task-1'},
      scope: scope,
    );
    expect(mismatch['code'], 'APPROVAL_MISMATCH');

    gate.approve(
      'op-stale-scope',
      name: 'task_update',
      arguments: const {'taskId': 'task-1', 'expectedVersion': 3},
      scope: scope,
    );
    final stale = gate.call(
      enabledTools: AgentToolCatalog.names,
      name: 'task_update',
      arguments: const {'taskId': 'task-1', 'expectedVersion': 3},
      operationId: 'op-stale-scope',
      invoke: () => {'id': 'task-1'},
      scope: const AgentApprovalScope(
        dataSpaceKey: 'workspace-a',
        writerGeneration: 3,
      ),
    );
    expect(stale['code'], 'APPROVAL_MISMATCH');
  });

  test('task_list reports cache_miss outside the covered external window', () {
    final database = QhDatabase.inMemory();
    addTearDown(database.close);
    final external = ExternalCalendarRepository(database);
    external.replaceCache(
      subscriptions: const [
        ExternalCalendarSubscription(
          id: 'sub-1',
          kind: 'ics',
          name: '团队日历',
          color: '#5479D4',
          enabled: true,
        ),
      ],
      events: [
        ExternalEvent(
          id: 'event-1',
          subscriptionId: 'sub-1',
          calendarName: '团队日历',
          title: '设计评审',
          startDate: DateTime(2026, 12, 20),
          endDate: DateTime(2026, 12, 20),
        ),
      ],
      coverageFrom: DateTime(2025, 1, 1),
      coverageTo: DateTime(2027, 12, 31),
    );
    final executor = AgentToolExecutor(
      repository: TaskRepository(database),
      externalCalendars: external,
      clock: () => DateTime(2026, 12, 19, 10),
    );
    final outside = executor.execute(
      name: 'task_list',
      arguments: const {'from': '2035-01-01', 'to': '2035-01-02'},
      operationId: 'outside-cache',
    );
    expect((outside['external'] as Map)['status'], 'cache_miss');
    expect((outside['external'] as Map)['available'], isFalse);
    expect(outside['warnings'], isNotEmpty);
    expect((outside['external'] as Map).containsKey('warnings'), isFalse);

    final inside = executor.execute(
      name: 'task_list',
      arguments: const {'from': '2026-06-01', 'to': '2026-06-07'},
      operationId: 'inside-cache',
    );
    expect((inside['external'] as Map)['status'], 'ok');
  });

  test(
    'task_list validates limits, filters end dates and ignores disabled calendars',
    () {
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final repository = TaskRepository(database);
      repository.createTask(const TaskDraft(title: '只有结束日期'));
      final endDateOnly = repository.listActive().single;
      repository.saveTask(
        endDateOnly.copyWith(dueDate: null, endDate: DateTime(2026, 12, 20)),
      );
      final external = ExternalCalendarRepository(database);
      external.replaceCache(
        subscriptions: const [
          ExternalCalendarSubscription(
            id: 'disabled',
            kind: 'ics',
            name: '停用日历',
            color: '#5479D4',
            enabled: false,
          ),
        ],
        events: [
          ExternalEvent(
            id: 'disabled-event',
            subscriptionId: 'disabled',
            calendarName: '停用日历',
            title: '不应出现',
            startDate: DateTime(2026, 12, 20),
            endDate: DateTime(2026, 12, 20),
          ),
        ],
        coverageFrom: DateTime(2026, 1, 1),
        coverageTo: DateTime(2026, 12, 31),
      );
      final executor = AgentToolExecutor(
        repository: repository,
        externalCalendars: external,
        clock: () => DateTime(2026, 12, 19, 10),
      );

      final byEndDate = executor.execute(
        name: 'task_list',
        arguments: const {'from': '2026-12-20', 'to': '2026-12-20'},
        operationId: 'end-date-filter',
      );
      expect(byEndDate['tasks'], hasLength(1));
      expect(byEndDate['externalEvents'], isEmpty);
      expect((byEndDate['external'] as Map)['status'], 'not_configured');

      for (final limit in const [0, 1001, 1.5]) {
        expect(
          () => executor.execute(
            name: 'task_list',
            arguments: {'limit': limit},
            operationId: 'bad-limit-$limit',
          ),
          throwsA(
            isA<AgentToolException>().having(
              (error) => error.code,
              'code',
              'INVALID_ARGUMENT',
            ),
          ),
        );
      }
    },
  );

  test(
    'current_time and runtime configuration use the platform IANA timezone',
    () {
      addTearDown(resetSystemTimezoneForTesting);
      configureSystemTimezone('America/New_York');
      final database = QhDatabase.inMemory();
      addTearDown(database.close);
      final executor = AgentToolExecutor(
        repository: TaskRepository(database),
        externalCalendars: ExternalCalendarRepository(database),
        clock: () => DateTime(2026, 12, 19, 10),
      );
      final result = executor.execute(
        name: 'current_time',
        arguments: const {},
        operationId: 'current-time-zone',
      );
      expect(result['timezone'], 'America/New_York');
    },
  );
}

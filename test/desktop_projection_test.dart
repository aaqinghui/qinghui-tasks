import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/desktop_widget.dart';
import 'package:qinghui_tasks/domain/models/organizer.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/desktop_projection.dart';

void main() {
  final day = DateTime(2026, 12, 21);
  final prev = DateTime(2026, 12, 20);
  Task task(
    String id, {
    DateTime? start,
    int? time,
    DateTime? end,
    int? until,
    String project = 'inbox',
    bool done = false,
    bool repeats = false,
    List<String> tags = const [],
  }) => Task(
    id: id,
    title: '内容$id',
    createdAt: prev,
    updatedAt: prev,
    projectId: project,
    dueDate: start,
    dueTimeMinutes: time,
    endDate: end,
    endTimeMinutes: until,
    status: done ? TaskStatus.completed : TaskStatus.open,
    repeatKind: repeats ? TaskRepeatKind.daily : TaskRepeatKind.none,
    labels: tags,
  );
  DesktopProjection data(
    List<Task> tasks, {
    List<DayPlanItem> plan = const [],
    List<TaskTag> tags = const [],
    List<SavedTaskFilter> filters = const [],
  }) => DesktopProjection(
    tasks: tasks,
    projects: const {'inbox': '收集箱', 'p': '购物'},
    plans: (_) => plan,
    tags: tags,
    filters: filters,
  );
  test(
    'A04 all five style presets preserve private source and content controls',
    () {
      final base = DesktopConfig(DeskKind.list, {
        'private': true,
        'source': 'project',
        'projectId': 'p',
        'alias': '办公',
        'completed': true,
        'add': false,
      });
      expect(base.styles, hasLength(5));
      for (final name in base.styles) {
        final c = DesktopConfig.decode(base.style(name).toJson());
        expect(c.preset, name);
        expect(c.private, isTrue);
        expect(c.alias, '办公');
        expect(c.projectId, 'p');
        expect(c.flag('completed'), isTrue);
        expect(c.showAdd, isFalse);
        expect(c.withValues({'private': false}).showAdd, isFalse);
      }
    },
  );

  test(
    'A05 count and truncation use the entire result across seven daily windows',
    () {
      final d = data([for (var i = 0; i < 65; i++) task('item$i', start: day)]);
      final c = DesktopConfig(DeskKind.today);
      final days = d.windows(c, day).toList();
      expect(days, hasLength(7));
      expect(days.first['total'], 65);
      expect(days.first['count'], 65);
      expect(days.first['rows'], hasLength(32));
      expect(days.last['date'], '2026-12-27');
      for (var i = 1; i < days.length; i++) {
        expect(days[i - 1]['until'], days[i]['from']);
        expect(days[i]['total'], 65);
      }
      final safe = d.windows(c.withValues({'private': true}), day);
      expect(
        safe.every((w) => !w.containsKey('rows') && !w.containsKey('days')),
        isTrue,
      );
      expect(jsonEncode(safe.toList()), isNot(contains('item')));
    },
  );

  test(
    'A17 saved filters neither widen after deletion nor silently choose an add target',
    () {
      final d = data(
        [
          task('active', start: day),
          task('done', done: true, start: day),
          task('later'),
        ],
        filters: const [
          SavedTaskFilter(
            id: 'f',
            name: '今日',
            criteria: TaskFilterCriteria(dateScope: TaskFilterDateScope.today),
            updatedAt: 1,
          ),
          SavedTaskFilter(
            id: 'gone',
            name: '失效',
            criteria: TaskFilterCriteria(tagId: 'deleted'),
            updatedAt: 1,
          ),
        ],
      );
      final c = DesktopConfig(DeskKind.list, {
        'source': 'filter',
        'sourceId': 'f',
        'completed': true,
      });
      expect(d.view(c, day).tasks.single.id, 'active');
      expect(d.input(c), isNull);
      expect(d.input(c.withValues({'inputProjectId': 'p'})), 'p');
      expect(d.view(c.withValues({'sourceId': 'gone'}), day).invalid, isTrue);
      expect(
        d.view(c.withValues({'sourceId': 'missing'}), day).invalid,
        isTrue,
      );
      expect(d.view(c.withValues({'source': 'all'}), day).tasks, hasLength(3));
    },
  );

  test(
    'A13 next time boundaries and A14 six-row month include the final date',
    () {
      final d = data([
        task('meeting', start: day, time: 540, until: 570),
        task('other', start: day, time: 600),
        task('end', start: DateTime(2026, 3, 31)),
      ]);
      final c = DesktopConfig(DeskKind.nextTask);
      final first = d.view(c, DateTime(2026, 12, 21, 9, 29));
      expect(first.tasks.single.id, 'meeting');
      expect(first.nextBoundary, DateTime(2026, 12, 21, 9, 30));
      expect(d.view(c, first.nextBoundary!).tasks.single.id, 'other');
      final month = d.window(
        DesktopConfig(DeskKind.monthAgenda),
        DateTime(2026, 3, 1),
      );
      expect((month['days'] as List).last['count'], 1);
      expect((month['days'] as List).first['week'], 7);
      expect((month['days'] as List).last['date'], '2026-03-31');
    },
  );

  test(
    'W3 distinguishes all-day, start, continuation and end on each day across a year',
    () {
      final start = DateTime(2026, 12, 30);
      final end = DateTime(2027, 1, 1);
      final projection = data([
        task('all', start: start),
        task('span', start: start, time: 1320, end: end, until: 480),
        task('end', start: start, end: end, until: 495),
      ]);
      final c = DesktopConfig(DeskKind.fiveDays);
      final days = projection.window(c, start)['days'] as List;
      String detail(int day, String id) => ((days[day]['items'] as List)
          .singleWhere((e) => e['taskId'] == id))['detail'];
      expect(days[2]['label'], '1/1');
      expect(detail(0, 'all'), '全天');
      expect(detail(0, 'span'), '22:00');
      expect(detail(1, 'span'), '延续');
      expect(detail(2, 'span'), '延续至 08:00');
      expect(detail(2, 'end'), '延续至 08:15');
      final hidden =
          projection.window(c.withValues({'time': false}), start)['days']
              as List;
      expect(
        (hidden[2]['items'] as List).every((e) => e['detail'] == ''),
        isTrue,
      );
    },
  );
  test('W3 marks overlapping times without mixing a different day', () {
    final d = data([
      task('a', start: day, time: 480, until: 540),
      task('b', start: day, time: 510),
      task('c', start: day, time: 600),
    ]);
    final w = d.window(DesktopConfig(DeskKind.fiveDays), day);
    final rows = (w['days'] as List).first['items'] as List;
    expect(rows.map((row) => row['overlap']), [true, true, false]);
  });
  test('R05 unknown schedules cannot expose a desktop completion', () {
    final unsupported = task('legacy').copyWith(
      repeatConfig: {
        'type': 'unsupported_legacy_rule',
        'originalRule': {'type': 'daily', 'endType': 'count', 'endCount': 0},
      },
    );
    expect(unsupported.hasUnsupportedRule, isTrue);
    final rows =
        data([unsupported, task('ok')]).window(
              DesktopConfig(DeskKind.list, {'source': 'all'}),
              day,
            )['rows']
            as List;
    expect(
      rows.singleWhere((r) => r['taskId'] == 'legacy')['canCheck'],
      isFalse,
    );
    expect(rows.singleWhere((r) => r['taskId'] == 'ok')['canCheck'], isTrue);
  });
  test(
    'R08 reopened instance under an abandoned series appears on all five date cards',
    () {
      final r = task('rescued', start: prev, time: 780, repeats: true).copyWith(
        status: TaskStatus.cancelled,
        repeatConfig: {
          'instances': {
            '2026-12-21': {'kanbanStatus': ''},
          },
        },
      );
      final p = data([r]);
      for (final kind in [
        DeskKind.today,
        DeskKind.fiveDays,
        DeskKind.nextTask,
        DeskKind.monthAgenda,
        DeskKind.dayProgress,
      ]) {
        expect(
          p.view(DesktopConfig(kind), day).tasks.map((t) => t.occurrenceDate),
          ['2026-12-21'],
          reason: kind.name,
        );
      }
    },
  );
  test(
    'R08 completed Monday on Wednesday plan must not mask overdue Tuesday',
    () {
      final r = task(
        'daily',
        start: day,
        repeats: true,
      ).copyWith(completedOccurrences: {'2026-12-21'});
      final p = data(
        [r],
        plan: const [
          DayPlanItem(taskId: 'daily', occurrenceDate: '2026-12-21'),
        ],
      );
      final wednesday = DateTime(2026, 12, 23);
      expect(
        p
            .view(DesktopConfig(DeskKind.today), wednesday)
            .tasks
            .map((t) => t.occurrenceDate),
        unorderedEquals(['2026-12-22', '2026-12-23']),
      );
      expect(p.view(DesktopConfig(DeskKind.dayProgress), wednesday).done, 1);
    },
  );
  test('今日卡片切换到未来 7 天时，今天仍算第一天', () {
    final p = data([
      task('第七天', start: DateTime(2026, 12, 27)),
      task('第八天', start: DateTime(2026, 12, 28)),
    ]);
    final config = DesktopConfig(DeskKind.today, {'future': true});
    final future = p.view(config, day);
    expect(future.upcoming, isTrue);
    expect(future.tasks.map((t) => t.id), ['第七天']);
    expect(p.view(config, DateTime(2026, 12, 22)).tasks.map((t) => t.id), [
      '第七天',
      '第八天',
    ]);
  });

  test(
    'R16 and R18 legacy quick add, future add target and cross-year dates are explicit',
    () {
      final p = data([task('tomorrow', start: DateTime(2026, 12, 22))]);
      expect(
        p.window(
          DesktopConfig(DeskKind.quickAdd, {'legacy': true}),
          day,
        )['target'],
        '沿用当前页面',
      );
      expect(
        p.window(
          DesktopConfig(DeskKind.today, {'future': true}),
          day,
        )['addLabel'],
        '添加到今天',
      );
      final days =
          p.window(
                DesktopConfig(DeskKind.fiveDays),
                DateTime(2026, 12, 30),
              )['days']
              as List;
      expect(days[2]['label'], '1/1');
    },
  );
  test('R13 preview and native cards share fit decisions', () {
    final today = DesktopConfig(DeskKind.today);
    final small = DesktopLayout.measure(
      today,
      {'count': 5},
      size: '4×2',
      height: 125,
      width: 250,
      scale: 1,
    );
    expect(small.rows, 1);
    expect(small.overflow, 4);
    final month = DesktopConfig(DeskKind.monthAgenda);
    final full = data([]).window(month, DateTime(2026, 3, 2));
    final six = DesktopLayout.measure(
      month,
      full,
      size: '4×4',
      height: 200,
      width: 250,
      scale: 2,
    );
    expect(six.monthRows, 6);
    expect(six.cellHeight, greaterThan(10));
    expect(six.cellHeight * 7 + six.rowHeight, lessThanOrEqualTo(180));
    final week = DesktopConfig(DeskKind.fiveDays);
    final compact = DesktopLayout.measure(week.style('紧凑'), {}, size: '4×4');
    expect(
      compact.weekHeight,
      lessThan(DesktopLayout.measure(week, {}, size: '4×4').weekHeight),
    );
  });
  test(
    'R09 occurrence picker must recheck effective labels, priority and completion',
    () {
      final series = task('rr', start: prev, repeats: true, tags: ['tag'])
          .copyWith(
            priority: TaskPriority.high,
            repeatConfig: const {
              'instances': {
                '2026-12-20': {
                  'date': '2026-12-21',
                  'priority': 'low',
                  'tagIds': <String>[],
                },
              },
            },
          );
      final p = data(
        [series],
        tags: const [TaskTag(id: 'tag', name: '关注', projectId: 'inbox')],
        filters: const [
          SavedTaskFilter(
            id: 'high',
            name: '高',
            criteria: TaskFilterCriteria(priority: 'high'),
            updatedAt: 1,
          ),
        ],
      );
      for (final c in [
        DesktopConfig(DeskKind.list, {
          'source': 'tag',
          'sourceId': 'tag',
          'projectId': 'inbox',
        }),
        DesktopConfig(DeskKind.list, {'source': 'filter', 'sourceId': 'high'}),
      ]) {
        final options = p
            .range(day, day)
            .where((row) => p.acceptsInstance(c, row, day))
            .toList();
        expect(options.map((t) => t.occurrenceDate), ['2026-12-21']);
        expect(
          p.acceptsInstance(
            c,
            options.single.copyWith(status: TaskStatus.completed),
            day,
          ),
          isFalse,
        );
        expect(data([series]).acceptsInstance(c, options.single, day), isFalse);
      }
    },
  );
  test(
    'W2 keeps undated tasks, never leaks titles in count mode and never widens a vanished tag',
    () {
      final d = data(
        [
          task('milk', project: 'p', tags: ['采购']),
          task('other', tags: ['采购']),
        ],
        tags: const [TaskTag(id: 'tid', projectId: 'p', name: '采购')],
      );
      final c = DesktopConfig(DeskKind.list, {
        'source': 'tag',
        'sourceId': 'tid',
        'projectId': 'p',
      });
      expect(d.view(c, day).tasks.map((t) => t.id), ['milk']);
      expect(d.view(c.withValues({'sourceId': 'gone'}), day).invalid, isTrue);
      final safe = c.withValues({'private': true, 'alias': '私有别名'});
      final json = jsonEncode(d.window(safe, day));
      for (final text in [
        '采购',
        '购物',
        '私有别名',
        'milk',
        '内容',
        'taskId',
        'rows',
        'tid',
      ]) {
        expect(json, isNot(contains(text)));
      }
      expect(d.window(safe, day)['total'], 1);
    },
  );
  test(
    'W1 includes unscheduled plan once, W7 keeps completed planned occurrences and excludes historical overdue',
    () {
      final daily = task(
        'daily',
        start: prev,
        repeats: true,
      ).copyWith(completedOccurrences: {'2026-12-20'});
      final d = data(
        [daily, task('x'), task('other', start: prev)],
        plan: const [
          DayPlanItem(taskId: 'daily', occurrenceDate: '2026-12-20'),
          DayPlanItem(taskId: 'x'),
        ],
      );
      expect(
        d.view(DesktopConfig(DeskKind.today), day).tasks.map((e) => e.id),
        unorderedEquals(['x', 'daily', 'other']),
      );
      final progress = d.view(DesktopConfig(DeskKind.dayProgress), day);
      expect(progress.tasks.length, 3);
      expect(progress.done, 1);
      expect(progress.tasks.any((e) => e.id == 'other'), isFalse);
    },
  );
  test('W5 end-only is a single point on the effective end date', () {
    final d = data([
      task('end', start: prev, end: day, until: 1080),
      task('first', start: day, time: 930),
    ]);
    final c = DesktopConfig(DeskKind.nextTask);
    expect(d.view(c, day).tasks.single.id, 'first');
    for (final minute in [1079, 1080]) {
      expect(
        d
            .view(c, day.add(Duration(minutes: minute, seconds: 59)))
            .tasks
            .single
            .id,
        'end',
      );
    }
    expect(d.view(c, day.add(const Duration(minutes: 1081))).tasks, isEmpty);
  });
  test('W3 five dates and W6 complete leap month with calendar marks', () {
    final leap = DateTime(2024, 2, 29);
    final d = data([task('last', start: leap)]);
    final weeks =
        d.window(DesktopConfig(DeskKind.fiveDays), leap)['days'] as List;
    expect(weeks.length, 5);
    expect(weeks[1]['date'], '2024-03-01');
    final days =
        d.window(DesktopConfig(DeskKind.monthAgenda), leap)['days'] as List;
    expect(days.length, 29);
    expect(days.last['count'], 1);
  });
  test('W4 and W8 carry no task or conversation data', () {
    final d = data([task('secret', start: day)]);
    for (final kind in [DeskKind.quickAdd, DeskKind.assistant]) {
      expect(
        jsonEncode(d.window(DesktopConfig(kind), day)),
        isNot(contains('secret')),
      );
    }
  });
}

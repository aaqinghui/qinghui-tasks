import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/transfer/export_scope.dart';
import 'package:qinghui_tasks/domain/transfer/task_csv.dart';

void main() {
  test('explicit source timezone wins over the receiving device', () {
    const file =
        'Title,List Name,Start Date,Is All Day,TimeZone,Priority,Status\n会议,工作,2027-01-13T04:30:00+0000,N,America/New_York,5,0';
    final row = TaskCsv.parse(
      file,
      dida: true,
      zone: 'Asia/Shanghai',
    ).rows.single;
    expect(row.task.timezone, 'America/New_York');
    expect(row.task.dueDate, DateTime(2027, 1, 12));
    expect(row.task.dueTimeMinutes, 1410);
    expect(row.task.priority, TaskPriority.high);
  });

  final start = DateTime(2027, 1, 1);
  Task make(String text) => Task(
    id: 'one',
    title: text,
    note: '包,含"引号"\n中文🗓️',
    projectId: 'work',
    dueDate: start,
    dueTimeMinutes: 0,
    createdAt: start,
    updatedAt: start,
    scheduleReminderEnabled: false,
    labels: const ['A', 'B'],
  );
  test(
    'CSV escapes risky text and quotes while preserving all original values',
    () {
      final csv = TaskCsv.encode(
        [make('=10+5')],
        projectNames: const {'work': '工作'},
      );
      expect(csv, contains("'=10+5"));
      final parsed = TaskCsv.parse(csv);
      expect(parsed.issues, isEmpty);
      final item = parsed.rows.single;
      expect(item.project, '工作');
      expect(item.task.note, make('').note);
      expect(item.task.title, '=10+5');
      expect(item.task.dueTimeMinutes, 0);
      expect(item.task.scheduleReminderEnabled, false);
      expect(item.task.labels, ['A', 'B']);
    },
  );
  test(
    'Chinese headers, invalid dates, quoted line breaks and duplicate IDs',
    () {
      final p = TaskCsv.parse(
        '编号,标题,开始日期,描述\r\na,一个,2027-01-01,"多行\n备注"\r\nb,坏日期,2027-02-30,\r\na,重复,,',
      );
      expect(p.rows, hasLength(1));
      expect(p.issues, hasLength(2));
      expect(p.rows.single.task.note, '多行\n备注');
      expect(() => TaskCsv.parse('title\n"unfinished'), throwsFormatException);
    },
  );
  test('privacy follows the effective project in both directions', () {
    final series = make('工作会议').copyWith(
      repeatKind: TaskRepeatKind.daily,
      repeatConfig: const {
        'instances': {
          '2027-01-02': {
            'projectId': 'private',
            'title': '私人标记',
            'note': '私密备忘',
            'url': 'https://private.invalid',
          },
        },
      },
    );
    final work = ExportScope(projects: {'work'}).select([series]);
    final csv = TaskCsv.encode(work.tasks);
    expect(csv, isNot(contains('私人标记')));
    expect(csv, isNot(contains('private.invalid')));
    expect(
      work.tasks.single.repeatConfig['excludeDates'],
      contains('2027-01-02'),
    );
    final other = ExportScope(projects: {'private'}).select([series]);
    expect(other.tasks.single.title, '私人标记');
    expect(other.tasks.single.repeats, false);
    expect(other.tasks.single.repeatConfig, isEmpty);
  });
  test(
    'an explicitly reopened instance is exported without its completed parent',
    () {
      final t = make('重开').copyWith(
        status: TaskStatus.completed,
        repeatKind: TaskRepeatKind.daily,
        repeatConfig: const {
          'instances': {
            '2027-01-02': {'completed': false},
          },
        },
      );
      final result = ExportScope(completed: false).select([t]);
      expect(result.tasks.single.isOpen, true);
      expect(result.tasks.single.dueDate, DateTime(2027, 1, 2));
    },
  );
}

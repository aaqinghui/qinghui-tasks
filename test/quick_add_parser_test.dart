import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/task.dart';
import 'package:qinghui_tasks/domain/services/quick_add_parser.dart';

void main() {
  final today = DateTime(2026, 12, 19);

  test('parses Chinese date, time, label and priority', () {
    final result = QuickAddParser.parse('明天下午三点交周报 #工作 !高', today: today);

    expect(result.title, '交周报');
    expect(result.dueDate, DateTime(2026, 12, 20));
    expect(result.dueTimeMinutes, 15 * 60);
    expect(result.labels, ['工作']);
    expect(result.priority, TaskPriority.high);
  });

  test('parses project and advance reminder without crossing midnight', () {
    final result = QuickAddParser.parse(
      '整理方案 @收集箱 2026-12-21 09:30 提前30分钟 !p2',
      today: today,
    );

    expect(result.title, '整理方案');
    expect(result.projectName, '收集箱');
    expect(result.dueDate, DateTime(2026, 12, 21));
    expect(result.dueTimeMinutes, 9 * 60 + 30);
    expect(result.reminderTimeMinutes, 9 * 60);
    expect(result.priority, TaskPriority.medium);
  });

  test('keeps cross-midnight advance reminder as ignored', () {
    final result = QuickAddParser.parse('明天 00:15 提交 提前30分钟', today: today);

    expect(result.dueTimeMinutes, 15);
    expect(result.advanceIgnored, isTrue);
    expect(result.reminderTimeMinutes, 15);
  });

  test('relative weekday and month end stay local dates', () {
    final weekday = QuickAddParser.parse('下周三复盘', today: today);
    expect(weekday.dueDate, DateTime(2026, 12, 23));

    final monthEnd = QuickAddParser.parse('月底整理账单', today: today);
    expect(monthEnd.dueDate, DateTime(2026, 12, 31));
  });

  test('leaves a URL as the task title', () {
    final result = QuickAddParser.parse(
      'https://example.com/read?q=1',
      today: today,
    );
    expect(result.title, 'https://example.com/read?q=1');
    expect(result.dueDate, isNull);
  });
}

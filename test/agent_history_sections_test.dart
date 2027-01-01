import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/domain/models/agent_conversation_models.dart';
import 'package:qinghui_tasks/domain/services/agent_history_sections.dart';

AgentConversation _conversation(String id, DateTime? updatedAt) {
  return AgentConversation(
    id: id,
    title: id,
    updatedAt: updatedAt?.millisecondsSinceEpoch ?? 0,
  );
}

void main() {
  test('groups history by local day, sorts stably and labels time', () {
    final now = DateTime(2026, 12, 25, 9, 30);
    final sections = groupAgentHistory([
      _conversation('yesterday', DateTime(2026, 12, 24, 23, 58)),
      _conversation('today-old', DateTime(2026, 12, 25, 7)),
      _conversation('older', DateTime(2026, 12, 20, 12)),
      _conversation('unknown', null),
      _conversation('today-recent', DateTime(2026, 12, 25, 9, 10)),
      _conversation('previous-year', DateTime(2025, 12, 31, 18, 5)),
    ], now: now);

    expect(sections.map((section) => section.label), [
      '今天',
      '昨天',
      '12 月 20 日',
      '2025 年 12 月 31 日',
      '较早',
    ]);
    expect(sections.first.entries.map((entry) => entry.conversation.id), [
      'today-recent',
      'today-old',
    ]);
    expect(sections.first.entries.map((entry) => entry.timeLabel), [
      '20 分钟前',
      '07:00',
    ]);
    expect(sections[1].entries.single.timeLabel, '23:58');
    expect(sections[2].entries.single.timeLabel, '12:00');
    expect(sections[3].entries.single.timeLabel, '18:05');
    expect(sections[4].entries.single.timeLabel, '未知时间');
  });

  test('New Year keeps yesterday relative and dates older history by year', () {
    final sections = groupAgentHistory([
      _conversation('today', DateTime(2027, 1, 1, 8)),
      _conversation('yesterday', DateTime(2026, 12, 31, 21, 16)),
      _conversation('older', DateTime(2026, 12, 27, 12)),
    ], now: DateTime(2027, 1, 1, 9));

    expect(sections.map((section) => section.label), [
      '今天',
      '昨天',
      '2026 年 12 月 27 日',
    ]);
  });

  test('same timestamp keeps id order and does not mutate input', () {
    final at = DateTime(2026, 12, 25, 9);
    final input = [_conversation('b', at), _conversation('a', at)];
    final sections = groupAgentHistory(
      input,
      now: DateTime(2026, 12, 25, 9, 1),
    );

    expect(sections.single.entries.map((entry) => entry.conversation.id), [
      'a',
      'b',
    ]);
    expect(input.map((item) => item.id), ['b', 'a']);
  });
}

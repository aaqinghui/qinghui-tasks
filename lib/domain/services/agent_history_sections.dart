// Groups conversation history by local calendar day without mutating state.
// The caller supplies "now" so midnight, timezone and DST behavior stay testable.
import '../models/agent_conversation_models.dart';

/// One history card with a local time label computed against the supplied now.
class AgentHistoryEntry {
  const AgentHistoryEntry({
    required this.conversation,
    required this.timeLabel,
  });

  final AgentConversation conversation;
  final String timeLabel;
}

/// A date heading and its newest-first history entries.
class AgentHistorySection {
  const AgentHistorySection({required this.label, required this.entries});

  final String label;
  final List<AgentHistoryEntry> entries;
}

/// Returns stable, newest-first history sections for presentation only.
List<AgentHistorySection> groupAgentHistory(
  Iterable<AgentConversation> conversations, {
  required DateTime now,
}) {
  final nowLocal = now.toLocal();
  final sorted = conversations.toList(growable: false)
    ..sort((left, right) {
      final byTime = right.updatedAt.compareTo(left.updatedAt);
      return byTime != 0 ? byTime : left.id.compareTo(right.id);
    });
  final buckets = <String, List<AgentHistoryEntry>>{};
  for (final conversation in sorted) {
    final local = _localDate(conversation.updatedAt);
    final label = local == null ? '较早' : _groupLabel(local, nowLocal);
    buckets
        .putIfAbsent(label, () => [])
        .add(
          AgentHistoryEntry(
            conversation: conversation,
            timeLabel: _timeLabel(local, nowLocal),
          ),
        );
  }
  return [
    for (final entry in buckets.entries)
      AgentHistorySection(label: entry.key, entries: entry.value),
  ];
}

DateTime? _localDate(int epochMs) {
  if (epochMs <= 0) return null;
  return DateTime.fromMillisecondsSinceEpoch(epochMs, isUtc: false).toLocal();
}

String _groupLabel(DateTime value, DateTime now) {
  final dayDelta = _calendarDay(now).difference(_calendarDay(value)).inDays;
  if (dayDelta == 0) return '今天';
  if (dayDelta == 1) return '昨天';
  if (value.year == now.year) return '${value.month} 月 ${value.day} 日';
  return '${value.year} 年 ${value.month} 月 ${value.day} 日';
}

DateTime _calendarDay(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

String _timeLabel(DateTime? value, DateTime now) {
  if (value == null) return '未知时间';
  final diff = now.difference(value);
  if (!diff.isNegative && diff.inMinutes < 1) return '刚刚更新';
  if (!diff.isNegative && diff.inMinutes < 60) {
    return '${diff.inMinutes} 分钟前';
  }
  final hour = value.hour.toString().padLeft(2, '0');
  final minute = value.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

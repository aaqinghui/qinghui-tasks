// Prompt library models, validation and template context.
import 'dart:convert';

import 'package:characters/characters.dart';

import '../services/generated/qh_control_policy.dart';

class AgentPromptItem {
  const AgentPromptItem({
    required this.id,
    required this.label,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String label;
  final String content;
  final int createdAt;
  final int updatedAt;

  AgentPromptItem copyWith({String? label, String? content, int? updatedAt}) {
    return AgentPromptItem(
      id: id,
      label: label ?? this.label,
      content: content ?? this.content,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'content': content,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

abstract final class AgentPromptRules {
  static const labelMaxLength = QhControlPolicy.agentPromptLabelMax;
  static const contentMaxLength = QhControlPolicy.agentPromptMaxLength;

  static const _defaultSpecs = <(String, String, String)>[
    ('seed-today-incomplete', '今天未完成', '今天还有哪些任务没完成？'),
    ('seed-plan-three', '规划今天', '帮我规划今天最重要的三件事'),
    ('seed-week-done', '本周回顾', '这周完成了哪些任务？'),
    ('seed-remind-meeting', '添加提醒', '明天上午十点提醒我开会'),
  ];
  static const _legacySpecs = <(String, String, String)>[
    ('seed-weekly-report', '交周报', '明天下午三点提醒我交周报'),
    ('seed-week-incomplete', '本周未完成', '这周还有哪些没完成的任务'),
    ('seed-move-task', '移动任务', '把「整理书桌」移到生活清单'),
  ];

  static String? validate(String label, String content) {
    final trimmedLabel = label.trim();
    final trimmedContent = content.trim();
    if (trimmedLabel.isEmpty) return '标签不能为空';
    if (trimmedLabel.characters.length > labelMaxLength) {
      return '标签不能超过 $labelMaxLength 个字符';
    }
    if (trimmedContent.isEmpty) return '内容不能为空';
    if (trimmedContent.characters.length > contentMaxLength) {
      return '内容不能超过 $contentMaxLength 个字符';
    }
    return null;
  }

  static List<AgentPromptItem> defaults(int now) {
    return [
      for (final spec in _defaultSpecs)
        AgentPromptItem(
          id: spec.$1,
          label: spec.$2,
          content: spec.$3,
          createdAt: now,
          updatedAt: now,
        ),
    ];
  }

  static List<AgentPromptItem> decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const [];
    }
    if (decoded is! List) return const [];
    final result = <AgentPromptItem>[];
    final seen = <String>{};
    for (final value in decoded) {
      if (value is! Map) continue;
      final id = value['id'] is String ? (value['id'] as String).trim() : '';
      final label = value['label'] is String
          ? (value['label'] as String).trim()
          : '';
      final content = value['content'] is String
          ? (value['content'] as String).trim()
          : '';
      if (id.isEmpty || label.isEmpty || content.isEmpty || !seen.add(id)) {
        continue;
      }
      final createdAtRaw = value['createdAt'];
      final createdAt = createdAtRaw is int ? createdAtRaw : 0;
      final updatedAtRaw = value['updatedAt'];
      final updatedAt = updatedAtRaw is int ? updatedAtRaw : createdAt;
      result.add(
        AgentPromptItem(
          id: id,
          label: label,
          content: content,
          createdAt: createdAt,
          updatedAt: updatedAt,
        ),
      );
    }
    return result;
  }

  static List<AgentPromptItem> prepare({
    required String? raw,
    required bool seeded,
    required int now,
  }) {
    final existing = decode(raw);
    if (!seeded) {
      return existing.isEmpty ? defaults(now) : existing;
    }
    final untouchedLegacyIds = <String>{};
    for (final prompt in existing) {
      for (final seed in _legacySpecs) {
        if (prompt.id == seed.$1 &&
            prompt.label == seed.$2 &&
            prompt.content == seed.$3) {
          untouchedLegacyIds.add(prompt.id);
        }
      }
    }
    if (untouchedLegacyIds.isEmpty) return existing;
    final currentSeedIds = _defaultSpecs.map((seed) => seed.$1).toSet();
    final custom = existing
        .where(
          (prompt) =>
              !untouchedLegacyIds.contains(prompt.id) &&
              !currentSeedIds.contains(prompt.id),
        )
        .toList(growable: false);
    return [...defaults(now), ...custom];
  }
}

abstract final class AgentPromptTemplate {
  static const maxLength = QhControlPolicy.agentPromptMaxLength;

  /// Each variable supplies its wire name, display label and display example.
  static const variables = <(String, String, String)>[
    ('time', '当前时间', '14:30'),
    ('date', '今天日期', '2026-12-08'),
    ('datetime', '日期和时间', '2026-12-08 14:30'),
    ('timezone', '时区', 'Asia/Shanghai'),
    ('weekday', '星期', '星期二'),
  ];

  static final _known = {for (final variable in variables) variable.$1};

  static String? validate(String template) {
    if (template.length > maxLength) {
      return '提示词不能超过 $maxLength 个字符';
    }
    var index = template.indexOf('{{');
    while (index >= 0) {
      final close = template.indexOf('}}', index + 2);
      if (close < 0) return '变量缺少结束的 }}';
      final name = template.substring(index + 2, close).trim();
      if (!_known.contains(name)) return '未知变量：{{$name}}';
      index = template.indexOf('{{', close + 2);
    }
    return null;
  }
}

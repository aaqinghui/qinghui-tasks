import 'dart:convert';

class AgentToolDefinition {
  const AgentToolDefinition({
    required this.name,
    required this.label,
    required this.description,
    required this.write,
  });

  final String name;
  final String label;
  final String description;
  final bool write;
}

abstract final class AgentToolCatalog {
  static const version = 2;

  static const tools = <AgentToolDefinition>[
    AgentToolDefinition(
      name: 'current_time',
      label: '获取当前时间',
      description: '读取调用时刻的日期、时间、星期和时区。',
      write: false,
    ),
    AgentToolDefinition(
      name: 'metadata_list',
      label: '读取清单与分类',
      description: '读取当前工作区的清单、分类、标签与筛选器。',
      write: false,
    ),
    AgentToolDefinition(
      name: 'task_list',
      label: '查询任务与日程',
      description: '按日期、清单、分类、状态或关键词查询任务，并合并只读外部日程。',
      write: false,
    ),
    AgentToolDefinition(
      name: 'task_get',
      label: '读取任务',
      description: '按完整 ID 读取任务或只读外部日程。',
      write: false,
    ),
    AgentToolDefinition(
      name: 'task_create',
      label: '创建任务',
      description: '创建本地任务并按默认策略保存提醒。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_update',
      label: '修改任务',
      description: '按 expectedVersion 更新任务字段。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_complete',
      label: '完成或恢复任务',
      description: '按 expectedVersion 完成或恢复任务。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_move',
      label: '移动任务',
      description: '按 expectedVersion 移动到另一清单。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_delete',
      label: '删除任务',
      description: '将任务移到最近删除。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_restore',
      label: '恢复任务',
      description: '从最近删除恢复任务。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_purge',
      label: '彻底删除任务',
      description: '彻底删除最近删除中的任务，不可恢复。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_batch_reschedule',
      label: '批量改期',
      description: '一次审批多个任务的日期改期，允许部分成功。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'task_batch_move',
      label: '批量移动',
      description: '一次审批把多个任务移到同一清单，允许部分成功。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'project_create',
      label: '创建清单',
      description: '创建一个本地清单。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'project_update',
      label: '修改清单',
      description: '按 expectedVersion 修改清单名称、颜色或归档状态。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'category_create',
      label: '创建分类',
      description: '创建一个任务分类。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'category_update',
      label: '修改分类',
      description: '按 expectedVersion 修改分类。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'category_delete',
      label: '删除分类',
      description: '删除未被任务引用的分类。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'tag_create',
      label: '创建标签',
      description: '在清单下创建标签。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'tag_update',
      label: '修改标签',
      description: '按 expectedVersion 修改标签。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'tag_delete',
      label: '删除标签',
      description: '删除标签并移除任务上的引用。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'filter_create',
      label: '创建筛选器',
      description: '保存命名筛选条件。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'filter_update',
      label: '修改筛选器',
      description: '按 expectedVersion 修改筛选器。',
      write: true,
    ),
    AgentToolDefinition(
      name: 'filter_delete',
      label: '删除筛选器',
      description: '删除保存的筛选器。',
      write: true,
    ),
  ];

  static const names = <String>{
    'current_time',
    'metadata_list',
    'task_list',
    'task_get',
    'task_create',
    'task_update',
    'task_complete',
    'task_move',
    'task_delete',
    'task_restore',
    'task_purge',
    'task_batch_reschedule',
    'task_batch_move',
    'project_create',
    'project_update',
    'category_create',
    'category_update',
    'category_delete',
    'tag_create',
    'tag_update',
    'tag_delete',
    'filter_create',
    'filter_update',
    'filter_delete',
  };
  static const writeNames = <String>{
    'task_create',
    'task_update',
    'task_complete',
    'task_move',
    'task_delete',
    'task_restore',
    'task_purge',
    'task_batch_reschedule',
    'task_batch_move',
    'project_create',
    'project_update',
    'category_create',
    'category_update',
    'category_delete',
    'tag_create',
    'tag_update',
    'tag_delete',
    'filter_create',
    'filter_update',
    'filter_delete',
  };

  static AgentToolDefinition? find(String name) {
    for (final tool in tools) {
      if (tool.name == name) return tool;
    }
    return null;
  }

  static String labelOf(String name) => find(name)?.label ?? name;

  static bool isWrite(String name) => writeNames.contains(name);
}

class AgentProviderProfile {
  const AgentProviderProfile({
    required this.id,
    required this.name,
    required this.defaultApi,
    required this.baseUrl,
    this.apis = const [
      'openai-completions',
      'openai-responses',
      'anthropic-messages',
      'google-generative-ai',
    ],
    this.baseUrls = const {},
  });

  final String id;
  final String name;
  final String defaultApi;
  final String baseUrl;
  final List<String> apis;
  final Map<String, String> baseUrls;

  String baseUrlFor(String api) => baseUrls[api] ?? baseUrl;
}

abstract final class AgentProviderCatalog {
  // OpenCode Go's System One endpoint serves classifiers, not chat models.
  // Only repair this exact first-party URL. Never redirect custom proxies.
  static String chatBaseUrl(String raw, String api) {
    final url = raw.trim();
    const classifier = 'https://opencode.ai/inference/go/systemone/v1';
    if ((api == 'openai-completions' || api == 'openai-responses') &&
        (url == classifier || url == '$classifier/')) {
      return find('opencode-go').baseUrlFor(api);
    }
    return url;
  }

  static const providers = <AgentProviderProfile>[
    AgentProviderProfile(
      id: 'opencode-go',
      name: 'OpenCode Go',
      defaultApi: 'openai-completions',
      baseUrl: 'https://opencode.ai/inference/go/openai/v1',
      baseUrls: {
        'openai-completions': 'https://opencode.ai/inference/go/openai/v1',
        'openai-responses': 'https://opencode.ai/inference/go/openai/v1',
        'anthropic-messages': 'https://opencode.ai/inference/go/anthropic',
        'google-generative-ai':
            'https://opencode.ai/inference/go/google/v1beta',
      },
    ),
    AgentProviderProfile(
      id: 'deepseek',
      name: 'DeepSeek',
      defaultApi: 'openai-completions',
      baseUrl: 'https://api.deepseek.com',
      apis: ['openai-completions'],
      baseUrls: {'openai-completions': 'https://api.deepseek.com'},
    ),
    AgentProviderProfile(
      id: 'openai',
      name: 'OpenAI',
      defaultApi: 'openai-responses',
      baseUrl: 'https://api.openai.com/v1',
      apis: ['openai-responses'],
      baseUrls: {'openai-responses': 'https://api.openai.com/v1'},
    ),
    AgentProviderProfile(
      id: 'anthropic',
      name: 'Anthropic',
      defaultApi: 'anthropic-messages',
      baseUrl: 'https://api.anthropic.com',
      apis: ['anthropic-messages'],
      baseUrls: {'anthropic-messages': 'https://api.anthropic.com'},
    ),
    AgentProviderProfile(
      id: 'google',
      name: 'Google',
      defaultApi: 'google-generative-ai',
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
      apis: ['google-generative-ai'],
      baseUrls: {
        'google-generative-ai':
            'https://generativelanguage.googleapis.com/v1beta',
      },
    ),
    AgentProviderProfile(
      id: 'custom',
      name: '自定义',
      defaultApi: 'openai-completions',
      baseUrl: '',
    ),
  ];

  static AgentProviderProfile find(String id) {
    return providers.firstWhere(
      (provider) => provider.id == id,
      orElse: () => providers.last,
    );
  }
}

class AgentCustomModel {
  const AgentCustomModel({
    required this.provider,
    required this.api,
    required this.id,
    required this.name,
  });

  final String provider;
  final String api;
  final String id;
  final String name;

  Map<String, Object?> toJson() => {
    'provider': provider,
    'api': api,
    'id': id,
    'name': name,
  };

  static AgentCustomModel? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final provider = raw['provider'] as String? ?? '';
    final api = raw['api'] as String? ?? '';
    final id = raw['id'] as String? ?? '';
    if (provider.isEmpty || api.isEmpty || id.trim().isEmpty) return null;
    final name = (raw['name'] as String? ?? '').trim();
    return AgentCustomModel(
      provider: provider,
      api: api,
      id: id.trim(),
      name: name.isEmpty ? id.trim() : name,
    );
  }
}

class AgentProfileModel {
  const AgentProfileModel({required this.id, required this.name});

  final String id;
  final String name;

  String get displayName => name.trim().isEmpty ? id : name.trim();

  Map<String, Object?> toJson() => {'id': id, 'name': name};

  static AgentProfileModel? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = raw['id'];
    if (rawId is! String) return null;
    final id = rawId.trim();
    if (id.isEmpty) return null;
    final rawName = raw['name'];
    final name = rawName is String ? rawName.trim() : '';
    return AgentProfileModel(id: id, name: name.isEmpty ? id : name);
  }
}

class AgentProviderProfileConfig {
  const AgentProviderProfileConfig({
    required this.id,
    required this.preset,
    required this.name,
    required this.api,
    required this.baseUrl,
    required this.selectedModel,
    this.models = const [],
    this.enabled = true,
  });

  final String id;
  final String preset;
  final String name;
  final String api;
  final String baseUrl;
  final String selectedModel;
  final List<AgentProfileModel> models;
  final bool enabled;

  AgentProfileModel? model(String id) {
    for (final item in models) {
      if (item.id == id) return item;
    }
    return null;
  }

  AgentProviderProfileConfig copyWith({
    String? preset,
    String? name,
    String? api,
    String? baseUrl,
    String? selectedModel,
    List<AgentProfileModel>? models,
    bool? enabled,
  }) {
    return AgentProviderProfileConfig(
      id: id,
      preset: preset ?? this.preset,
      name: name ?? this.name,
      api: api ?? this.api,
      baseUrl: baseUrl ?? this.baseUrl,
      selectedModel: selectedModel ?? this.selectedModel,
      models: models ?? this.models,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'preset': preset,
    'name': name,
    'api': api,
    'baseUrl': baseUrl,
    'selectedModel': selectedModel,
    'models': [for (final model in models) model.toJson()],
    'enabled': enabled,
  };

  static AgentProviderProfileConfig? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawId = raw['id'];
    if (rawId is! String) return null;
    final id = rawId.trim();
    if (id.isEmpty) return null;
    final rawPreset = raw['preset'] is String ? raw['preset'] as String : '';
    final preset =
        AgentProviderCatalog.providers.any(
          (provider) => provider.id == rawPreset,
        )
        ? rawPreset
        : 'custom';
    final profile = AgentProviderCatalog.find(preset);
    final rawApi = raw['api'] is String ? raw['api'] as String : '';
    final api = profile.apis.contains(rawApi) ? rawApi : profile.defaultApi;
    final rawName = raw['name'] is String ? (raw['name'] as String).trim() : '';
    final models = <AgentProfileModel>[];
    final seen = <String>{};
    final rawModels = raw['models'];
    if (rawModels is List) {
      for (final value in rawModels) {
        final model = AgentProfileModel.fromJson(value);
        if (model != null && seen.add(model.id)) {
          models.add(
            AgentProfileModel(
              id: model.id.length <= 100
                  ? model.id
                  : model.id.substring(0, 100),
              name: model.name.length <= 100
                  ? model.name
                  : model.name.substring(0, 100),
            ),
          );
        }
        if (models.length >= 200) break;
      }
    }
    final selectedRaw = raw['selectedModel'] ?? raw['model'];
    final selected = selectedRaw is String ? selectedRaw.trim() : '';
    if (selected.isNotEmpty && seen.add(selected)) {
      models.add(AgentProfileModel(id: selected, name: selected));
    }
    final rawUrl = raw['baseUrl'] is String
        ? (raw['baseUrl'] as String).trim()
        : '';
    final rawNameValue = rawName.isEmpty ? profile.name : rawName;
    return AgentProviderProfileConfig(
      id: id,
      preset: preset,
      name: rawNameValue.length <= 30
          ? rawNameValue
          : rawNameValue.substring(0, 30),
      api: api,
      baseUrl: rawUrl.isEmpty ? profile.baseUrlFor(api) : rawUrl,
      selectedModel: selected,
      models: models,
      enabled: raw['enabled'] != false,
    );
  }
}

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
  static const labelMaxLength = 20;
  static const contentMaxLength = 2000;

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
    if (trimmedLabel.length > labelMaxLength) {
      return '标签不能超过 $labelMaxLength 个字符';
    }
    if (trimmedContent.isEmpty) return '内容不能为空';
    if (trimmedContent.length > contentMaxLength) {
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
  static const maxLength = 2000;

  static const variables = <(String, String)>[
    ('time', '当前时间，例如 14:30'),
    ('date', '今天日期，例如 2026-12-08'),
    ('datetime', '日期和时间'),
    ('timezone', 'IANA 时区，例如 Asia/Shanghai'),
    ('weekday', '星期，例如 星期二'),
  ];

  static const _known = <String>{
    'time',
    'date',
    'datetime',
    'timezone',
    'weekday',
  };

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

class AgentModelSettings {
  const AgentModelSettings({
    this.provider = 'opencode-go',
    this.providerName = 'OpenCode Go',
    this.api = 'openai-completions',
    this.baseUrl = 'https://opencode.ai/inference/go/openai/v1',
    this.model = 'deepseek-v4.1-flash',
    this.thinkingLevel = 'medium',
    this.promptTemplate = '',
    this.enabledTools = AgentToolCatalog.names,
    this.customModels = const [],
    this.hasApiKey = false,
  });

  final String provider;
  final String providerName;
  final String api;
  final String baseUrl;
  final String model;
  final String thinkingLevel;
  final String promptTemplate;
  final Set<String> enabledTools;
  final List<AgentCustomModel> customModels;
  final bool hasApiKey;

  AgentModelSettings copyWith({
    String? provider,
    String? providerName,
    String? api,
    String? baseUrl,
    String? model,
    String? thinkingLevel,
    String? promptTemplate,
    Set<String>? enabledTools,
    List<AgentCustomModel>? customModels,
    bool? hasApiKey,
  }) {
    return AgentModelSettings(
      provider: provider ?? this.provider,
      providerName: providerName ?? this.providerName,
      api: api ?? this.api,
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
      thinkingLevel: thinkingLevel ?? this.thinkingLevel,
      promptTemplate: promptTemplate ?? this.promptTemplate,
      enabledTools: enabledTools ?? this.enabledTools,
      customModels: customModels ?? this.customModels,
      hasApiKey: hasApiKey ?? this.hasApiKey,
    );
  }

  Map<String, dynamic> toRuntimeConfig({
    required String timezone,
    required bool hasApiKey,
    String databaseName = '',
  }) {
    return {
      'provider': provider,
      'providerName': providerName,
      'api': api,
      'baseUrl': baseUrl,
      'model': model,
      'apiKey': hasApiKey ? '__QH_HOST_MANAGED__' : '',
      'keyProvider': provider,
      'thinkingLevel': thinkingLevel,
      'timezone': timezone,
      'promptTemplate': promptTemplate,
      'customModels': [for (final model in customModels) model.toJson()],
      if (databaseName.isNotEmpty) 'databaseName': databaseName,
      'enabledTools': AgentToolCatalog.tools
          .map((tool) => tool.name)
          .where(enabledTools.contains)
          .toList(growable: false),
    };
  }
}

class AgentConversation {
  const AgentConversation({
    required this.id,
    required this.title,
    required this.updatedAt,
    this.deleted = false,
    this.snapshotJson = '',
  });

  final String id;
  final String title;
  final int updatedAt;
  final bool deleted;
  final String snapshotJson;
}

class AgentApprovalField {
  const AgentApprovalField({required this.label, required this.value});

  final String label;
  final String value;
}

class AgentApprovalRequest {
  const AgentApprovalRequest({
    required this.operationId,
    required this.name,
    required this.label,
    required this.title,
    required this.summary,
    this.fields = const [],
    this.warning = '',
    this.details = '',
  });

  final String operationId;
  final String name;
  final String label;
  final String title;
  final String summary;
  final List<AgentApprovalField> fields;
  final String warning;
  final String details;

  static AgentApprovalRequest? fromEvent(Map<String, dynamic> event) {
    final operationId = event['operationId'] as String? ?? '';
    if (operationId.isEmpty) return null;
    final name = event['name'] as String? ?? '';
    final fields = <AgentApprovalField>[];
    final rawFields = event['fields'];
    if (rawFields is List) {
      for (final value in rawFields.whereType<Map>()) {
        final label = value['label'] as String? ?? '';
        final content = value['value'] as String? ?? '';
        if (label.isNotEmpty || content.isNotEmpty) {
          fields.add(AgentApprovalField(label: label, value: content));
        }
      }
    }
    final rawDetails = event['details'];
    final arguments = event['arguments'] ?? rawDetails;
    return AgentApprovalRequest(
      operationId: operationId,
      name: name,
      label: event['label'] as String? ?? AgentToolCatalog.labelOf(name),
      title: event['title'] as String? ?? AgentToolCatalog.labelOf(name),
      summary: event['summary'] as String? ?? '',
      fields: fields,
      warning: event['warning'] as String? ?? '',
      details: arguments == null
          ? ''
          : const JsonEncoder.withIndent('  ').convert(arguments),
    );
  }

  String get callId {
    final separator = operationId.indexOf(':');
    return separator >= 0 && separator + 1 < operationId.length
        ? operationId.substring(separator + 1)
        : '';
  }
}

class AgentTaskResultView {
  const AgentTaskResultView({
    required this.taskId,
    required this.title,
    required this.dueDate,
    required this.dueTime,
    required this.projectId,
    required this.completed,
    required this.deleted,
    required this.readOnly,
    required this.sourceName,
  });

  final String taskId;
  final String title;
  final String dueDate;
  final String dueTime;
  final String projectId;
  final bool completed;
  final bool deleted;
  final bool readOnly;
  final String sourceName;

  static AgentTaskResultView? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'] as String? ?? '';
    if (id.isEmpty) return null;
    return AgentTaskResultView(
      taskId: id,
      title: raw['title'] as String? ?? '',
      dueDate: raw['dueDate'] as String? ?? '',
      dueTime: raw['dueTime'] as String? ?? '',
      projectId: raw['projectId'] as String? ?? '',
      completed: raw['completed'] == true,
      deleted: raw['deleted'] == true,
      readOnly: raw['readOnly'] == true,
      sourceName: raw['sourceName'] as String? ?? '',
    );
  }
}

class AgentToolCallView {
  const AgentToolCallView({
    required this.callId,
    required this.name,
    required this.status,
    this.inputSummary = '',
    this.resultSummary = '',
    this.error = '',
    this.taskResult,
  });

  final String callId;
  final String name;
  final String status;
  final String inputSummary;
  final String resultSummary;
  final String error;
  final AgentTaskResultView? taskResult;

  static List<AgentToolCallView> fromList(
    Object? raw, {
    Map<String, AgentTaskResultView> resultsByCallId = const {},
  }) {
    if (raw is! List) return const [];
    return [
      for (final value in raw.whereType<Map>())
        AgentToolCallView(
          callId: value['callId'] as String? ?? '',
          name: value['name'] as String? ?? '',
          status: value['status'] as String? ?? 'unknown',
          inputSummary: value['inputSummary'] as String? ?? '',
          resultSummary: value['resultSummary'] as String? ?? '',
          error: value['error'] as String? ?? '',
          taskResult: resultsByCallId[value['callId'] as String? ?? ''],
        ),
    ].where((call) => call.callId.isNotEmpty && call.name.isNotEmpty).toList();
  }
}

class AgentChatMessage {
  const AgentChatMessage({
    required this.id,
    required this.user,
    required this.text,
    this.thinking = '',
    this.toolCalls = const [],
  });

  final String id;
  final bool user;
  final String text;
  final String thinking;
  final List<AgentToolCallView> toolCalls;

  static List<AgentChatMessage> fromSnapshot(Map<String, dynamic> snapshot) {
    final raw = snapshot['messages'];
    if (raw is! List) return const [];
    final resultsByCallId = _resultsByCallId(snapshot['results']);
    final result = <AgentChatMessage>[];
    for (var index = 0; index < raw.length; index++) {
      final value = raw[index];
      if (value is! Map) continue;
      final role = value['role'] as String? ?? '';
      final id = value['id'] as String? ?? '$index';
      final text = value['text'] as String? ?? '';
      if (role == 'user') {
        if (text.trim().isNotEmpty) {
          result.add(AgentChatMessage(id: id, user: true, text: text));
        }
        continue;
      }
      final thinking = value['thinking'] as String? ?? '';
      final tools = AgentToolCallView.fromList(
        value['toolCalls'],
        resultsByCallId: resultsByCallId,
      );
      if (text.trim().isEmpty && thinking.trim().isEmpty && tools.isEmpty) {
        continue;
      }
      result.add(
        AgentChatMessage(
          id: id,
          user: false,
          text: text,
          thinking: thinking,
          toolCalls: tools,
        ),
      );
    }
    return result;
  }

  static AgentChatMessage? streamingFromSnapshot(
    Map<String, dynamic> snapshot,
  ) {
    final streaming = snapshot['streaming'];
    if (streaming is! Map) return null;
    final value = Map<String, dynamic>.from(streaming);
    final text = value['text'] as String? ?? '';
    final thinking = value['thinking'] as String? ?? '';
    final resultsByCallId = _resultsByCallId(snapshot['results']);
    final tools = AgentToolCallView.fromList(
      value['toolCalls'],
      resultsByCallId: resultsByCallId,
    );
    if (text.trim().isEmpty && thinking.trim().isEmpty && tools.isEmpty) {
      return null;
    }
    return AgentChatMessage(
      id: 'streaming',
      user: false,
      text: text,
      thinking: thinking,
      toolCalls: tools,
    );
  }

  static Map<String, AgentTaskResultView> _resultsByCallId(Object? raw) {
    if (raw is! List) return const {};
    final result = <String, AgentTaskResultView>{};
    for (final value in raw.whereType<Map>()) {
      final callId = value['callId'] as String? ?? '';
      final task = AgentTaskResultView.fromJson(value['task']);
      if (callId.isEmpty || task == null) continue;
      result[callId] = task;
    }
    return result;
  }
}

class AgentMarkdownDocument {
  const AgentMarkdownDocument({
    required this.id,
    required this.blocks,
    this.truncated = false,
  });

  final String id;
  final List<Map<String, dynamic>> blocks;
  final bool truncated;

  static AgentMarkdownDocument? fromJson(
    Object? raw, {
    String fallbackId = '',
  }) {
    if (raw is! Map) return null;
    final id = raw['id'] as String? ?? fallbackId;
    final blocks = parseBlocks(raw['blocks']);
    if (id.isEmpty && blocks.isEmpty) return null;
    return AgentMarkdownDocument(
      id: id,
      blocks: blocks,
      truncated: raw['truncated'] == true,
    );
  }

  static List<Map<String, dynamic>> parseBlocks(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final block in raw.whereType<Map>())
        Map<String, dynamic>.from(block),
    ];
  }
}

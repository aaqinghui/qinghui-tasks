// Provider profiles, model options and runtime settings.
import 'agent_tool_catalog.dart';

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
  /// Credentials follow the effective HTTP origin, independent of model paths.
  static String? credentialOrigin(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        uri.host.isEmpty ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    final port = uri.hasPort ? ':${uri.port}' : '';
    return '${uri.scheme.toLowerCase()}://${uri.host.toLowerCase()}$port';
  }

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
    String extraPrompt = '',
  }) {
    final runtimePrompt = [
      promptTemplate.trim(),
      extraPrompt.trim(),
    ].where((part) => part.isNotEmpty).join('\n\n');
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
      'promptTemplate': runtimePrompt,
      'customModels': [for (final model in customModels) model.toJson()],
      if (databaseName.isNotEmpty) 'databaseName': databaseName,
      'enabledTools': AgentToolCatalog.tools
          .map((tool) => tool.name)
          .where(enabledTools.contains)
          .toList(growable: false),
    };
  }
}

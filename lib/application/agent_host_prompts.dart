// Prompt library initialization, persistence and settings commands.
// The host retains workspace ownership, credentials and lifecycle.
// Public commands still dispatch through AgentHostController.
part of 'agent_controller.dart';

extension _AgentHostPrompts on AgentHostController {
  List<AgentPromptItem> _initializePrompts() {
    final raw = _preferences.getString(_promptsKey);
    final seeded =
        _preferences.getString(_promptsSeededKey) == _promptsSeededValue;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final prompts = AgentPromptRules.prepare(
      raw: raw,
      seeded: seeded,
      now: now,
    );
    final encoded = jsonEncode([for (final prompt in prompts) prompt.toJson()]);
    if (!seeded || encoded != raw) {
      unawaited(_preferences.setString(_promptsKey, encoded));
      unawaited(_preferences.setString(_promptsSeededKey, _promptsSeededValue));
    }
    return prompts;
  }

  Future<bool> _implSavePromptTemplate(String template) async {
    final validation = AgentPromptTemplate.validate(template);
    if (validation != null) {
      _hostState = _hostState.copyWith(error: validation);
      return false;
    }
    final normalized = template.trim();
    await _preferences.setString(_promptKey, normalized);
    if (!_hostRef.mounted) return false;
    _hostState = _hostState.copyWith(
      settings: _hostState.settings.copyWith(promptTemplate: normalized),
      error: '',
    );
    if (_transport != null) await _configureRuntime();
    return true;
  }

  Future<String?> _implAddPrompt(String label, String content) async {
    final validation = AgentPromptRules.validate(label, content);
    if (validation != null) return validation;
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final prompt = AgentPromptItem(
      id: _nextPromptId(now),
      label: label.trim(),
      content: content.trim(),
      createdAt: now,
      updatedAt: now,
    );
    await _persistPrompts([..._hostState.prompts, prompt]);
    return null;
  }

  Future<String?> _implUpdatePrompt(
    String id,
    String label,
    String content,
  ) async {
    final validation = AgentPromptRules.validate(label, content);
    if (validation != null) return validation;
    final index = _hostState.prompts.indexWhere((prompt) => prompt.id == id);
    if (index < 0) return '提示词不存在';
    final previous = _hostState.prompts[index];
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final updated = previous.copyWith(
      label: label.trim(),
      content: content.trim(),
      updatedAt: now > previous.updatedAt ? now : previous.updatedAt,
    );
    final prompts = [..._hostState.prompts]..[index] = updated;
    await _persistPrompts(prompts);
    return null;
  }

  Future<bool> _implDeletePrompt(String id) async {
    if (_hostState.prompts.every((prompt) => prompt.id != id)) return false;
    await _persistPrompts(
      _hostState.prompts
          .where((prompt) => prompt.id != id)
          .toList(growable: false),
    );
    return true;
  }

  Future<void> _implSaveEnabledTools(Set<String> tools) async {
    final normalized = AgentToolCatalog.tools
        .map((tool) => tool.name)
        .where(tools.contains)
        .toList(growable: false);
    await _preferences.setStringList(_enabledToolsKey, normalized);
    _executor.matrix.clear();
    if (!_hostRef.mounted) return;
    _hostState = _hostState.copyWith(
      settings: _hostState.settings.copyWith(enabledTools: normalized.toSet()),
    );
    if (_transport != null) await _configureRuntime();
  }

  String _nextPromptId(int now) {
    var candidate = 'prompt-$now-${++_promptSequence}';
    while (_hostState.prompts.any((prompt) => prompt.id == candidate)) {
      candidate = 'prompt-$now-${++_promptSequence}';
    }
    return candidate;
  }

  Future<void> _persistPrompts(List<AgentPromptItem> prompts) async {
    final encoded = jsonEncode([for (final prompt in prompts) prompt.toJson()]);
    await _preferences.setString(_promptsKey, encoded);
    await _preferences.setString(_promptsSeededKey, _promptsSeededValue);
    if (!_hostRef.mounted) return;
    _hostState = _hostState.copyWith(prompts: List.unmodifiable(prompts));
  }
}

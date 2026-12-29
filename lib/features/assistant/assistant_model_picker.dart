// The picker only returns one local draft. The settings page owns persistence.
// Refreshing the catalog uses saved credentials, so opening or searching this
// sheet must never implicitly issue a request or write a connection.
part of 'assistant_settings_pages.dart';

class _ModelPicker extends ConsumerStatefulWidget {
  const _ModelPicker({
    required this.profileId,
    required this.provider,
    required this.api,
    required this.endpoint,
    required this.hasPendingKey,
    required this.added,
    required this.onRefresh,
  });

  final String profileId;
  final String provider;
  final String api;
  final String endpoint;
  final bool Function() hasPendingKey;
  final Set<String> added;
  final Future<String> Function() onRefresh;

  @override
  ConsumerState<_ModelPicker> createState() => _ModelPickerState();
}

class _ModelPickerState extends ConsumerState<_ModelPicker> {
  // The lazy list can dispose its header while the filtered rows stay visible.
  final _search = TextEditingController();
  String _error = '';
  bool _saving = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _manual() async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _AddModelDialog(),
    );
    if (!mounted || result == null) return;
    Navigator.pop(context, AgentProfileModel(id: result.$1, name: result.$2));
  }

  Future<void> _refresh() async {
    if (_saving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('刷新远端模型？'),
        content: const Text('将保存此页的提供商配置、密钥和模型改动，再向该提供商请求模型列表。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认刷新'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      _saving = true;
      _error = '';
    });
    final error = await widget.onRefresh();
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(agentHostControllerProvider);
    final palette = QhPalette.of(context);
    final text = Theme.of(context).textTheme;
    final secondary = text.bodySmall?.copyWith(color: palette.mutedStrong);
    // Profiles can use the same provider template at different endpoints.
    final matches =
        !widget.hasPendingKey() &&
        state.settings.hasApiKey &&
        state.activeProfileId == widget.profileId &&
        state.settings.api == widget.api &&
        state.settings.baseUrl == widget.endpoint;
    final loading = _saving || (matches && state.modelsLoading);
    final error = _error.isNotEmpty
        ? _error
        : matches
        ? state.modelsError
        : '';
    final query = _search.text.trim().toLowerCase();
    final models = [
      if (matches)
        for (final model in _remoteModelsFor(
          state,
          widget.provider,
          widget.api,
        ))
          if (!widget.added.contains(model.id) &&
              (model.id.toLowerCase().contains(query) ||
                  model.name.toLowerCase().contains(query)))
            AgentProfileModel(id: model.id, name: model.name),
    ];
    return _SubmissionGuard(
      busy: _saving,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: ListView.builder(
            shrinkWrap: true,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(QhSpacing.md),
            itemCount: models.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('添加模型', style: text.titleLarge)),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: _saving
                              ? null
                              : () => Navigator.pop(context),
                          icon: const Icon(Symbols.close_rounded),
                        ),
                      ],
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('手动添加'),
                      trailing: const Icon(Symbols.chevron_right_rounded),
                      onTap: _saving ? null : _manual,
                    ),
                    Row(
                      children: [
                        const Expanded(child: QhSettingsSectionTitle('远端模型')),
                        IconButton(
                          tooltip: '刷新远端模型',
                          onPressed: loading ? null : _refresh,
                          icon: const Icon(Symbols.refresh_rounded),
                        ),
                      ],
                    ),
                    TextField(
                      key: const ValueKey('remote-model-search'),
                      controller: _search,
                      decoration: const InputDecoration(
                        hintText: '搜索名称或模型 ID',
                        prefixIcon: Icon(Symbols.search_rounded),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: QhSpacing.sm),
                    if (loading || error.isNotEmpty || models.isEmpty)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          loading
                              ? '正在从远端拉取模型…'
                              : error.isNotEmpty
                              ? error
                              : query.isNotEmpty
                              ? '没有匹配的模型'
                              : matches && state.models.isNotEmpty
                              ? '没有可添加的模型'
                              : '刷新后可从提供商的模型列表中选择。',
                          style: error.isEmpty
                              ? secondary
                              : secondary?.copyWith(color: palette.highRed),
                        ),
                      ),
                  ],
                );
              }
              final model = models[index - 1];
              void add() => Navigator.pop(context, model);
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(model.displayName),
                subtitle: model.displayName == model.id
                    ? null
                    : Text(model.id, style: secondary),
                onTap: loading ? null : add,
                trailing: IconButton(
                  tooltip: '添加 ${model.displayName}',
                  onPressed: loading ? null : add,
                  icon: Icon(Symbols.add_rounded, color: palette.primary),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

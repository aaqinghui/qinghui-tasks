// Assistant provider profiles and connection form settings.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'assistant_settings_pages.dart';

class AgentProvidersPage extends ConsumerStatefulWidget {
  const AgentProvidersPage({super.key});

  @override
  ConsumerState<AgentProvidersPage> createState() => _AgentProvidersPageState();
}

class _AgentProvidersPageState extends ConsumerState<AgentProvidersPage> {
  String _error = '';

  Future<void> _addProvider() async {
    final draft =
        await showModalBottomSheet<({String preset, String api, String name})>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          builder: (_) => const _AddProviderSheet(),
        );
    if (draft == null || !mounted) return;
    final created = await ref
        .read(agentHostControllerProvider.notifier)
        .addProviderProfile(
          preset: draft.preset,
          api: draft.api,
          name: draft.name,
        );
    if (!mounted) return;
    if (created == null) {
      setState(() {
        _error = ref.read(agentHostControllerProvider).error;
      });
      return;
    }
    Navigator.of(context).pop(created.id);
  }

  Future<void> _toggle(AgentProviderProfileConfig profile, bool enabled) async {
    final ok = await ref
        .read(agentHostControllerProvider.notifier)
        .setProviderEnabled(profile.id, enabled);
    if (!mounted) return;
    setState(() {
      _error = ok ? '' : ref.read(agentHostControllerProvider).error;
    });
  }

  Future<void> _select(AgentProviderProfileConfig profile) async {
    final controller = ref.read(agentHostControllerProvider.notifier);
    final ok = await controller.selectProviderProfile(profile.id);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _error = ref.read(agentHostControllerProvider).error;
      });
      return;
    }
    Navigator.of(context).pop(profile.id);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(agentHostControllerProvider);
    final shownError = _error.isNotEmpty ? _error : state.error;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('提供商'),
        actions: [
          IconButton(
            tooltip: '添加提供商',
            onPressed: _addProvider,
            icon: const Icon(Symbols.add_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          if (shownError.isNotEmpty) _ErrorBanner(shownError),
          Expanded(
            child: state.providerProfiles.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(QhSpacing.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '还没有添加提供商',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: QhSpacing.xs),
                          const Text(
                            '点右上角加号，从预置提供商中选择或创建自定义提供商。',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: QhSpacing.md),
                          FilledButton(
                            onPressed: _addProvider,
                            child: const Text('添加提供商'),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      QhSpacing.md,
                      QhSpacing.sm,
                      QhSpacing.md,
                      QhSpacing.xl,
                    ),
                    itemCount: state.providerProfiles.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: QhSpacing.xs),
                    itemBuilder: (context, index) {
                      final profile = state.providerProfiles[index];
                      return _ProviderProfileRow(
                        profile: profile,
                        active: profile.id == state.activeProfileId,
                        onOpen: () => _select(profile),
                        onToggle: (enabled) => _toggle(profile, enabled),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ProviderProfileRow extends StatelessWidget {
  const _ProviderProfileRow({
    required this.profile,
    required this.active,
    required this.onOpen,
    required this.onToggle,
  });

  final AgentProviderProfileConfig profile;
  final bool active;
  final VoidCallback onOpen;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final initial = profile.name.trim().isEmpty
        ? '?'
        : profile.name.trim().substring(0, 1).toUpperCase();
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(QhRadii.lg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: profile.enabled ? onOpen : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: QhSpacing.md,
            vertical: QhSpacing.xs,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.primarySoft,
                  borderRadius: BorderRadius.circular(QhRadii.sm),
                ),
                child: Text(
                  initial,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(color: palette.primary),
                ),
              ),
              const SizedBox(width: QhSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            profile.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(width: QhSpacing.xs),
                          Text(
                            '当前',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: palette.primary),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      _protocolLabel(profile.api),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: QhSpacing.xs),
              Switch(value: profile.enabled, onChanged: onToggle),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddProviderSheet extends StatefulWidget {
  const _AddProviderSheet();

  @override
  State<_AddProviderSheet> createState() => _AddProviderSheetState();
}

class _AddProviderSheetState extends State<_AddProviderSheet> {
  String _preset = 'opencode-go';
  late String _api;
  late final TextEditingController _name;
  String _error = '';

  @override
  void initState() {
    super.initState();
    final template = AgentProviderCatalog.find(_preset);
    _api = template.defaultApi;
    _name = TextEditingController(text: template.name);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _selectPreset(String id) {
    final template = AgentProviderCatalog.find(id);
    setState(() {
      _preset = id;
      _api = template.defaultApi;
      _name.text = template.name;
      _error = '';
    });
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '名称不能为空');
      return;
    }
    if (name.length > 30) {
      setState(() => _error = '名称不能超过 30 个字符');
      return;
    }
    Navigator.of(context).pop((preset: _preset, api: _api, name: name));
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final template = AgentProviderCatalog.find(_preset);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: Material(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(QhRadii.lg),
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.lg,
                QhSpacing.sm,
                QhSpacing.lg,
                QhSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '添加提供商',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Symbols.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: QhSpacing.sm),
                  DropdownButtonFormField<String>(
                    key: ValueKey('provider-preset-$_preset'),
                    initialValue: _preset,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '预置提供商'),
                    items: [
                      for (final provider in AgentProviderCatalog.providers)
                        DropdownMenuItem(
                          value: provider.id,
                          child: Text(
                            provider.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) _selectPreset(value);
                    },
                  ),
                  const SizedBox(height: QhSpacing.sm),
                  DropdownButtonFormField<String>(
                    key: ValueKey('provider-api-$_preset-$_api'),
                    initialValue: _api,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '接口协议'),
                    items: [
                      for (final api in template.apis)
                        DropdownMenuItem(
                          value: api,
                          child: Text(
                            _protocolLabel(api),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() {
                          _api = value;
                          _error = '';
                        });
                      }
                    },
                  ),
                  const SizedBox(height: QhSpacing.sm),
                  TextField(
                    key: const ValueKey('provider-name-input'),
                    controller: _name,
                    maxLength: 30,
                    decoration: const InputDecoration(
                      labelText: '名称',
                      hintText: '给这个提供商起个名字',
                      counterText: '',
                    ),
                    onChanged: (_) => setState(() => _error = ''),
                  ),
                  if (_error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: QhSpacing.xs),
                      child: Text(
                        _error,
                        style: TextStyle(color: palette.highRed, fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: QhSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('取消'),
                      ),
                      const SizedBox(width: QhSpacing.xs),
                      FilledButton(onPressed: _submit, child: const Text('添加')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

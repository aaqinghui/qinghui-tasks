// Grouped model menu, active model selection and provider settings entry.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'assistant_page.dart';

class _AgentModelOption {
  const _AgentModelOption({
    required this.id,
    required this.name,
    required this.profileId,
  });

  final String id;
  final String name;
  final String profileId;
}

class _AgentModelGroup {
  const _AgentModelGroup({
    required this.profileId,
    required this.providerName,
    required this.models,
  });

  final String profileId;
  final String providerName;
  final List<_AgentModelOption> models;
}

sealed class _ModelMenuAction {
  const _ModelMenuAction();
}

class _SelectModelAction extends _ModelMenuAction {
  const _SelectModelAction(this.profileId, this.modelId);

  final String profileId;
  final String modelId;
}

class _OpenSettingsAction extends _ModelMenuAction {
  const _OpenSettingsAction();
}

List<_AgentModelGroup> _modelGroups(AgentHostState state) {
  return [
    for (final profile in state.providerProfiles)
      if (profile.enabled && profile.models.isNotEmpty)
        _AgentModelGroup(
          profileId: profile.id,
          providerName: profile.name,
          models: [
            for (final model in profile.models)
              _AgentModelOption(
                id: model.id,
                name: model.displayName,
                profileId: profile.id,
              ),
          ],
        ),
  ];
}

class _ModelMenuButton extends StatelessWidget {
  const _ModelMenuButton({
    required this.currentModel,
    required this.groups,
    required this.selectedProfileId,
    required this.onSelect,
    required this.onOpenSettings,
  });

  final String currentModel;
  final List<_AgentModelGroup> groups;
  final String selectedProfileId;
  final void Function(String profileId, String modelId) onSelect;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Theme(
      data: Theme.of(context).copyWith(
        splashFactory: NoSplash.splashFactory,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
      ),
      child: QhMenuButton<_ModelMenuAction>(
        tooltip: '切换模型',
        position: PopupMenuPosition.under,
        padding: EdgeInsets.zero,
        onSelected: (action) {
          switch (action) {
            case _OpenSettingsAction():
              onOpenSettings();
            case _SelectModelAction(:final profileId, :final modelId):
              onSelect(profileId, modelId);
          }
        },
        itemBuilder: (context) => [
          if (groups.isEmpty)
            const PopupMenuItem<_ModelMenuAction>(
              enabled: false,
              child: Text('还没有已添加的模型'),
            ),
          for (final group in groups) ...[
            PopupMenuItem<_ModelMenuAction>(
              enabled: false,
              height: 34,
              child: Text(
                group.providerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(color: palette.mutedStrong),
              ),
            ),
            for (final model in group.models)
              PopupMenuItem<_ModelMenuAction>(
                value: _SelectModelAction(group.profileId, model.id),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child:
                          group.profileId == selectedProfileId &&
                              model.id == currentModel
                          ? Icon(
                              Symbols.check_rounded,
                              size: 18,
                              color: palette.primary,
                            )
                          : null,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            model.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (model.name != model.id)
                            Text(
                              model.id,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: palette.mutedStrong),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const PopupMenuDivider(),
          const PopupMenuItem<_ModelMenuAction>(
            value: _OpenSettingsAction(),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: Icon(Symbols.settings_rounded, size: 18),
                ),
                Text('模型与连接'),
              ],
            ),
          ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: QhControl.minTouch),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: Container(
              key: const ValueKey('agent-model-pill'),
              constraints: BoxConstraints(
                maxWidth: 260,
                minHeight: QhSpacing.xl + QhSpacing.sm,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.xs,
                vertical: QhSpacing.xxs,
              ),
              decoration: BoxDecoration(
                color: palette.surface,
                border: Border.all(color: palette.line),
                borderRadius: BorderRadius.circular(QhRadii.md),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Symbols.auto_awesome_rounded,
                    size: QhSpacing.editorDocument,
                    color: palette.primary,
                  ),
                  const SizedBox(width: QhSpacing.xs),
                  Flexible(
                    child: Text(
                      currentModel.trim().isEmpty ? '未配置模型' : currentModel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: palette.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: QhSpacing.xxs),
                  Icon(
                    Symbols.expand_more_rounded,
                    size: QhSpacing.editorDocument,
                    color: palette.mutedStrong,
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

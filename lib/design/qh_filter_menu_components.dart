// Shared search scopes, filter layouts, menu anchors and dialog action placement.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'qh_components.dart';

class QhSearchScopeControl extends StatelessWidget {
  const QhSearchScopeControl({
    super.key,
    required this.allLists,
    required this.onChanged,
  });

  final bool allLists;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    Widget option(String label, bool selected, VoidCallback onTap) {
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          child: Material(
            color: selected ? palette.primarySoft : Colors.transparent,
            borderRadius: BorderRadius.circular(QhRadii.button),
            child: InkWell(
              borderRadius: BorderRadius.circular(QhRadii.button),
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: QhControl.minTouch,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (selected) ...[
                      Icon(
                        Symbols.check_rounded,
                        size: 16,
                        color: palette.primary,
                      ),
                      const SizedBox(width: QhSpacing.xxs),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: selected ? palette.primary : palette.ink,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.all(QhSpacing.xxs),
      decoration: BoxDecoration(
        color: palette.line.withValues(alpha: 0.38),
        borderRadius: BorderRadius.circular(QhRadii.lg),
      ),
      child: Row(
        children: [
          option('当前范围', !allLists, () => onChanged(false)),
          const SizedBox(width: QhSpacing.xxs),
          option('全部清单', allLists, () => onChanged(true)),
        ],
      ),
    );
  }
}

/// Lays out a search field and its scope control according to the search rule.
class QhSearchScopeLayout extends StatelessWidget {
  const QhSearchScopeLayout({
    super.key,
    required this.searchField,
    required this.allLists,
    required this.onChanged,
  });

  final Widget searchField;
  final bool allLists;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final largeFont = MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
    final inline =
        QhAppearanceScope.layoutOf(context, 'search', page: 'search') ==
        'inline';
    return LayoutBuilder(
      builder: (context, constraints) {
        if (inline && !largeFont && constraints.maxWidth >= 380) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: QhSpacing.xs),
            child: Row(
              children: [
                Expanded(child: searchField),
                const SizedBox(width: QhSpacing.xs),
                SizedBox(
                  width: 164,
                  child: QhSearchScopeControl(
                    allLists: allLists,
                    onChanged: onChanged,
                  ),
                ),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            searchField,
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.md,
                vertical: QhSpacing.xs,
              ),
              child: QhSearchScopeControl(
                allLists: allLists,
                onChanged: onChanged,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Filter section whose choices stack vertically under the `options=rows` rule.
class QhFilterSection extends StatelessWidget {
  const QhFilterSection({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = QhAppearanceScope.layoutOf(context, 'options') == 'rows';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: QhPalette.of(context).mutedStrong,
          ),
        ),
        const SizedBox(height: QhSpacing.xs),
        if (rows)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < children.length; index++)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: index == children.length - 1 ? 0 : QhSpacing.xxs,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: children[index],
                  ),
                ),
            ],
          )
        else
          Wrap(
            spacing: QhSpacing.xs,
            runSpacing: QhSpacing.xs,
            children: children,
          ),
      ],
    );
  }
}

/// Menu trigger that follows the `menupos` rule without changing callers.
class QhMenuButton<T> extends StatelessWidget {
  const QhMenuButton({
    super.key,
    required this.itemBuilder,
    this.onSelected,
    this.tooltip,
    this.icon,
    this.child,
    this.padding,
    this.position,
  });

  final PopupMenuPosition? position;
  final List<PopupMenuEntry<T>> Function(BuildContext context) itemBuilder;
  final ValueChanged<T>? onSelected;
  final String? tooltip;
  final Widget? icon;
  final Widget? child;
  final EdgeInsetsGeometry? padding;

  Future<void> _openBottomMenu(BuildContext context) async {
    final entries = itemBuilder(context);
    final selected = await showModalBottomSheet<T>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final entry in entries)
                if (entry is PopupMenuItem<T>)
                  ListTile(
                    enabled: entry.enabled,
                    title: entry.child,
                    onTap: entry.enabled
                        ? () => Navigator.of(sheetContext).pop(entry.value)
                        : null,
                  )
                else
                  const Divider(height: 1),
            ],
          ),
        ),
      ),
    );
    if (selected != null) onSelected?.call(selected);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = QhAppearanceScope.layoutOf(context, 'menupos') == 'bottom';
    if (!bottom) {
      return PopupMenuButton<T>(
        key: key,
        // The SDK's staggered reveal and reverse hold make small action
        // menus feel unresponsive, especially while switching overlays.
        popUpAnimationStyle: AnimationStyle.noAnimation,
        position: position,
        tooltip: tooltip,
        padding: padding ?? const EdgeInsets.all(8),
        icon: icon,
        onSelected: onSelected,
        itemBuilder: itemBuilder,
        child: child,
      );
    }
    if (child != null) {
      return Tooltip(
        message: tooltip ?? '',
        child: InkWell(onTap: () => _openBottomMenu(context), child: child),
      );
    }
    return IconButton(
      key: key,
      tooltip: tooltip,
      padding: padding,
      onPressed: () => _openBottomMenu(context),
      icon: icon ?? const SizedBox.shrink(),
    );
  }
}

/// Returns dialog actions stacked when the `dialog` rule or large text requires it.
List<Widget> qhDialogActions(BuildContext context, List<Widget> actions) {
  final stack =
      QhAppearanceScope.layoutOf(context, 'dialog') == 'stack' ||
      MediaQuery.textScalerOf(context).scale(16) / 16 >= 1.4;
  if (!stack) return actions;
  return [
    SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < actions.length; index++)
            Padding(
              padding: EdgeInsets.only(top: index == 0 ? 0 : QhSpacing.xs),
              child: actions[index],
            ),
        ],
      ),
    ),
  ];
}

/// Select an item by stable identity, including an empty ID for an unassigned
/// board column. Dismissal returns null and never changes the caller's draft.
Future<String?> showChoiceSheet(
  BuildContext context, {
  required String title,
  required String selected,
  required Map<String, String> choices,
}) {
  FocusScope.of(context).unfocus();
  var query = '';
  return showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) {
        final matches = choices.entries
            .where((e) => e.value.toLowerCase().contains(query))
            .toList();
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            top: false,
            child: FractionallySizedBox(
              heightFactor: choices.length > 8 ? 0.82 : null,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.85,
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: QhSpacing.sm),
                  children: [
                    ListTile(
                      title: Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      trailing: IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Symbols.close_rounded),
                      ),
                    ),
                    if (choices.length > 8)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: QhSpacing.md,
                        ),
                        child: TextField(
                          decoration: InputDecoration(
                            hintText: '搜索$title',
                            prefixIcon: const Icon(Symbols.search_rounded),
                          ),
                          onChanged: (value) =>
                              refresh(() => query = value.trim().toLowerCase()),
                        ),
                      ),
                    if (matches.isEmpty) const ListTile(title: Text('没有匹配结果')),
                    for (final entry in matches)
                      ListTile(
                        title: Text(entry.value),
                        selected: entry.key == selected,
                        trailing: entry.key == selected
                            ? const Icon(Symbols.check_rounded)
                            : null,
                        onTap: () => Navigator.pop(context, entry.key),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// A single-choice field for the task and organizer forms. Short menus follow
/// the user's popup preference. Long option lists open a searchable sheet.
class QhChoiceField extends StatelessWidget {
  const QhChoiceField({
    super.key,
    required this.label,
    required this.value,
    required this.choices,
    required this.onChanged,
    this.shortMenu = false,
  });
  final String label;
  final String value;
  final Map<String, String> choices;
  final ValueChanged<String> onChanged;
  final bool shortMenu;

  @override
  Widget build(BuildContext context) {
    final content = InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: const Icon(Symbols.keyboard_arrow_down_rounded),
      ),
      child: Text(
        choices[value] ?? '未选择',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    if (shortMenu) {
      return QhMenuButton<String>(
        position: PopupMenuPosition.under,
        onSelected: onChanged,
        itemBuilder: (_) => [
          for (final entry in choices.entries)
            PopupMenuItem(
              value: entry.key,
              child: Row(
                children: [
                  Expanded(child: Text(entry.value)),
                  if (entry.key == value) const Icon(Symbols.check_rounded),
                ],
              ),
            ),
        ],
        child: content,
      );
    }
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(QhRadii.input),
        onTap: () async {
          final result = await showChoiceSheet(
            context,
            title: label,
            selected: value,
            choices: choices,
          );
          if (context.mounted && result != null && result != value) {
            onChanged(result);
          }
        },
        child: content,
      ),
    );
  }
}

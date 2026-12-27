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

AnimationStyle qhMenuMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? AnimationStyle.noAnimation
    : const AnimationStyle(
        duration: Duration(milliseconds: QhMotionMs.quickMs),
        reverseDuration: Duration(milliseconds: QhMotionMs.pressMs),
        reverseCurve: Curves.easeOut,
      );

AnimationStyle qhSheetMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? AnimationStyle.noAnimation
    : const AnimationStyle(
        duration: Duration(milliseconds: QhMotionMs.sheetMs),
        reverseDuration: Duration(milliseconds: QhMotionMs.standardMs),
      );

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
    this.enabled = true,
  });
  final bool enabled;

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
      sheetAnimationStyle: qhSheetMotion(context),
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
    if (context.mounted && selected != null) onSelected?.call(selected);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = QhAppearanceScope.layoutOf(context, 'menupos') == 'bottom';
    if (!bottom) {
      return PopupMenuButton<T>(
        key: key,
        enabled: enabled,
        popUpAnimationStyle: qhMenuMotion(context),
        position: position ?? PopupMenuPosition.under,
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
        child: InkWell(
          onTap: enabled ? () => _openBottomMenu(context) : null,
          child: child,
        ),
      );
    }
    return IconButton(
      key: key,
      tooltip: tooltip,
      padding: padding,
      onPressed: enabled ? () => _openBottomMenu(context) : null,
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
Future<T?> showChoiceSheet<T extends Object>(
  BuildContext context, {
  required String title,
  required T selected,
  required Map<T, String> choices,
  Widget? Function(T)? leading,
  String? Function(T)? subtitle,
  bool Function(T)? isSelected,
  Widget? extraAction,
}) {
  FocusScope.of(context).unfocus();
  var query = '';
  return showModalBottomSheet<T>(
    context: context,
    sheetAnimationStyle: qhSheetMotion(context),
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) {
        final matches = choices.entries
            .where(
              (e) =>
                  e.value.toLowerCase().contains(query) ||
                  (subtitle?.call(e.key)?.toLowerCase().contains(query) ??
                      false),
            )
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
                    ?extraAction,
                    if (matches.isEmpty) const ListTile(title: Text('没有匹配结果')),
                    for (final entry in matches)
                      ListTile(
                        leading: leading?.call(entry.key),
                        title: Text(entry.value),
                        subtitle: subtitle?.call(entry.key) == null
                            ? null
                            : Text(subtitle!(entry.key)!),
                        selected:
                            isSelected?.call(entry.key) ??
                            entry.key == selected,
                        trailing:
                            (isSelected?.call(entry.key) ??
                                entry.key == selected)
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
class QhChoiceField<T extends Object> extends StatelessWidget {
  const QhChoiceField({
    super.key,
    required this.label,
    required this.value,
    required this.choices,
    required this.onChanged,
    this.shortMenu = false,
    this.subtitle,
    this.missingLabel = '未选择',
    this.leading,
    this.active = false,
  });
  final String label;
  final T value;
  final Map<T, String> choices;
  final ValueChanged<T>? onChanged;
  final Widget? Function(T)? leading;
  final bool active;
  final bool shortMenu;
  final String? Function(T)? subtitle;
  final String missingLabel;

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    final mark = choices.containsKey(value) ? leading?.call(value) : null;
    final content = InputDecorator(
      decoration: InputDecoration(
        enabled: onChanged != null,
        labelText: label,
        filled: active ? true : null,
        fillColor: active ? palette.primaryContainer : null,
        labelStyle: active ? TextStyle(color: palette.primary) : null,
        suffixIcon: const Icon(Symbols.keyboard_arrow_down_rounded),
      ),
      child: Row(
        children: [
          if (mark != null) ...[mark, const SizedBox(width: QhSpacing.xs)],
          Expanded(
            child: Text(
              choices[value] == null
                  ? missingLabel
                  : [choices[value]!, ?subtitle?.call(value)].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: active
                  ? TextStyle(
                      color: palette.primary,
                      fontWeight: FontWeight.w600,
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
    if (onChanged == null) return content;
    if (shortMenu && choices.length <= 8) {
      return QhMenuButton<T>(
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
            leading: leading,
            subtitle: subtitle,
          );
          if (context.mounted && result != null && result != value) {
            onChanged!(result);
          }
        },
        child: content,
      ),
    );
  }
}

// Shared Material 3 components styled only from generated design tokens.
// Pages reuse these primitives instead of restyling default controls or
// scattering raw colors/spacing; large-font and dark-mode states stay shared.
import 'dart:math' as math;

import 'package:qinghui_tasks/design/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'generated/qh_tokens.dart';
import 'qh_appearance.dart';
import 'qh_theme.dart';

class QhPageHeader extends StatelessWidget {
  const QhPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.footer,
    this.page,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  final Widget? footer;
  final String? page;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    final centered =
        QhAppearanceScope.layoutOf(context, 'title', page: page) == 'centre';
    return Material(
      color: palette.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.xs,
              QhSpacing.xxs,
              QhSpacing.xs,
              QhSpacing.xxs,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: QhControl.topBarHeight,
              ),
              child: Row(
                children: [
                  ?leading,
                  const SizedBox(width: QhSpacing.xxs),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: centered
                          ? CrossAxisAlignment.center
                          : CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: centered
                              ? TextAlign.center
                              : TextAlign.start,
                          style: textTheme.headlineMedium,
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: centered
                                ? TextAlign.center
                                : TextAlign.start,
                            style: textTheme.labelMedium?.copyWith(
                              color: palette.mutedStrong,
                            ),
                          ),
                      ],
                    ),
                  ),
                  ...actions,
                ],
              ),
            ),
          ),
          ?footer,
          Divider(height: 1, thickness: 1, color: palette.line),
        ],
      ),
    );
  }
}

class QhSectionCard extends StatelessWidget {
  const QhSectionCard({
    super.key,
    required this.children,
    this.margin = const EdgeInsets.symmetric(horizontal: QhSpacing.md),
    this.showDividers = true,
    this.radius = QhRadii.section,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry margin;
  final bool showDividers;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final dividerMode = QhAppearanceScope.layoutOf(context, 'divider');
    final rows = <Widget>[];
    for (var index = 0; index < children.length; index++) {
      if (showDividers && dividerMode != 'none' && index > 0) {
        rows.add(
          Divider(
            height: 1,
            thickness: 1,
            indent: dividerMode == 'inset' ? 64 : 0,
            color: palette.line,
          ),
        );
      }
      rows.add(children[index]);
    }
    return Padding(
      padding: margin,
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: rows),
      ),
    );
  }
}

class QhGroupHeading extends StatelessWidget {
  const QhGroupHeading({
    super.key,
    required this.title,
    required this.count,
    required this.dotColor,
    this.trailing,
    this.actionLabel,
    this.onAction,
    this.expanded,
    this.onToggle,
  });

  final String title;
  final int count;
  final Color dotColor;
  final Widget? trailing;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool? expanded;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(QhSpacing.md, 13, 10, 11),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: QhSpacing.xs),
          Flexible(
            child: Text(
              title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            '$count',
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: palette.muted),
          ),
          if (expanded != null && onToggle != null && actionLabel == null)
            const SizedBox(width: QhSpacing.xs)
          else
            const Spacer(),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(40, 36),
                padding: const EdgeInsets.symmetric(horizontal: QhSpacing.xs),
                visualDensity: VisualDensity.compact,
              ),
              child: Text(
                actionLabel!,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          if (expanded != null && onToggle != null) ...[
            Text(
              expanded! ? '收起' : '展开',
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: palette.muted),
            ),
            Icon(
              expanded!
                  ? Symbols.keyboard_arrow_up_rounded
                  : Symbols.keyboard_arrow_down_rounded,
              size: 18,
              color: palette.muted,
            ),
          ],
          ?trailing,
        ],
      ),
    );
    return onToggle == null
        ? row
        : InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(QhRadii.md),
            child: row,
          );
  }
}

class QhCategoryBadge extends StatelessWidget {
  const QhCategoryBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon = '',
  });

  final String label;
  final Color color;
  final String icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '分类 $label',
      child: Container(
        constraints: const BoxConstraints(
          maxWidth: QhControl.categoryBadgeMaxWidth,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(QhRadii.sm),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon.isNotEmpty) ...[
              Text(
                icon,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: QhType.captionSize,
                  height: QhType.captionLineHeight / QhType.captionSize,
                ),
              ),
              const SizedBox(width: 3),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontSize: QhType.captionSize,
                  height: QhType.captionLineHeight / QhType.captionSize,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class QhTaskCheckbox extends StatelessWidget {
  const QhTaskCheckbox({
    super.key,
    required this.completed,
    required this.onTap,
    this.semanticLabel,
    this.color,
  });

  final bool completed;
  final VoidCallback onTap;
  final String? semanticLabel;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final size = QhControl.taskCheckInner;
    final tint = color ?? palette.green;
    return Semantics(
      button: true,
      checked: completed,
      label: semanticLabel ?? (completed ? '取消完成' : '完成'),
      child: InkResponse(
        key: ValueKey('task-checkbox-$completed'),
        onTap: onTap,
        radius: QhControl.minTouch / 2,
        child: SizedBox(
          width: QhControl.minTouch,
          height: QhControl.minTouch,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: QhMotionMs.quickMs),
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: completed ? tint : Colors.transparent,
                borderRadius: BorderRadius.circular(QhRadii.check),
                border: Border.all(
                  color: completed ? tint : palette.mutedStrong,
                  width: 1.5,
                ),
              ),
              child: completed
                  ? const Icon(
                      Symbols.check_rounded,
                      size: 16,
                      color: Colors.white,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class QhEmptyState extends StatelessWidget {
  const QhEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Padding(
          padding: const EdgeInsets.all(QhSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: palette.primarySoft,
                  borderRadius: BorderRadius.circular(36),
                ),
                child: Icon(icon, color: palette.primary, size: 28),
              ),
              const SizedBox(height: QhSpacing.sm),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              if (message != null && message!.isNotEmpty) ...[
                const SizedBox(height: QhSpacing.xxs),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: QhSpacing.md),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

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
                constraints: const BoxConstraints(minHeight: 40),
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
                    Text(
                      label,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: selected ? palette.primary : palette.ink,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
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
    final inline = QhAppearanceScope.layoutOf(context, 'search') == 'inline';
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
  });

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

class QhSegmented extends StatelessWidget {
  const QhSegmented({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelect,
    this.width = QhControl.boardModeWidth,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final double width;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: QhControl.minTouch,
        minWidth: width,
        maxWidth: width,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.line,
          borderRadius: BorderRadius.circular(QhRadii.chip),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              for (var index = 0; index < labels.length; index++)
                Expanded(
                  child: Semantics(
                    selected: index == selectedIndex,
                    button: true,
                    child: Material(
                      color: index == selectedIndex
                          ? palette.surface
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(QhRadii.chip),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(QhRadii.chip),
                        onTap: () => onSelect(index),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 36),
                          child: Center(
                            child: Text(
                              labels[index],
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(
                                    color: index == selectedIndex
                                        ? palette.primary
                                        : palette.mutedStrong,
                                    fontWeight: index == selectedIndex
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class QhSettingsSectionTitle extends StatelessWidget {
  const QhSettingsSectionTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.xxs,
        QhSpacing.md,
        QhSpacing.xxs,
        QhSpacing.xs,
      ),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: QhPalette.of(context).mutedStrong,
        ),
      ),
    );
  }
}

class QhSettingsSurface extends StatelessWidget {
  const QhSettingsSurface({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: QhPalette.of(context).surface,
      borderRadius: BorderRadius.circular(QhRadii.lg),
      clipBehavior: Clip.antiAlias,
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );
  }
}

class QhSettingsActionRow extends StatelessWidget {
  const QhSettingsActionRow({
    super.key,
    required this.icon,
    required this.title,
    this.value = '',
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: QhControl.minTouch),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: QhSpacing.md,
            vertical: 14,
          ),
          child: Row(
            children: [
              Container(
                width: QhControl.settingsIconTile,
                height: QhControl.settingsIconTile,
                decoration: BoxDecoration(
                  color: palette.canvas,
                  borderRadius: BorderRadius.circular(QhRadii.icon),
                ),
                child: Icon(icon, size: 19, color: palette.mutedStrong),
              ),
              const SizedBox(width: QhSpacing.sm),
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              if (value.isNotEmpty) ...[
                const SizedBox(width: QhSpacing.sm),
                Expanded(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: palette.mutedStrong,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              const SizedBox(width: QhSpacing.xs),
              trailing ??
                  Icon(
                    Symbols.chevron_right_rounded,
                    size: 18,
                    color: palette.mutedStrong,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class QhSettingsChoiceGrid<T> extends StatelessWidget {
  const QhSettingsChoiceGrid({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    this.maxColumns = 3,
    this.leadingBuilder,
  });

  final List<T> values;
  final T? selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onSelected;
  final int maxColumns;
  final Widget Function(T value)? leadingBuilder;

  @override
  Widget build(BuildContext context) {
    final fontScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableColumns = (constraints.maxWidth / (68 * fontScale))
            .floor()
            .clamp(1, maxColumns)
            .clamp(1, values.length)
            .toInt();
        final columns = math.min(availableColumns, maxColumns);
        final gap = QhSpacing.xxs;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var offset = 0; offset < values.length; offset += columns)
              Padding(
                padding: EdgeInsets.only(
                  bottom: offset + columns < values.length ? gap : 0,
                ),
                child: Row(
                  children: [
                    for (
                      var index = offset;
                      index < math.min(offset + columns, values.length);
                      index++
                    ) ...[
                      if (index > offset) SizedBox(width: gap),
                      SizedBox(
                        width: width,
                        child: _QhSettingsChoice(
                          selected: values[index] == selected,
                          label: labelOf(values[index]),
                          leading: leadingBuilder?.call(values[index]),
                          onTap: () => onSelected(values[index]),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _QhSettingsChoice extends StatelessWidget {
  const _QhSettingsChoice({
    required this.selected,
    required this.label,
    required this.onTap,
    this.leading,
  });

  final bool selected;
  final String label;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? palette.primarySoft : Colors.transparent,
        borderRadius: BorderRadius.circular(QhRadii.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(QhRadii.md),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: QhControl.minTouch),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.xs,
                vertical: QhSpacing.xs,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (leading != null) ...[
                    leading!,
                    const SizedBox(width: QhSpacing.xs),
                  ],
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
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: selected ? palette.primary : palette.mutedStrong,
                        fontWeight: FontWeight.w500,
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
}

void showQhMessage(
  ScaffoldMessengerState messenger,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        action: actionLabel == null || onAction == null
            ? null
            : SnackBarAction(label: actionLabel, onPressed: onAction),
      ),
    );
}

Color colorFromHex(String hex, {Color fallback = QhColors.qinghuiPrimary}) {
  final value = hex.replaceFirst('#', '');
  if (!RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(value)) return fallback;
  return Color(int.parse('FF$value', radix: 16));
}

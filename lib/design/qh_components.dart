// Shared Material 3 components styled only from generated design tokens.
// Pages reuse these primitives instead of restyling default controls or
// scattering raw colors/spacing; large-font and dark-mode states stay shared.
import 'package:qinghui_tasks/design/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'generated/qh_tokens.dart';
import 'qh_appearance.dart';
import 'qh_theme.dart';

export 'qh_settings_components.dart';

part 'qh_filter_menu_components.dart';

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
    this.busy = false,
    this.selectionMode = false,
  });

  final bool completed;
  final VoidCallback onTap;
  final String? semanticLabel;
  final Color? color;
  final bool busy;
  final bool selectionMode;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final size = QhControl.taskCheckInner;
    final tint = color ?? palette.green;
    return Semantics(
      button: true,
      enabled: !busy,
      checked: completed,
      label: semanticLabel ?? (completed ? '取消完成' : '完成'),
      child: InkResponse(
        key: ValueKey('task-checkbox-$completed'),
        splashFactory: selectionMode ? NoSplash.splashFactory : null,
        highlightColor: selectionMode
            ? QhPalette.of(context).primarySoft
            : null,
        onTap: busy ? null : onTap,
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
      child: Material(
        color: palette.line,
        borderRadius: BorderRadius.circular(QhRadii.chip),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              for (var index = 0; index < labels.length; index++) ...[
                if (index > 0) const SizedBox(width: QhSpacing.xxs),
                Expanded(
                  child: Semantics(
                    selected: index == selectedIndex,
                    button: true,
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(QhRadii.chip),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(QhRadii.chip),
                        onTap: () => onSelect(index),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: QhControl.minTouch,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 36),
                              child: Ink(
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: index == selectedIndex
                                      ? palette.surface
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(
                                    QhRadii.chip,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: QhSpacing.xxs,
                                  ),
                                  child: Center(
                                    child: Text(
                                      labels[index],
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge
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
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// A newer command must supersede a text undo, even when consecutive
// completion messages normally queue to keep each completion actionable.
final _pendingTextUndo = Expando<bool>();

void showQhMessage(
  ScaffoldMessengerState messenger,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
  bool replaceCurrent = true,
  bool textUndo = false,
}) {
  if (replaceCurrent || _pendingTextUndo[messenger] == true) {
    messenger.hideCurrentSnackBar();
  }
  _pendingTextUndo[messenger] = textUndo;
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: duration,
      persist: false,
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

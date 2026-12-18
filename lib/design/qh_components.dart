import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'generated/qh_tokens.dart';
import 'qh_theme.dart';

class QhPageHeader extends StatelessWidget {
  const QhPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.xs,
        QhSpacing.xs,
        QhSpacing.xs,
        QhSpacing.xs,
      ),
      child: Row(
        children: [
          ?leading,
          const SizedBox(width: QhSpacing.xxs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.headlineLarge,
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: palette.mutedStrong,
                    ),
                  ),
              ],
            ),
          ),
          ...actions,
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
  });

  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final rows = <Widget>[];
    for (var index = 0; index < children.length; index++) {
      if (index > 0) {
        rows.add(
          Divider(height: 1, thickness: 1, indent: 64, color: palette.line),
        );
      }
      rows.add(children[index]);
    }
    return Padding(
      padding: margin,
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(QhRadii.lg),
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
  });

  final String title;
  final int count;
  final Color dotColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return SizedBox(
      height: 58,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
        child: Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: palette.muted),
            ),
            const Spacer(),
            ?trailing,
          ],
        ),
      ),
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
        constraints: const BoxConstraints(maxWidth: 104),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(QhRadii.chip),
        ),
        child: Text(
          '$icon $label'.trim(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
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
  });

  final bool completed;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final size = QhControl.taskCheckInner;
    return Semantics(
      button: true,
      checked: completed,
      label: semanticLabel ?? (completed ? '标记为未完成' : '标记为完成'),
      child: InkResponse(
        key: ValueKey('task-checkbox-$completed'),
        onTap: onTap,
        radius: QhControl.taskCheckTouch / 2,
        child: SizedBox(
          width: QhControl.taskCheckTouch,
          height: QhControl.taskCheckTouch,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: QhMotionMs.quickMs),
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: completed ? palette.green : Colors.transparent,
                borderRadius: BorderRadius.circular(QhRadii.sm),
                border: Border.all(
                  color: completed ? palette.green : palette.mutedStrong,
                  width: completed ? 1 : 2.2,
                ),
              ),
              child: completed
                  ? const Icon(
                      Symbols.check_rounded,
                      size: 18,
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
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: palette.primarySoft,
                  borderRadius: BorderRadius.circular(QhRadii.xl),
                ),
                child: Icon(icon, color: palette.primary, size: 30),
              ),
              const SizedBox(height: QhSpacing.md),
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              if (message != null) ...[
                const SizedBox(height: QhSpacing.xs),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: palette.mutedStrong),
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: QhSpacing.lg),
                action!,
              ],
            ],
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

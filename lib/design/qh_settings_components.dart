// Shared settings surfaces, action rows and choice grids.
import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';

import 'material.dart';

import 'generated/qh_tokens.dart';
import 'qh_theme.dart';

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

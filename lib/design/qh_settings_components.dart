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

class QhSettingsActionRow extends StatefulWidget {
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
  State<QhSettingsActionRow> createState() => _QhSettingsActionRowState();
}

class _QhSettingsActionRowState extends State<QhSettingsActionRow>
    with SingleTickerProviderStateMixin {
  late final _pressure = AnimationController.unbounded(vsync: this);
  late final _states = WidgetStatesController()..addListener(_updatePress);
  bool _down = false;
  bool _reduce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) _pressure.value = 0;
  }

  @override
  void didUpdateWidget(QhSettingsActionRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onTap == null && oldWidget.onTap != null) {
      _down = false;
      _pressure.value = 0;
    }
  }

  // The ListTile owns gesture arbitration and keyboard activation. A scroll
  // cancels the press without committing a tap or playing a success bounce.
  void _updatePress() {
    final down =
        widget.onTap != null && _states.value.contains(WidgetState.pressed);
    if (_down == down) return;
    _down = down;
    if (_reduce) return;
    _pressure.animateTo(
      down ? 1 : 0,
      duration: const Duration(milliseconds: QhMotionMs.pressMs),
      curve: Curves.easeOut,
    );
  }

  void _activate() {
    if (!_reduce) {
      _pressure.value = 1;
      _pressure.animateTo(
        0,
        duration: const Duration(milliseconds: QhMotionMs.standardMs),
        curve: Curves.easeOutBack,
      );
    }
    widget.onTap?.call();
  }

  @override
  void dispose() {
    _states.dispose();
    _pressure.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final hasValue = widget.value.isNotEmpty;
    final title = Text(
      widget.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: textTheme.titleSmall,
    );
    return Theme(
      data: theme.copyWith(
        splashFactory: NoSplash.splashFactory,
        highlightColor: palette.primarySoft.withValues(
          alpha: QhControl.rowWashOpacity,
        ),
      ),
      child: ListTile(
        onTap: widget.onTap == null ? null : _activate,
        statesController: _states,
        contentPadding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
        horizontalTitleGap: QhSpacing.sm,
        minLeadingWidth: QhControl.settingsIconTile,
        leading: AnimatedBuilder(
          animation: _pressure,
          builder: (context, child) {
            final p = _pressure.value;
            return Transform.scale(
              scale: 1 - (1 - QhControl.settingPressScale) * p,
              transformHitTests: false,
              child: Container(
                width: QhControl.settingsIconTile,
                height: QhControl.settingsIconTile,
                decoration: BoxDecoration(
                  color: Color.lerp(palette.canvas, palette.primarySoft, p),
                  borderRadius: BorderRadius.circular(QhRadii.icon),
                ),
                child: Icon(
                  widget.icon,
                  size: QhControl.settingIconSize,
                  color: Color.lerp(
                    palette.mutedStrong,
                    palette.primaryPressed,
                    p,
                  ),
                ),
              ),
            );
          },
        ),
        title: !hasValue
            ? title
            : LayoutBuilder(
                builder: (context, box) {
                  // Reserve a readable value slot while keeping the ordinary
                  // title at its natural width and the value flush with the end.
                  final reserve = math.min(
                    box.maxWidth / 3,
                    MediaQuery.textScalerOf(
                          context,
                        ).scale(QhType.bodyMediumSize) *
                        2,
                  );
                  return Row(
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: math.max(
                            0,
                            box.maxWidth - reserve - QhSpacing.sm,
                          ),
                        ),
                        child: title,
                      ),
                      const SizedBox(width: QhSpacing.sm),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: Duration(
                            milliseconds: _reduce ? 0 : QhMotionMs.standardMs,
                          ),
                          layoutBuilder: (current, previous) => current!,
                          transitionBuilder: _valueTransition,
                          child: Text(
                            widget.value,
                            key: ValueKey(widget.value),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: textTheme.bodyMedium?.copyWith(
                              color: palette.mutedStrong,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
        trailing:
            widget.trailing ?? _SettingsChevron(_pressure, palette.mutedStrong),
      ),
    );
  }

  static Widget _valueTransition(Widget child, Animation<double> animation) =>
      AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (_, child) {
          final progress = Curves.easeOut.transform(animation.value);
          return Transform.translate(
            offset: Offset(0, QhControl.settingValueTravel * (1 - progress)),
            child: Opacity(opacity: .25 + .75 * progress, child: child),
          );
        },
      );
}

// Keep the standard Icon slot and hit geometry while moving only its glyph.
class _SettingsChevron extends Icon {
  const _SettingsChevron(this.pressure, Color color)
    : super(
        Symbols.chevron_right_rounded,
        size: QhControl.settingArrowSize,
        color: color,
      );
  final Animation<double> pressure;

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    return AnimatedBuilder(
      animation: pressure,
      child: super.build(context),
      builder: (_, child) => Transform.translate(
        offset: Offset(
          direction * QhControl.settingArrowTravel * pressure.value,
          0,
        ),
        transformHitTests: false,
        child: child,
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

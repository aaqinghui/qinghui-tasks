// Shared Material 3 components styled only from generated design tokens.
// Pages reuse these primitives instead of restyling default controls or
// scattering raw colors/spacing; large-font and dark-mode states stay shared.
import 'dart:async';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/services.dart' show KeyDownEvent, LogicalKeyboardKey;
import 'package:qinghui_tasks/design/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../domain/models/task.dart';
import '../domain/models/organizer.dart';
import 'generated/qh_tokens.dart';
import 'qh_appearance.dart';
import 'qh_theme.dart';

export 'qh_settings_components.dart';
export 'qh_button_feedback.dart';
export 'qh_tool_buttons.dart';

part 'qh_filter_menu_components.dart';
part 'qh_selection_controls.dart';
part 'qh_segmented.dart';
part 'qh_task_choices.dart';

class QhPageHeader extends StatelessWidget {
  const QhPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.titleAccessory,
    this.leading,
    this.actions = const [],
    this.footer,
    this.page,
  });

  final String title;
  final String? subtitle;
  final Widget? titleAccessory;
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
                        if (titleAccessory == null)
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: centered
                                ? TextAlign.center
                                : TextAlign.start,
                            style: textTheme.headlineMedium,
                          )
                        else
                          Row(
                            mainAxisAlignment: centered
                                ? MainAxisAlignment.center
                                : MainAxisAlignment.start,
                            children: [
                              Flexible(
                                child: Text(
                                  title,
                                  maxLines:
                                      MediaQuery.textScalerOf(
                                            context,
                                          ).scale(16) >=
                                          24
                                      ? 2
                                      : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      MediaQuery.textScalerOf(
                                            context,
                                          ).scale(16) >=
                                          24
                                      ? textTheme.titleMedium
                                      : textTheme.headlineMedium,
                                ),
                              ),
                              const SizedBox(width: QhSpacing.xs),
                              titleAccessory!,
                            ],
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
    this.animateCount = false,
    this.recentTitle,
    this.actionLabel,
    this.onAction,
    this.expanded,
    this.onToggle,
  });

  final String title;
  final int count;
  final Color dotColor;
  final Widget? trailing;
  final bool animateCount;
  final String? recentTitle;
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
          AnimatedSwitcher(
            duration: Duration(
              milliseconds:
                  animateCount && !MediaQuery.disableAnimationsOf(context)
                  ? QhMotionMs.standardMs
                  : 0,
            ),
            transitionBuilder: (child, a) => ScaleTransition(
              scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
              child: child,
            ),
            child: Text(
              '$count',
              key: ValueKey(count),
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: animateCount ? palette.green : palette.muted,
              ),
            ),
          ),
          if (expanded == false &&
              recentTitle != null &&
              MediaQuery.textScalerOf(context).scale(16) < 24)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: QhSpacing.xs),
                child: Text(
                  '刚刚 · $recentTitle',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: palette.green),
                ),
              ),
            )
          else if (expanded != null && onToggle != null && actionLabel == null)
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

/// Animate only a local change, never rows loaded from history or sync.
class QhTaskCheckbox extends StatefulWidget {
  const QhTaskCheckbox({
    super.key,
    required this.completed,
    required this.onTap,
    this.semanticLabel,
    this.color,
    this.busy = false,
    this.selectionMode = false,
    this.compact = false,
  });
  final bool completed;
  final VoidCallback onTap;
  final String? semanticLabel;
  final Color? color;
  final bool busy;
  final bool selectionMode;
  final bool compact;
  @override
  State<QhTaskCheckbox> createState() => _QhTaskCheckboxState();
}

class _QhTaskCheckboxState extends State<QhTaskCheckbox> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final pulse =
        widget.busy && widget.completed && !widget.selectionMode && !reduce;
    final completed = widget.completed;
    final size = widget.compact
        ? QhControl.taskBoardCheck
        : QhControl.taskCheckInner;
    final color = widget.color ?? palette.green;
    return Semantics(
      button: true,
      enabled: !widget.busy,
      checked: completed,
      label: widget.semanticLabel ?? (completed ? '取消完成' : '完成'),
      child: InkResponse(
        splashFactory: NoSplash.splashFactory,
        highlightColor: widget.selectionMode
            ? palette.primarySoft
            : Colors.transparent,
        onHighlightChanged: (value) {
          if (mounted && pressed != value) setState(() => pressed = value);
        },
        onTap: widget.busy ? null : widget.onTap,
        radius: QhControl.minTouch / 2,
        child: SizedBox.square(
          key: ValueKey('task-checkbox-$completed'),
          dimension: QhControl.minTouch,
          child: Center(
            child: AnimatedScale(
              scale: pressed && !reduce ? QhControl.taskPressScale : 1,
              duration: Duration(milliseconds: reduce ? 0 : QhMotionMs.pressMs),
              child: TweenAnimationBuilder<double>(
                key: ValueKey(pulse ? 'completion-pop' : 'completion-idle'),
                tween: Tween(begin: pulse ? 0 : 1, end: 1),
                duration: Duration(
                  milliseconds: pulse ? QhMotionMs.emphasizedMs : 0,
                ),
                builder: (_, t, child) {
                  final scale = t < .45
                      ? QhControl.taskPressScale +
                            (QhControl.taskPopScale -
                                    QhControl.taskPressScale) *
                                Curves.easeOut.transform(t / .45)
                      : QhControl.taskPopScale -
                            (QhControl.taskPopScale - 1) *
                                Curves.easeOutBack.transform((t - .45) / .55);
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: size,
                      height: size,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: completed ? color : Colors.transparent,
                        borderRadius: BorderRadius.circular(QhRadii.check),
                        border: Border.all(
                          color: completed ? color : palette.mutedStrong,
                          width: QhControl.taskCheckStroke,
                        ),
                      ),
                      child: completed
                          ? ClipRect(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                widthFactor: (t * 1.5).clamp(0, 1),
                                child: child,
                              ),
                            )
                          : null,
                    ),
                  );
                },
                child: const Icon(
                  Symbols.check_rounded,
                  size: QhControl.taskCheckMark,
                  color: Colors.white,
                ),
              ),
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

// The floating completion strip and Material snack bars share the same
// messenger. A new undo must retire the previous surface in either order.
final _undoSurfaces = Expando<VoidCallback>();
void claimUndoSurface(ScaffoldMessengerState messenger, VoidCallback dismiss) {
  final previous = _undoSurfaces[messenger];
  if (previous != dismiss) previous?.call();
  _undoSurfaces[messenger] = dismiss;
}

void releaseUndoSurface(
  ScaffoldMessengerState messenger,
  VoidCallback dismiss,
) {
  if (_undoSurfaces[messenger] == dismiss) _undoSurfaces[messenger] = null;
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
  if (onAction != null && actionLabel != null) _undoSurfaces[messenger]?.call();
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

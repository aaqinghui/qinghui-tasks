// Icon-only tool faces share Material actions and accessibility labels.
// The original tool owns its menu, focus and submission. The strip can borrow
// horizontal gutters on narrow devices without moving the surrounding fields.
import 'generated/qh_tokens.dart';
import 'material.dart';
import 'qh_button_feedback.dart';
import 'qh_theme.dart';

/// A single logical row. Each child owns its original 48-unit hit target.
class QhToolStrip extends StatelessWidget {
  const QhToolStrip({super.key, required this.children, this.inset = 0});
  final List<Widget> children;
  final double inset;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final minimum = children.length * QhControl.minTouch;
      final room = box.maxWidth - minimum;
      final margin = (room / 2).clamp(0.0, inset);
      final gap = children.length < 2
          ? 0.0
          : ((room - 2 * margin) / (children.length - 1)).clamp(
              0.0,
              QhControl.toolGap,
            );
      final row = Row(
        mainAxisSize: MainAxisSize.min,
        spacing: gap,
        children: [
          for (final child in children)
            SizedBox.square(dimension: QhControl.minTouch, child: child),
        ],
      );
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: margin),
        child: room < 0
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: row,
              )
            : Align(alignment: AlignmentDirectional.centerStart, child: row),
      );
    },
  );
}

/// A named, icon-only action. Long press and screen readers use the same label.
class QhToolButton extends StatelessWidget {
  const QhToolButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.active = false,
  });
  final IconData icon;
  final String semanticLabel;
  final bool active;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: semanticLabel,
    excludeFromSemantics: true,
    child: Semantics(
      label: semanticLabel,
      button: true,
      enabled: onTap != null,
      child: InkWell(
        borderRadius: BorderRadius.circular(QhRadii.icon),
        splashFactory: NoSplash.splashFactory,
        onTap: onTap,
        child: QhToolIcon(icon: icon, active: active, enabled: onTap != null),
      ),
    ),
  );
}

/// Visual child of a named, keyboard-accessible menu trigger or InkWell.
class QhToolIcon extends StatelessWidget {
  const QhToolIcon({
    super.key,
    required this.icon,
    this.active = false,
    this.color,
    this.showMarker = true,
    this.enabled = true,
  });
  final IconData icon;
  final bool active;
  final Color? color;
  final bool showMarker;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final ink = enabled
        ? color ?? (active ? palette.primary : palette.mutedStrong)
        : Theme.of(context).disabledColor;
    return QhButtonMotion(
      icon: true,
      enabled: enabled,
      surface: (down, content) => SizedBox.square(
        dimension: QhControl.minTouch,
        child: Center(
          child: AnimatedContainer(
            key: ValueKey(active ? 'tool-active' : 'tool-idle'),
            duration: Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context)
                  ? 0
                  : QhMotionMs.quickMs,
            ),
            width: QhControl.toolFace,
            height: QhControl.toolFace,
            decoration: BoxDecoration(
              color: active || down ? palette.primarySoft : Colors.transparent,
              borderRadius: BorderRadius.circular(QhRadii.icon),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                content,
                if (active && showMarker)
                  Positioned(
                    bottom: QhSpacing.xxs,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: ink,
                        shape: BoxShape.circle,
                      ),
                      child: const SizedBox.square(
                        dimension: QhControl.toolMarker,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      child: ExcludeSemantics(
        child: Icon(
          icon,
          size: QhControl.toolIcon,
          color: ink,
          fill: !showMarker && active ? 1 : 0,
        ),
      ),
    );
  }
}

/// A focus outline painted outside the field's existing padding.
/// It never changes the editable's constraints, cursor or selection.
class QhInputFocus extends StatefulWidget {
  const QhInputFocus({super.key, required this.child});
  final Widget child;
  @override
  State<QhInputFocus> createState() => _QhInputFocusState();
}

class _QhInputFocusState extends State<QhInputFocus> {
  bool _focused = false;
  @override
  Widget build(BuildContext context) {
    final colors = QhPalette.of(context);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focus) {
        if (mounted) setState(() => _focused = focus);
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          widget.child,
          Positioned.fill(
            left: -QhSpacing.xs,
            right: -QhSpacing.xs,
            child: IgnorePointer(
              child: AnimatedContainer(
                key: const ValueKey('quick-input-focus'),
                duration: Duration(
                  milliseconds: MediaQuery.disableAnimationsOf(context)
                      ? 0
                      : QhMotionMs.quickMs,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(QhRadii.input),
                  border: Border.all(
                    color: _focused ? colors.primary : Colors.transparent,
                    width: QhControl.inputFocusStroke,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

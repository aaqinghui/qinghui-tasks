// Shared list decoration and clipping. Neither owns a selection or a write.
part of 'qh_components.dart';

/// Paints an inset rule inside the existing row, without adding scroll extent.
class QhRowRule extends StatelessWidget {
  const QhRowRule({
    super.key,
    required this.child,
    required this.visible,
    required this.start,
    this.end = 0,
  });
  final Widget child;
  final bool visible;
  final double start;
  final double end;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        if (visible &&
            QhAppearanceScope.layoutOf(context, 'divider') == 'inset')
          PositionedDirectional(
            bottom: 0,
            start: start,
            end: end,
            child: IgnorePointer(
              child: Divider(
                height: QhControl.sectionRuleWidth,
                thickness: QhControl.sectionRuleWidth,
                color: QhPalette.of(context).line,
              ),
            ),
          ),
      ],
    );
  }
}

/// Rows in a settings card share the leading icon and title inset.
class QhSettingsActionGroup extends StatelessWidget {
  const QhSettingsActionGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (index, child) in children.indexed)
        QhRowRule(
          visible: index + 1 < children.length,
          start: QhSpacing.md + QhControl.settingsIconTile + QhSpacing.sm,
          child: child,
        ),
    ],
  );
}

/// Only an explicit fold changes this factor. Task transfers retain their own
/// clock. A closed group does not build, focus or announce any of its rows.
class QhGroupReveal extends StatelessWidget {
  const QhGroupReveal({super.key, required this.expanded, required this.child});
  final bool expanded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return expanded ? child : const SizedBox.shrink();
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(end: expanded ? 1.0 : 0.0),
      duration: const Duration(milliseconds: QhMotionMs.standardMs),
      curve: Curves.easeInOut,
      child: child,
      builder: (context, t, body) {
        if (t == 0) return const SizedBox.shrink();
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: t,
            child: ExcludeFocus(
              excluding: !expanded,
              child: ExcludeSemantics(
                excluding: !expanded,
                child: IgnorePointer(ignoring: !expanded, child: body),
              ),
            ),
          ),
        );
      },
    );
  }
}

Widget _countTransition(Widget child, Animation<double> animation) {
  final scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: QhControl.groupCountStart,
        end: QhControl.groupCountPeak,
      ),
      weight: 60,
    ),
    TweenSequenceItem(
      tween: Tween(begin: QhControl.groupCountPeak, end: 1.0),
      weight: 40,
    ),
  ]).animate(animation);
  return FadeTransition(
    opacity: Tween(begin: .6, end: 1.0).animate(animation),
    child: ScaleTransition(scale: scale, child: child),
  );
}

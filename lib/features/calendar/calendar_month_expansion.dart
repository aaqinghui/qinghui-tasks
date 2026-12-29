part of 'calendar_page.dart';

// The hit and semantic bounds must shrink with each retained week. Clipping
// a full-height cell leaves its tap center behind the expanded panel.
class _ExpandingMonth extends StatefulWidget {
  const _ExpandingMonth({
    super.key,
    required this.weekCount,
    required this.anchor,
    required this.panel,
    required this.row,
  });

  final int weekCount;
  final int anchor;
  final Widget? panel;
  final Widget Function(int, Animation<double>) row;

  @override
  State<_ExpandingMonth> createState() => _ExpandingMonthState();
}

class _ExpandingMonthState extends State<_ExpandingMonth>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;
  late final Animation<double> _progress;
  int _anchor = 0;
  bool _reduced = false;
  Widget? _panel;

  @override
  void initState() {
    super.initState();
    _motion =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: QhMotionMs.emphasizedMs),
        )..addStatusListener((status) {
          if (status == AnimationStatus.dismissed && mounted) {
            setState(() => _panel = null);
          }
        });
    _progress = _motion.drive(CurveTween(curve: Curves.fastOutSlowIn));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(_ExpandingMonth oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.panel != null && widget.anchor >= 0) {
      _panel = widget.panel;
      _anchor = widget.anchor;
      if (_reduced) {
        _motion.value = 1;
      } else if (_motion.isDismissed ||
          _motion.status == AnimationStatus.reverse) {
        _motion.forward();
      }
    } else if (_reduced || _motion.isDismissed) {
      if (!_motion.isDismissed) _motion.value = 0;
      _panel = null;
    } else if (_motion.status != AnimationStatus.reverse) {
      _motion.reverse();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = List.generate(
      widget.weekCount,
      (i) => widget.row(i, _progress),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        final normal = height / rows.length;
        final compact = math.min(normal, QhControl.calendarExpandedRowHeight);
        final panelHeight =
            height - compact * (_anchor + 1 < rows.length ? 2 : 1);
        return AnimatedBuilder(
          animation: _progress,
          builder: (context, child) {
            final t = _progress.value;
            double mix(double start, double end) => start + (end - start) * t;
            Widget layer(int index) {
              final offset = index - _anchor;
              final retained = offset == 0 || offset == 1;
              final target = offset <= 0
                  ? offset * normal
                  : offset == 1
                  ? height - compact
                  : height + (offset - 2) * normal;
              return Positioned(
                left: 0,
                right: 0,
                top: mix(index * normal, target),
                child: IgnorePointer(
                  ignoring: t > 0 && !retained,
                  child: Opacity(
                    opacity: retained ? 1 : 1 - t,
                    child: SizedBox(
                      height: retained ? mix(normal, compact) : normal,
                      child: rows[index],
                    ),
                  ),
                ),
              );
            }

            return ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  for (var i = 0; i < rows.length; i++) layer(i),
                  if (child != null && t > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: mix((_anchor + 1) * normal, compact),
                      child: IgnorePointer(
                        ignoring: widget.panel == null,
                        child: Opacity(
                          opacity: t,
                          child: ClipRect(
                            child: Align(
                              alignment: Alignment.topCenter,
                              heightFactor: t,
                              child: SizedBox(
                                height: panelHeight,
                                child: child,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
          child: _panel,
        );
      },
    );
  }
}

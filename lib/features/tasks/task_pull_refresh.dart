// Pull-to-refresh surface for the task list.
// Gesture thresholds and the "同步中…" indicator follow the shared Android
// interaction contract, while the scrollable child owns its empty/short state.
import 'package:qinghui_tasks/design/material.dart';

import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../domain/services/interaction_rules.dart';

class TaskPullRefresh extends StatefulWidget {
  const TaskPullRefresh({
    super.key,
    required this.enabled,
    required this.onRefresh,
    required this.child,
  });

  final bool enabled;
  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<TaskPullRefresh> createState() => _TaskPullRefreshState();
}

class _TaskPullRefreshState extends State<TaskPullRefresh> {
  static const _edgeSlack = 0.5;

  double _rawPull = 0;
  bool _dragging = false;
  bool _refreshing = false;

  double get _resistance => QhInteractionRules.pullRefreshResistance;
  double get _triggerDistance => QhInteractionRules.pullRefreshTriggerDistance;
  double get _maxDistance => QhInteractionRules.pullRefreshMaxDistance;
  double get _indicatorHeight => QhInteractionRules.pullRefreshIndicatorHeight;
  double get _displayDistance =>
      (_rawPull * _resistance).clamp(0.0, _maxDistance);

  void _setRawPull(double value) {
    final next = value.clamp(0.0, _maxDistance / _resistance);
    if ((next - _rawPull).abs() < 0.01) return;
    setState(() => _rawPull = next);
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical ||
        _refreshing) {
      return false;
    }
    final metrics = notification.metrics;
    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null &&
          metrics.pixels <= metrics.minScrollExtent + _edgeSlack) {
        _dragging = true;
        _rawPull = 0;
      }
    } else if (notification is OverscrollNotification) {
      if (_dragging &&
          widget.enabled &&
          notification.dragDetails != null &&
          notification.overscroll < 0) {
        _setRawPull(_rawPull - notification.overscroll);
      }
    } else if (notification is ScrollUpdateNotification) {
      if (_dragging && widget.enabled && notification.dragDetails != null) {
        final pulled = metrics.minScrollExtent - metrics.pixels;
        if (pulled > _rawPull) _setRawPull(pulled);
      }
    } else if (notification is ScrollEndNotification) {
      if (!_dragging) return false;
      _dragging = false;
      if (widget.enabled && _displayDistance >= _triggerDistance) {
        _startRefresh();
      } else {
        _setRawPull(0);
      }
    }
    return false;
  }

  Future<void> _startRefresh() async {
    setState(() {
      _refreshing = true;
      _rawPull = _triggerDistance / _resistance;
    });
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        setState(() {
          _refreshing = false;
          _rawPull = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final distance = _displayDistance;
    final visible = _refreshing || distance > 0;
    final fade = _refreshing
        ? 1.0
        : (distance / _triggerDistance).clamp(0.0, 1.0);
    final snapDuration = _dragging
        ? Duration.zero
        : const Duration(milliseconds: QhMotionMs.standardMs);
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: distance),
            duration: snapDuration,
            curve: Curves.easeOutCubic,
            builder: (context, offset, child) =>
                Transform.translate(offset: Offset(0, offset), child: child),
            child: NotificationListener<ScrollNotification>(
              onNotification: _handleScroll,
              child: widget.child,
            ),
          ),
          if (visible)
            AnimatedPositioned(
              duration: snapDuration,
              curve: Curves.easeOutCubic,
              top: distance - _indicatorHeight,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  duration: snapDuration,
                  opacity: fade,
                  child: Center(
                    child: Container(
                      height: _indicatorHeight,
                      padding: const EdgeInsets.symmetric(
                        horizontal: QhSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(QhRadii.lg),
                        border: Border.all(color: palette.line),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: QhInteractionRules.spinnerDiameter,
                            height: QhInteractionRules.spinnerDiameter,
                            child: CircularProgressIndicator(
                              strokeWidth:
                                  QhInteractionRules.spinnerStrokeWidth,
                              color: palette.primary,
                            ),
                          ),
                          const SizedBox(width: QhSpacing.xs),
                          Text(
                            '同步中…',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: palette.mutedStrong),
                          ),
                        ],
                      ),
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

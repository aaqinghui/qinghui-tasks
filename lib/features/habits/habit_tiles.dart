// Habit rows share action targets in Today, the full list and previews.
// The control and its description remain siblings so tapping a title never
// records progress. Domain calculations are supplied by the caller.
import '../../design/material.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';

/// Separate daily and weekly totals, excluding periods with no obligations.
class HabitSummary extends StatelessWidget {
  const HabitSummary({super.key, required this.days, required this.weeks});
  final (int, int) days, weeks;
  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final text = Theme.of(context).textTheme;
    Widget progress(String label, (int, int) pair, Color color) {
      final value = pair.$1 / pair.$2;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('$label ${pair.$1}/${pair.$2}', style: text.titleSmall),
          const SizedBox(height: QhSpacing.xs),
          TweenAnimationBuilder<double>(
            tween: Tween(end: value),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: QhMotionMs.standardMs),
            builder: (_, v, child) => ExcludeSemantics(
              child: LinearProgressIndicator(
                borderRadius: BorderRadius.circular(QhRadii.sm),
                value: v,
                color: color,
                backgroundColor: color.withValues(alpha: 0.12),
              ),
            ),
          ),
        ],
      );
    }

    final bars = [
      if (days.$2 > 0) progress('今日', days, palette.primary),
      if (weeks.$2 > 0) progress('本周达标', weeks, palette.green),
    ];
    if (bars.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(QhSpacing.md),
      child: MediaQuery.textScalerOf(context).scale(14) > 20
          ? Column(spacing: QhSpacing.sm, children: bars)
          : Row(
              spacing: QhSpacing.lg,
              children: [for (final bar in bars) Expanded(child: bar)],
            ),
    );
  }
}

/// An anchored row with independent detail, value, and immediate actions.
class HabitRow extends StatelessWidget {
  const HabitRow({
    super.key,
    required this.name,
    required this.icon,
    required this.progress,
    required this.done,
    required this.onOpen,
    required this.onRecord,
    this.step,
    this.tint,
    this.onValue,
    this.onMenu,
    this.actionLabel,
  });
  final String name, progress;
  final IconData icon;
  final Color? tint;
  final int? step;
  final bool done;
  final VoidCallback onOpen;
  final VoidCallback? onRecord, onValue, onMenu;
  final String? actionLabel;
  @override
  Widget build(BuildContext context) {
    final p = QhPalette.of(context);
    final color = tint ?? p.primary;
    final label =
        actionLabel ??
        (step != null
            ? '增加 $step'
            : done
            ? '查看记录'
            : '打卡');
    final button = IconButton(
      tooltip: '$name，$label',
      onPressed: onRecord,
      color: done ? p.green : color,
      icon: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: QhMotionMs.quickMs),
        child: step != null
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '+$step',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: onRecord == null
                        ? p.muted
                        : done
                        ? p.green
                        : color,
                  ),
                ),
              )
            : Icon(
                done ? Icons.check_circle_rounded : Icons.circle_outlined,
                key: ValueKey(done),
              ),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: onOpen,
            onLongPress: onMenu,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.sm,
                vertical: QhSpacing.xs,
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(QhSpacing.xs),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(QhRadii.icon),
                    ),
                    child: Icon(icon, color: color),
                  ),
                  const SizedBox(width: QhSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: Theme.of(context).textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (onValue == null)
                          Text(
                            progress,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: done ? p.green : p.mutedStrong,
                                ),
                          )
                        else
                          InkWell(
                            onTap: onValue,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: kMinInteractiveDimension,
                              ),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  progress,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(color: done ? p.green : color),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        button,
        if (onMenu != null)
          IconButton(
            tooltip: '管理$name',
            onPressed: onMenu,
            icon: Icon(Icons.more_horiz, color: p.mutedStrong),
          )
        else
          const SizedBox(width: QhSpacing.xs),
      ],
    );
  }
}

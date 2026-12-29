// Habit rows share action targets in Today, the full list and previews.
// The control and its description remain siblings so tapping a title never
// records progress. Domain calculations are supplied by the caller.
import '../../design/material.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import 'habit_action.dart';

/// Separate daily and weekly totals, excluding periods with no obligations.
class HabitSummary extends StatelessWidget {
  const HabitSummary({
    super.key,
    required this.days,
    required this.weeks,
    this.dayLabel = '今日',
    this.weekLabel = '本周达标',
    this.future = false,
  });
  final String dayLabel, weekLabel;
  final bool future;
  final (int, int) days, weeks;
  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final text = Theme.of(context).textTheme;
    Widget progress(String label, (int, int) pair, Color color) {
      final value = pair.$1 / pair.$2;
      return Column(
        key: ValueKey(label),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text('$label ${pair.$1}/${pair.$2}', style: text.titleSmall),
          ),
          const SizedBox(height: QhSpacing.xs),
          TweenAnimationBuilder<double>(
            tween: Tween(end: value),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: QhMotionMs.standardMs),
            builder: (_, v, child) => ExcludeSemantics(
              child: LinearProgressIndicator(
                minHeight: QhControl.habitBarHeight,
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
      if (days.$2 > 0)
        if (future)
          Text('$dayLabel ${days.$2} 项', style: text.titleSmall)
        else
          progress(dayLabel, days, palette.primary),
      if (weeks.$2 > 0) progress(weekLabel, weeks, palette.green),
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
    this.meter,
    this.tint,
    this.onValue,
    this.onMenu,
    this.dragIndex,
    this.actionLabel,
  });
  final String name, progress;
  final IconData icon;
  final Color? tint;
  final int? step;
  final ({int value, int goal, String unit})? meter;
  final bool done;
  final VoidCallback onOpen;
  final VoidCallback? onRecord, onValue, onMenu;
  final String? actionLabel;
  final int? dragIndex;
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
    final button = HabitAction(
      tooltip: '$name，$label',
      onTap: onRecord,
      color: color,
      step: step,
      water: icon == Icons.water_drop_outlined,
      readOnly: actionLabel != null,
      done: done,
    );
    final current = meter;
    final textColor = done ? p.green : p.mutedStrong;
    final body = Theme.of(
      context,
    ).textTheme.bodyMedium!.copyWith(color: textColor);
    Widget caption() {
      if (current == null) {
        return Text(
          progress,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: textColor),
        );
      }
      TextSpan label(int value, String status) => TextSpan(
        style: body,
        children: [
          TextSpan(
            text: _digits(value),
            style: TextStyle(
              color: done ? p.green : color,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          TextSpan(text: ' / ${_digits(current.goal)} ${current.unit}'),
          if (status.isNotEmpty) TextSpan(text: ' · $status'),
        ],
      );
      final result = Text.rich(
        label(current.value, progress),
        semanticsLabel:
            '${current.value} / ${current.goal} ${current.unit} $progress',
      );
      if (done || onValue == null) return result;
      // Reserve the actual reached label's height at this width, not a fixed
      // extra line. Crossing the goal should not move the next tap target.
      return LayoutBuilder(
        builder: (context, box) {
          final status = progress.isEmpty ? '已达标' : '$progress · 已达标';
          final measured = TextPainter(
            text: label(current.goal, status),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            locale: Localizations.maybeLocaleOf(context),
          )..layout(maxWidth: box.maxWidth);
          final height = measured.height;
          measured.dispose();
          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              heightFactor: 1,
              child: result,
            ),
          );
        },
      );
    }

    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: onOpen,
            onLongPress: dragIndex == null ? onMenu : null,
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
                        Builder(
                          builder: (c) {
                            final title = Text(
                              name,
                              style: Theme.of(c).textTheme.titleMedium,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            );
                            return dragIndex == null
                                ? title
                                : ReorderableDelayedDragStartListener(
                                    index: dragIndex!,
                                    child: SizedBox(
                                      width: double.infinity,
                                      child: title,
                                    ),
                                  );
                          },
                        ),
                        if (onValue == null)
                          caption()
                        else
                          Semantics(
                            button: true,
                            liveRegion: true,
                            hint: '精确录入$name',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(QhRadii.row),
                              onTap: onValue,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: QhControl.minTouch,
                                ),
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: caption(),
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

// Formatting never changes the underlying amount or the user's unit.
String _digits(int amount) => amount.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (match) => '${match[1]},',
);

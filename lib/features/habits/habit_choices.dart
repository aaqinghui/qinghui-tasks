// Fit the widest label before deciding geometry, independent of selection.
// Narrow layouts provide discrete keyboard and tap targets without a drag.
// Horizontal gestures belong exclusively to the single-row track.
part of 'habit_page.dart';

class _HabitChoices<T> extends StatelessWidget {
  const _HabitChoices({
    required this.values,
    required this.selected,
    required this.label,
    required this.change,
    this.track = true,
  });
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> change;
  final bool track;
  @override
  Widget build(BuildContext context) {
    final labels = values.map(label).toList();
    final style = Theme.of(
      context,
    ).textTheme.labelLarge!.copyWith(fontWeight: FontWeight.w600);
    final palette = QhPalette.of(context);
    double widest = QhControl.minTouch;
    for (final s in labels) {
      final painter = TextPainter(
        text: TextSpan(text: s, style: style),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
      )..layout();
      widest = math.max(widest, painter.width.ceilToDouble() + QhSpacing.md);
      painter.dispose();
    }
    return LayoutBuilder(
      builder: (context, box) {
        final n = values.length;
        if (track &&
            box.maxWidth >= widest * n + 2 * QhControl.segmentTrackPadding) {
          return QhSegmented(
            labels: labels,
            width: box.maxWidth,
            selectedIndex: values.indexOf(selected),
            onSelect: (i) => change(values[i]),
          );
        }
        final count = box.maxWidth >= widest * n
            ? n
            : box.maxWidth >= widest * 2
            ? 2
            : 1;
        return Wrap(
          children: [
            for (int i = 0; i < n; i++)
              SizedBox(
                width: box.maxWidth / count,
                child: Semantics(
                  selected: values[i] == selected,
                  inMutuallyExclusiveGroup: true,
                  child: TextButton(
                    onPressed: () {
                      if (values[i] != selected) change(values[i]);
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: QhSpacing.xxs,
                      ),
                      backgroundColor: values[i] == selected
                          ? palette.primarySoft
                          : null,
                      foregroundColor: values[i] == selected
                          ? palette.primary
                          : palette.mutedStrong,
                      textStyle: style,
                    ),
                    child: Text(labels[i], textAlign: TextAlign.center),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Templates extends StatelessWidget {
  const _Templates(this.apply, {this.compact = false});
  final ValueChanged<HabitDraft> apply;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final maxWidth =
        MediaQuery.textScalerOf(context).scale(12) * 3 + QhSpacing.xs;
    return LayoutBuilder(
      builder: (c, b) {
        final items = _presets.take(compact ? 3 : 6);
        final w = math.max(maxWidth, QhControl.minTouch);
        final columns = b.maxWidth >= items.length * w
            ? items.length
            : b.maxWidth >= 3 * w
            ? 3
            : b.maxWidth >= 2 * w
            ? 2
            : 1;
        return Wrap(
          runSpacing: QhSpacing.xs,
          alignment: WrapAlignment.center,
          children: [
            for (final t in items)
              SizedBox(
                width: b.maxWidth / columns,
                child: Tooltip(
                  message: t.quota > 0
                      ? '每周任选 ${t.quota} 天'
                      : t.kind == HabitKind.check
                      ? '每天上午'
                      : '每天 ${t.target} ${t.kind == HabitKind.quantity ? t.unit : t.kind.unit}，每次增加 ${t.step}',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(QhRadii.md),
                    onTap: () => apply(t),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: QhSpacing.xxs,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_icons[t.icon], color: _colors(c)[t.color]),
                          const SizedBox(height: QhSpacing.xxs),
                          Text(
                            t.name,
                            style: Theme.of(c).textTheme.bodySmall,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AmountField extends StatelessWidget {
  const _AmountField(
    this.title,
    this.fieldKey,
    this.focus,
    this.controller,
    this.unit,
    this.changed,
  );
  final String title, fieldKey, unit;
  final FocusNode focus;
  final TextEditingController controller;
  final VoidCallback changed;
  void bump(int by) {
    final value = int.tryParse(controller.text) ?? 0;
    final next = (value + by).clamp(1, 999999).toString();
    if (controller.text == next) return;
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    changed();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final number = _positiveInput(controller.text);
    final palette = QhPalette.of(context);
    Widget step(int by) => IconButton(
      tooltip: '${by < 0 ? '减少' : '增加'}$title',
      onPressed: by < 0 && number == 1 || by > 0 && number == 999999
          ? null
          : () => bump(by),
      icon: Icon(
        by < 0 ? Icons.remove_rounded : Icons.add_rounded,
        size: QhSpacing.lg,
      ),
    );
    final numberBox = TextField(
      key: ValueKey(fieldKey),
      focusNode: focus,
      controller: controller,
      keyboardType: TextInputType.number,
      onChanged: (_) => changed(),
      onTap: () => controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: controller.text.length,
      ),
      textAlign: TextAlign.center,
      style: theme.titleMedium,
      decoration: InputDecoration(
        semanticCounterText: title,
        isDense: true,
        filled: false,
        contentPadding: const EdgeInsets.symmetric(vertical: QhSpacing.sm),
        border: InputBorder.none,
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: palette.primary),
        ),
        enabledBorder: InputBorder.none,
      ),
    );
    return LayoutBuilder(
      builder: (c, b) {
        final size = scaler.scale(16);
        final inputWidth = math.max(
          QhControl.minTouch,
          6 * size * .7 + QhSpacing.xs,
        );
        final wide =
            b.maxWidth >=
            size * (5 + unit.characters.length) +
                inputWidth +
                QhControl.minTouch * 2 +
                QhSpacing.sm;
        final content = Row(
          mainAxisSize: wide ? MainAxisSize.min : MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            step(-1),
            SizedBox(
              width: math.min(
                inputWidth,
                b.maxWidth - 2 * QhControl.minTouch - QhSpacing.xl,
              ),
              child: Semantics(label: title, child: numberBox),
            ),
            Flexible(
              child: Text(
                unit,
                style: theme.bodyMedium?.copyWith(color: palette.mutedStrong),
              ),
            ),
            step(1),
          ],
        );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: QhSpacing.xxs),
          child: wide
              ? Row(
                  children: [
                    Text(title),
                    Expanded(child: content),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text(title), content],
                ),
        );
      },
    );
  }
}

// Separate a cancelled picker from an explicit request to remove an end date.
// Days are local calendar values. Browsing never commits the source form.
// The same bounds apply to gestures, keyboard input and the home week strip.
part of 'habit_page.dart';

final _firstDay = DateTime(1900), _lastDay = DateTime(2200);
bool _within(DateTime d) => !d.isBefore(_firstDay) && !d.isAfter(_lastDay);
String _label(DateTime d, DateTime today) =>
    '${today.year == d.year ? '' : '${d.year}年'}${d.month}月${d.day}日 周${'一二三四五六日'[d.weekday - 1]}';

class _DateResult {
  const _DateResult(this.day);
  final DateTime? day;
}

// A modal dismissal cancels the whole picker. System back is handled
// separately by the picker so it can return from the year or input page.
class _PickerRoute extends ModalBottomSheetRoute<_DateResult> {
  _PickerRoute(BuildContext source, Widget child)
    : super(
        capturedThemes: InheritedTheme.capture(
          from: source,
          to: Navigator.of(source).context,
        ),
        isScrollControlled: true,
        useSafeArea: true,
        modalBarrierColor: Theme.of(source).bottomSheetTheme.modalBarrierColor,
        barrierLabel: MaterialLocalizations.of(source).scrimLabel,
        barrierOnTapHint: MaterialLocalizations.of(
          source,
        ).scrimOnTapHint(MaterialLocalizations.of(source).bottomSheetLabel),
        builder: (context) => CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                Navigator.pop(context),
          },
          child: Focus(autofocus: true, skipTraversal: true, child: child),
        ),
      );
  @override
  Widget buildModalBarrier() => AnimatedModalBarrier(
    color: animation!.drive(
      ColorTween(
        begin: barrierColor.withValues(alpha: 0),
        end: barrierColor,
      ).chain(CurveTween(curve: barrierCurve)),
    ),
    semanticsLabel: barrierLabel,
    semanticsOnTapHint: barrierOnTapHint,
    onDismiss: () {
      if (isCurrent) navigator?.pop();
    },
  );
}

typedef _LowerBound = DateTime Function(DateTime);
DateTime _minimum(_LowerBound? rule, DateTime today) {
  final value = rule?.call(today) ?? _firstDay;
  return value.isBefore(_firstDay) ? _firstDay : value;
}

Future<_DateResult?> _pick(
  BuildContext context,
  DateTime initial, {
  required String title,
  _LowerBound? minimum,
  bool clear = false,
}) {
  final today = dateOnly(
    ProviderScope.containerOf(
      context,
      listen: false,
    ).read(habitRepositoryProvider).clock(),
  );
  if (_minimum(minimum, today).isAfter(_lastDay)) {
    showQhMessage(ScaffoldMessenger.of(context), '没有可选日期，请先检查开始日期');
    return Future.value();
  }
  return Navigator.of(context).push(
    _PickerRoute(context, _HabitDateSheet(title, initial, minimum, clear)),
  );
}

enum _Layer { days, years, input }

class _HabitDateSheet extends ConsumerStatefulWidget {
  const _HabitDateSheet(this.title, this.initial, this.minimum, this.clear);
  final String title;
  final DateTime initial;
  final _LowerBound? minimum;
  final bool clear;
  @override
  ConsumerState<_HabitDateSheet> createState() => _HabitDateState();
}

class _HabitDateState extends ConsumerState<_HabitDateSheet> {
  DateTime get liveDay => dateOnly(ref.read(habitRepositoryProvider).clock());
  DateTime get low => _minimum(widget.minimum, liveDay);
  late DateTime selected = bounded(widget.initial);
  final input = TextEditingController();
  _Layer layer = _Layer.days;
  String? error;
  double drag = 0;
  DateTime bounded(DateTime d) => d.isBefore(low)
      ? low
      : d.isAfter(_lastDay)
      ? _lastDay
      : d;
  bool valid(DateTime d) => d == bounded(d);
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void show(_Layer next) => setState(() {
    if (next == _Layer.input) {
      input.value = TextEditingValue(
        text: isoDate(selected),
        selection: const TextSelection(baseOffset: 0, extentOffset: 10),
      );
    }
    layer = next;
    error = null;
  });
  void choose(DateTime d) => setState(() {
    error = null;
    selected = bounded(d);
    layer = _Layer.days;
  });
  void month(int y, int m) =>
      choose(DateTime(y, m, math.min(selected.day, DateTime(y, m + 1, 0).day)));
  void finish() {
    if (layer == _Layer.years) {
      show(_Layer.days);
      return;
    }
    if (layer == _Layer.input) {
      var s = input.text.trim();
      if (RegExp(r'^\d{8}$').hasMatch(s)) {
        s = '${s.substring(0, 4)}-${s.substring(4, 6)}-${s.substring(6)}';
      }
      final d = parseIsoDate(s);
      if (d == null || !valid(d)) {
        setState(
          () => error = '请输入有效日期，范围为 ${isoDate(low)} 至 ${isoDate(_lastDay)}',
        );
        return;
      }
      selected = d;
    }
    // Keep the chosen business day; a new lower bound must not silently
    // replace an expired candidate with a different date.
    if (!valid(selected)) {
      setState(() => error = '日期已变化，请重新选择 ${isoDate(low)} 或之后的日期');
      return;
    }
    Navigator.pop(context, _DateResult(selected));
  }

  Widget grid(DateTime today) {
    final d = selected;
    final dates = monthGridDates(d);
    final p = QhPalette.of(context);
    return GestureDetector(
      onHorizontalDragStart: (_) => drag = 0,
      onHorizontalDragUpdate: (e) => drag += e.delta.dx,
      onHorizontalDragEnd: (_) {
        if (drag.abs() > QhControl.minTouch) {
          month(d.year, d.month + (drag > 0 ? -1 : 1));
        }
      },
      child: Table(
        children: [
          TableRow(
            children: [
              for (final w in '一二三四五六日'.split(''))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: QhSpacing.xs),
                  child: Center(
                    child: Text(
                      w,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: p.mutedStrong),
                    ),
                  ),
                ),
            ],
          ),
          for (int i = 0; i < dates.length; i += 7)
            TableRow(
              children: [
                for (final day in dates.skip(i).take(7))
                  _DayButton(
                    day: day,
                    selected: selected,
                    today: today,
                    onTap: valid(day) ? () => choose(day) : null,
                    key: ValueKey('pick-${isoDate(day)}'),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(habitRevisionProvider);
    final today = liveDay;
    final d = selected;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final years = layer == _Layer.years, typing = layer == _Layer.input;
    final prev = DateTime(d.year, d.month, 0),
        next = DateTime(d.year, d.month + 1);
    return PopScope<_DateResult>(
      canPop: layer == _Layer.days,
      onPopInvokedWithResult: (popped, result) {
        if (!popped) show(_Layer.days);
      },
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.md,
              QhSpacing.xs,
              QhSpacing.md,
              QhSpacing.sm,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.title != '选择日期')
                  Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                if (typing)
                  TextField(
                    key: const ValueKey('habit-date-input'),
                    controller: input,
                    autofocus: true,
                    keyboardType: TextInputType.datetime,
                    decoration: InputDecoration(
                      labelText: '年-月-日',
                      hintText: '2026-12-29',
                      errorText: error,
                      errorMaxLines: 4,
                    ),
                    onSubmitted: (_) => finish(),
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Tooltip(
                            message: years ? '返回月历' : '选择年份',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(QhRadii.md),
                              splashFactory: NoSplash.splashFactory,
                              highlightColor: QhPalette.of(context).primarySoft,
                              onTap: () =>
                                  show(years ? _Layer.days : _Layer.years),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: QhControl.minTouch,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        years
                                            ? '${d.year}年'
                                            : '${d.year}年${d.month}月',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                    ),
                                    Icon(
                                      years
                                          ? Icons.expand_less
                                          : Icons.expand_more,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (!years) ...[
                        IconButton(
                          tooltip: '上个月',
                          onPressed: prev.isBefore(low)
                              ? null
                              : () => month(d.year, d.month - 1),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        IconButton(
                          tooltip: '下个月',
                          onPressed: next.isAfter(_lastDay)
                              ? null
                              : () => month(d.year, d.month + 1),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ],
                  ),
                  if (low.isAfter(_lastDay))
                    const Text('当前范围没有可选日期')
                  else if (years)
                    SizedBox(
                      height: QhControl.minTouch * 6,
                      child: YearPicker(
                        firstDate: low,
                        lastDate: _lastDay,
                        selectedDate: bounded(d),
                        currentDate: today,
                        onChanged: (y) => month(y.year, d.month),
                      ),
                    )
                  else
                    grid(today),
                  if (error != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: QhSpacing.xs),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (typing)
                      TextButton(
                        onPressed: () => show(_Layer.days),
                        child: const Text('返回月历'),
                      )
                    else if (!years)
                      IconButton(
                        tooltip: '手动输入日期',
                        onPressed: () => show(_Layer.input),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    if (!typing && !years && widget.clear)
                      TextButton(
                        onPressed: () =>
                            Navigator.pop(context, const _DateResult(null)),
                        child: const Text('长期坚持'),
                      )
                    else if (!typing && !years && valid(today))
                      TextButton(
                        onPressed: () => choose(liveDay),
                        child: const Text('今天'),
                      ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(
                        '取消',
                        style: TextStyle(
                          color: QhPalette.of(context).mutedStrong,
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: finish,
                      child: Text(years ? '返回' : '完成'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateCurve extends Curve {
  const _DateCurve();
  @override
  double transformInternal(double t) {
    const peak =
        (QhControl.calendarDatePeak - 1) / (1 - QhControl.calendarDatePress);
    return t < .52
        ? (1 + peak) * Curves.easeOut.transform(t / .52)
        : 1 + peak * (1 - Curves.easeInOut.transform((t - .52) / .48));
  }
}

class _DayButton extends StatelessWidget {
  const _DayButton({
    super.key,
    required this.day,
    required this.selected,
    required this.today,
    required this.onTap,
    this.week = false,
  });
  final DateTime day, selected, today;
  final VoidCallback? onTap;
  final bool week;
  @override
  Widget build(BuildContext context) {
    final p = QhPalette.of(context);
    final enabled = onTap != null,
        picked = enabled && day == selected,
        now = day == today;
    final diameter = math.max(
      QhControl.calendarDateSurface,
      MediaQuery.textScalerOf(context).scale(15) * 1.45,
    );
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: picked,
      enabled: enabled,
      label:
          '${isoDate(day)} 周${'一二三四五六日'[day.weekday - 1]}${now ? '，今天' : ''}${enabled ? '' : '，不可选'}',
      onTap: onTap,
      child: ExcludeSemantics(
        child: QhLocalPress(
          onTap: onTap,
          radius: BorderRadius.circular(QhRadii.pill),
          highlightColor: Colors.transparent,
          releaseCurve: const _DateCurve(),
          releaseMs: QhMotionMs.settleMs,
          builder: (pressure) => ConstrainedBox(
            constraints: const BoxConstraints(minHeight: QhControl.minTouch),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (week) ...[
                  Text(
                    '一二三四五六日'[day.weekday - 1],
                    style: text.bodySmall?.copyWith(color: p.mutedStrong),
                  ),
                  const SizedBox(height: QhSpacing.xxs),
                ],
                AnimatedBuilder(
                  animation: pressure,
                  builder: (_, child) => Transform.scale(
                    scale:
                        1 - (1 - QhControl.calendarDatePress) * pressure.value,
                    transformHitTests: false,
                    child: child,
                  ),
                  child: AnimatedContainer(
                    duration: Duration(
                      milliseconds: MediaQuery.disableAnimationsOf(context)
                          ? 0
                          : QhMotionMs.quickMs,
                    ),
                    alignment: Alignment.center,
                    constraints: BoxConstraints(minHeight: diameter),
                    width: diameter,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: picked ? p.primary : Colors.transparent,
                      border: now && !picked
                          ? Border.all(color: p.primary)
                          : null,
                    ),
                    child: Text(
                      '${day.day}',
                      style: text.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: !enabled
                            ? p.muted
                            : picked
                            ? Theme.of(context).colorScheme.onPrimary
                            : now
                            ? p.primary
                            : !week && day.month != selected.month
                            ? p.mutedStrong
                            : p.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

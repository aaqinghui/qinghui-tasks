// The command owns all persisted values. Only a successful activation on
// this route requests a haptic and hands its exact ID to the undo action.
// Reloads and sync projections do not enter this path.
part of 'habit_page.dart';

String? _commitRecord(
  BuildContext c,
  WidgetRef ref,
  HabitProjector p,
  DateTime date, {
  int? amount,
  ValueChanged<String>? onAdded,
  ValueChanged<HabitFact>? onRemoved,
}) {
  final h = p.habit, d = p.day(date);
  final repo = ref.read(habitRepositoryProvider);
  final lease = repo.ledger.lease;
  final commands = ref.read(habitRevisionProvider.notifier);
  final messenger = ScaffoldMessenger.of(c);
  final binary = h.kind == HabitKind.check;
  final delta = amount ?? h.step;
  final String key;
  try {
    key = commands.run(
      (r) => r.record(h.id, d.day, amount: binary ? null : delta),
    );
  } on Exception catch (error) {
    return error is FormatException ? error.message : '保存失败，请重试';
  }
  final entry = binary ? null : repo.find('entry', key);
  onAdded?.call(key);
  if (!MediaQuery.disableAnimationsOf(c)) {
    unawaited(HapticFeedback.lightImpact());
  }
  // Rapid activations must leave the newest receipt, not a queue of earlier
  // amounts. The undo callback checks the original revision and dataset.
  messenger.removeCurrentSnackBar();
  showQhMessage(
    messenger,
    binary ? '已打卡「${h.name}」' : '${h.name} +$delta ${h.unit}',
    actionLabel: '撤销',
    onAction: () {
      try {
        if (lease != repo.ledger.lease) throw const FormatException('数据空间已变化');
        commands.run((r) {
          if (!identical(r, repo)) throw const FormatException('数据空间已变化');
          if (binary) {
            r.removeObserved(h.id, d.day, {key});
          } else if (entry != null) {
            r.changeEntry(entry, null);
          } else {
            throw const FormatException('记录已变化');
          }
        });
        if (entry != null) onRemoved?.call(entry);
        if (binary &&
            repo.one(h.id, date: date).day(date).done &&
            messenger.mounted) {
          showQhMessage(messenger, '另一台设备也已打卡');
        }
      } catch (_) {
        if (messenger.mounted) showQhMessage(messenger, '记录已变化，请在明细中核对');
      }
    },
  );
  return null;
}

/// A local insertion expands once, then the settled row shares the same
/// 150/450 ms highlight as a task. The parent keeps the identity stable.
class _HabitArrival extends StatefulWidget {
  const _HabitArrival({required this.id, required this.child});
  final String id;
  final Widget child;
  @override
  State<_HabitArrival> createState() => _HabitArrivalState();
}

class _HabitArrivalState extends State<_HabitArrival>
    with SingleTickerProviderStateMixin {
  static const hold = QhMotionMs.landingHoldMs, fade = QhMotionMs.landingFadeMs;
  late final AnimationController _clock = AnimationController(vsync: this);
  late Animation<double> _size, _glow;
  Timer? _clear;
  bool _started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (_started) {
      if (reduce && _clock.isAnimating) _clock.value = 1;
      return;
    }
    _started = true;
    if (reduce) {
      _size = const AlwaysStoppedAnimation(1);
      _glow = ReverseAnimation(_clock);
      _clear = Timer(
        const Duration(milliseconds: hold + fade),
        () => _clock.value = 1,
      );
      return;
    }
    const total = QhMotionMs.settleMs + hold + fade;
    _size = _clock.drive(
      CurveTween(
        curve: const Interval(
          0,
          QhMotionMs.settleMs / total,
          curve: Curves.easeOutCubic,
        ),
      ),
    );
    _glow = ReverseAnimation(
      _clock.drive(
        CurveTween(
          curve: const Interval(
            (QhMotionMs.settleMs + hold) / total,
            1,
            curve: Curves.easeInOut,
          ),
        ),
      ),
    );
    _clock.duration = const Duration(milliseconds: total);
    _clock.forward();
  }

  @override
  void dispose() {
    _clear?.cancel();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return SizeTransition(
      sizeFactor: _size,
      alignment: Alignment.topCenter,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: FadeTransition(
                key: ValueKey('habit-highlight-${widget.id}'),
                opacity: _glow,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.primarySoft,
                    borderRadius: BorderRadius.circular(QhRadii.row),
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FractionallySizedBox(
                      heightFactor: .45,
                      child: Container(
                        width: QhControl.toolMarker,
                        decoration: BoxDecoration(
                          color: palette.primary,
                          borderRadius: BorderRadius.circular(QhRadii.check),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          FadeTransition(opacity: _size, child: widget.child),
        ],
      ),
    );
  }
}

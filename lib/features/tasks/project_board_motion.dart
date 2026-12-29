// Transient board motion. Only committed moves and successful restores
// create a flight. Real cards remain in their list's authoritative order.
// Neither the overlay nor a late destination can issue a second command.
part of 'project_board.dart';

typedef _Place = (String, String);

Rect? _boardRect(RenderObject? object) {
  if (object is! RenderBox || !object.attached || !object.hasSize) return null;
  final point = object.localToGlobal(Offset.zero);
  return point.isFinite ? point & object.size : null;
}

class _BoardMove {
  _BoardMove(this.place, this.from, this.forward, TickerProvider vsync)
    : clock = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: QhMotionMs.emphasizedMs),
      ),
      flying = from != null;
  final _Place place;
  final arrival = QhArrivalSignal();
  final Rect? from;
  final bool forward;
  final AnimationController clock;
  bool flying, landed = false, projected = false;
  Rect? painted;
  RenderObject? target;
  Timer? expiry;
  void dispose() {
    expiry?.cancel();
    clock.dispose();
  }
}

mixin _BoardFeedback on ConsumerState<ProjectBoard>, TickerProvider {
  final _viewport = GlobalKey();
  final _slots = <_Place, GlobalKey>{};
  final _moves = <String, _BoardMove>{};
  List<String> _columns = const [];
  bool _scheduled = false;

  void _clearMoves() {
    final active = _moves.values.toList();
    _moves.clear();
    for (final move in active) {
      move.dispose();
    }
    _slots.clear();
  }

  void _placeCard(Task original, String source, String dest, {Offset? drop}) {
    if (!mounted || original.projectId != widget.projectId) return;
    final id = taskSelectionKey(original);
    final previous = _moves.remove(id);
    final spot = _slots[(id, source)]?.currentContext?.findRenderObject();
    final bounds = previous?.painted ?? _boardRect(spot);
    previous?.dispose();
    final reduced = MediaQuery.disableAnimationsOf(context);
    final origin = drop != null && bounds != null ? drop & bounds.size : bounds;
    final view = _boardRect(_viewport.currentContext?.findRenderObject());
    final from =
        reduced || origin == null || view == null || !view.overlaps(origin)
        ? null
        : origin;
    final move = _BoardMove(
      (id, dest),
      from,
      _columns.indexOf(dest) > _columns.indexOf(source),
      this,
    );
    // A lazily built column may be entirely off screen. Keep its arrival
    // pending during the existing undo window, without moving either list.
    _expireMove(move, QhInteractionRules.completionFeedbackMillis);
    setState(() => _moves[id] = move);
  }

  void _expireMove(_BoardMove move, int delay) {
    final id = move.place.$1;
    move.expiry?.cancel();
    move.expiry = Timer(Duration(milliseconds: delay), () {
      if (!mounted || _moves[id] != move) return;
      setState(() => _moves.remove(id));
      move.dispose();
    });
  }

  bool _visible(_BoardMove move) {
    final view = _boardRect(_viewport.currentContext?.findRenderObject());
    final target = _boardRect(move.target);
    if (view == null || target == null || !view.overlaps(target)) return false;
    final portion = target.intersect(view);
    return portion.width >= target.width * .4 &&
        portion.height >= QhControl.minTouch;
  }

  void _land(_BoardMove move) {
    if (!mounted || _moves[move.place.$1] != move) return;
    move.target = _slots[move.place]?.currentContext?.findRenderObject();
    setState(() {
      move.flying = false;
      move.painted = null;
      move.landed = _visible(move);
    });
    if (move.landed) {
      // A late arrival still gets its full highlight, independent of undo.
      _expireMove(move, QhMotionMs.landingHoldMs + QhMotionMs.landingFadeMs);
    }
  }

  void _checkDestinations() {
    if (_scheduled ||
        !_moves.values.any(
          (m) => m.projected && !m.landed && !m.clock.isAnimating,
        )) {
      return;
    }
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      for (final move in _moves.values) {
        if (!move.projected || move.landed || move.clock.isAnimating) continue;
        move.target = _slots[move.place]?.currentContext?.findRenderObject();
        if (move.flying) {
          if (MediaQuery.disableAnimationsOf(context)) {
            _land(move);
          } else {
            // Hand off on the painted endpoint. A simulation can report
            // completion one tick after its value has already reached one.
            void arrived() {
              if (move.clock.value < 1) return;
              move.clock.removeListener(arrived);
              _land(move);
            }

            move.clock.addListener(arrived);
            move.clock.forward();
          }
        } else if (_visible(move)) {
          _land(move);
        }
      }
    });
  }

  Widget _wrapCard(Task task, Widget card) {
    final id = taskSelectionKey(task), column = taskBoardColumnId(task);
    final place = (id, column);
    final move = _moves[id];
    final moving = move?.place == place && move!.flying;
    final arrived = move?.place == place && move!.landed;
    return KeyedSubtree(
      key: _slots.putIfAbsent(place, () => GlobalKey()),
      child: QhArrival(
        signal: arrived ? move.arrival : null,
        paintKey: ValueKey('board-arrival-$id'),
        color: task.completed
            ? QhPalette.of(context).green
            : QhPalette.of(context).primary,
        radius: QhRadii.lg,
        child: IgnorePointer(
          ignoring: moving,
          child: Opacity(opacity: moving ? 0 : 1, child: card),
        ),
      ),
    );
  }

  Widget _boardWithFeedback(
    Widget list,
    List<BoardGroup> groups,
    Map<String, String> tagNames,
    bool vertical,
  ) {
    _columns = [for (final g in groups) g.column.id];
    final shown = {
      for (final g in groups)
        for (final t in g.tasks) (taskSelectionKey(t), g.column.id): t,
    };
    _slots.removeWhere((place, _) => !shown.containsKey(place));
    if (_moves.isEmpty) return _boardStack(list, const []);
    final flights = <Widget>[];
    for (final move in _moves.values) {
      final task = shown[move.place];
      move.projected = task != null;
      if (task == null || !move.flying) continue;
      flights.add(
        Positioned.fill(
          key: ObjectKey(move),
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Flow(
                key: ValueKey('board-flight-${move.place.$1}'),
                delegate: _BoardFlightPainter(move, _viewport, vertical),
                children: [
                  Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(QhRadii.lg),
                    elevation: QhControl.boardDragElevation,
                    child: _BoardTaskCard(
                      task: task,
                      store: widget.store,
                      today: widget.today,
                      tagNames: tagNames,
                      palette: QhPalette.of(context),
                      busy: false,
                      onTap: () {},
                      onToggle: () {},
                      onChoose: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    _checkDestinations();
    return _boardStack(list, flights);
  }

  Widget _boardStack(Widget list, List<Widget> flights) =>
      NotificationListener<ScrollNotification>(
        onNotification: (_) {
          _checkDestinations();
          return false;
        },
        child: Stack(
          key: _viewport,
          fit: StackFit.passthrough,
          children: [list, ...flights],
        ),
      );
}

class _BoardFlightPainter extends FlowDelegate {
  _BoardFlightPainter(this.move, this.viewport, this.vertical)
    : super(repaint: move.clock);
  final _BoardMove move;
  final GlobalKey viewport;
  final bool vertical;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: move.from!.width);
  @override
  void paintChildren(FlowPaintingContext context) {
    final view = _boardRect(viewport.currentContext?.findRenderObject());
    final start = move.from!;
    if (view == null || !view.overlaps(start)) return;
    final end = _boardRect(move.target);
    final visible = end != null && end.overlaps(view);
    final edge = vertical
        ? Offset(
            start.left,
            move.forward ? view.bottom : view.top - start.height,
          )
        : Offset(
            move.forward ? view.right : view.left - start.width,
            start.top,
          );
    final t = Curves.easeInOut.transform(move.clock.value);
    final to = visible ? end.topLeft : edge;
    final offset = Offset.lerp(start.topLeft, to, t)!;
    move.painted = offset & context.getChildSize(0)!;
    final local = offset - view.topLeft;
    context.paintChild(
      0,
      transform: Matrix4.translationValues(local.dx, local.dy, 0),
      opacity: visible ? 1 : 1 - t,
    );
  }

  @override
  bool shouldRepaint(_BoardFlightPainter oldDelegate) =>
      oldDelegate.move != move || oldDelegate.vertical != vertical;
}

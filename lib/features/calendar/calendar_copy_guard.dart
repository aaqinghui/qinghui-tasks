// A read permission or a change of destination invalidates the whole flow,
// including an already-open draft and any sub-sheet over it. A committed
// task remains independent. Only its opaque local ID is remembered here.
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/calendar_gateway.dart';
import '../../application/s3_controller.dart';
import '../../application/task_controller.dart';
import '../../application/transfer_controller.dart';
import '../../data/database/sync_ledger.dart';
import '../../design/material.dart';
import '../../domain/models/external_event.dart';
import '../../domain/models/task.dart';
import '../../platform/device_calendar_gateway.dart';

class CalendarCopyGuard {
  CalendarCopyGuard(this.scope, this.event)
    : ticket = scope.read(taskRepositoryProvider).ledger.lease;
  final ProviderContainer scope;
  final ExternalEvent event;
  final SyncLease ticket;
  String get destination => scope.read(calendarDestinationProvider);
  String get _location => 'copy:${ticket.dataset}';
  String get _key => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            event.subscriptionId,
            event.calendarId,
            event.uid.isEmpty ? event.id : event.uid,
            event.recurrenceId,
          ]),
        ),
      )
      .toString();
  bool get device => event.subscriptionId.startsWith('device:');
  bool get file => event.subscriptionId.startsWith('file:');
  bool closed = false;

  bool current() {
    if (closed || scope.read(taskRepositoryProvider).ledger.lease != ticket) {
      return false;
    }
    if (device) {
      final choice = scope.read(
        deviceChoicesProvider,
      )[event.subscriptionId.substring(7)];
      return choice != null && choice.visibility != 'hidden';
    }
    if (file) {
      return scope
          .read(fileCalendarsProvider)
          .any(
            (f) =>
                'file:${f.id}' == event.subscriptionId &&
                f.visibility != 'hidden',
          );
    }
    return true;
  }

  Future<bool> verify() async {
    if (!current()) return false;
    if (!device) return true;
    try {
      if (!await DeviceCalendarGateway.allowed()) return false;
      final sources = await DeviceCalendarGateway.calendars();
      return current() &&
          sources.any((s) => 'device:${s.id}' == event.subscriptionId);
    } on Object {
      return false;
    }
  }

  Task? get saved {
    if (!current()) return null;
    final repo = scope.read(taskRepositoryProvider);
    final id = repo.ledger.get(_location, _key);
    return id == null ? null : repo.findById(id, includeDeleted: false);
  }

  void remember(Task task) {
    if (current()) {
      scope.read(taskRepositoryProvider).ledger.put(_location, _key, task.id);
    }
  }

  Widget protect(Widget child) => _Protected(guard: this, child: child);
}

class _Protected extends ConsumerStatefulWidget {
  const _Protected({required this.guard, required this.child});
  final CalendarCopyGuard guard;
  final Widget child;
  @override
  ConsumerState<_Protected> createState() => _ProtectedState();
}

class _ProtectedState extends ConsumerState<_Protected>
    with WidgetsBindingObserver {
  bool hidden = false;
  int epoch = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    final version = ++epoch;
    if (widget.guard.device) setState(() => hidden = true);
    widget.guard.verify().then((allowed) {
      if (!mounted || version != epoch) return;
      if (!allowed) {
        _close();
      } else if (hidden) {
        setState(() => hidden = false);
      }
    });
  }

  void _close() {
    if (!mounted || widget.guard.closed) return;
    widget.guard.closed = true;
    final route = ModalRoute.of(context), nav = Navigator.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || route == null || !route.isActive) return;
      nav.popUntil((r) => identical(r, route));
      if (route.isActive) nav.removeRoute(route);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(syncDestinationProvider);
    if (widget.guard.device) ref.watch(deviceChoicesProvider);
    if (widget.guard.file) ref.watch(fileCalendarsProvider);
    if (!widget.guard.current()) {
      _close();
      return const SizedBox.shrink();
    }
    return Offstage(offstage: hidden, child: widget.child);
  }
}

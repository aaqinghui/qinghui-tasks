// Bind the collection consent and the destination lease to the same operation.
// No requests are issued merely because the user has a stored S3/DAV profile.
// The normal foreground sync transports also call this after task sync.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/transfer/calendar_exchange.dart';
import '../data/transfer/calendar_ports.dart';
import 's3_controller.dart';
import 'sync_controller.dart';
import 'task_controller.dart';
import 'transfer_controller.dart';

final calendarGatewayProvider = Provider((ref) {
  ref.watch(qhDatabaseProvider);
  return CalendarGateway(ref);
});

/// Resolve a human-readable target without revealing passwords or tokens.
final calendarDestinationProvider = Provider<String>((ref) {
  final scope = ref.watch(syncDestinationProvider);
  if (scope.phase != 'active') {
    return scope.phase == 'new' ? '仅保存在本机' : '同步已暂停，待确认位置';
  }
  switch (scope.lease.channel) {
    case 'http':
      final session = ref.watch(syncControllerProvider);
      final host = Uri.tryParse(session.serverUrl)?.host ?? '';
      return session.authenticated ? '$host · ${session.email}' : '等待验证服务器账号';
    case 's3':
      final c = ref.watch(s3ControllerProvider).config;
      return c == null || c.source != scope.lease.source
          ? 'S3 位置待确认'
          : 'S3 · ${c.bucket}/${c.key}';
    case 'webdav':
      final c = ref.watch(webDavControllerProvider).config;
      return c == null || c.source != scope.lease.source
          ? 'WebDAV 位置待确认'
          : 'WebDAV · ${c.base.host}${c.directory}';
    default:
      return '仅保存在本机';
  }
});

/// The current grant must match at every network boundary, not just on entry.
class CalendarGateway {
  CalendarGateway(this.ref);
  final Ref ref;
  late final CalendarExchange data = CalendarExchange(
    ref.read(qhDatabaseProvider),
  );
  bool _busy = false;

  Future<T> _use<T>(Future<T> Function(CalendarPort port) action) async {
    if (_busy) throw const FormatException('日历正在同步，请稍后再试');
    _busy = true;
    try {
      final exchange = data;
      final lease = exchange.book.lease;
      final granted = exchange.grants;
      void guard(String? id) {
        if (!ref.mounted ||
            !exchange.book.active ||
            exchange.book.lease != lease ||
            (id != null &&
                (!granted.containsKey(id) ||
                    exchange.grants[id] != granted[id]))) {
          throw const FormatException('日历授权已变化');
        }
      }

      guard(null);
      Future<T> files(Object wire) => action(FileCalendarPort(wire, guard));
      switch (lease.channel) {
        case 'http':
          return await ref
              .read(syncControllerProvider.notifier)
              .withVerifiedHttpSession(
                lease,
                (sync) => action(
                  HttpCalendarPort(
                    ref.read(syncClientProvider),
                    sync.serverUrl,
                    sync.token!,
                    sync.deviceId,
                    guard,
                  ),
                ),
              );
        case 's3':
          return await ref.read(s3ServiceProvider).withCalendarWire(files);
        case 'webdav':
          return await ref.read(webDavServiceProvider).withCalendarWire(files);
        default:
          throw const FormatException('请先选择同步位置');
      }
    } finally {
      _busy = false;
    }
  }

  Future<List<String>> discover() => _use((port) => port.list());
  Future<int> sync({String? id, String? resolve}) async {
    final exchange = data;
    if (!exchange.book.active || exchange.grants.isEmpty) return 0;
    final count = await _use(
      (p) => exchange.sync(
        p,
        only: id,
        resolve: resolve,
        committed: () {
          if (ref.mounted) ref.invalidate(fileCalendarsProvider);
        },
      ),
    );
    return count;
  }

  Future<String> afterTasks() async {
    try {
      final count = await sync();
      return count == 0 ? '' : '，文件日历 $count 项';
    } on Exception {
      return '，文件日历有待处理的更新';
    }
  }
}

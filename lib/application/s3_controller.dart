// Foreground-only scheduling and state for file storage. Every trigger uses the same
// single-flight service and HTTP writer fence. Never store keys in view state
// or display a transport exception, which could include Authorization.
import 'dart:async';
import 'calendar_gateway.dart';
import '../app/app_preferences.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database/sync_ledger.dart';
import '../data/sync/file_store.dart';
import '../data/sync/webdav_config.dart';
import '../data/sync/webdav_service.dart';
import '../data/sync/webdav_wire.dart';
import '../data/sync/s3_wire.dart';
import '../data/sync/s3_service.dart';
import '../data/sync/s3_merge.dart';
import '../data/sync/s3_codec.dart';
import 'agent_controller.dart';
import 'organizer_controller.dart';
import 'sync_controller.dart';
import 'task_controller.dart';
import 'habit_controller.dart';

final s3ServiceProvider = Provider<S3Service>(
  (ref) => S3Service(
    ref.watch(taskRepositoryProvider),
    ref.watch(agentCredentialStoreProvider),
  ),
);
final s3ControllerProvider = NotifierProvider<S3Controller, S3View>(
  S3Controller.new,
);

final webDavServiceProvider = Provider<WebDavService>(
  (ref) => WebDavService(
    ref.watch(taskRepositoryProvider),
    ref.watch(agentCredentialStoreProvider),
  ),
);
final webDavControllerProvider =
    NotifierProvider<WebDavController, FileSyncView<WebDavConfig>>(
      WebDavController.new,
    );
typedef S3View = FileSyncView<S3Config>;

/// Re-read only after a committed authorization change. A stale timer must
/// still validate its own lease even when the UI has not rebuilt yet.
final syncDestinationProvider =
    NotifierProvider<SyncDestination, ({SyncLease lease, String phase})>(
      SyncDestination.new,
    );

class SyncDestination extends Notifier<({SyncLease lease, String phase})> {
  @override
  ({SyncLease lease, String phase}) build() {
    final book = ref.watch(taskRepositoryProvider).ledger;
    var changed = false;
    final changes = book.db.updatesSync.listen((event) {
      if (event.tableName == 'sync_authority') changed = true;
    });
    final commits = book.db.commits.listen((_) {
      if (!changed) return;
      changed = false;
      scheduleMicrotask(() {
        if (ref.mounted) refresh();
      });
    });
    ref.onDispose(() {
      changes.cancel();
      commits.cancel();
    });
    return (lease: book.lease, phase: book.phase);
  }

  void refresh() {
    final book = ref.read(taskRepositoryProvider).ledger;
    final now = (lease: book.lease, phase: book.phase);
    if (state != now) state = now;
  }
}

class S3Controller extends FileSyncController<S3Config> {
  @override
  FileSyncService<S3Config> createService() => ref.watch(s3ServiceProvider);
}

class WebDavController extends FileSyncController<WebDavConfig> {
  Future<void> createDirectory(
    WebDavConfig c,
    String secret,
    int first, {
    required bool reuseSaved,
    required bool Function() current,
  }) => _run(
    '正在创建目录…',
    () async {
      final made = await ref
          .read(webDavServiceProvider)
          .createDirectory(
            c,
            secret,
            first,
            reuseSaved: reuseSaved,
            current: current,
          );
      return made ? '目录已创建，连接成功' : '目录已存在，连接成功';
    },
    writer: true,
    switching: true,
  );
  @override
  FileSyncService<WebDavConfig> createService() =>
      ref.watch(webDavServiceProvider);
}

/// A view snapshot deliberately excludes all credential material.
class FileSyncView<C extends FileLocation> {
  const FileSyncView({
    this.config,
    this.message = '',
    this.busy = false,
    this.automatic = false,
    this.transferring = false,
    this.transferError = false,
    this.transferMessage = '',
    this.last,
    this.conflicts = const [],
    this.devices = const [],
    this.error = false,
  });
  final C? config;
  final String message, transferMessage;
  final bool busy, automatic, error, transferring, transferError;
  final int? last;
  final List<S3Conflict> conflicts;
  final List<DeviceSlot> devices;
  String get status => busy || message.isNotEmpty
      ? message
      : config == null
      ? '未配置'
      : automatic
      ? '已开启自动同步'
      : '已配置';
}

/// Debounces committed edits, including changes made while a PUT is pending.
/// A pause cancels only the timer. Resuming rechecks the minimum interval.
class S3Schedule {
  S3Schedule(this.trigger, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now;
  final Future<void> Function() trigger;
  final DateTime Function() _now;
  Timer? _timer;
  DateTime? last;
  void pause() {
    _timer?.cancel();
    _timer = null;
  }

  bool immediate = false;
  void request({bool edit = false, Duration? retry}) {
    pause();
    if (immediate) {
      _timer = Timer(retry ?? Duration.zero, () {
        _timer = null;
        unawaited(trigger());
      });
      return;
    }
    final remaining =
        last?.add(const Duration(minutes: 1)).difference(_now()) ??
        Duration.zero;
    final delay = edit ? const Duration(seconds: 5) : Duration.zero;
    _timer = Timer(remaining > delay ? remaining : delay, () {
      _timer = null;
      unawaited(trigger());
    });
  }
}

abstract class FileSyncController<C extends FileLocation>
    extends Notifier<FileSyncView<C>> {
  late FileSyncService<C> _service;
  FileSyncService<C> createService();
  Completer<void>? _flight;
  bool get requiresReview => _service.requiresReview;
  bool get active => _service.enabled;
  Future<String?> refreshTarget(SyncLease requested) async {
    await ready;
    final current = _flight;
    if (current != null) await current.future;
    if (!ref.mounted ||
        _service.ledger.lease != requested ||
        !_service.enabled) {
      return '同步目标已变化，请重新确认';
    }
    await sync();
    if (!ref.mounted || _service.ledger.lease != requested) {
      return '同步目标已变化，请重新确认';
    }
    if (state.error || state.conflicts.isNotEmpty) return state.message;
    return null;
  }

  void pause() {
    if (_running || !active) return;
    if (_service.incremental && _service.pending) {
      _show('请先核对未确认的上传，再暂停同步', error: true);
      return;
    }
    _schedule.pause();
    _service.ledger.pause();
    _show('已暂停');
    ref.read(syncDestinationProvider.notifier).refresh();
  }

  late S3Schedule _schedule;
  late Future<void> ready;
  bool _foreground = true;
  bool _running = false;
  bool _again = false;
  int _backoff = 2;
  bool _otherGroups = true;
  List<DeviceSlot> _devices = [];
  List<S3Conflict> _conflicts = [];
  @override
  FileSyncView<C> build() {
    _service = createService();
    _schedule = S3Schedule(_auto);
    final db = ref.watch(qhDatabaseProvider).raw;
    // File-backed S3 applies use a separate connection and cannot recursively
    // trigger this listener. Ignore local preferences and calendar cache writes.
    var changed = false;
    var profileChange = false;
    String? previousPending;
    if (ref.read(navigationRepositoryProvider) != null) {
      ref.listen(appPreferencesProvider, (previous, next) {
        if (_enabled &&
            (previous?.mainTabs != next.mainTabs ||
                previous?.bottomMode != next.bottomMode)) {
          final nav = ref.read(navigationRepositoryProvider);
          if (nav != null &&
              nav.authorized &&
              nav.book.get(nav.target, 'navigation:pending') != null) {
            _otherGroups = true;
            _schedule.request(edit: true);
          }
        }
      });
    }
    final updates = db.updatesSync.listen((event) {
      if (event.tableName == 'sync_local_state') profileChange = true;
      if (event.tableName == 'matrix_rule_sets' ||
          event.tableName == 'habit_operations' ||
          event.tableName == 'file_calendars') {
        _otherGroups = true;
      }
      if (const {
        'tasks',
        'projects',
        'project_folders',
        'categories',
        'saved_task_filters',
        'organizer_documents',
        'task_repeat_configs',
        'task_occurrence_completions',
        'task_history_redactions',
        'task_history_settings',
        'checklist_items',
        'task_tags',
        'reminders',
        'task_extras',
        'habit_operations',
        'matrix_rule_sets',
        'file_calendars',
      }.contains(event.tableName)) {
        changed = true;
      }
    });
    final commits = db.commits.listen((_) {
      if (profileChange && ref.mounted && _enabled) {
        final source = _service.ledger.lease.source;
        final pending = _service.ledger.get(source, 'nick.pending');
        if (pending != null &&
            previousPending != pending &&
            _service.ledger.get(source, 'nick.grant') != null) {
          changed = true;
          _otherGroups = true;
        }
        previousPending = pending;
      }
      profileChange = false;
      if (changed && ref.mounted) {
        if (_enabled) _schedule.request(edit: true);
        if (_service.incremental && !_running) {
          scheduleMicrotask(() {
            if (ref.mounted && !_running && _service.queued) _show('');
          });
        }
      }
      changed = false;
    });
    final rollbacks = db.rollbacks.listen((_) {
      changed = false;
    });
    ref.listen(syncDestinationProvider, (_, next) {
      if (!_service.enabled) _schedule.pause();
    });
    ref.onDispose(() {
      updates.cancel();
      commits.cancel();
      rollbacks.cancel();
      _schedule.pause();
    });
    ready = Future.microtask(_load);
    return FileSyncView<C>(busy: true, message: '正在读取配置…');
  }

  bool get _enabled =>
      _foreground &&
      _service.automatic &&
      _service.enabled &&
      !_service.requiresReview &&
      (!_service.pending || _service.incremental);
  Future<void> _load() async {
    try {
      await _service.load();
      _schedule.immediate = _service.incremental;
      if (!ref.mounted) return;
      _conflicts = _service.conflicts;
      final last = _service.last;
      if (last != null) {
        _schedule.last = DateTime.fromMillisecondsSinceEpoch(last);
      }
      _show('');
      if (_enabled) _schedule.request();
    } catch (_) {
      _show('安全存储不可用，请检查设备解锁状态或重新配置', error: true);
    }
  }

  void foreground(bool value) {
    _foreground = value;
    if (!value) {
      _schedule.pause();
    } else if (_enabled) {
      _otherGroups = true;
      _schedule.request();
    }
  }

  /// A committed background SQLite transaction bypasses main-connection
  /// hooks. Route it through the existing debounce and destination guard.
  void externalCommit(SyncLease ticket) {
    if (_enabled && _service.ledger.lease == ticket) {
      _otherGroups = true;
      _schedule.request(edit: true);
    }
  }

  Future<void> _auto() async {
    if (!ref.mounted || !_enabled) return;
    if (_running) {
      _again = true;
      return;
    }
    final retry = _service.retryAfter;
    if (retry != null && retry.isAfter(DateTime.now())) {
      _schedule.request(retry: retry.difference(DateTime.now()));
      return;
    }
    final tasksOnly = _service.incremental && !_otherGroups;
    _otherGroups = false;
    await _run(
      '正在同步…',
      () => _transfer(tasksOnly: tasksOnly),
      writer: true,
      transfer: true,
    );
  }

  bool _transferring = false, _transferError = false;
  String _transferMessage = '';
  void _show(String message, {bool busy = false, bool error = false}) {
    if (!ref.mounted) return;
    state = FileSyncView<C>(
      config: _service.config,
      transferring: _transferring,
      transferError: _transferError,
      transferMessage: _transferMessage,
      message:
          !busy &&
              !error &&
              _service.incremental &&
              _service.enabled &&
              _conflicts.isEmpty &&
              (_service.queued || _service.pending)
          ? (_service.pending ? '正在核对上传结果' : '已存本机，待上传')
          : !busy && !error && _service.maintenanceLimited && _conflicts.isEmpty
          ? '${message.isEmpty ? '任务已同步' : message} · 存储不支持安全清理，旧历史分块仍保留'
          : message,
      busy: busy,
      automatic: _service.automatic,
      last: _service.last,
      conflicts: _conflicts,
      devices: _devices,
      error: error,
    );
  }

  Future<void> _run(
    String label,
    Future<String> Function() action, {
    bool writer = false,
    bool switching = false,
    bool transfer = false,
  }) async {
    if (_running) return;
    _running = true;
    final done = _flight = Completer<void>();
    await ready;
    if (!ref.mounted) {
      done.complete();
      return;
    }
    _transferring = transfer;
    _show(label, busy: true);
    String message = '';
    var failed = false;
    try {
      if (writer) {
        final ok = await ref
            .read(syncControllerProvider.notifier)
            .withFileWriter(
              () async {
                message = await action();
              },
              switching: switching,
              fileEnabled: _service.enabled,
            );
        if (!ok) throw const S3Error('当前同步已暂停或有其他操作正在进行');
      } else {
        message = await action();
      }
    } on S3HistoryWarning catch (warning) {
      failed = true;
      message = warning.message;
    } catch (e) {
      failed = true;
      if (writer &&
          _service.enabled &&
          e is DavError &&
          e.code == 401 &&
          !switching) {
        _service.ledger.pause();
      }
      message = e is S3Error
          ? e.message
          : e is SyncScopeException
          ? e.message
          : '操作失败，请检查安全存储、网络和本机数据后重试';
    } finally {
      if (_transferring) {
        _transferError = failed;
        _transferMessage = failed ? message : '';
      }
      _transferring = false;
      _running = false;
      _flight = null;
      done.complete();
      if (ref.mounted) {
        ref.read(syncDestinationProvider.notifier).refresh();
        if (writer) {
          ref.read(taskControllerProvider.notifier).refresh();
          ref.read(organizerControllerProvider.notifier).refresh();
          ref.read(habitRevisionProvider.notifier).refresh();
        }
        try {
          _conflicts = _service.conflicts;
        } catch (_) {
          failed = true;
          message = '本机同步状态异常，请检查配置';
        }
        _show(message, error: failed);
        _schedule.immediate = _service.incremental;
        if (failed &&
            writer &&
            !switching &&
            _enabled &&
            _service.incremental) {
          _otherGroups = true;
          _service.deferAutomatic(
            DateTime.now().add(Duration(seconds: _backoff)),
          );
          _schedule.request(retry: Duration(seconds: _backoff));
          _backoff = (_backoff * 2).clamp(2, 300);
        } else {
          if (!failed && writer) {
            _backoff = 2;
            _service.deferAutomatic(null);
          }
          if (_again && _enabled) {
            _schedule.request(edit: true);
          } else if (_enabled &&
              _service.incremental &&
              _service.queued &&
              _conflicts.isEmpty) {
            final wait = _service.ledger.undoWait;
            _schedule.request(
              retry: Duration(milliseconds: wait > 0 ? wait + 20 : 0),
            );
          }
        }
        _again = false;
      }
    }
  }

  Future<int?> test(C c, String a, String s, {bool reuseSaved = true}) async {
    int? gap;
    await _run('正在测试连接…', () async {
      gap = await _service.test(c, a, s, reuseSaved: reuseSaved);
      return gap == null ? '连接成功' : '未找到同步目录';
    });
    return gap;
  }

  void _afterMerge() {
    if (!ref.mounted) return;
    ref.read(taskControllerProvider.notifier).refresh();
    ref.read(organizerControllerProvider.notifier).refresh();
  }

  Future<C?> save(
    C c,
    String a,
    String s, {
    required ConfirmS3Target confirm,
    bool reuseSaved = true,
    bool reviewPrior = false,
    bool Function()? current,
    void Function()? installed,
    bool incremental = false,
  }) async {
    C? saved;
    await _run(
      '正在核对同步位置…',
      () async {
        final result = await _service.saveAndSync(
          c,
          a,
          s,
          confirm: confirm,
          incremental: incremental,
          reuseSaved: reuseSaved,
          reviewPrior: reviewPrior,
          current: current,
          installed: () {
            _transferError = false;
            _transferring = true;
            installed?.call();
          },
          onCommitted: _afterMerge,
          progress: (s) => _show(s, busy: true),
        );
        if (result == null) return '已取消，原配置未变';
        saved = _service.config;
        _schedule.immediate = _service.incremental;
        _schedule.pause();
        _schedule.last = DateTime.now();
        return _summary(result);
      },
      writer: true,
      switching: true,
    );
    return saved;
  }

  Future<void> syncNickname(SyncLease ticket) async {
    if (_running) throw const S3Error('请等待本次同步完成');
    await _run('正在核对昵称…', () async {
      await _service.syncNickname(ticket);
      return '';
    }, writer: true);
    if (ref.mounted && state.error) throw S3Error(state.message);
  }

  Future<void> sync() => _run('正在同步…', _transfer, writer: true, transfer: true);
  Future<String> _transfer({bool tasksOnly = false}) async {
    _schedule.pause();
    _schedule.last = DateTime.now();
    final result = await _service.sync(
      tasksOnly: tasksOnly,
      onCommitted: _afterMerge,
      progress: (s) => _show(s, busy: true),
    );
    if (!ref.mounted || tasksOnly) return _summary(result);
    final calendars = await ref.read(calendarGatewayProvider).afterTasks();
    final matrixError = _service.ledger.get(
      _service.ledger.lease.source,
      'matrix:error',
    );
    return '${_summary(result)}$calendars${matrixError == null ? '' : '。$matrixError'}';
  }

  String _summary(S3Result result) {
    _devices = [];
    if (result.pulled == 0 && result.pushed == 0 && result.conflicts == 0) {
      return '已是最新';
    }
    return '拉取 ${result.pulled} 项，上传 ${result.pushed} 项，冲突 ${result.conflicts} 项';
  }

  Future<void> clear() => _run('正在清除…', () async {
    _schedule.pause();
    await _service.clear();
    _devices = [];
    return '已清除本机配置';
  });
  Future<void> automatic(bool enabled) => _run('正在保存…', () async {
    await _service.setAutomatic(enabled);
    if (!enabled) _schedule.pause();
    if (enabled && _enabled && _service.incremental) _schedule.request();
    return enabled ? '已开启前台自动同步' : '已关闭自动同步';
  });
  Future<void> resolve(S3Conflict c, S3Entity? choice) =>
      _run('正在处理冲突…', () async {
        await _service.resolve(c, choice);
        if (_enabled) _schedule.request(edit: true);
        return '冲突已处理，下次同步时上传';
      }, writer: true);
  Future<void> saveAsCopy(S3Conflict conflict, S3Entity candidate) =>
      _run('正在另存…', () async {
        await _service.saveAsCopy(conflict, candidate);
        if (_enabled) _schedule.request(edit: true);
        return '已另存为新任务，原任务保持删除';
      }, writer: true);
  Future<void> recover(ConfirmS3Target confirm) => _run(
    '正在只读核对设备快照…',
    () async {
      final done = await _service.recoverReadOnly(confirm);
      return done ? '已恢复到本机并暂停同步，请选择新目录' : '已取消，未修改数据';
    },
    writer: true,
    switching: true,
  );
  Future<void> listDevices() => _run('正在读取设备…', () async {
    _devices = await _service.devices();
    return _devices.isEmpty ? '还没有设备快照' : '已刷新设备列表';
  });
  Future<void> remove(DeviceSlot device) => _run('正在移除…', () async {
    await _service.remove(device);
    _devices = _devices.where((d) => d != device).toList();
    return '已移除设备快照';
  }, writer: true);
}

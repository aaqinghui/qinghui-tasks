// Foreground-only scheduling and state for S3. Every trigger uses the same
// single-flight service and HTTP writer fence. Never store keys in view state
// or display a transport exception, which could include Authorization.
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/sync/s3_wire.dart';
import '../data/sync/s3_service.dart';
import '../data/sync/s3_merge.dart';
import '../data/sync/s3_codec.dart';
import 'agent_controller.dart';
import 'organizer_controller.dart';
import 'sync_controller.dart';
import 'task_controller.dart';

final s3ServiceProvider = Provider<S3Service>(
  (ref) => S3Service(
    ref.watch(taskRepositoryProvider),
    ref.watch(agentCredentialStoreProvider),
  ),
);
final s3ControllerProvider = NotifierProvider<S3Controller, S3View>(
  S3Controller.new,
);

/// A view snapshot deliberately excludes all credential material.
class S3View {
  const S3View({
    this.config,
    this.message = '',
    this.busy = false,
    this.automatic = false,
    this.last,
    this.conflicts = const [],
    this.devices = const [],
    this.error = false,
  });
  final S3Config? config;
  final String message;
  final bool busy, automatic, error;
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

  void request({bool edit = false}) {
    pause();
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

class S3Controller extends Notifier<S3View> {
  late S3Service _service;
  late S3Schedule _schedule;
  late Future<void> ready;
  bool _foreground = true;
  bool _running = false;
  bool _again = false;
  List<DeviceSlot> _devices = [];
  List<S3Conflict> _conflicts = [];
  @override
  S3View build() {
    _service = ref.watch(s3ServiceProvider);
    _schedule = S3Schedule(_auto);
    final db = ref.watch(qhDatabaseProvider).raw;
    // File-backed S3 applies use a separate connection and cannot recursively
    // trigger this listener. Ignore local preferences and calendar cache writes.
    var changed = false;
    final updates = db.updatesSync.listen((event) {
      if (const {
        'tasks',
        'projects',
        'project_folders',
        'categories',
        'saved_task_filters',
        'organizer_documents',
        'task_repeat_configs',
        'task_occurrence_completions',
        'checklist_items',
        'task_tags',
        'reminders',
        'task_extras',
      }.contains(event.tableName)) {
        changed = true;
      }
    });
    final commits = db.commits.listen((_) {
      if (changed && ref.mounted && _enabled) _schedule.request(edit: true);
      changed = false;
    });
    final rollbacks = db.rollbacks.listen((_) {
      changed = false;
    });
    ref.listen(syncControllerProvider.select((v) => v.authenticated), (
      _,
      active,
    ) {
      if (active) _schedule.pause();
    });
    ref.onDispose(() {
      updates.cancel();
      commits.cancel();
      rollbacks.cancel();
      _schedule.pause();
    });
    ready = Future.microtask(_load);
    return const S3View(busy: true, message: '正在读取配置…');
  }

  bool get _enabled =>
      _foreground &&
      _service.automatic &&
      !ref.read(syncControllerProvider).authenticated;
  Future<void> _load() async {
    try {
      await _service.load();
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
      _schedule.request();
    }
  }

  Future<void> _auto() async {
    if (!ref.mounted || !_enabled) return;
    if (_running) {
      _again = true;
      return;
    }
    await sync();
  }

  void _show(String message, {bool busy = false, bool error = false}) {
    if (!ref.mounted) return;
    state = S3View(
      config: _service.config,
      message: message,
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
  }) async {
    if (_running) return;
    _running = true;
    await ready;
    if (!ref.mounted) return;
    _show(label, busy: true);
    String message = '';
    var failed = false;
    try {
      if (writer) {
        final ok = await ref.read(syncControllerProvider.notifier).withS3Writer(
          () async {
            message = await action();
          },
        );
        if (!ok) throw const S3Error('服务器账号已登录或正在同步，S3 同步已暂停');
      } else {
        message = await action();
      }
    } catch (e) {
      failed = true;
      message = e is S3Error ? e.message : '操作失败，请检查安全存储、网络和本机数据后重试';
    } finally {
      _running = false;
      if (ref.mounted) {
        if (writer) {
          ref.read(taskControllerProvider.notifier).refresh();
          ref.read(organizerControllerProvider.notifier).refresh();
        }
        try {
          _conflicts = _service.conflicts;
        } catch (_) {
          failed = true;
          message = '本机同步状态异常，请检查配置';
        }
        _show(message, error: failed);
        if (_again && _enabled) _schedule.request(edit: true);
        _again = false;
      }
    }
  }

  Future<void> test(S3Config c, String a, String s) =>
      _run('正在测试连接…', () async {
        await _service.test(c, a, s);
        return '只读连接成功，可列举设备快照，尚未验证读写';
      });
  void _afterMerge() {
    if (!ref.mounted) return;
    ref.read(taskControllerProvider.notifier).refresh();
    ref.read(organizerControllerProvider.notifier).refresh();
  }

  Future<void> save(
    S3Config c,
    String a,
    String s, {
    required ConfirmS3Target confirm,
  }) => _run('正在核对同步位置…', () async {
    final result = await _service.saveAndSync(
      c,
      a,
      s,
      confirm: confirm,
      onCommitted: _afterMerge,
      progress: (s) => _show(s, busy: true),
    );
    if (result == null) return '已取消，原配置未变';
    _schedule.pause();
    _schedule.last = DateTime.now();
    return _summary(result);
  }, writer: true);
  Future<void> sync() => _run('正在同步…', _transfer, writer: true);
  Future<String> _transfer() async {
    _schedule.pause();
    _schedule.last = DateTime.now();
    final result = await _service.sync(
      onCommitted: _afterMerge,
      progress: (s) => _show(s, busy: true),
    );
    return _summary(result);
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
    return enabled ? '已开启前台自动同步' : '已关闭自动同步';
  });
  Future<void> resolve(S3Conflict c, S3Entity? choice) =>
      _run('正在处理冲突…', () async {
        await _service.resolve(c, choice);
        if (_enabled) _schedule.request(edit: true);
        return '冲突已处理，下次同步时上传';
      }, writer: true);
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

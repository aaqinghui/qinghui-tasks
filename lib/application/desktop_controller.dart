// Owns add/edit/claim and publishes per-placement windows to Android and Form Kit.
// Operations share a serialized writer. Native guards are committed first so an
// interrupted privacy change never causes the old configuration to be re-sent.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../app/app_preferences.dart';
import '../data/desktop_store.dart';
import '../data/repositories/task_repository.dart';
import '../domain/services/reminder_planner.dart';
import '../domain/services/habit_reminders.dart';
import '../domain/services/local_date.dart';
import 'habit_controller.dart';
import '../design/qh_theme.dart';
import '../domain/models/desktop_widget.dart';
import '../domain/models/task.dart';
import '../domain/services/desktop_projection.dart';
import '../domain/services/task_definition.dart';
import '../platform/native_identity.dart';
import 'organizer_controller.dart';
import 'task_controller.dart';

final desktopIsBackground = Provider<bool>((ref) => false);
final desktopControllerProvider =
    NotifierProvider<DesktopController, DeskState>(DesktopController.new);
final desktopProjectionProvider = Provider<DesktopProjection>((ref) {
  final data = ref.watch(taskControllerProvider);
  final org = ref.watch(organizerControllerProvider);
  return DesktopProjection(
    tasks: data.tasks,
    projects: {for (final p in data.projects) p.id: p.name},
    categories: data.categories.map((e) => e.id).toSet(),
    plans: org.dayPlanFor,
    tags: org.tags,
    filters: org.filters,
    sort:
        ref.read(sharedPreferencesProvider).getString('tasks.sort_mode') ??
        'date',
  );
});

/// The platform inventory can be incomplete. Only a complete read implies removal.
class DeskState {
  const DeskState({
    this.cards = const [],
    this.candidates = const [],
    this.draft,
    this.harmony = false,
    this.pin = false,
    this.error = '',
    this.message = '',
    this.loaded = false,
    this.scope = '',
    this.identifying,
    this.identifyId,
  });
  final List<DeskCard> cards;
  final List<DeskHost> candidates;
  final DesktopConfig? draft;
  final bool harmony, pin, loaded;
  final String error, message, scope;
  final String? identifying, identifyId;
  DeskCard? find(String key) => cards.where((e) => e.id == key).firstOrNull;
}

/// A failed host call must not be confused with an empty desktop.
Future<Map<String, dynamic>> desktopCall(
  String op, [
  Map<String, dynamic> args = const {},
]) async {
  final raw = await const MethodChannel('qinghui/native_surfaces')
      .invokeMethod<String>('desktopWidgets', {
        'payload': jsonEncode({'op': op, ...args}),
      })
      .timeout(const Duration(seconds: 10));
  if (raw == null) throw MissingPluginException();
  return jsonDecode(raw) as Map<String, dynamic>;
}

class DesktopController extends Notifier<DeskState> {
  DesktopStore? _db;
  List<DeskHost> _hosts = [];
  bool _pin = false, _harmony = false, _complete = false;
  String _message = '';
  Future<void> _tail = Future.value();
  Timer? _timer;
  Timer? _retry;
  Timer? _expiry;
  String? _identifying, _identifyId;
  int _failures = 0;
  bool get needsBackgroundRetry =>
      _jobsPending || (_db?.needsReminders ?? false);
  int _generation = 0;
  bool _jobsPending = false;
  bool _masked = false;
  bool get requiresBarrier =>
      Platform.isAndroid || Platform.operatingSystem == 'ohos' || _db != null;
  Future<void> _locate() async {
    if (_db != null) return;
    final result = await desktopCall('location');
    if (ref.mounted && result['root'] is String) {
      _db = DesktopStore(result['root']);
    }
  }

  void _blocked(String message) {
    _complete = false;
    _clearIdentification();
    _hosts = [];
    _last.clear();
    if (ref.mounted) {
      state = DeskState(loaded: true, harmony: _harmony, error: message);
    }
  }

  final _last = <String, String>{};

  static const _scopeKey = 'desktop.scopeEpoch';

  @override
  DeskState build() {
    ref.onDispose(() {
      _timer?.cancel();
      _retry?.cancel();
      _expiry?.cancel();
      _db?.close();
      _db = null;
    });
    return const DeskState();
  }

  String get scope {
    final id = ref.read(nativeIdentityProvider);
    final token =
        ref.read(sharedPreferencesProvider).getString(_scopeKey) ?? '';
    return '${id.dataSpaceId}:${id.writerGeneration}:$token';
  }

  Future<T> _enqueue<T>(Future<T> Function() op) {
    final next = _tail.then((_) => op());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  void _emit([String error = '']) {
    if (!ref.mounted) return;
    if (_masked || _db?.owns == false) {
      _blocked('正在保护桌面内容，请刷新后重试');
      return;
    }
    state = DeskState(
      cards: _db?.cards ?? state.cards,
      candidates: _db?.candidates(_hosts) ?? const [],
      draft: _db?.draft,
      harmony: _harmony,
      pin: _pin,
      loaded: true,
      scope: scope,
      error: error,
      message: _message,
      identifying: _identifying,
      identifyId: _identifyId,
    );
  }

  void schedule() {
    if (!Platform.isAndroid && Platform.operatingSystem != 'ohos') return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 90), () {
      if (ref.mounted) unawaited(refresh(force: false));
    });
  }

  Future<void> refresh({bool force = true}) => _enqueue(() async {
    if (!ref.mounted || Platform.isIOS) return;
    final generation = _generation;
    try {
      await _locate();
      if (!ref.mounted || generation != _generation) return;
      _db?.acquire();
      final inv = await desktopCall('inspect');
      if (!ref.mounted || generation != _generation || _db?.owns == false) {
        return;
      }
      final frozen = inv['frozen'] as String? ?? '';
      if (frozen.isNotEmpty || _masked) {
        _blocked('桌面保护未完成，请重试');
        if (force && !ref.read(desktopIsBackground)) {
          await _finishRevocation(frozen.isEmpty ? null : frozen);
          _masked = false;
          schedule();
        }
        return;
      }
      _harmony = inv['os'] == 'ohos';
      _complete = inv['complete'] == true;
      _pin = inv['pin'] == true;
      final root = inv['root'] as String;
      if (root.isEmpty) throw const FormatException();
      final db = _db ??= DesktopStore(root);
      final hosts = (inv['hosts'] as List)
          .map((m) => DeskHost.fromJson(m))
          .toList();
      _hosts = hosts;
      final inventory = (inv['hosts'] as List).cast<Map<String, dynamic>>();
      final visible = inventory
          .where(
            (h) =>
                h['identifyId'] is String &&
                h['identifyUntil'] is int &&
                h['identifyUntil'] > DateTime.now().millisecondsSinceEpoch,
          )
          .firstOrNull;
      if (visible != null) {
        _rememberIdentity(
          visible['key'],
          visible['identifyId'],
          visible['identifyUntil'],
        );
      } else if (_identifying != null && _complete) {
        _clearIdentification();
      }
      if (_complete) {
        _last.removeWhere((key, _) => !hosts.any((h) => h.key == key));
      }
      final upgrade = db.mayMigrate;
      db.reconcile(hosts, scope, complete: _complete);
      if (_complete) db.finishMigration();
      for (final h in hosts) {
        if (!ref.mounted || generation != _generation) return;
        final card = db.get(h.key)!;
        if (card.config != null) {
          if (ref
              .read(desktopProjectionProvider)
              .view(card.config!, DateTime.now())
              .invalid) {
            await _retire(card);
          }
          continue;
        }
        final request = db.requestId;
        if (request != null &&
            h.request == request &&
            db.candidates(hosts).any((e) => e.key == h.key)) {
          await _bind(card, db.draft!, request);
        } else if (upgrade &&
            h.legacy &&
            !db.candidates(hosts).any((candidate) => candidate.key == h.key) &&
            card.revision == 0 &&
            h.guard.isEmpty &&
            h.kind != DeskKind.list) {
          await _bind(
            card,
            DesktopConfig(h.kind, {'future': true, 'legacy': true}),
            null,
          );
        }
      }
      if (!ref.mounted || generation != _generation) return;
      _jobsPending = false;
      if (inv['queued'] == true) await _consume(generation);
      if (ref.mounted &&
          db.owns &&
          generation == _generation &&
          db.needsReminders) {
        await _refreshReminders(db);
      }
      if (!ref.mounted || generation != _generation) return;
      _emit();
      for (final h in hosts) {
        if (!ref.mounted || generation != _generation) return;
        await _publish(db.get(h.key)!, force: force || inv['queued'] == true);
      }
      if (!ref.mounted || generation != _generation) return;
      if (_message.startsWith('设置已保存，桌面待更新') &&
          !db.cards.any((card) => card.pending)) {
        _message = '桌面已更新';
      }
      _emit(_complete ? '' : '桌面信息不完整，请重试');
      if (state.cards.any((c) => c.pending) ||
          !_complete ||
          db.needsReminders ||
          _jobsPending) {
        _tryLater();
      } else {
        _failures = 0;
        _retry?.cancel();
      }
    } on DesktopWriterChanged {
      // The new owner will reconcile its own inventory.
      return;
    } on MissingPluginException {
      _complete = false;
      if (ref.mounted) state = const DeskState(loaded: true);
    } catch (_) {
      _complete = false;
      if (ref.mounted) {
        _blocked('暂时无法读取桌面，请重试');
        // A host that hasn't supplied an inventory has no safe target for
        // a background retry. Let the user retry or wait for the next resume.
        if (_db != null && _hosts.isNotEmpty) _tryLater();
      }
    }
  });
  Future<void> _retire(DeskCard card) async {
    final fresh = const Uuid().v4();
    final db = _db!;
    if (!db.owns) throw const DesktopWriterChanged();
    final result = await desktopCall('protect', {
      'key': card.id,
      'guard': card.host.guard,
      'next': fresh,
      'private': true,
    });
    if (result['ok'] != true) throw const FormatException('无法遮挡已失效的来源');
    db.retire(card, fresh);
    _hosts = [
      for (final h in _hosts) h.key == card.id ? h.withGuard(fresh) : h,
    ];
    _last.remove(card.id);
    _message = '来源已失效，请重新选择';
  }

  Future<void> _refreshReminders(DesktopStore db) async {
    try {
      final tasks = ref.read(taskControllerProvider).tasks;
      final now = DateTime.now();
      final identity = ref.read(nativeIdentityProvider);
      final plan = ReminderPlanner.upcoming(
        tasks,
        now: now,
        dataSpaceId: identity.dataSpaceId,
        writerGeneration: identity.writerGeneration,
      );
      // Native sync replaces the complete desired set. A cold desktop
      // completion must leave the foreground's habit alarms in that set.
      final habits = ref
          .read(habitRepositoryProvider)
          .load(from: now, to: addCalendarDays(now, 14));
      final habitPlan = HabitReminderPlanner.upcoming(
        habits,
        now: now,
        dataSpaceId: identity.dataSpaceId,
        writerGeneration: identity.writerGeneration,
      );
      final states = ReminderPlanner.taskStates(
        tasks,
        now: now,
        dataSpaceId: identity.dataSpaceId,
        writerGeneration: identity.writerGeneration,
      );
      final raw = await const MethodChannel('qinghui/native_surfaces')
          .invokeMethod<String>('syncReminders', {
            'plan': jsonEncode(
              [...plan, ...habitPlan].map((e) => e.toJson()).toList(),
            ),
            'taskStates': jsonEncode(states.map((e) => e.toJson()).toList()),
            'requestPermission': false,
          })
          .timeout(const Duration(seconds: 6));
      final status = jsonDecode(raw!) as Map;
      if (ref.mounted &&
          db.owns &&
          status['error'] == null &&
          status['superseded'] != true &&
          (status['cancelFailed'] ?? 0) == 0 &&
          (status['unknown'] ?? 0) == 0 &&
          (status['failed'] ?? 0) == 0) {
        db.authorized(() => db.markReminders(false));
      }
    } catch (_) {
      // Keep the durable marker even after the action itself was receipted.
      _message = '任务已更新，提醒待重试';
    }
  }

  Future<void> _consume(int generation) async {
    final queue = await desktopCall('queue');
    for (final action
        in (queue['actions'] as List).whereType<Map<String, dynamic>>()) {
      if (!ref.mounted || generation != _generation) return;
      final db = _db!;
      if (!db.owns) throw const DesktopWriterChanged();
      final id = action['launchId'];
      if (id is! String || id.isEmpty) continue;
      try {
        final card = db.get(action['key']);
        final c = card?.config;
        final now = DateTime.now();
        if (action['target'] == 'check' &&
            c != null &&
            c.kind.isList &&
            !c.private &&
            card!.host.guard == action['guard'] &&
            _hosts.any((h) => h.key == card.id) &&
            action['issuedAt'] is int &&
            action['until'] is int &&
            action['issuedAt'] >= 0 &&
            action['issuedAt'] <= 8640000000000000 &&
            action['version'] is int &&
            action['key'] is String &&
            action['issuedAt'] < action['until'] &&
            (action['offset'] == null ||
                action['offset'] == now.timeZoneOffset.inMinutes)) {
          final issued = DateTime.fromMillisecondsSinceEpoch(
            action['issuedAt'],
          );
          final task = ref
              .read(desktopProjectionProvider)
              .view(c, issued)
              .tasks
              .where(
                (t) =>
                    t.id == action['taskId'] &&
                    t.occurrenceDate == action['occurrenceDate'],
              )
              .firstOrNull;
          if (task != null &&
              !task.hasUnsupportedRule &&
              task.isOpen &&
              (!task.repeats || task.occurrenceDate != null) &&
              taskOccurrenceKey(task) == action['definitionKey'] &&
              (task.repeats || task.version == action['version'])) {
            db.authorized(() {
              if (db.get(card.id)?.host.guard != action['guard']) {
                throw const DesktopWriterChanged();
              }
              db.markReminders(true);
            });
            db.authorized(() {
              ref.read(taskRepositoryProvider).runInTransaction(() {
                if (db.get(card.id)?.host.guard != action['guard']) {
                  throw const DesktopWriterChanged();
                }
                ref
                    .read(taskControllerProvider.notifier)
                    .applyNativeCommand(
                      commandId: 'desk-$id',
                      type: 'complete',
                      taskId: task.id,
                      expectedVersion: action['version'],
                      issuedAt: action['issuedAt'],
                      occurrenceDate: task.occurrenceDate,
                      definitionKey: action['definitionKey'],
                    );
              });
            });
          }
        }
      } on DesktopWriterChanged {
        rethrow;
      } on TaskValidationException {
        _message = '小组件任务已变化，已跳过该次操作';
      } on NativeCommandConflictException {
        _message = '重复的小组件操作已隔离';
      } on FormatException {
        _message = '小组件操作已过期';
      } on TypeError {
        _message = '小组件命令格式无效';
      } on Exception {
        _jobsPending = true;
        continue;
      }
      // A stale or already completed item is terminal. On DB/transport failure
      // leave the immutable file to replay with its original id.
      try {
        final ack = await desktopCall('ack', {'token': id});
        if (ack['ok'] != true) _jobsPending = true;
      } on Exception {
        _jobsPending = true;
      }
    }
  }

  void _tryLater() {
    if (!ref.mounted || _retry?.isActive == true || _failures >= 3) return;
    _retry = Timer(Duration(seconds: [5, 30, 120][_failures++]), () {
      if (ref.mounted) unawaited(refresh());
    });
  }

  void clearMessage() {
    _message = '';
    _emit();
  }

  void _requireLive() {
    if (_db == null || !_complete || state.scope != scope) {
      throw StateError('请先刷新桌面信息');
    }
  }

  Future<bool> add(DesktopConfig c) => _enqueue(() async {
    _requireLive();
    final id = const Uuid().v4();
    _db!.request(c, scope, _hosts, id);
    _message = '';
    _emit();
    return _requestPin(c, id);
  });

  /// Recheck the launcher before retrying a cancelled or unconfirmed request.
  Future<bool> continueAdding() async {
    final pending = _db?.requestId;
    await refresh(force: false);
    return _enqueue(() async {
      final c = state.draft;
      if (c == null ||
          pending == null ||
          _db?.requestId != pending ||
          state.candidates.isNotEmpty ||
          !_complete ||
          state.error.isNotEmpty) {
        return false;
      }
      return _requestPin(c, pending);
    });
  }

  Future<bool> _requestPin(DesktopConfig c, String id) async {
    if (!_pin) return false;
    try {
      final result = await desktopCall('pin', {
        'kind': c.kind.name,
        'request': id,
        'size': c.suggestedSize,
      });
      return result['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> discard() => _enqueue(() async {
    _db?.discard();
    _message = '';
    _emit();
  });
  Future<void> save(
    DeskCard card,
    DesktopConfig config, {
    bool claim = false,
  }) => _enqueue(() async {
    _requireLive();
    final id = claim ? _db!.requestId : null;
    if (claim &&
        (id == null || !state.candidates.any((e) => e.key == card.id))) {
      throw StateError('请重新确认卡片');
    }
    final generation = _generation;
    _db!.acquire();
    final updated = await _bind(card, config, id);
    if (generation != _generation || !ref.mounted) return;
    final ok = await _publish(updated, force: true);
    if (!ok) _message = '设置已保存，桌面待更新，请重试或从桌面移除';
    _emit();
  });
  Future<DeskCard> _bind(
    DeskCard card,
    DesktopConfig c,
    String? request,
  ) async {
    final db = _db!;
    if (!db.owns) throw const DesktopWriterChanged();
    final current = db.get(card.id);
    final generation = _generation;
    if (current == null ||
        current.revision != card.revision ||
        current.host.guard != card.host.guard ||
        current.host.kind != c.kind) {
      throw StateError('小组件已变化，请重新打开');
    }
    final fresh = const Uuid().v4();
    final oldScope = scope;
    final result = await desktopCall('protect', {
      'key': card.id,
      'guard': card.host.guard,
      'next': fresh,
      'private': c.private,
    });
    if (result['ok'] != true ||
        !ref.mounted ||
        generation != _generation ||
        scope != oldScope) {
      throw StateError('无法确认桌面已隐藏，请重试或移除小组件');
    }
    db.bind(current, c, fresh, scope, requestId: request);
    _hosts = [
      for (final h in _hosts) h.key == card.id ? h.withGuard(fresh) : h,
    ];
    _message =
        c.suggestedSize.isNotEmpty &&
            current.host.size.isNotEmpty &&
            c.suggestedSize != current.host.size
        ? '桌面已按 ${current.host.size} 显示，可点开查看效果'
        : request != null
        ? '已添加到桌面'
        : '小组件已更新';
    return db.get(card.id)!;
  }

  void _clearIdentification() {
    _expiry?.cancel();
    _identifying = null;
    _identifyId = null;
    if (_message.startsWith('回桌面查找')) _message = '';
  }

  void _rememberIdentity(String key, String id, int expires) {
    _expiry?.cancel();
    _identifying = key;
    _identifyId = id;
    _expiry = Timer(
      Duration(milliseconds: expires - DateTime.now().millisecondsSinceEpoch),
      () {
        if (ref.mounted && _identifyId == id) {
          _clearIdentification();
          _emit();
        }
      },
    );
  }

  Future<void> identify(DeskCard card, {bool stop = false, String? expected}) =>
      _enqueue(() async {
        _requireLive();
        if (stop && (_identifying != card.id || expected != _identifyId)) {
          return;
        }
        final id = stop ? expected! : const Uuid().v4();
        final until = DateTime.now()
            .add(const Duration(seconds: 30))
            .millisecondsSinceEpoch;
        final result = await desktopCall('identify', {
          'key': card.id,
          'guard': card.host.guard,
          'number': card.label,
          'stop': stop,
          'identifyId': id,
          'identifyUntil': until,
        });
        if (result['ok'] != true) throw StateError('桌面暂未更新，请重试');
        if (!ref.mounted) return;
        if (stop) {
          _clearIdentification();
        } else {
          _rememberIdentity(card.id, id, until);
        }
        _message = stop ? '已结束辨认' : '回桌面查找 ${card.label}，约 30 秒后恢复';
        _emit();
      });

  /// Only invoked after an explicit in-app confirmation; no external payload
  /// can select a task that is no longer actionable on this placement.
  Future<bool> confirmCompletion(DeskCard card, Task expected) =>
      _enqueue(() async {
        final db = _db;
        if (db == null || _masked || !_complete || scope != state.scope) {
          return false;
        }
        db.acquire();
        final saved = db.get(card.id);
        final config = saved?.config;
        if (config == null ||
            !config.kind.isList ||
            config.private ||
            saved!.host.guard != card.host.guard) {
          return false;
        }
        final now = DateTime.now();
        final task = ref
            .read(desktopProjectionProvider)
            .view(config, now)
            .tasks
            .where((t) => desktopTaskKey(t) == desktopTaskKey(expected))
            .firstOrNull;
        if (task == null ||
            !task.isOpen ||
            task.hasUnsupportedRule ||
            task.repeats && task.occurrenceDate == null ||
            !task.repeats && task.version != expected.version ||
            taskOccurrenceKey(task) != taskOccurrenceKey(expected)) {
          return false;
        }
        final queue = await desktopCall('queue');
        if (!ref.mounted || _masked || !db.owns || scope != state.scope) {
          return false;
        }
        final original = (queue['actions'] as List)
            .whereType<Map>()
            .where(
              (a) =>
                  a['key'] == card.id &&
                  a['guard'] == card.host.guard &&
                  a['taskId'] == task.id &&
                  a['occurrenceDate'] == task.occurrenceDate &&
                  a['definitionKey'] == taskOccurrenceKey(task) &&
                  a['version'] == task.version,
            )
            .firstOrNull;
        final id = original?['launchId'] as String? ?? const Uuid().v4();
        db.authorized(() => db.markReminders(true));
        final valid = db.authorized(() {
          if (db.get(card.id)?.host.guard != card.host.guard) return false;
          return ref.read(taskRepositoryProvider).runInTransaction(() {
            final fresh = ref
                .read(desktopProjectionProvider)
                .view(config, DateTime.now())
                .tasks
                .where((t) => desktopTaskKey(t) == desktopTaskKey(task))
                .firstOrNull;
            if (fresh == null ||
                !fresh.isOpen ||
                taskOccurrenceKey(fresh) != taskOccurrenceKey(task)) {
              return false;
            }
            return ref
                    .read(taskControllerProvider.notifier)
                    .applyNativeCommand(
                      commandId: 'desk-$id',
                      type: 'complete',
                      taskId: task.id,
                      expectedVersion: task.version,
                      issuedAt:
                          original?['issuedAt'] ?? now.millisecondsSinceEpoch,
                      occurrenceDate: task.occurrenceDate,
                      definitionKey: taskOccurrenceKey(task),
                    )
                    .status ==
                'applied';
          });
        });
        if (valid && original != null) await desktopCall('ack', {'token': id});
        await _refreshReminders(db);
        return valid;
      });
  Future<bool> _publish(DeskCard card, {required bool force}) async {
    final c = card.config;
    final generation = _generation;
    final db = _db!;
    try {
      final now = DateTime.now();
      final prefs = ref.read(appPreferencesProvider);
      final projection = ref.read(desktopProjectionProvider);
      final color =
          QhPaletteName.values.where((p) => p.name == c?.accent).firstOrNull ??
          prefs.palette;
      final invalid = c != null && projection.view(c, now).invalid;
      final body = <String, dynamic>{
        'version': 3,
        'key': card.id,
        'kind': card.host.kind.name,
        'number': card.label,
        'guard': card.host.guard,
        'revision': card.revision,
        'unbound': c == null,
        'invalid': invalid,
        if (c != null) ...{
          'private': c.private,
          'theme': c.theme,
          'accent': color.color.toARGB32(),
          'opacity': c.opacity,
          'compact': c.compact,
          'font': c.font,
          'header': c.flag('header', true),
          'add': c.showAdd,
        },
      };
      // Avoid redundant writes on unrelated changes; forced inventory refresh
      // regenerates the schedule even when the current visible rows didn't change.
      final windows = <Map<String, dynamic>>[];
      if (c != null && !invalid) {
        var bytes = 0;
        for (final w in projection.windows(c, now)) {
          if (!c.private) {
            w['layout'] = DesktopLayout.measure(
              c,
              w,
              size: card.host.size,
              width: card.host.width,
              height: card.host.height,
              scale: card.host.scale,
            ).toJson();
          }
          bytes += utf8.encode(jsonEncode(w)).length;
          if (bytes > 450000 && windows.isNotEmpty) break;
          windows.add(w);
          if (c.kind.staticContent) break;
        }
      }
      body['windows'] = windows;
      final signature = jsonEncode({
        ...body,
        'windows': [
          for (final w in windows)
            {...w, 'from': identical(w, windows.first) ? 0 : w['from']},
        ],
      });
      if (!force && !card.pending && _last[card.id] == signature) return true;
      if (!ref.mounted || _generation != generation) return false;
      if (!db.owns) throw const DesktopWriterChanged();
      final seq = db.authorized(db.nextSequence);
      body['seq'] = seq;
      final result = await desktopCall('publish', body);
      if (!ref.mounted || generation != _generation) return false;
      if (result['ok'] != true) throw StateError('更新失败');
      _last[card.id] = signature;
      db.published(card);

      return true;
    } catch (_) {
      if (ref.mounted && generation == _generation && db.owns) {
        db.published(card, failed: true);

        _tryLater();
      }
      return false;
    }
  }

  Future<void> _barrier(String op, String token) async {
    final result = await desktopCall(op, {'token': token});
    if (result['ok'] != true || result['token'] != token) {
      throw const FormatException('无法确认桌面隐私保护，请重试');
    }
  }

  Future<void> _finishRevocation(String? existing) async {
    final token = existing ?? const Uuid().v4();
    if (existing == null) await _barrier('freeze', token);
    final preferences = ref.read(sharedPreferencesProvider);
    if (!await preferences.setString(_scopeKey, token)) {
      throw const FormatException('无法保存桌面状态');
    }
    _db?.forgetSpace(scope);
    await _barrier('reset', token);
  }

  /// Hide every native window before the transaction. A no-op or rollback
  /// resumes the same bindings; only a committed import consumes their guards.
  Future<void> importWithProtection(bool Function() apply) async {
    if (!requiresBarrier) {
      apply();
      return;
    }
    _generation++;
    _timer?.cancel();
    _retry?.cancel();
    _masked = true;
    _message = '';
    _blocked('正在保护桌面内容');
    return _enqueue(() async {
      await _locate();
      _db?.acquire();
      final token = const Uuid().v4();
      await _barrier('freeze', token);
      bool commit = false;
      try {
        commit = apply();
      } finally {
        if (commit) {
          await _finishRevocation(token);
        } else {
          await _barrier('resume', token);
        }
        _masked = false;
        _complete = true;
        _emit();
        if (ref.mounted) schedule();
      }
    });
  }

  Future<void> resetScope() => importWithProtection(() => true);
}

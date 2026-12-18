import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/task_controller.dart';
import '../design/qh_theme.dart';
import '../domain/services/reminder_planner.dart';
import '../domain/services/widget_snapshot.dart';
import '../platform/native_surfaces.dart';
import '../platform/native_identity.dart';
import '../data/repositories/task_repository.dart';
import 'app_preferences.dart';
import 'router.dart';

final nativeSurfacesProvider = Provider<NativeSurfaces>(
  (ref) => NativeSurfaces(),
);
final rootScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

class QinghuiApp extends ConsumerStatefulWidget {
  const QinghuiApp({super.key});

  @override
  ConsumerState<QinghuiApp> createState() => _QinghuiAppState();
}

class _QinghuiAppState extends ConsumerState<QinghuiApp>
    with WidgetsBindingObserver {
  bool _surfaceSyncRunning = false;
  bool _surfaceSyncDirty = false;
  bool _consumeRunning = false;
  bool _consumeDirty = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestCommandConsume();
      _requestSurfaceSync();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _requestCommandConsume();
      _requestSurfaceSync();
    }
  }

  void _requestCommandConsume() {
    _consumeDirty = true;
    if (!_consumeRunning) _drainNativeCommands();
  }

  Future<void> _drainNativeCommands() async {
    _consumeRunning = true;
    try {
      while (_consumeDirty && mounted) {
        _consumeDirty = false;
        final commands = await ref
            .read(nativeSurfacesProvider)
            .consumeTaskCommands();
        final identity = ref.read(nativeIdentityProvider);
        for (final command in commands) {
          if (command.dataSpaceId != identity.dataSpaceId ||
              command.writerGeneration != identity.writerGeneration) {
            await ref
                .read(nativeSurfacesProvider)
                .ackTaskCommand(command.commandId);
            rootScaffoldMessengerKey.currentState?.showSnackBar(
              const SnackBar(content: Text('收到旧数据空间的通知动作，已拒绝')),
            );
            continue;
          }
          try {
            final result = ref
                .read(taskControllerProvider.notifier)
                .applyNativeCommand(
                  commandId: command.commandId,
                  type: command.type,
                  taskId: command.taskId,
                  expectedVersion: command.expectedVersion,
                  issuedAt: command.issuedAtMs,
                );
            await ref
                .read(nativeSurfacesProvider)
                .ackTaskCommand(command.commandId);
            if (result.status != 'applied') {
              rootScaffoldMessengerKey.currentState?.showSnackBar(
                SnackBar(
                  content: Text(
                    result.reason == null
                        ? '旧通知动作已过期，未修改任务'
                        : '通知动作未执行：${result.reason}',
                  ),
                ),
              );
            }
          } on NativeCommandConflictException {
            await ref
                .read(nativeSurfacesProvider)
                .ackTaskCommand(command.commandId);
            _requestSurfaceSync();
            rootScaffoldMessengerKey.currentState?.showSnackBar(
              const SnackBar(content: Text('一条旧原生命令内容不一致，已隔离')),
            );
          } on Exception {
            // Keep the failed entry durable, but do not block later commands.
            continue;
          }
        }
      }
    } catch (_) {
      // Native commands remain durable at the source when reconciliation fails.
    } finally {
      _consumeRunning = false;
      if (_consumeDirty && mounted) _drainNativeCommands();
    }
  }

  void _requestSurfaceSync() {
    _surfaceSyncDirty = true;
    if (!_surfaceSyncRunning) _drainSurfaceSync();
  }

  Future<void> _drainSurfaceSync() async {
    _surfaceSyncRunning = true;
    try {
      while (_surfaceSyncDirty && mounted) {
        _surfaceSyncDirty = false;
        final tasks = ref.read(taskControllerProvider).tasks;
        final now = DateTime.now();
        final identity = ref.read(nativeIdentityProvider);
        final plan = ReminderPlanner.upcoming(
          tasks,
          now: now,
          dataSpaceId: identity.dataSpaceId,
          writerGeneration: identity.writerGeneration,
        );
        await ref
            .read(nativeSurfacesProvider)
            .syncReminders(plan, requestPermission: plan.isNotEmpty);
        final snapshot = WidgetSnapshotPlanner.build(
          tasks,
          now: now,
          dataSpaceId: identity.dataSpaceId,
          writerGeneration: identity.writerGeneration,
        );
        await ref
            .read(nativeSurfacesProvider)
            .syncWidgetSnapshot(snapshot.encode());
      }
    } catch (_) {
      // Reminder and widget projections are rebuildable; retry on the next change.
    } finally {
      _surfaceSyncRunning = false;
      if (_surfaceSyncDirty && mounted) _drainSurfaceSync();
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(appPreferencesProvider);
    ref.listen(taskControllerProvider, (previous, next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _requestSurfaceSync();
      });
    });
    return MaterialApp.router(
      title: '清辉清单',
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      routerConfig: appRouter,
      theme: QhTheme.light(palette: preferences.palette),
      darkTheme: QhTheme.dark(palette: preferences.palette),
      themeMode: preferences.themeMode,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final systemFactor = media.textScaler.scale(16) / 16;
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(
              systemFactor * preferences.textSize.scale,
            ),
          ),
          child: child!,
        );
      },
    );
  }
}

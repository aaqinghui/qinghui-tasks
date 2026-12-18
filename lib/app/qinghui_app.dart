import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/task_controller.dart';
import '../design/qh_theme.dart';
import '../domain/services/reminder_planner.dart';
import '../domain/services/widget_snapshot.dart';
import '../platform/native_surfaces.dart';
import 'app_preferences.dart';
import 'router.dart';

final nativeSurfacesProvider = Provider<NativeSurfaces>(
  (ref) => NativeSurfaces(),
);

class QinghuiApp extends ConsumerStatefulWidget {
  const QinghuiApp({super.key});

  @override
  ConsumerState<QinghuiApp> createState() => _QinghuiAppState();
}

class _QinghuiAppState extends ConsumerState<QinghuiApp>
    with WidgetsBindingObserver {
  bool _syncingReminders = false;
  bool _consumingCommands = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _consumeNativeCommands();
      _syncReminders();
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
      _consumeNativeCommands();
      _syncReminders();
    }
  }

  Future<void> _consumeNativeCommands() async {
    if (_consumingCommands) return;
    _consumingCommands = true;
    try {
      final commands = await ref
          .read(nativeSurfacesProvider)
          .consumeTaskCommands();
      for (final command in commands) {
        ref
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
      }
    } catch (_) {
      // Native commands remain durable at the source when reconciliation fails.
    } finally {
      _consumingCommands = false;
    }
  }

  Future<void> _syncReminders() async {
    if (_syncingReminders || !mounted) return;
    _syncingReminders = true;
    try {
      final tasks = ref.read(taskControllerProvider).tasks;
      final now = DateTime.now();
      final plan = ReminderPlanner.upcoming(tasks, now: now);
      await ref
          .read(nativeSurfacesProvider)
          .syncReminders(plan, requestPermission: plan.isNotEmpty);
      final snapshot = WidgetSnapshotPlanner.build(tasks, now: now);
      await ref
          .read(nativeSurfacesProvider)
          .syncWidgetSnapshot(snapshot.encode());
    } finally {
      _syncingReminders = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(appPreferencesProvider);
    ref.listen(taskControllerProvider, (previous, next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncReminders();
      });
    });
    return MaterialApp.router(
      title: '清辉清单',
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

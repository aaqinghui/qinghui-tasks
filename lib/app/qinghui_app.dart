// Application composition root: database, preferences, routing and native bridges.
// Projects reminders/widgets after local writes and surfaces native failures.
// Native identity and reminder contracts live in platform/native_surfaces.dart.
import 'package:qinghui_tasks/design/material.dart';
import 'dart:io';
import 'package:flutter_localizations/flutter_localizations.dart';
import '../application/desktop_controller.dart';
import '../application/organizer_controller.dart';
import '../features/desktop/desktop_destination.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/task_controller.dart';
import '../application/s3_controller.dart';
import '../application/navigation_controller.dart';
import '../application/reminder_sync_feedback.dart';
import '../design/qh_appearance.dart';
import '../design/qh_theme.dart';
import '../domain/models/task_draft.dart';
import '../domain/services/local_date.dart';
import '../domain/services/system_timezone.dart';
import 'localization_delegates.dart';
import '../domain/services/reminder_planner.dart';
import '../domain/services/widget_snapshot.dart';
import '../platform/native_surfaces.dart';
import 'system_accent.dart';
import '../platform/native_identity.dart';
import '../data/repositories/task_repository.dart';
import '../features/tasks/quick_add_sheet.dart';
import '../features/tasks/task_editor_sheet.dart';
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
  final _desktopRoutes = DesktopRoutes();
  bool _launchActionRunning = false;
  bool _launchActionDirty = false;
  String _lastReminderWarning = '';
  late NativeSurfaces _nativeSurfaces;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(s3ControllerProvider);
    ref.read(webDavControllerProvider);
    _nativeSurfaces = ref.read(nativeSurfacesProvider);
    _nativeSurfaces.setLaunchActionListener(_requestLaunchAction);
    _nativeSurfaces.setSurfaceSyncListener(_requestSurfaceSync);
    _nativeSurfaces.onDesktopRefresh = () {
      if (!mounted) return;
      // A short-lived host may have finished a receipt during UI startup.
      ref.read(taskControllerProvider.notifier).refresh();
      ref.read(organizerControllerProvider.notifier).refresh();
      ref.read(desktopControllerProvider.notifier).schedule();
    };
    _nativeSurfaces.setSystemDynamicSchemeListener(
      _refreshPlatformCapabilities,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestCommandConsume();
      _requestSurfaceSync();
      _requestLaunchAction();
      _refreshPlatformCapabilities();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nativeSurfaces.setLaunchActionListener(null);
    _nativeSurfaces.onDesktopRefresh = null;
    _nativeSurfaces.setSurfaceSyncListener(null);
    _nativeSurfaces.setSystemDynamicSchemeListener(null);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ref
        .read(s3ControllerProvider.notifier)
        .foreground(state == AppLifecycleState.resumed);
    ref
        .read(webDavControllerProvider.notifier)
        .foreground(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed) {
      _requestCommandConsume();
      _requestSurfaceSync();
      _requestLaunchAction();
      _refreshPlatformCapabilities();
    }
  }

  @override
  void didChangePlatformBrightness() {
    ref.read(desktopControllerProvider.notifier).schedule();
    _refreshPlatformCapabilities();
  }

  void _requestLaunchAction() {
    _launchActionDirty = true;
    if (!_launchActionRunning) _drainLaunchActions();
  }

  Future<void> _refreshPlatformCapabilities() async {
    final previousZone = systemTimezoneId();
    final zone = await readSystemTimezone();
    if (!mounted) return;
    configureSystemTimezone(zone);
    if (previousZone != systemTimezoneId()) {
      // Reload wall dates after the asynchronous IANA lookup, even if two
      // locations currently have the same abbreviation or UTC offset.
      ref.read(taskControllerProvider.notifier).refresh();
    }
    final value = await readSystemAccentColor();
    final scheme = QhPlatformColorScheme.fromMap(
      await readSystemDynamicScheme(),
    );
    if (!mounted) return;
    ref.read(systemAccentRefreshedProvider.notifier).setValue(value);
    ref.read(systemDynamicSchemeRefreshedProvider.notifier).setValue(scheme);
  }

  Future<void> _drainLaunchActions() async {
    _launchActionRunning = true;
    try {
      while (mounted) {
        _launchActionDirty = false;
        final action = await ref
            .read(nativeSurfacesProvider)
            .consumeLaunchAction();
        if (action == null) {
          if (_launchActionDirty) continue;
          break;
        }
        final handled = await _handleLaunchAction(action);
        if (!handled) {
          if (mounted) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _requestLaunchAction();
            });
          }
          break;
        }
        await ref
            .read(nativeSurfacesProvider)
            .ackLaunchAction(action['launchId'] as String?);
      }
    } finally {
      _launchActionRunning = false;
      if (_launchActionDirty && mounted) _drainLaunchActions();
    }
  }

  Future<bool> _handleLaunchAction(Map<String, dynamic> action) async {
    final context = rootNavigatorKey.currentState?.overlay?.context;
    if (context == null) return false;
    final identity = ref.read(nativeIdentityProvider);
    final actionSpace = action['dataSpaceId'] as String?;
    final actionGeneration = action['writerGeneration'];
    final type = action['action'] as String?;
    final hasSpace = actionSpace != null && actionSpace.isNotEmpty;
    final hasGeneration = actionGeneration is num;
    final hasIdentity = hasSpace && hasGeneration;
    final malformedIdentity = hasSpace != hasGeneration;
    if (malformedIdentity ||
        (hasIdentity &&
            (actionSpace != identity.dataSpaceId ||
                actionGeneration.toInt() != identity.writerGeneration))) {
      rootScaffoldMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('收到旧数据空间的入口，已拒绝')),
      );
      return true;
    }
    if (action['volatile'] == true) {
      rootScaffoldMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('存储空间不足，本次入口仅在当前进程处理')),
      );
    }
    switch (type) {
      case 'desktop':
        try {
          await _desktopRoutes.open(context, ref, action);
        } on Exception {
          rootScaffoldMessengerKey.currentState?.showSnackBar(
            const SnackBar(content: Text('小组件操作未能完成，请重试')),
          );
        }
        return true;
      case 'today':
        ref.read(mainTabProvider.notifier).select(MainTab.tasks);
        ref
            .read(taskLocationProvider.notifier)
            .select(const TaskLocation.today());
        return true;
      case 'quick_add':
        final view = _calendarView(action['view'] as String?);
        final now = dateOnly(DateTime.now());
        DateTime? initialDate;
        String? initialProjectId;
        String? initialCategoryId;
        if (view == CalendarTargetView.week) {
          final rawDate = action['date'] as String?;
          final requested = rawDate == null ? null : DateTime.tryParse(rawDate);
          initialDate = requested == null ? now : dateOnly(requested);
          ref.read(mainTabProvider.notifier).select(MainTab.calendar);
          ref.read(calendarSelectedDateProvider.notifier).select(initialDate);
          ref
              .read(calendarFocusProvider.notifier)
              .focus(initialDate, view: CalendarTargetView.week);
        } else {
          final tab = ref.read(mainTabProvider);
          if (tab == MainTab.calendar) {
            initialDate = dateOnly(ref.read(calendarSelectedDateProvider));
          } else if (tab == MainTab.tasks) {
            final location = ref.read(taskLocationProvider);
            initialDate = switch (location.view) {
              TaskView.today => now,
              TaskView.upcoming => addCalendarDays(now, 1),
              _ => null,
            };
            initialProjectId = switch (location.view) {
              TaskView.inbox => 'inbox',
              TaskView.project => location.projectId,
              _ => null,
            };
            initialCategoryId = location.view == TaskView.category
                ? location.categoryId
                : null;
          }
        }
        final text = (action['text'] as String? ?? '').trim();
        final store = ref.read(taskControllerProvider);
        final draft = TaskDraft(
          title: text,
          projectId: initialProjectId ?? 'inbox',
          categoryId:
              initialCategoryId ?? store.categories.firstOrNull?.id ?? 'life',
          dueDate: initialDate,
        );
        if (text.isEmpty) {
          await showTaskEditor(context, null, initialDraft: draft);
        } else {
          await showQuickAddSheet(
            context,
            initialText: text,
            initialDraft: draft,
          );
        }
        return true;
      case 'task':
        final taskId = action['taskId'] as String?;
        if (taskId == null || taskId.isEmpty) return true;
        final exists = ref
            .read(taskControllerProvider)
            .tasks
            .any((task) => task.id == taskId);
        if (!exists) {
          rootScaffoldMessengerKey.currentState?.showSnackBar(
            const SnackBar(content: Text('对应任务已不存在')),
          );
          return true;
        }
        final occurrenceDate = action['occurrenceDate'] as String?;
        if (occurrenceDate != null && occurrenceDate.isNotEmpty) {
          await showTaskOccurrenceActions(
            context,
            taskId: taskId,
            occurrenceDate: occurrenceDate,
          );
        } else {
          await showTaskEditor(context, taskId);
        }
        return true;
      case 'calendar':
        ref.read(mainTabProvider.notifier).select(MainTab.calendar);
        final rawDate = action['date'] as String?;
        final date = rawDate == null ? null : DateTime.tryParse(rawDate);
        final view =
            _calendarView(action['view'] as String?) ??
            CalendarTargetView.month;
        ref
            .read(calendarFocusProvider.notifier)
            .focus(date ?? DateTime.now(), view: view);
        return true;
      default:
        return true;
    }
  }

  CalendarTargetView? _calendarView(String? value) {
    return switch (value) {
      'month' => CalendarTargetView.month,
      'week' => CalendarTargetView.week,
      'three_day' => CalendarTargetView.threeDay,
      'day' => CalendarTargetView.day,
      'year' => CalendarTargetView.year,
      'agenda' => CalendarTargetView.agenda,
      _ => null,
    };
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
            _requestSurfaceSync();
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
                  occurrenceDate: command.occurrenceDate,
                  definitionKey: command.definitionKey,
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
            _requestSurfaceSync();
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
            _requestSurfaceSync();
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
    ref.read(desktopControllerProvider.notifier).schedule();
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
        final taskStates = ReminderPlanner.taskStates(
          tasks,
          now: now,
          dataSpaceId: identity.dataSpaceId,
          writerGeneration: identity.writerGeneration,
        );
        final reminderResult = await ref
            .read(nativeSurfacesProvider)
            .syncReminders(
              plan,
              taskStates: taskStates,
              requestPermission: plan.isNotEmpty,
            );
        final warning = reminderSyncWarning(
          reminderResult,
          hasPlan: plan.isNotEmpty,
        );
        if (warning != _lastReminderWarning) {
          _lastReminderWarning = warning;
          if (warning.isNotEmpty) {
            rootScaffoldMessengerKey.currentState?.showSnackBar(
              SnackBar(content: Text(warning)),
            );
          }
        }
        // Only legacy platforms receive a shared v2 document. Never expose it
        // to per-instance hosts, even if a v3 publish has just failed.
        if (Platform.isAndroid || Platform.operatingSystem == 'ohos') continue;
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
    final systemAccentValue =
        ref.watch(systemAccentRefreshedProvider) ??
        ref.watch(systemAccentColorValueProvider);
    final systemScheme =
        ref.watch(systemDynamicSchemeRefreshedProvider) ??
        ref.watch(systemDynamicSchemeValueProvider);
    final appearance = preferences.appearance;
    final appearanceStyle = qhAppearanceCatalog.resolveStyle(appearance);
    final appearanceAccent = qhAppearanceAccentColor(appearanceStyle.accent);
    final usePlatformScheme = preferences.dynamicColor && systemScheme != null;
    final fallbackDynamicAccent =
        preferences.dynamicColor &&
            !usePlatformScheme &&
            systemAccentValue != null
        ? Color(systemAccentValue)
        : null;
    final accentColor = appearanceAccent ?? fallbackDynamicAccent;
    ref.listen(
      organizerControllerProvider,
      (_, _) => ref.read(desktopControllerProvider.notifier).schedule(),
    );
    ref.listen(
      appPreferencesProvider,
      (_, _) => ref.read(desktopControllerProvider.notifier).schedule(),
    );
    ref.listen(
      nativeIdentityProvider,
      (_, _) => ref.read(desktopControllerProvider.notifier).schedule(),
    );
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
      theme: QhTheme.light(
        palette: preferences.palette,
        accentColor: accentColor,
        appearance: appearance,
        platformColors: usePlatformScheme
            ? systemScheme.forBrightness(Brightness.light)
            : null,
      ),
      darkTheme: QhTheme.dark(
        palette: preferences.palette,
        accentColor: accentColor,
        appearance: appearance,
        platformColors: usePlatformScheme
            ? systemScheme.forBrightness(Brightness.dark)
            : null,
      ),
      themeMode: preferences.themeMode,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: const [
        qhMaterialLocalizationsDelegate,
        GlobalWidgetsLocalizations.delegate,
        qhCupertinoLocalizationsDelegate,
      ],
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final systemFactor = media.textScaler.scale(16) / 16;
        return QhAppearanceScope(
          config: appearance,
          catalog: qhAppearanceCatalog,
          child: MediaQuery(
            data: media.copyWith(
              textScaler: TextScaler.linear(
                systemFactor * preferences.textSize.scale,
              ),
            ),
            child: child!,
          ),
        );
      },
    );
  }
}

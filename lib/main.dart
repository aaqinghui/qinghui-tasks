import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'application/desktop_controller.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app_preferences.dart';
import 'app/legacy_startup.dart';
import 'data/repositories/navigation_repository.dart';
import 'features/assistant/assistant_page.dart';
import 'app/qinghui_app.dart';
import 'app/system_accent.dart';
import 'application/task_controller.dart';
import 'data/database/qh_database.dart';
import 'data/repositories/task_repository.dart';
import 'design/generated/qh_tokens.dart';
import 'design/qh_theme.dart';
import 'domain/services/system_timezone.dart';
import 'platform/native_surfaces.dart';

/// Android and Form Kit cold callback. Reuses the foreground transaction
/// without starting sync, assistant sessions or notification prompts.
@pragma('vm:entry-point')
Future<void> desktopBackground() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('qinghui/native_surfaces');
  var more = true;
  while (more) {
    QhDatabase? db;
    ProviderContainer? container;
    try {
      final support = await getApplicationSupportDirectory();
      final path = p.join(support.path, 'qinghui_tasks.sqlite');
      if (!File(path).existsSync()) return;
      configureSystemTimezone(await readSystemTimezone());
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      db = QhDatabase.open(path);
      container = ProviderContainer(
        overrides: [
          desktopIsBackground.overrideWithValue(true),
          sharedPreferencesProvider.overrideWithValue(prefs),
          qhDatabaseProvider.overrideWithValue(db),
        ],
      );
      final controller = container.read(desktopControllerProvider.notifier);
      await controller.refresh();
      // A short-lived engine cannot depend on a Timer after it is disposed.
      // Retry the durable work once now. Later wakeups retain the same ids.
      if (controller.needsBackgroundRetry) {
        await Future<void>.delayed(const Duration(milliseconds: 240));
        await controller.refresh(force: false);
      }
    } finally {
      container?.dispose();
      db?.close();
      more = await channel.invokeMethod<bool>('desktopDone') ?? false;
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final support = await getApplicationSupportDirectory();
  final dbFile = File(p.join(support.path, 'qinghui_tasks.sqlite'));
  final freshNavigation =
      !await dbFile.exists() && preferences.getKeys().isEmpty;
  final zone = await readSystemTimezone();
  configureSystemTimezone(zone);
  if (Platform.isAndroid || Platform.operatingSystem == 'ohos') {
    await prepareLegacy(dbFile.path, zone);
  }
  final QhDatabase database;
  try {
    database = QhDatabase.open(dbFile.path);
  } on NewerTaskDatabase catch (error) {
    // Never downgrade a newer store or start background writers against it.
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: QhTheme.light(),
        darkTheme: QhTheme.dark(),
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(QhSpacing.xl),
                child: Text(
                  '请更新清辉清单\n\n本机数据版本为 ${error.version}，当前应用最高支持 ${QhDatabase.schemaVersion}。'
                  '请直接覆盖安装支持本机数据版本的应用。不要卸载或清除应用数据。',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  initializeNavigation(
    NavigationRepository(database),
    preferences,
    fresh: freshNavigation,
  );
  TaskRepository(database).cleanHistory(afterRestart: true);
  final systemAccentColor = await readSystemAccentColor();
  // Native queues peek without consuming. Avoid starting a WebView that would
  // write an index before the shortcut user has chosen to start a conversation.
  final launch = await NativeSurfaces().consumeLaunchAction();
  final readOnly =
      launch?['action'] == 'desktop' && launch?['kind'] == 'assistant';
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        navigationRepositoryProvider.overrideWithValue(
          NavigationRepository(database),
        ),
        desktopAssistantBootProvider.overrideWithValue(readOnly),
        qhDatabaseProvider.overrideWithValue(database),
        systemAccentColorValueProvider.overrideWithValue(systemAccentColor),
      ],
      child: const QinghuiApp(),
    ),
  );
}

import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app_preferences.dart';
import 'app/qinghui_app.dart';
import 'app/system_accent.dart';
import 'application/task_controller.dart';
import 'data/database/qh_database.dart';
import 'data/repositories/task_repository.dart';
import 'design/generated/qh_tokens.dart';
import 'design/qh_theme.dart';
import 'domain/services/system_timezone.dart';
import 'platform/native_surfaces.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final support = await getApplicationSupportDirectory();
  final QhDatabase database;
  try {
    database = QhDatabase.open(p.join(support.path, 'qinghui_tasks.sqlite'));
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
  configureSystemTimezone(await readSystemTimezone());
  TaskRepository(database).cleanHistory(afterRestart: true);
  final systemAccentColor = await readSystemAccentColor();
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        qhDatabaseProvider.overrideWithValue(database),
        systemAccentColorValueProvider.overrideWithValue(systemAccentColor),
      ],
      child: const QinghuiApp(),
    ),
  );
}

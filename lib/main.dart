import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app_preferences.dart';
import 'app/qinghui_app.dart';
import 'app/system_accent.dart';
import 'application/task_controller.dart';
import 'data/database/qh_database.dart';
import 'domain/services/system_timezone.dart';
import 'platform/native_surfaces.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  final support = await getApplicationSupportDirectory();
  final database = QhDatabase.open(
    p.join(support.path, 'qinghui_tasks.sqlite'),
  );
  configureSystemTimezone(await readSystemTimezone());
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

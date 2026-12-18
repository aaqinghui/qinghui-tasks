import 'package:go_router/go_router.dart';

import '../features/settings/trash_page.dart';
import '../features/settings/backup_page.dart';
import '../features/settings/sync_page.dart';
import '../features/calendar/external_calendars_page.dart';
import 'app_shell.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const AppShell()),
    GoRoute(path: '/trash', builder: (context, state) => const TrashPage()),
    GoRoute(path: '/sync', builder: (context, state) => const SyncPage()),
    GoRoute(path: '/backup', builder: (context, state) => const BackupPage()),
    GoRoute(
      path: '/external-calendars',
      builder: (context, state) => const ExternalCalendarsPage(),
    ),
  ],
);

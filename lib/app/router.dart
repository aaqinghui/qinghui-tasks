import 'package:go_router/go_router.dart';
import 'package:flutter/widgets.dart';

import '../features/settings/trash_page.dart';
import '../features/settings/backup_page.dart';
import '../features/settings/appearance_page.dart';
import '../features/settings/projects_page.dart';
import '../features/settings/settings_options_pages.dart';
import '../features/settings/sync_page.dart';
import '../features/tasks/completed_archive_page.dart';
import '../features/calendar/external_calendars_page.dart';
import '../features/review/weekly_review_page.dart';
import '../features/planning/day_plan_page.dart';
import '../features/templates/list_templates_page.dart';
import 'app_shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const AppShell()),
    GoRoute(path: '/trash', builder: (context, state) => const TrashPage()),
    GoRoute(
      path: '/settings/recently-deleted',
      builder: (context, state) => const TrashOptionsPage(),
    ),
    GoRoute(
      path: '/completed',
      builder: (context, state) => const CompletedArchivePage(),
    ),
    GoRoute(
      path: '/settings/completed',
      builder: (context, state) => const CompletedOptionsPage(),
    ),
    GoRoute(
      path: '/settings/calendar',
      builder: (context, state) => const CalendarDisplaySettingsPage(),
    ),
    GoRoute(
      path: '/settings/tabs',
      builder: (context, state) => const MainTabsSettingsPage(),
    ),
    GoRoute(
      path: '/appearance',
      builder: (context, state) => const AppearancePage(),
    ),
    GoRoute(
      path: '/weekly-review',
      builder: (context, state) => const WeeklyReviewPage(),
    ),
    GoRoute(
      path: '/day-plan',
      builder: (context, state) => const DayPlanPage(),
    ),
    GoRoute(
      path: '/templates',
      builder: (context, state) => const ListTemplatesPage(),
    ),
    GoRoute(path: '/sync', builder: (context, state) => const SyncPage()),
    GoRoute(
      path: '/account',
      builder: (context, state) => const SyncPage(accountOnly: true),
    ),
    GoRoute(path: '/backup', builder: (context, state) => const BackupPage()),
    GoRoute(
      path: '/projects',
      builder: (context, state) => const ProjectsPage(),
    ),
    GoRoute(path: '/manage', builder: (context, state) => const ProjectsPage()),
    GoRoute(
      path: '/external-calendars',
      builder: (context, state) => const ExternalCalendarsPage(),
    ),
  ],
);

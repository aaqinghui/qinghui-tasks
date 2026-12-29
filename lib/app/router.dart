import 'package:go_router/go_router.dart';
import '../design/material.dart';
import '../design/generated/qh_tokens.dart';

import '../features/settings/settings_home_page.dart';
import '../features/desktop/desktop_settings.dart';
import '../features/settings/trash_page.dart';
import '../features/settings/backup_page.dart';
import '../features/transfer/transfer_page.dart';
import '../features/settings/appearance_page.dart';
import '../features/settings/projects_page.dart';
import '../features/settings/settings_options_pages.dart';
import '../features/settings/sync_page.dart';
import '../features/settings/s3_page.dart';
import '../features/settings/webdav_page.dart';
import '../features/tasks/completed_archive_page.dart';
import '../features/activity/activity_page.dart';
import '../features/tasks/task_page.dart';
import '../features/tasks/completion_feedback.dart';
import '../features/habits/habit_page.dart';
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
    _settingsRoute(
      '/search',
      const Scaffold(
        body: SafeArea(
          child: CompletionSurface(
            active: true,
            child: TaskPage(drawerSearch: true),
          ),
        ),
      ),
    ),
    _settingsRoute('/habits', const HabitPage()),
    _settingsRoute('/habits/manage', const HabitManagement()),
    GoRoute(
      path: '/habits/:id',
      builder: (context, state) => HabitDetail(
        id: state.pathParameters['id']!,
        date:
            DateTime.tryParse(state.uri.queryParameters['day'] ?? '') ??
            DateTime.now(),
      ),
    ),
    _settingsRoute('/trash', const TrashPage()),
    _settingsRoute('/settings/recently-deleted', const TrashOptionsPage()),
    _settingsRoute('/statistics', const WeeklyReviewPage(overview: true)),
    _settingsRoute('/completed', const CompletedArchivePage()),
    _settingsRoute('/activity', const TaskActivityPage()),
    _settingsRoute('/settings/completed', const CompletedOptionsPage()),
    _settingsRoute('/settings/calendar', const CalendarDisplaySettingsPage()),
    _settingsRoute('/settings/tabs', const MainTabsSettingsPage()),
    _settingsRoute('/settings/widgets', const DesktopSettings()),
    _settingsRoute('/appearance', const AppearancePage()),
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
    _settingsRoute('/sync', const SyncPage()),
    _settingsRoute('/sync/s3', const S3Page()),
    _settingsRoute('/sync/webdav', const WebDavPage()),
    _settingsRoute('/account', const SyncPage(accountOnly: true)),
    _settingsRoute(
      '/account/subscription',
      const SyncPage(subscriptionOnly: true),
    ),
    _settingsRoute('/transfer', const TransferPage()),
    _settingsRoute('/backup', const BackupPage()),
    GoRoute(
      path: '/projects',
      builder: (context, state) => const ProjectsPage(),
    ),
    _settingsRoute('/manage', const ProjectsPage()),
    _settingsRoute('/settings', const SettingsHomePage(standalone: true)),
    _settingsRoute('/external-calendars', const ExternalCalendarsPage()),
  ],
);

// Keep dialogs and unrelated destinations on their platform defaults. Only
// full-screen settings use an opaque slide so two text layers cannot blend.
GoRoute _settingsRoute(String path, Widget page) => GoRoute(
  path: path,
  pageBuilder: (context, state) {
    final theme = Theme.of(context);
    if (MediaQuery.disableAnimationsOf(context)) {
      return NoTransitionPage<void>(key: state.pageKey, child: page);
    }
    if (theme.platform == TargetPlatform.iOS ||
        theme.platform == TargetPlatform.macOS) {
      // Preserve the native interactive edge-swipe and cancellation gesture.
      return MaterialPage<void>(key: state.pageKey, child: page);
    }
    const duration = Duration(milliseconds: QhMotionMs.emphasizedMs);
    return CustomTransitionPage<void>(
      key: state.pageKey,
      transitionDuration: duration,
      reverseTransitionDuration: duration,
      child: ColoredBox(
        key: ValueKey('settings-route-$path'),
        color: theme.scaffoldBackgroundColor,
        child: page,
      ),
      transitionsBuilder: (context, animation, secondary, child) {
        final slide = SlideTransition(
          position: Tween(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).chain(CurveTween(curve: Curves.easeInOutCubic)).animate(animation),
          textDirection: Directionality.of(context),
          child: child,
        );
        final route = ModalRoute.of(context);
        if (theme.platform != TargetPlatform.android || route is! PageRoute) {
          return slide;
        }
        // Keep the SDK's predictive-back detector attached. The slide already
        // tracks route progress, so suppress its ordinary fade-through layers.
        return const PredictiveBackPageTransitionsBuilder().buildTransitions(
          route,
          context,
          kAlwaysCompleteAnimation,
          kAlwaysDismissedAnimation,
          slide,
        );
      },
    );
  },
);

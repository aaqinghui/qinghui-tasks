import 'package:go_router/go_router.dart';

import '../features/settings/trash_page.dart';
import 'app_shell.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const AppShell()),
    GoRoute(path: '/trash', builder: (context, state) => const TrashPage()),
  ],
);

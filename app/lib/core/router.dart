import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/auth_providers.dart';
import '../features/auth/login_screen.dart';
import '../features/breakdowns/breakdown_screen.dart';
import '../features/catalogs/catalog_screen.dart';
import '../features/contacts/contacts_screen.dart';
import '../features/gifts/gifts_screen.dart';
import '../features/projects/project_detail_screen.dart';
import '../features/projects/projects_screen.dart';
import '../features/tasks/tasks_screen.dart';
import '../widgets/home_shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final authStream = ref.watch(authStateChangesProvider.stream);

  return GoRouter(
    initialLocation: '/projects',
    refreshListenable: GoRouterRefreshStream(authStream),
    redirect: (context, state) {
      final session = ref.read(currentSessionProvider);
      final loggedIn = session != null;
      final loggingIn = state.matchedLocation == '/login';
      if (!loggedIn && !loggingIn) return '/login';
      if (loggedIn && loggingIn) return '/projects';
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (_, __) => const LoginScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => HomeShell(child: child),
        routes: [
          GoRoute(
            path: '/projects',
            builder: (_, __) => const ProjectsScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, state) =>
                    ProjectDetailScreen(projectId: state.pathParameters['id']!),
                routes: [
                  GoRoute(
                    path: 'breakdown/:bid',
                    builder: (_, state) => BreakdownScreen(
                      breakdownId: state.pathParameters['bid']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(path: '/tasks', builder: (_, __) => const TasksScreen()),
          GoRoute(
            path: '/contacts',
            builder: (_, __) => const ContactsScreen(),
          ),
          GoRoute(path: '/catalogs', builder: (_, __) => const CatalogScreen()),
          GoRoute(path: '/gifts', builder: (_, __) => const GiftsScreen()),
        ],
      ),
    ],
  );
});

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<AuthState> stream) {
    notifyListeners();
    _sub = stream.listen((_) => notifyListeners());
  }
  late final dynamic _sub;
  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

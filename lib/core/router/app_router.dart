import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:aminci/features/active_sessions/presentation/screens/active_sessions_screen.dart';
import 'package:aminci/features/app/app_shell.dart';
import 'package:aminci/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:aminci/features/hotspot/presentation/screens/hotspot_screen.dart';
import 'package:aminci/features/login/presentation/bloc/login_bloc.dart';
import 'package:aminci/features/login/presentation/screens/login_screen.dart';
import 'package:aminci/features/launch/presentation/screens/launch_screen.dart';
import 'package:aminci/features/profiles/presentation/screens/profiles_screen.dart';
import 'package:aminci/features/routers/presentation/screens/routers_screen.dart';
import 'package:aminci/features/setup/presentation/screens/setup_screen.dart';

/// Routes accessibles sans session authentifiée.
const _publicPaths = {'/launch', '/setup', '/login'};

/// Construit le routeur de l'application.
///
/// [loginBloc] doit être l'instance fournie à l'arbre de widgets : la garde
/// lit son état pour bloquer toute route non publique tant que l'utilisateur
/// n'est pas [LoginAuthenticated], et se réévalue à chaque changement d'état.
GoRouter createAppRouter(LoginBloc loginBloc) {
  return GoRouter(
    initialLocation: '/launch',
    refreshListenable: _StreamListenable(loginBloc.stream),
    redirect: (context, state) {
      final isAuthenticated = loginBloc.state is LoginAuthenticated;
      if (isAuthenticated || _publicPaths.contains(state.matchedLocation)) return null;
      return '/login';
    },
    routes: [
      GoRoute(path: '/launch', builder: (ctx, s) => const LaunchScreen()),
      GoRoute(path: '/setup', builder: (ctx, s) => const SetupScreen()),
      GoRoute(path: '/login', builder: (ctx, s) => const LoginScreen()),
      GoRoute(path: '/routers', builder: (ctx, s) => const RoutersScreen()),
      GoRoute(path: '/hotspots', builder: (ctx, s) => const HotspotScreen()),
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(path: '/dashboard', builder: (ctx, s) => const DashboardScreen()),
          GoRoute(path: '/sessions', builder: (ctx, s) => const ActiveSessionsScreen()),
          GoRoute(path: '/profiles', builder: (ctx, s) => const ProfilesScreen()),
          GoRoute(path: '/history', builder: (ctx, s) => const Placeholder()),
        ],
      ),
    ],
  );
}

/// Adapte un [Stream] en [Listenable] pour `refreshListenable` de go_router.
class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<dynamic> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

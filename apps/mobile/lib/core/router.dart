import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/forgot_password_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/home/home_shell.dart';
import '../features/import/import_screen.dart';
import '../features/menus/menus_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/scan/scan_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/splash/splash_screen.dart';
import 'session.dart';

/// Menjembatani perubahan sesi Riverpod ke refreshListenable go_router.
class _SessionListenable extends ChangeNotifier {
  _SessionListenable(Ref ref) {
    ref.listen<SessionState>(sessionProvider, (_, _) => notifyListeners());
    ref.listen<bool>(introDoneProvider, (_, _) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final listenable = _SessionListenable(ref);
  ref.read(sessionProvider.notifier).bootstrap();
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: listenable,
    redirect: (context, state) {
      final s = ref.read(sessionProvider);
      final loc = state.matchedLocation;
      if (!s.ready || !ref.read(introDoneProvider)) return loc == '/splash' ? null : '/splash';
      final guest = loc == '/masuk' || loc == '/daftar' || loc == '/lupa-sandi';
      if (!s.loggedIn) return guest ? null : '/masuk';
      if (s.store != null && !s.store!.onboardingDone && loc != '/mulai' && !loc.startsWith('/impor') && !loc.startsWith('/scan')) {
        return '/mulai';
      }
      if (guest || loc == '/splash') return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/splash', pageBuilder: (_, s) => _fade(s, const SplashScreen())),
      GoRoute(path: '/masuk', pageBuilder: (_, s) => _fade(s, LoginScreen(initialEmail: s.uri.queryParameters['email'] ?? ''))),
      GoRoute(path: '/daftar', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/lupa-sandi', builder: (_, s) => ForgotPasswordScreen(initialEmail: s.uri.queryParameters['email'] ?? '')),
      GoRoute(path: '/mulai', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: '/', pageBuilder: (_, s) => _fade(s, const HomeShell())),
      GoRoute(path: '/scan', builder: (_, _) => const ScanScreen()),
      GoRoute(path: '/impor', builder: (_, _) => const ImportScreen()),
      GoRoute(path: '/menu', builder: (_, _) => const MenusScreen()),
      GoRoute(path: '/pengaturan', builder: (_, _) => const SettingsScreen()),
    ],
  );
});

/// Transisi memudar (dipakai dari splash ke login/beranda).
CustomTransitionPage<void> _fade(GoRouterState state, Widget child) => CustomTransitionPage(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 550),
      transitionsBuilder: (_, a, _, c) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: ScaleTransition(scale: Tween(begin: 1.04, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: c),
      ),
    );

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/home/home_shell.dart';
import '../features/import/import_screen.dart';
import '../features/menus/menus_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/scan/scan_screen.dart';
import '../features/settings/settings_screen.dart';
import '../widgets/common.dart';
import 'session.dart';

/// Menjembatani perubahan sesi Riverpod ke refreshListenable go_router.
class _SessionListenable extends ChangeNotifier {
  _SessionListenable(Ref ref) {
    ref.listen<SessionState>(sessionProvider, (_, _) => notifyListeners());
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
      if (!s.ready) return loc == '/splash' ? null : '/splash';
      final guest = loc == '/masuk' || loc == '/daftar';
      if (!s.loggedIn) return guest ? null : '/masuk';
      if (s.store != null && !s.store!.onboardingDone && loc != '/mulai' && !loc.startsWith('/impor') && !loc.startsWith('/scan')) {
        return '/mulai';
      }
      if (guest || loc == '/splash') return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const _Splash()),
      GoRoute(path: '/masuk', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/daftar', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/mulai', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: '/', builder: (_, _) => const HomeShell()),
      GoRoute(path: '/scan', builder: (_, _) => const ScanScreen()),
      GoRoute(path: '/impor', builder: (_, _) => const ImportScreen()),
      GoRoute(path: '/menu', builder: (_, _) => const MenusScreen()),
      GoRoute(path: '/pengaturan', builder: (_, _) => const SettingsScreen()),
    ],
  );
});

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Logo(size: 56),
          SizedBox(height: 24),
          SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5)),
        ])),
      );
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/home/home_screen.dart';
import '../features/pairing/consent_screen.dart';
import '../features/pairing/enter_code_screen.dart';
import '../features/pairing/scan_screen.dart';
import '../features/pairing/welcome_screen.dart';
import 'child_session.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(childSessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  const pairingRoutes = {'/welcome', '/scan', '/enter-code', '/consent'};

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final session = ref.read(childSessionProvider);
      final loc = state.matchedLocation;
      if (session.isLoading && !session.hasValue) return loc == '/splash' ? null : '/splash';
      if (session.value == null) return pairingRoutes.contains(loc) ? null : '/welcome';
      return loc == '/home' ? null : '/home';
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const Scaffold(body: FsLoadingView()),
      ),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/scan', builder: (_, _) => const ScanScreen()),
      GoRoute(path: '/enter-code', builder: (_, _) => const EnterCodeScreen()),
      GoRoute(
        path: '/consent',
        redirect: (_, state) => state.extra is String ? null : '/welcome',
        builder: (_, state) => ConsentScreen(code: state.extra! as String),
      ),
      GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
    ],
  );
});

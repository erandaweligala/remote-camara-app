import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_controller.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/mfa_login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/devices/device_details_screen.dart';
import '../features/devices/rules_editor_screen.dart';
import '../features/home/home_shell.dart';
import '../features/pairing/pair_device_screen.dart';
import '../features/security/mfa_setup_screen.dart';
import '../features/security/verify_email_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  // Only sign-in/sign-out matters for routing; profile reloads (email verified, MFA on) must not
  // rebuild the route stack under a pushed screen.
  ref.listen(authControllerProvider, (prev, next) {
    final before = (loading: prev == null || (prev.isLoading && !prev.hasValue), signedIn: prev?.value != null);
    final after = (loading: next.isLoading && !next.hasValue, signedIn: next.value != null);
    if (before != after) refresh.value++;
  });
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;
      if (auth.isLoading && !auth.hasValue) return loc == '/splash' ? null : '/splash';
      final signedIn = auth.value != null;
      final onAuthPage = loc == '/login' || loc == '/register' || loc == '/mfa';
      if (!signedIn) return onAuthPage ? null : '/login';
      if (onAuthPage || loc == '/splash') return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const Scaffold(body: FsLoadingView()),
      ),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: '/mfa',
        redirect: (_, state) => state.extra is LoginMfaRequired ? null : '/login',
        builder: (_, state) => MfaLoginScreen(challenge: state.extra! as LoginMfaRequired),
      ),
      GoRoute(path: '/verify-email', builder: (_, _) => const VerifyEmailScreen()),
      GoRoute(path: '/mfa/setup', builder: (_, _) => const MfaSetupScreen()),
      GoRoute(path: '/home', builder: (_, _) => const HomeShell()),
      GoRoute(path: '/pair', builder: (_, _) => const PairDeviceScreen()),
      GoRoute(
        path: '/devices/:id',
        builder: (_, state) => DeviceDetailsScreen(deviceId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/devices/:id/rules',
        builder: (_, state) => RulesEditorScreen(deviceId: state.pathParameters['id']!),
      ),
    ],
  );
});

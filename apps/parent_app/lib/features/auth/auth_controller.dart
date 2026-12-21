import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';

import '../../core/providers.dart';
import '../../core/push/push_registration.dart';

/// Signed-in parent, or null when signed out.
final authControllerProvider = AsyncNotifierProvider<AuthController, Me?>(AuthController.new);

class AuthController extends AsyncNotifier<Me?> {
  @override
  Future<Me?> build() async {
    final tokens = ref.read(tokenStoreProvider);
    if (!await tokens.hasSession()) return null;
    try {
      return await ref.read(parentApiProvider).me();
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await tokens.clear();
        return null;
      }
      rethrow;
    }
  }

  /// Returns a challenge when the account has two-step verification; the caller then asks for a code.
  Future<LoginMfaRequired?> login(String email, String password) async {
    final result = await ref.read(parentApiProvider).login(email: email.trim(), password: password);
    switch (result) {
      case LoginAuthenticated(:final tokens):
        await _signIn(tokens);
        return null;
      case LoginMfaRequired():
        return result;
    }
  }

  Future<void> completeMfa(String challengeToken, String code) async {
    final tokens = await ref.read(parentApiProvider).verifyMfa(challengeToken: challengeToken, code: code.trim());
    await _signIn(tokens);
  }

  Future<void> register(String email, String password, String displayName) async {
    final tokens = await ref
        .read(parentApiProvider)
        .register(email: email.trim(), password: password, displayName: displayName.trim());
    await _signIn(tokens);
  }

  /// Confirms the parent is present (password, or MFA code) and stores the fresh access token.
  Future<void> stepUp({String? password, String? code}) async {
    final access = await ref.read(parentApiProvider).stepUp(password: password, code: code?.trim());
    await ref.read(tokenStoreProvider).saveAccessToken(access.token);
  }

  /// Re-reads the profile after email verification or MFA changes.
  Future<void> reloadProfile() async {
    state = AsyncData(await ref.read(parentApiProvider).me());
  }

  Future<void> logout() async {
    // Stop alerts to this phone while the session can still tell the server.
    await ref.read(pushRegistrationProvider.notifier).disable();
    final store = ref.read(tokenStoreProvider);
    final refresh = await store.refreshToken();
    if (refresh != null) {
      try {
        await ref.read(parentApiProvider).logout(refresh);
      } on ApiException {
        // Signing out locally must still work when the server is unreachable.
      }
    }
    await store.clear();
    state = const AsyncData(null);
  }

  /// Called by the HTTP layer when the refresh token is no longer valid.
  void sessionExpired() {
    if (state.value != null) state = const AsyncData(null);
  }

  Future<void> _signIn(TokenPair tokens) async {
    await ref.read(tokenStoreProvider).save(tokens);
    final me = await ref.read(parentApiProvider).me();
    state = AsyncData(me);
  }
}

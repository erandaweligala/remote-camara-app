import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';

import '../../core/providers.dart';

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

  Future<void> login(String email, String password) async {
    final tokens = await ref.read(parentApiProvider).login(email: email.trim(), password: password);
    await _signIn(tokens);
  }

  Future<void> register(String email, String password, String displayName) async {
    final tokens = await ref
        .read(parentApiProvider)
        .register(email: email.trim(), password: password, displayName: displayName.trim());
    await _signIn(tokens);
  }

  Future<void> logout() async {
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

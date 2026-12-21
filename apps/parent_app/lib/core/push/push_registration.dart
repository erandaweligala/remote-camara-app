import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';

import '../parent_api.dart';
import '../providers.dart';

enum PushEnableResult { enabled, permissionDenied, unavailable }

/// Alerts on this phone: on only when the parent turns them on, and removed from the server at sign-out.
/// State is whether this phone is registered.
final pushRegistrationProvider = AsyncNotifierProvider<PushRegistration, bool>(PushRegistration.new);

/// What the server says about alerts (null while loading or when it could not be reached).
final pushStatusProvider = FutureProvider.autoDispose<PushStatus?>((ref) async {
  try {
    return await ref.watch(parentApiProvider).pushStatus();
  } on ApiException {
    return null;
  }
});

class PushRegistration extends AsyncNotifier<bool> {
  static const tokenKey = 'parent.pushToken';
  StreamSubscription<String>? _refreshes;

  KeyValueStore get _store => ref.read(keyValueStoreProvider);

  @override
  Future<bool> build() async {
    ref.onDispose(() => _refreshes?.cancel());
    final registered = await _store.read(tokenKey) != null;
    if (registered) _followRefreshes();
    return registered;
  }

  Future<PushEnableResult> enable() async {
    final messaging = ref.read(pushMessagingProvider);
    if (!messaging.supported) return PushEnableResult.unavailable;
    if (!await messaging.requestPermission()) return PushEnableResult.permissionDenied;
    final token = await messaging.token();
    if (token == null) return PushEnableResult.unavailable;
    await ref.read(parentApiProvider).registerPushToken(token);
    await _store.write(tokenKey, token);
    _followRefreshes();
    state = const AsyncData(true);
    ref.invalidate(pushStatusProvider);
    return PushEnableResult.enabled;
  }

  /// Removes this phone from the server, then forgets the token locally even if the server was unreachable.
  Future<void> disable() async {
    final token = await _store.read(tokenKey);
    // Stop following token refreshes; no need to wait for the platform to confirm.
    unawaited(_refreshes?.cancel());
    _refreshes = null;
    if (token != null) {
      try {
        await ref.read(parentApiProvider).unregisterPushToken(token);
      } on ApiException {
        // A stale token is dropped by the server when FCM reports it as unregistered.
      }
    }
    try {
      await ref.read(pushMessagingProvider).deleteToken();
    } on Object {
      // Nothing more to do: the token is no longer kept or sent anywhere by this app.
    }
    await _store.delete(tokenKey);
    state = const AsyncData(false);
    ref.invalidate(pushStatusProvider);
  }

  void _followRefreshes() {
    _refreshes ??= ref.read(pushMessagingProvider).tokenRefreshes.listen((token) async {
      final api = ref.read(parentApiProvider);
      try {
        final previous = await _store.read(tokenKey);
        await api.registerPushToken(token);
        await _store.write(tokenKey, token);
        if (previous != null && previous != token) await api.unregisterPushToken(previous);
      } on ApiException {
        // Retried with the next refresh or when alerts are turned on again.
      }
    });
  }
}

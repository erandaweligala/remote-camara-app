import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// The phone's push channel. Alerts only work in a build made with a Firebase project
/// (FIREBASE_* dart-defines); any other build says so instead of pretending to deliver alerts.
abstract interface class PushMessaging {
  /// Whether this build of the app can receive alerts at all.
  bool get supported;

  /// Shows the system permission dialog where needed (Android 13+). Never bypassed.
  Future<bool> requestPermission();

  Future<String?> token();

  Stream<String> get tokenRefreshes;

  Future<void> deleteToken();
}

class DisabledPushMessaging implements PushMessaging {
  const DisabledPushMessaging();

  @override
  bool get supported => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<String?> token() async => null;

  @override
  Stream<String> get tokenRefreshes => const Stream.empty();

  @override
  Future<void> deleteToken() async {}
}

/// Firebase settings for this build, from `--dart-define`s; nothing secret, but kept out of the repository.
class FirebaseSettings {
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

  static bool get configured => [apiKey, appId, senderId, projectId].every((v) => v.isNotEmpty);

  static FirebaseOptions get options =>
      const FirebaseOptions(apiKey: apiKey, appId: appId, messagingSenderId: senderId, projectId: projectId);
}

/// Starts Firebase when this build is configured for it; returns the push channel to use.
Future<PushMessaging> initPushMessaging() async {
  if (!FirebaseSettings.configured || defaultTargetPlatform != TargetPlatform.android) {
    return const DisabledPushMessaging();
  }
  try {
    await Firebase.initializeApp(options: FirebaseSettings.options);
    return FirebasePushMessaging(FirebaseMessaging.instance);
  } on Object catch (e) {
    debugPrint('Push alerts unavailable: ${e.runtimeType}');
    return const DisabledPushMessaging();
  }
}

/// Uses FCM registration tokens, which the backend's HTTP v1 sender targets. firebase_messaging 17 marks the
/// token API deprecated in favour of installation-ID registration; moving to that needs a matching server change.
// ignore_for_file: deprecated_member_use
class FirebasePushMessaging implements PushMessaging {
  FirebasePushMessaging(this._messaging);

  final FirebaseMessaging _messaging;

  @override
  bool get supported => true;

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> token() => _messaging.getToken();

  @override
  Stream<String> get tokenRefreshes => _messaging.onTokenRefresh;

  @override
  Future<void> deleteToken() => _messaging.deleteToken();
}

import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size;
import 'package:fs_core/fs_core.dart';
import 'package:parent_app/app.dart';
import 'package:parent_app/core/live_events.dart';
import 'package:parent_app/core/parent_api.dart';
import 'package:parent_app/core/providers.dart';
import 'package:parent_app/core/push/push_messaging.dart';

/// In-memory backend for widget tests. Does not pretend to be a device capability.
class FakeParentApi implements ParentApi {
  final users = <String, String>{}; // email -> password
  Family? family;
  final devices = <Device>[];
  int _ids = 0;
  String _id(String p) => '$p-${_ids++}';

  bool emailVerified = true;
  bool mfaEnabled = false;

  /// When true, sensitive calls fail with STEP_UP_REQUIRED until [stepUp] succeeds.
  bool stepUpRequired = false;
  int stepUps = 0;
  final emailCodesSent = <int>[];
  static const validTotp = '123456';
  static const challenge = 'fsm_challenge';
  static const recoveryCodes = ['AAAA-BBBB-CCCC', 'DDDD-EEEE-FFFF'];

  void _requireStepUp() {
    if (stepUpRequired) {
      throw const ApiException(statusCode: 403, code: ApiErrorCodes.stepUpRequired, message: 'Please confirm');
    }
  }

  /// Device that "redeems" the next pairing code the first time devices are listed after it.
  Device? deviceToAppearOnNextPoll;

  TokenPair _tokens() => TokenPair(
    accessToken: 'access-${_ids++}',
    accessTokenExpiresAt: clock.now().add(const Duration(minutes: 15)),
    refreshToken: 'refresh-${_ids++}',
    refreshTokenExpiresAt: clock.now().add(const Duration(days: 30)),
  );

  @override
  Future<TokenPair> register({required String email, required String password, required String displayName}) async {
    users[email] = password;
    return _tokens();
  }

  @override
  Future<LoginResult> login({required String email, required String password}) async {
    if (users[email] != password) {
      throw const ApiException(statusCode: 401, code: 'INVALID_CREDENTIALS', message: 'Invalid email or password');
    }
    if (mfaEnabled) {
      return LoginMfaRequired(challengeToken: challenge, expiresAt: clock.now().add(const Duration(minutes: 5)));
    }
    return LoginAuthenticated(_tokens());
  }

  @override
  Future<TokenPair> verifyMfa({required String challengeToken, required String code}) async {
    if (challengeToken != challenge) {
      throw const ApiException(statusCode: 401, code: ApiErrorCodes.mfaChallengeInvalid, message: 'Sign-in expired');
    }
    if (code != validTotp && !recoveryCodes.contains(code.toUpperCase())) {
      throw const ApiException(statusCode: 401, code: ApiErrorCodes.mfaCodeInvalid, message: "That code didn't work");
    }
    return _tokens();
  }

  @override
  Future<AccessToken> stepUp({String? password, String? code}) async {
    final ok = mfaEnabled ? code == validTotp : users.values.contains(password);
    if (!ok) {
      throw const ApiException(statusCode: 401, code: 'INVALID_CREDENTIALS', message: 'Incorrect password');
    }
    stepUps++;
    stepUpRequired = false;
    return AccessToken(token: 'stepped-up', expiresAt: clock.now().add(const Duration(minutes: 15)));
  }

  @override
  Future<void> sendEmailVerification() async => emailCodesSent.add(emailCodesSent.length);

  @override
  Future<void> verifyEmail(String code) async {
    if (code != '654321') {
      throw const ApiException(statusCode: 400, code: 'VERIFICATION_CODE_INVALID', message: 'That code is wrong');
    }
    emailVerified = true;
  }

  @override
  Future<TotpSetup> startTotpSetup() async {
    _requireStepUp();
    return const TotpSetup(secret: 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP', otpauthUri: 'otpauth://totp/x?secret=JBSW');
  }

  @override
  Future<List<String>> confirmTotpSetup(String code) async {
    if (code != validTotp) {
      throw const ApiException(statusCode: 401, code: ApiErrorCodes.mfaCodeInvalid, message: "That code didn't match");
    }
    mfaEnabled = true;
    return recoveryCodes;
  }

  @override
  Future<void> disableMfa() async {
    _requireStepUp();
    mfaEnabled = false;
  }

  @override
  Future<List<String>> regenerateRecoveryCodes() async {
    _requireStepUp();
    return recoveryCodes;
  }

  @override
  Future<void> logout(String refreshToken) async {}

  final rules = <String, DeviceRules>{};
  final ruleWrites = <String>[];

  @override
  Future<DeviceRules> getRules(String deviceId) async =>
      rules[deviceId] ?? DeviceRules(deviceId: deviceId, version: '0-0');

  @override
  Future<DeviceRules> setScreenTime(String deviceId, {required bool enabled, required int dailyLimitMinutes}) async {
    ruleWrites.add('screen-time');
    final r = await getRules(deviceId);
    return rules[deviceId] = DeviceRules(
      deviceId: deviceId,
      paused: r.paused,
      screenTime: ScreenTimeLimit(enabled: enabled, dailyLimitMinutes: dailyLimitMinutes),
      downtimeEnabled: r.downtimeEnabled,
      windows: r.windows,
      version: '${ruleWrites.length}',
    );
  }

  @override
  Future<DeviceRules> setDowntime(
    String deviceId, {
    required bool enabled,
    required List<DowntimeWindow> windows,
  }) async {
    ruleWrites.add('downtime');
    final r = await getRules(deviceId);
    return rules[deviceId] = DeviceRules(
      deviceId: deviceId,
      paused: r.paused,
      screenTime: r.screenTime,
      downtimeEnabled: enabled,
      windows: windows,
      version: '${ruleWrites.length}',
    );
  }

  final usage = <String, UsageSummary>{};
  int usageReads = 0;

  @override
  Future<UsageSummary> getUsage(String deviceId) async {
    usageReads++;
    final u = usage[deviceId];
    if (u == null) throw const ApiException(statusCode: 409, code: 'CAPABILITY_NOT_SHARED', message: 'Not shared');
    return u;
  }

  bool pushAvailable = true;
  final pushTokens = <String>{};

  @override
  Future<PushStatus> pushStatus() async =>
      PushStatus(available: pushAvailable, registeredInstallations: pushTokens.length);

  @override
  Future<void> registerPushToken(String token, {String platform = 'ANDROID'}) async {
    if (!pushAvailable) {
      throw const ApiException(statusCode: 409, code: 'PUSH_UNAVAILABLE', message: 'Alerts are not available');
    }
    pushTokens.add(token);
  }

  @override
  Future<void> unregisterPushToken(String token) async => pushTokens.remove(token);

  @override
  Future<Me> me() async =>
      Me(id: 'u1', email: 'p@example.com', displayName: 'Pat', emailVerified: emailVerified, mfaEnabled: mfaEnabled);

  @override
  Future<List<FamilySummary>> listFamilies() async =>
      family == null ? [] : [FamilySummary(id: family!.id, name: family!.name)];

  @override
  Future<Family> getFamily(String familyId) async => family!;

  @override
  Future<Family> createFamily(String name) async {
    family = Family(
      id: _id('f'),
      name: name,
      members: const [FamilyMember(id: 'm-parent', displayName: 'Pat', role: MemberRole.parent)],
    );
    return family!;
  }

  @override
  Future<FamilyMember> createChild(String familyId, String displayName) async {
    final child = FamilyMember(id: _id('c'), displayName: displayName, role: MemberRole.childProfile);
    family = Family(id: family!.id, name: family!.name, members: [...family!.members, child]);
    return child;
  }

  @override
  Future<List<Device>> listDevices(String familyId) async {
    final next = deviceToAppearOnNextPoll;
    if (next != null && lastPairing != null) {
      devices.add(next);
      deviceToAppearOnNextPoll = null;
    }
    return devices.where((d) => d.status != DeviceStatus.revoked).toList();
  }

  @override
  Future<Device> getDevice(String deviceId) async => devices.firstWhere((d) => d.id == deviceId);

  @override
  Future<Device> confirmDevice(String deviceId) async => _replace(deviceId, DeviceStatus.active);

  @override
  Future<void> unlinkDevice(String deviceId) async => _replace(deviceId, DeviceStatus.revoked);

  PairingRequestCreated? lastPairing;

  @override
  Future<PairingRequestCreated> createPairingRequest(
    String familyId,
    String childProfileId,
    List<Capability> capabilities,
  ) async {
    if (!emailVerified) {
      throw const ApiException(
        statusCode: 403,
        code: ApiErrorCodes.emailNotVerified,
        message: 'Verify your email address first',
      );
    }
    _requireStepUp();
    lastPairing = PairingRequestCreated(
      pairingRequestId: _id('pr'),
      pairingCode: 'AB12-CD34-EF56',
      qrPayload: 'familysafety://pair?code=AB12-CD34-EF56',
      expiresAt: clock.now().add(const Duration(minutes: 5)),
      requestedCapabilities: capabilities,
    );
    return lastPairing!;
  }

  Device _replace(String id, DeviceStatus status) {
    final i = devices.indexWhere((d) => d.id == id);
    final d = devices[i];
    devices[i] = copyDevice(
      d,
      status: status,
      confirmedAt: status == DeviceStatus.active ? clock.now() : d.confirmedAt,
    );
    return devices[i];
  }

  /// What the backend would hold after the device reported (or the child paused sharing).
  void updateDevice(String id, Device Function(Device) change) {
    final i = devices.indexWhere((d) => d.id == id);
    devices[i] = change(devices[i]);
  }
}

Device copyDevice(
  Device d, {
  DeviceStatus? status,
  DateTime? confirmedAt,
  DateTime? lastSeenAt,
  bool? online,
  bool? live,
  bool? backgroundReporting,
  BatteryReading? battery,
  NetworkReading? network,
  List<CapabilityStatus>? capabilities,
  bool clearReadings = false,
}) => Device(
  id: d.id,
  familyId: d.familyId,
  childProfileId: d.childProfileId,
  platform: d.platform,
  deviceName: d.deviceName,
  deviceModel: d.deviceModel,
  appVersion: d.appVersion,
  status: status ?? d.status,
  lastSeenAt: lastSeenAt ?? d.lastSeenAt,
  createdAt: d.createdAt,
  confirmedAt: confirmedAt ?? d.confirmedAt,
  online: online ?? d.online,
  live: live ?? online ?? d.live,
  backgroundReporting: backgroundReporting ?? d.backgroundReporting,
  battery: clearReadings ? null : battery ?? d.battery,
  network: clearReadings ? null : network ?? d.network,
  capabilities: capabilities ?? d.capabilities,
);

/// Server side of `/ws` for widget tests: answers AUTH / SUBSCRIBE / PING like the backend and lets a test push
/// events or drop the connection.
class FakeLiveServer {
  final sockets = <FakeLiveSocket>[];
  final received = <Map<String, dynamic>>[];
  bool reachable = true;

  Future<LiveSocket> connect(Uri uri) async {
    if (!reachable) throw StateError('unreachable');
    final s = FakeLiveSocket(this);
    sockets.add(s);
    return s;
  }

  FakeLiveSocket get current => sockets.lastWhere((s) => !s.closed);

  void push(Map<String, dynamic> message) => current.deliver(jsonEncode(message));

  void event(String type, {required String familyId, String? deviceId, Map<String, dynamic> payload = const {}}) =>
      push({
        'eventId': 'e-${DateTime.now().microsecondsSinceEpoch}-${sockets.length}',
        'type': type,
        'occurredAt': clock.now().toUtc().toIso8601String(),
        'familyId': familyId,
        'deviceId': ?deviceId,
        'payload': payload,
      });

  void dropAll({int code = 1006}) {
    for (final s in sockets.where((s) => !s.closed).toList()) {
      s.serverClose(code);
    }
  }
}

class FakeLiveSocket implements LiveSocket {
  FakeLiveSocket(this.server);

  final FakeLiveServer server;
  final _controller = StreamController<String>();
  bool closed = false;
  @override
  int? closeCode;

  @override
  Stream<String> get messages => _controller.stream;

  void deliver(String message) => _controller.add(message);

  @override
  void send(String message) {
    final m = jsonDecode(message) as Map<String, dynamic>;
    server.received.add(m);
    final reply = switch (m['type']) {
      'AUTH' => {'type': 'AUTH_OK', 'expiresAt': clock.now().add(const Duration(minutes: 15)).toIso8601String()},
      'SUBSCRIBE' => {'type': 'SUBSCRIBED', 'familyId': m['familyId']},
      'PING' => {'type': 'PONG'},
      _ => null,
    };
    if (reply != null) scheduleMicrotask(() => closed ? null : deliver(jsonEncode(reply)));
  }

  void serverClose(int code) {
    closeCode = code;
    closed = true;
    _controller.close();
  }

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    unawaited(_controller.close());
  }
}

Device pendingDevice({required String familyId, required String childId, String id = 'd-1'}) => Device(
  id: id,
  familyId: familyId,
  childProfileId: childId,
  platform: 'ANDROID',
  deviceName: "Sam's phone",
  deviceModel: 'Pixel 9',
  status: DeviceStatus.pendingConfirmation,
  lastSeenAt: clock.now(),
);

class FakePushMessaging implements PushMessaging {
  FakePushMessaging({this.supported = true});

  @override
  final bool supported;
  bool grant = true;
  int permissionRequests = 0;
  String current = 'fcm-token-1';
  bool deleted = false;
  final refreshes = StreamController<String>.broadcast();

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return grant;
  }

  @override
  Future<String?> token() async => current;

  @override
  Stream<String> get tokenRefreshes => refreshes.stream;

  @override
  Future<void> deleteToken() async => deleted = true;
}

/// Pumps the real app wired to [api]. [signedIn] pre-populates a stored session.
Future<InMemoryKeyValueStore> pumpApp(
  WidgetTester tester,
  FakeParentApi api, {
  bool signedIn = false,
  FakeLiveServer? live,
  PushMessaging push = const DisabledPushMessaging(),
}) async {
  final server = live ?? FakeLiveServer();
  // Phone-sized viewport (412x915 logical), like a typical Android handset.
  tester.view.physicalSize = const Size(1236, 2745);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final store = InMemoryKeyValueStore();
  if (signedIn) {
    store.values['parent.accessToken'] = 'access';
    store.values['parent.refreshToken'] = 'refresh';
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        keyValueStoreProvider.overrideWithValue(store),
        parentApiProvider.overrideWithValue(api),
        liveSocketConnectorProvider.overrideWithValue(server.connect),
        pushMessagingProvider.overrideWithValue(push),
      ],
      child: const ParentApp(),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

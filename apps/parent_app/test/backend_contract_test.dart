// Runs the app's real HTTP client and models against a live backend. Skipped unless FS_E2E_BASE_URL is set.
// The verification email is read from Mailpit (docs/runbook.md):
//   FS_E2E_BASE_URL=http://localhost:8080 FS_E2E_MAILPIT_URL=http://localhost:8025 \
//     flutter test test/backend_contract_test.dart
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fs_core/fs_core.dart';

import 'package:parent_app/core/auth_interceptor.dart';
import 'package:parent_app/core/live_events.dart';
import 'package:parent_app/core/parent_api.dart';
import 'package:parent_app/core/token_store.dart';

void main() {
  final baseUrl = Platform.environment['FS_E2E_BASE_URL'];
  final mailpitUrl = Platform.environment['FS_E2E_MAILPIT_URL'] ?? 'http://localhost:8025';

  /// Latest 6-digit verification code Mailpit received for [email].
  Future<String> verificationCodeFor(String email) async {
    final mailpit = Dio(BaseOptions(baseUrl: mailpitUrl));
    for (var i = 0; i < 20; i++) {
      final search = await mailpit.get<Map<String, dynamic>>('/api/v1/search', queryParameters: {'query': 'to:$email'});
      final messages = search.data!['messages'] as List<dynamic>;
      if (messages.isNotEmpty) {
        final id = (messages.first as Map<String, dynamic>)['ID'];
        final msg = await mailpit.get<Map<String, dynamic>>('/api/v1/message/$id');
        return RegExp(r'\b(\d{6})\b').firstMatch(msg.data!['Text'] as String)!.group(1)!;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw StateError('no verification email for $email');
  }

  test('parent + device pairing contract', () async {
    final config = ApiConfig(baseUrl: baseUrl!);
    final tokens = TokenStore(InMemoryKeyValueStore());
    final dio = createDio(config);
    dio.interceptors.add(
      AuthInterceptor(tokens: tokens, dio: dio, refreshDio: createDio(config), onSessionExpired: () {}),
    );
    final api = HttpParentApi(dio);

    final email = 'e2e-${DateTime.now().microsecondsSinceEpoch}@example.test';
    await tokens.save(await api.register(email: email, password: 'correct-horse-battery', displayName: 'E2E'));
    expect((await api.me()).email, email);
    expect((await api.me()).emailVerified, isFalse);

    // A second sign-in on an account without MFA is authenticated straight away.
    final login = await api.login(email: email, password: 'correct-horse-battery');
    expect(login, isA<LoginAuthenticated>());
    await tokens.save((login as LoginAuthenticated).tokens);

    await api.verifyEmail(await verificationCodeFor(email));
    expect((await api.me()).emailVerified, isTrue);

    // Pairing needs a recent sign-in; the step-up endpoint takes the password for non-MFA accounts.
    final access = await api.stepUp(password: 'correct-horse-battery');
    await tokens.saveAccessToken(access.token);

    final family = await api.createFamily('Contract Family');
    final child = await api.createChild(family.id, 'Sam');
    expect((await api.getFamily(family.id)).children.single.id, child.id);

    final req = await api.createPairingRequest(family.id, child.id, [
      Capability.deviceStatus,
      Capability.appUsage,
      Capability.screenTimeRules,
      Capability.location,
    ]);
    expect(pairingCodeFromScan(req.qrPayload), req.pairingCode);

    // Device side, using the same wire format as the child app.
    final device = createDio(config);
    final preview = PairingPreview.fromJson(
      (await device.post<Map<String, dynamic>>('/pairing/preview', data: {'pairingCode': req.pairingCode})).data!,
    );
    expect(preview.familyName, 'Contract Family');
    expect(preview.requestedCapabilities, [
      Capability.deviceStatus,
      Capability.appUsage,
      Capability.screenTimeRules,
      Capability.location,
    ]);

    final redeemed = PairingRedeemed.fromJson(
      (await device.post<Map<String, dynamic>>(
        '/devices/pair',
        data: {
          'pairingCode': req.pairingCode,
          'platform': 'ANDROID',
          'deviceName': "Sam's phone",
          'deviceModel': 'Pixel',
        },
      )).data!,
    );
    expect(redeemed.status, DeviceStatus.pendingConfirmation);

    final pending = await api.listDevices(family.id);
    expect(pending.single.status, DeviceStatus.pendingConfirmation);
    expect((await api.confirmDevice(redeemed.deviceId)).status, DeviceStatus.active);

    final self = Device.fromJson(
      (await device.get<Map<String, dynamic>>(
        '/devices/${redeemed.deviceId}',
        options: Options(headers: {'Authorization': 'Bearer ${redeemed.deviceCredential}'}),
      )).data!,
    );
    expect(self.status, DeviceStatus.active);
    expect(self.stateOf(Capability.deviceStatus), CapabilityState.offline);

    // Live updates: the parent follows the family over /ws while the device reports its status.
    final live = LiveEventsClient(
      uri: config.liveEventsUri,
      connector: connectWebSocket,
      accessToken: () async {
        await api.me();
        return tokens.accessToken();
      },
    );
    final events = <FamilyLiveEvent>[];
    final sub = live.events.listen(events.add);
    final subscribed = live.resyncs.first;
    live.follow(family.id);
    await subscribed.timeout(const Duration(seconds: 10));

    final deviceAuth = Options(headers: {'Authorization': 'Bearer ${redeemed.deviceCredential}'});
    final reported = DeviceLiveStatus.fromJson(
      (await device.post<Map<String, dynamic>>(
        '/devices/${redeemed.deviceId}/telemetry',
        data: {'batteryPercent': 64, 'charging': false, 'networkType': 'CELLULAR'},
        options: deviceAuth,
      )).data!,
    );
    expect(reported.online, isTrue);
    expect(reported.heartbeatInterval, const Duration(seconds: 60));

    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!events.any((e) => e.type == 'BATTERY_UPDATED') && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(events.map((e) => e.type), containsAll(['DEVICE_ONLINE', 'BATTERY_UPDATED']));
    expect(events.every((e) => e.deviceId == redeemed.deviceId), isTrue);

    final seen = (await api.listDevices(family.id)).single;
    expect(isLive(seen), isTrue);
    expect(seen.battery!.percent, 64);
    expect(seen.network!.type, NetworkType.cellular);

    // Background check-ins: the child turns them on, the parent sees the mode.
    final background = DeviceLiveStatus.fromJson(
      (await device.put<Map<String, dynamic>>(
        '/devices/${redeemed.deviceId}/background-reporting',
        data: {'enabled': true},
        options: deviceAuth,
      )).data!,
    );
    expect(background.backgroundReporting, isTrue);
    expect(background.backgroundInterval, const Duration(minutes: 15));
    expect((await api.getDevice(redeemed.deviceId)).backgroundReporting, isTrue);

    // App usage: nothing until the phone reports Usage Access; then daily totals for whole local days.
    expect((await api.getUsage(redeemed.deviceId)).state, CapabilityState.permissionRequired);
    final now = DateTime.now();
    await device.post<void>(
      '/devices/${redeemed.deviceId}/usage/daily',
      data: {
        'timezone': 'UTC',
        'days': [
          {
            'date': isoDate(now.toUtc()),
            'apps': [
              {'packageName': 'com.example.video', 'label': 'Video', 'foregroundSeconds': 1800},
            ],
          },
        ],
      },
      options: deviceAuth,
    );
    final usage = await api.getUsage(redeemed.deviceId);
    expect(usage.state, CapabilityState.available);
    expect(usage.days.single.totalSeconds, 1800);
    expect(usage.days.single.apps.single.label, 'Video');

    // Screen-time rules: set by the parent, read by the phone.
    await api.setScreenTime(redeemed.deviceId, enabled: true, dailyLimitMinutes: 90);
    await api.setDowntime(
      redeemed.deviceId,
      enabled: true,
      windows: const [DowntimeWindow(dayOfWeek: 1, start: 21 * 60, end: 7 * 60)],
    );
    final phoneRules = DeviceRules.fromJson(
      (await device.get<Map<String, dynamic>>('/devices/${redeemed.deviceId}/rules', options: deviceAuth)).data!,
    );
    expect(phoneRules.activeLimitMinutes, 90);
    expect(phoneRules.windows.single.label, 'Mon 21:00 – 07:00 (next day)');
    expect(phoneRules.paused, isFalse);

    // Alerts: the server says whether push is available; registering is idempotent and reversible.
    expect((await api.pushStatus()).registeredInstallations, 0);
    await api.registerPushToken('contract-test-token');
    await api.registerPushToken('contract-test-token');
    expect((await api.pushStatus()).registeredInstallations, 1);
    await api.unregisterPushToken('contract-test-token');
    expect((await api.pushStatus()).registeredInstallations, 0);

    // The child pauses status sharing: the parent sees the pause and no readings (background stops too).
    await device.put<void>(
      '/devices/${redeemed.deviceId}/sharing',
      data: {'capability': 'DEVICE_STATUS', 'paused': true},
      options: deviceAuth,
    );
    final paused = await api.getDevice(redeemed.deviceId);
    expect(paused.stateOf(Capability.deviceStatus), CapabilityState.pausedByChild);
    expect(paused.battery, isNull);
    expect(paused.backgroundReporting, isFalse);
    await sub.cancel();
    await live.dispose();

    await api.unlinkDevice(redeemed.deviceId);
    await expectLater(
      guardApi(
        () => device.get<void>(
          '/devices/${redeemed.deviceId}',
          options: Options(headers: {'Authorization': 'Bearer ${redeemed.deviceCredential}'}),
        ),
      ),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
    );

    // Expired access token path: force a refresh through the interceptor.
    await tokens.save(
      TokenPair(
        accessToken: 'expired.invalid.token',
        accessTokenExpiresAt: DateTime.now(),
        refreshToken: (await tokens.refreshToken())!,
        refreshTokenExpiresAt: DateTime.now().add(const Duration(days: 1)),
      ),
    );
    expect((await api.me()).email, email);
  }, skip: baseUrl == null ? 'set FS_E2E_BASE_URL to run against a live backend' : null);
}

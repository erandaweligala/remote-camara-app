// Runs the app's real HTTP client and models against a live backend. Skipped unless FS_E2E_BASE_URL is set:
//   FS_E2E_BASE_URL=http://localhost:8080 flutter test test/backend_contract_test.dart
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fs_core/fs_core.dart';
import 'package:parent_app/core/auth_interceptor.dart';
import 'package:parent_app/core/parent_api.dart';
import 'package:parent_app/core/token_store.dart';

void main() {
  final baseUrl = Platform.environment['FS_E2E_BASE_URL'];

  test('parent + device pairing contract', () async {
    final config = ApiConfig(baseUrl: baseUrl!);
    final tokens = TokenStore(InMemoryKeyValueStore());
    final dio = createDio(config);
    dio.interceptors.add(AuthInterceptor(tokens: tokens, dio: dio, refreshDio: createDio(config), onSessionExpired: () {}));
    final api = HttpParentApi(dio);

    final email = 'e2e-${DateTime.now().microsecondsSinceEpoch}@example.test';
    await tokens.save(await api.register(email: email, password: 'correct-horse-battery', displayName: 'E2E'));
    expect((await api.me()).email, email);

    final family = await api.createFamily('Contract Family');
    final child = await api.createChild(family.id, 'Sam');
    expect((await api.getFamily(family.id)).children.single.id, child.id);

    final req = await api.createPairingRequest(family.id, child.id, [Capability.deviceStatus, Capability.location]);
    expect(pairingCodeFromScan(req.qrPayload), req.pairingCode);

    // Device side, using the same wire format as the child app.
    final device = createDio(config);
    final preview = PairingPreview.fromJson(
        (await device.post<Map<String, dynamic>>('/pairing/preview', data: {'pairingCode': req.pairingCode})).data!);
    expect(preview.familyName, 'Contract Family');
    expect(preview.requestedCapabilities, [Capability.deviceStatus, Capability.location]);

    final redeemed = PairingRedeemed.fromJson((await device.post<Map<String, dynamic>>('/devices/pair', data: {
      'pairingCode': req.pairingCode, 'platform': 'ANDROID', 'deviceName': "Sam's phone", 'deviceModel': 'Pixel',
    })).data!);
    expect(redeemed.status, DeviceStatus.pendingConfirmation);

    final pending = await api.listDevices(family.id);
    expect(pending.single.status, DeviceStatus.pendingConfirmation);
    expect((await api.confirmDevice(redeemed.deviceId)).status, DeviceStatus.active);

    final self = Device.fromJson((await device.get<Map<String, dynamic>>('/devices/${redeemed.deviceId}',
            options: Options(headers: {'Authorization': 'Bearer ${redeemed.deviceCredential}'})))
        .data!);
    expect(self.status, DeviceStatus.active);

    await api.unlinkDevice(redeemed.deviceId);
    await expectLater(
      guardApi(() => device.get<void>('/devices/${redeemed.deviceId}',
          options: Options(headers: {'Authorization': 'Bearer ${redeemed.deviceCredential}'}))),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
    );

    // Expired access token path: force a refresh through the interceptor.
    await tokens.save(TokenPair(
      accessToken: 'expired.invalid.token',
      accessTokenExpiresAt: DateTime.now(),
      refreshToken: (await tokens.refreshToken())!,
      refreshTokenExpiresAt: DateTime.now().add(const Duration(days: 1)),
    ));
    expect((await api.me()).email, email);
  }, skip: baseUrl == null ? 'set FS_E2E_BASE_URL to run against a live backend' : null);
}

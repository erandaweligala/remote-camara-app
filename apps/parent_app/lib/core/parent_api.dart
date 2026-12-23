import 'package:dio/dio.dart';
import 'package:fs_core/fs_core.dart';

/// Every backend call the parent app makes. An interface so screens can be tested with a fake.
abstract interface class ParentApi {
  Future<TokenPair> register({required String email, required String password, required String displayName});
  Future<LoginResult> login({required String email, required String password});
  Future<TokenPair> verifyMfa({required String challengeToken, required String code});

  /// Re-authenticates for a sensitive action: [password] when MFA is off, otherwise [code].
  Future<AccessToken> stepUp({String? password, String? code});

  Future<void> sendEmailVerification();
  Future<void> verifyEmail(String code);

  Future<TotpSetup> startTotpSetup();

  /// Returns the one-time recovery codes.
  Future<List<String>> confirmTotpSetup(String code);
  Future<void> disableMfa();
  Future<List<String>> regenerateRecoveryCodes();
  Future<void> logout(String refreshToken);
  Future<Me> me();

  Future<List<FamilySummary>> listFamilies();
  Future<Family> getFamily(String familyId);
  Future<Family> createFamily(String name);
  Future<FamilyMember> createChild(String familyId, String displayName);

  Future<List<Device>> listDevices(String familyId);
  Future<Device> getDevice(String deviceId);
  Future<Device> confirmDevice(String deviceId);
  Future<void> unlinkDevice(String deviceId);

  Future<PairingRequestCreated> createPairingRequest(
    String familyId,
    String childProfileId,
    List<Capability> capabilities,
  );

  /// Daily app usage; the server defaults to the device's last 7 local days.
  Future<UsageSummary> getUsage(String deviceId);

  Future<DeviceRules> getRules(String deviceId);

  Future<DeviceRules> setScreenTime(String deviceId, {required bool enabled, required int dailyLimitMinutes});

  /// Replaces all downtime windows.
  Future<DeviceRules> setDowntime(String deviceId, {required bool enabled, required List<DowntimeWindow> windows});

  Future<PushStatus> pushStatus();
  Future<void> registerPushToken(String token, {String platform = 'ANDROID'});
  Future<void> unregisterPushToken(String token);
}

/// Whether the server can send alerts, and on how many of the parent's installations they are on.
class PushStatus {
  const PushStatus({required this.available, required this.registeredInstallations});

  factory PushStatus.fromJson(Map<String, dynamic> json) => PushStatus(
    available: json['available'] as bool? ?? false,
    registeredInstallations: (json['registeredInstallations'] as num?)?.toInt() ?? 0,
  );

  final bool available;
  final int registeredInstallations;
}

class HttpParentApi implements ParentApi {
  HttpParentApi(this._dio);

  final Dio _dio;

  Future<Map<String, dynamic>> _post(String path, [Object? body]) =>
      guardApi(() async => (await _dio.post<Map<String, dynamic>>(path, data: body)).data ?? const {});

  Future<T> _get<T>(String path) => guardApi(() async => (await _dio.get<T>(path)).data as T);

  @override
  Future<TokenPair> register({required String email, required String password, required String displayName}) async =>
      TokenPair.fromJson(
        await _post('/auth/register', {'email': email, 'password': password, 'displayName': displayName}),
      );

  @override
  Future<LoginResult> login({required String email, required String password}) async =>
      LoginResult.fromJson(await _post('/auth/login', {'email': email, 'password': password}));

  @override
  Future<TokenPair> verifyMfa({required String challengeToken, required String code}) async =>
      TokenPair.fromJson(await _post('/auth/mfa/verify', {'challengeToken': challengeToken, 'code': code}));

  @override
  Future<AccessToken> stepUp({String? password, String? code}) async =>
      AccessToken.fromJson(await _post('/auth/step-up', {'password': ?password, 'code': ?code}));

  @override
  Future<void> sendEmailVerification() => guardApi(() => _dio.post<void>('/auth/email/verification'));

  @override
  Future<void> verifyEmail(String code) => guardApi(() => _dio.post<void>('/auth/email/verify', data: {'code': code}));

  @override
  Future<TotpSetup> startTotpSetup() async => TotpSetup.fromJson(await _post('/auth/mfa/totp/setup'));

  @override
  Future<List<String>> confirmTotpSetup(String code) async =>
      _codes(await _post('/auth/mfa/totp/confirm', {'code': code}));

  @override
  Future<void> disableMfa() => guardApi(() => _dio.post<void>('/auth/mfa/disable'));

  @override
  Future<List<String>> regenerateRecoveryCodes() async => _codes(await _post('/auth/mfa/recovery-codes'));

  static List<String> _codes(Map<String, dynamic> json) => (json['recoveryCodes'] as List).map((e) => '$e').toList();

  @override
  Future<void> logout(String refreshToken) =>
      guardApi(() => _dio.post<void>('/auth/logout', data: {'refreshToken': refreshToken}));

  @override
  Future<Me> me() async => Me.fromJson(await _get<Map<String, dynamic>>('/me'));

  @override
  Future<List<FamilySummary>> listFamilies() async =>
      (await _get<List<dynamic>>('/families')).map((e) => FamilySummary.fromJson(e as Map<String, dynamic>)).toList();

  @override
  Future<Family> getFamily(String familyId) async =>
      Family.fromJson(await _get<Map<String, dynamic>>('/families/$familyId'));

  @override
  Future<Family> createFamily(String name) async => Family.fromJson(await _post('/families', {'name': name}));

  @override
  Future<FamilyMember> createChild(String familyId, String displayName) async =>
      FamilyMember.fromJson(await _post('/families/$familyId/children', {'displayName': displayName}));

  @override
  Future<List<Device>> listDevices(String familyId) async =>
      (await _get<List<dynamic>>('/families/$familyId/devices'))
          .map((e) => Device.fromJson(e as Map<String, dynamic>))
          .toList();

  @override
  Future<Device> getDevice(String deviceId) async =>
      Device.fromJson(await _get<Map<String, dynamic>>('/devices/$deviceId'));

  @override
  Future<Device> confirmDevice(String deviceId) async => Device.fromJson(await _post('/devices/$deviceId/confirm'));

  @override
  Future<void> unlinkDevice(String deviceId) => guardApi(() => _dio.delete<void>('/devices/$deviceId'));

  @override
  Future<PairingRequestCreated> createPairingRequest(
    String familyId,
    String childProfileId,
    List<Capability> capabilities,
  ) async => PairingRequestCreated.fromJson(
    await _post('/families/$familyId/pairing-requests', {
      'childProfileId': childProfileId,
      'capabilities': capabilities.map((c) => c.wireName).toList(),
    }),
  );

  @override
  Future<PushStatus> pushStatus() async => PushStatus.fromJson(await _get<Map<String, dynamic>>('/me/push'));

  @override
  Future<void> registerPushToken(String token, {String platform = 'ANDROID'}) =>
      guardApi(() => _dio.put<void>('/me/push-tokens', data: {'token': token, 'platform': platform}));

  @override
  Future<void> unregisterPushToken(String token) =>
      guardApi(() => _dio.post<void>('/me/push-tokens/unregister', data: {'token': token}));

  @override
  Future<UsageSummary> getUsage(String deviceId) async =>
      UsageSummary.fromJson(await _get<Map<String, dynamic>>('/devices/$deviceId/usage'));

  @override
  Future<DeviceRules> getRules(String deviceId) async =>
      DeviceRules.fromJson(await _get<Map<String, dynamic>>('/devices/$deviceId/rules'));

  @override
  Future<DeviceRules> setScreenTime(String deviceId, {required bool enabled, required int dailyLimitMinutes}) =>
      guardApi(
        () async => DeviceRules.fromJson(
          (await _dio.put<Map<String, dynamic>>(
            '/devices/$deviceId/rules/screen-time',
            data: {'enabled': enabled, 'dailyLimitMinutes': dailyLimitMinutes},
          )).data!,
        ),
      );

  @override
  Future<DeviceRules> setDowntime(String deviceId, {required bool enabled, required List<DowntimeWindow> windows}) =>
      guardApi(
        () async => DeviceRules.fromJson(
          (await _dio.put<Map<String, dynamic>>(
            '/devices/$deviceId/rules/downtime',
            data: {
              'enabled': enabled,
              'windows': [for (final w in windows) w.toJson()],
            },
          )).data!,
        ),
      );
}

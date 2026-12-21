import 'package:dio/dio.dart';
import 'package:fs_core/fs_core.dart';

/// Every backend call the parent app makes. An interface so screens can be tested with a fake.
abstract interface class ParentApi {
  Future<TokenPair> register({required String email, required String password, required String displayName});
  Future<TokenPair> login({required String email, required String password});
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
  Future<TokenPair> login({required String email, required String password}) async =>
      TokenPair.fromJson(await _post('/auth/login', {'email': email, 'password': password}));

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
}

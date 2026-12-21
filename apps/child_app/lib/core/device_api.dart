import 'package:dio/dio.dart';
import 'package:fs_core/fs_core.dart';

/// Backend calls made by the child device. Interface so screens can be tested with a fake.
abstract interface class DeviceApi {
  Future<PairingPreview> preview(String pairingCode);

  Future<PairingRedeemed> redeem({
    required String pairingCode,
    required String deviceName,
    String? deviceModel,
    String? appVersion,
  });

  /// Reads this device's own record using its credential. Throws 401 once the device is unlinked.
  Future<Device> getSelf(String deviceId, String credential);

  Future<void> unlinkSelf(String deviceId, String credential);
}

class HttpDeviceApi implements DeviceApi {
  HttpDeviceApi(this._dio);

  final Dio _dio;

  Options _auth(String credential) => Options(headers: {'Authorization': 'Bearer $credential'});

  @override
  Future<PairingPreview> preview(String pairingCode) => guardApi(
    () async => PairingPreview.fromJson(
      (await _dio.post<Map<String, dynamic>>('/pairing/preview', data: {'pairingCode': pairingCode})).data!,
    ),
  );

  @override
  Future<PairingRedeemed> redeem({
    required String pairingCode,
    required String deviceName,
    String? deviceModel,
    String? appVersion,
  }) => guardApi(
    () async => PairingRedeemed.fromJson(
      (await _dio.post<Map<String, dynamic>>(
        '/devices/pair',
        data: {
          'pairingCode': pairingCode,
          'platform': 'ANDROID',
          'deviceName': deviceName,
          'deviceModel': ?deviceModel,
          'appVersion': ?appVersion,
        },
      )).data!,
    ),
  );

  @override
  Future<Device> getSelf(String deviceId, String credential) => guardApi(
    () async =>
        Device.fromJson((await _dio.get<Map<String, dynamic>>('/devices/$deviceId', options: _auth(credential))).data!),
  );

  @override
  Future<void> unlinkSelf(String deviceId, String credential) =>
      guardApi(() => _dio.delete<void>('/devices/$deviceId', options: _auth(credential)));
}

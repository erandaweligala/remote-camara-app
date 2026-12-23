import 'package:dio/dio.dart';
import 'package:fs_core/fs_core.dart';

import 'status_signals.dart';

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

  /// Sends one battery/network reading; it also counts as a heartbeat. Fails with CAPABILITY_NOT_SHARED (409)
  /// while status sharing is paused.
  Future<DeviceLiveStatus> sendStatus(String deviceId, String credential, StatusReading reading);

  /// The child allows or stops reporting while the app is closed.
  Future<DeviceLiveStatus> setBackgroundReporting(String deviceId, String credential, {required bool enabled});

  /// Daily per-app totals, keyed by local day (midnight). Each day replaces what the server holds for it.
  Future<void> uploadUsage(
    String deviceId,
    String credential, {
    required String timezone,
    required Map<DateTime, List<AppUsage>> days,
  });

  /// Whether the child has granted Android Usage Access.
  Future<void> reportUsageAccess(String deviceId, String credential, {required bool granted});

  /// Daily limit and downtime set by a parent. 409 when the phone was not paired with screen-time rules.
  Future<DeviceRules> getRules(String deviceId, String credential);

  /// The child pauses or resumes sharing a capability.
  Future<DeviceLiveStatus> setSharing(
    String deviceId,
    String credential,
    Capability capability, {
    required bool paused,
  });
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

  @override
  Future<DeviceLiveStatus> sendStatus(String deviceId, String credential, StatusReading reading) => guardApi(
    () async => DeviceLiveStatus.fromJson(
      (await _dio.post<Map<String, dynamic>>(
        '/devices/$deviceId/telemetry',
        options: _auth(credential),
        data: {
          'batteryPercent': reading.batteryPercent,
          'charging': reading.charging,
          'networkType': reading.networkType.wireName,
        },
      )).data!,
    ),
  );

  @override
  Future<DeviceLiveStatus> setBackgroundReporting(String deviceId, String credential, {required bool enabled}) =>
      guardApi(
        () async => DeviceLiveStatus.fromJson(
          (await _dio.put<Map<String, dynamic>>(
            '/devices/$deviceId/background-reporting',
            options: _auth(credential),
            data: {'enabled': enabled},
          )).data!,
        ),
      );

  @override
  Future<void> uploadUsage(
    String deviceId,
    String credential, {
    required String timezone,
    required Map<DateTime, List<AppUsage>> days,
  }) => guardApi(
    () => _dio.post<void>(
      '/devices/$deviceId/usage/daily',
      options: _auth(credential),
      data: {
        'timezone': timezone,
        'days': [
          for (final e in days.entries) {'date': isoDate(e.key), 'apps': e.value.map((a) => a.toJson()).toList()},
        ],
      },
    ),
  );

  @override
  Future<DeviceRules> getRules(String deviceId, String credential) => guardApi(
    () async => DeviceRules.fromJson(
      (await _dio.get<Map<String, dynamic>>('/devices/$deviceId/rules', options: _auth(credential))).data!,
    ),
  );

  @override
  Future<void> reportUsageAccess(String deviceId, String credential, {required bool granted}) => guardApi(
    () => _dio.put<void>('/devices/$deviceId/usage-access', options: _auth(credential), data: {'granted': granted}),
  );

  @override
  Future<DeviceLiveStatus> setSharing(
    String deviceId,
    String credential,
    Capability capability, {
    required bool paused,
  }) => guardApi(
    () async => DeviceLiveStatus.fromJson(
      (await _dio.put<Map<String, dynamic>>(
        '/devices/$deviceId/sharing',
        options: _auth(credential),
        data: {'capability': capability.wireName, 'paused': paused},
      )).data!,
    ),
  );
}

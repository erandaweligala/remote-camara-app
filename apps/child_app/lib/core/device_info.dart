import 'package:device_info_plus/device_info_plus.dart';

/// Model shown to the parent at confirmation so they can recognise the phone.
class DeviceDescription {
  const DeviceDescription({this.model, this.appVersion});

  final String? model;
  final String? appVersion;
}

abstract interface class DeviceInfoSource {
  Future<DeviceDescription> describe();
}

class PlatformDeviceInfoSource implements DeviceInfoSource {
  static const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '0.1.0');

  @override
  Future<DeviceDescription> describe() async {
    try {
      final android = await DeviceInfoPlugin().androidInfo;
      return DeviceDescription(model: '${android.manufacturer} ${android.model}'.trim(), appVersion: appVersion);
    } on Object {
      return const DeviceDescription(appVersion: appVersion);
    }
  }
}

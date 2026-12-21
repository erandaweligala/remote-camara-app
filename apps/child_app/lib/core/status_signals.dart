import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fs_core/fs_core.dart';

/// One battery + network reading taken on this phone. Neither needs a runtime permission on Android.
class StatusReading {
  const StatusReading({required this.batteryPercent, required this.charging, required this.networkType});

  final int batteryPercent;
  final bool charging;
  final NetworkType networkType;
}

/// Source of readings. An interface so the reporter can be tested without a phone.
abstract interface class StatusSignals {
  Future<StatusReading> read();
}

class PlatformStatusSignals implements StatusSignals {
  PlatformStatusSignals({Battery? battery, Connectivity? connectivity})
    : _battery = battery ?? Battery(),
      _connectivity = connectivity ?? Connectivity();

  final Battery _battery;
  final Connectivity _connectivity;

  @override
  Future<StatusReading> read() async {
    final level = await _battery.batteryLevel;
    final state = await _battery.batteryState;
    final networks = await _connectivity.checkConnectivity();
    return StatusReading(
      batteryPercent: level.clamp(0, 100),
      charging: state == BatteryState.charging || state == BatteryState.full,
      networkType: networkTypeOf(networks),
    );
  }
}

/// Picks the connection that carries traffic: Wi-Fi over Ethernet over mobile data.
NetworkType networkTypeOf(List<ConnectivityResult> results) {
  if (results.contains(ConnectivityResult.wifi)) return NetworkType.wifi;
  if (results.contains(ConnectivityResult.ethernet)) return NetworkType.ethernet;
  if (results.contains(ConnectivityResult.mobile)) return NetworkType.cellular;
  if (results.isEmpty || results.every((r) => r == ConnectivityResult.none)) return NetworkType.none;
  return NetworkType.other;
}

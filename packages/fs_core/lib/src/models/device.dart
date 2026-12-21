import '../util/time_format.dart';
import 'capability.dart';

enum DeviceStatus {
  pendingConfirmation('PENDING_CONFIRMATION', 'Waiting for confirmation'),
  active('ACTIVE', 'Active'),
  revoked('REVOKED', 'Unlinked');

  const DeviceStatus(this.wireName, this.label);
  final String wireName;
  final String label;

  static DeviceStatus fromWire(String v) =>
      values.firstWhere((s) => s.wireName == v, orElse: () => DeviceStatus.revoked);
}

class Device {
  const Device({
    required this.id,
    required this.familyId,
    required this.childProfileId,
    required this.platform,
    required this.deviceName,
    required this.status,
    this.deviceModel,
    this.appVersion,
    this.lastSeenAt,
    this.createdAt,
    this.confirmedAt,
    this.online = false,
    this.battery,
    this.network,
    this.capabilities = const [],
  });

  factory Device.fromJson(Map<String, dynamic> json) => Device(
    id: json['id'] as String,
    familyId: json['familyId'] as String,
    childProfileId: json['childProfileId'] as String,
    platform: json['platform'] as String,
    deviceName: json['deviceName'] as String,
    deviceModel: json['deviceModel'] as String?,
    appVersion: json['appVersion'] as String?,
    status: DeviceStatus.fromWire(json['status'] as String),
    lastSeenAt: _date(json['lastSeenAt']),
    createdAt: _date(json['createdAt']),
    confirmedAt: _date(json['confirmedAt']),
    online: json['online'] as bool? ?? false,
    battery: BatteryReading.fromJsonOrNull(json['battery']),
    network: NetworkReading.fromJsonOrNull(json['network']),
    capabilities: CapabilityStatus.listFromJson(json['capabilities']),
  );

  final String id;
  final String familyId;
  final String childProfileId;
  final String platform;
  final String deviceName;
  final String? deviceModel;
  final String? appVersion;
  final DeviceStatus status;
  final DateTime? lastSeenAt;
  final DateTime? createdAt;
  final DateTime? confirmedAt;

  /// Server's view when this was fetched; combine with [lastSeenAt] (see `isLive`) before showing "Online".
  final bool online;
  final BatteryReading? battery;
  final NetworkReading? network;

  /// Capabilities the child agreed to at pairing, with their current state.
  final List<CapabilityStatus> capabilities;

  CapabilityState? stateOf(Capability c) => capabilityState(capabilities, c);

  static DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);
}

DateTime? _parseDate(Object? v) => v == null ? null : DateTime.parse(v as String);

CapabilityState? capabilityState(List<CapabilityStatus> list, Capability c) {
  for (final s in list) {
    if (s.capability == c) return s.state;
  }
  return null;
}

enum NetworkType {
  wifi('WIFI', 'Wi-Fi'),
  cellular('CELLULAR', 'Mobile data'),
  ethernet('ETHERNET', 'Ethernet'),
  none('NONE', 'No connection'),
  other('OTHER', 'Other network');

  const NetworkType(this.wireName, this.label);
  final String wireName;
  final String label;

  static NetworkType fromWire(Object? v) => values.firstWhere((t) => t.wireName == v, orElse: () => NetworkType.other);
}

class BatteryReading {
  const BatteryReading({required this.percent, required this.charging, required this.recordedAt});

  static BatteryReading? fromJsonOrNull(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    return BatteryReading(
      percent: (json['percent'] as num).toInt(),
      charging: json['charging'] as bool? ?? false,
      recordedAt: DateTime.parse(json['recordedAt'] as String),
    );
  }

  final int percent;
  final bool charging;
  final DateTime recordedAt;
}

class NetworkReading {
  const NetworkReading({required this.type, required this.recordedAt});

  static NetworkReading? fromJsonOrNull(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    return NetworkReading(
      type: NetworkType.fromWire(json['type']),
      recordedAt: DateTime.parse(json['recordedAt'] as String),
    );
  }

  final NetworkType type;
  final DateTime recordedAt;
}

class CapabilityStatus {
  const CapabilityStatus(this.capability, this.state);

  final Capability capability;
  final CapabilityState state;

  /// Skips capabilities this app version does not know.
  static List<CapabilityStatus> listFromJson(Object? json) => [
    for (final e in (json as List? ?? const []).cast<Map<String, dynamic>>())
      if (Capability.fromWire('${e['capability']}') case final c?)
        CapabilityStatus(c, CapabilityState.fromWire(e['state'])),
  ];
}

/// `GET /devices/{id}/status`, also returned to the device by heartbeat, telemetry and sharing calls.
class DeviceLiveStatus {
  const DeviceLiveStatus({
    required this.deviceId,
    required this.online,
    required this.capabilities,
    this.lastSeenAt,
    this.battery,
    this.network,
    this.heartbeatInterval = const Duration(seconds: 60),
    this.offlineAfter = const Duration(minutes: 3),
  });

  factory DeviceLiveStatus.fromJson(Map<String, dynamic> json) => DeviceLiveStatus(
    deviceId: json['deviceId'] as String,
    online: json['online'] as bool? ?? false,
    lastSeenAt: _parseDate(json['lastSeenAt']),
    battery: BatteryReading.fromJsonOrNull(json['battery']),
    network: NetworkReading.fromJsonOrNull(json['network']),
    capabilities: CapabilityStatus.listFromJson(json['capabilities']),
    heartbeatInterval: Duration(seconds: (json['heartbeatIntervalSeconds'] as num?)?.toInt() ?? 60),
    offlineAfter: Duration(seconds: (json['offlineAfterSeconds'] as num?)?.toInt() ?? 180),
  );

  final String deviceId;
  final bool online;
  final DateTime? lastSeenAt;
  final BatteryReading? battery;
  final NetworkReading? network;
  final List<CapabilityStatus> capabilities;
  final Duration heartbeatInterval;
  final Duration offlineAfter;

  CapabilityState? stateOf(Capability c) => capabilityState(capabilities, c);
}

/// A live device is one the server called online whose last contact is still recent (spec §9.4: never show
/// "Live" for stale data, even if the screen has not been refreshed).
bool isLive(Device d, {Duration offlineAfter = const Duration(minutes: 3), DateTime? now}) =>
    d.status == DeviceStatus.active && d.online && !isStale(d.lastSeenAt, threshold: offlineAfter, now: now);

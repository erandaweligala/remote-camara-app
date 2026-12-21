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

  static DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);
}

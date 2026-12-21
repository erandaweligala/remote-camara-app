/// Event envelope pushed over `/ws` (spec §8). Payloads are minimal; clients re-read the device when needed.
class FamilyLiveEvent {
  const FamilyLiveEvent({
    required this.eventId,
    required this.type,
    required this.familyId,
    required this.occurredAt,
    this.deviceId,
    this.payload = const {},
  });

  static FamilyLiveEvent? tryParse(Map<String, dynamic> json) {
    final id = json['eventId'];
    final family = json['familyId'];
    final occurred = json['occurredAt'];
    if (id is! String || family is! String || occurred is! String) return null;
    return FamilyLiveEvent(
      eventId: id,
      type: '${json['type']}',
      familyId: family,
      deviceId: json['deviceId'] as String?,
      occurredAt: DateTime.parse(occurred),
      payload: (json['payload'] as Map<String, dynamic>?) ?? const {},
    );
  }

  final String eventId;

  /// DEVICE_ONLINE, DEVICE_OFFLINE, BATTERY_UPDATED, DEVICE_STATUS_CHANGED; unknown types are still delivered.
  final String type;
  final String familyId;
  final String? deviceId;
  final DateTime occurredAt;
  final Map<String, dynamic> payload;
}

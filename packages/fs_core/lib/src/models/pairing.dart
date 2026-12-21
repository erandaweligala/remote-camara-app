import 'capability.dart';
import 'device.dart';

class PairingRequestCreated {
  const PairingRequestCreated({
    required this.pairingRequestId,
    required this.pairingCode,
    required this.qrPayload,
    required this.expiresAt,
    required this.requestedCapabilities,
  });

  factory PairingRequestCreated.fromJson(Map<String, dynamic> json) => PairingRequestCreated(
    pairingRequestId: json['pairingRequestId'] as String,
    pairingCode: json['pairingCode'] as String,
    qrPayload: json['qrPayload'] as String,
    expiresAt: DateTime.parse(json['expiresAt'] as String),
    requestedCapabilities: Capability.listFromJson(json['requestedCapabilities']),
  );

  final String pairingRequestId;
  final String pairingCode;
  final String qrPayload;
  final DateTime expiresAt;
  final List<Capability> requestedCapabilities;
}

class PairingPreview {
  const PairingPreview({
    required this.familyName,
    required this.childDisplayName,
    required this.requestedCapabilities,
    required this.expiresAt,
  });

  factory PairingPreview.fromJson(Map<String, dynamic> json) => PairingPreview(
    familyName: json['familyName'] as String,
    childDisplayName: json['childDisplayName'] as String? ?? '',
    requestedCapabilities: Capability.listFromJson(json['requestedCapabilities']),
    expiresAt: DateTime.parse(json['expiresAt'] as String),
  );

  final String familyName;
  final String childDisplayName;
  final List<Capability> requestedCapabilities;
  final DateTime expiresAt;
}

class PairingRedeemed {
  const PairingRedeemed({
    required this.deviceId,
    required this.familyId,
    required this.status,
    required this.deviceCredential,
  });

  factory PairingRedeemed.fromJson(Map<String, dynamic> json) => PairingRedeemed(
    deviceId: json['deviceId'] as String,
    familyId: json['familyId'] as String,
    status: DeviceStatus.fromWire(json['status'] as String),
    deviceCredential: json['deviceCredential'] as String,
  );

  final String deviceId;
  final String familyId;
  final DeviceStatus status;
  final String deviceCredential;
}

/// Extracts a pairing code from a scanned QR payload (`familysafety://pair?code=...`)
/// or returns typed input unchanged. Returns null for unrelated QR codes.
String? pairingCodeFromScan(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri != null && uri.scheme == 'familysafety' && uri.host == 'pair') {
    final code = uri.queryParameters['code'];
    return (code == null || code.isEmpty) ? null : code;
  }
  return null;
}

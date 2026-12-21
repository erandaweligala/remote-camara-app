import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';

import 'background/background_flag.dart';
import 'providers.dart';

/// What this device remembers after pairing. The credential lives only in secure storage.
class PairedDevice {
  const PairedDevice({
    required this.deviceId,
    required this.credential,
    required this.familyName,
    required this.childName,
    required this.capabilities,
  });

  factory PairedDevice.fromJson(Map<String, dynamic> json) => PairedDevice(
    deviceId: json['deviceId'] as String,
    credential: json['credential'] as String,
    familyName: json['familyName'] as String,
    childName: json['childName'] as String,
    capabilities: Capability.listFromJson(json['capabilities']),
  );

  final String deviceId;
  final String credential;
  final String familyName;
  final String childName;
  final List<Capability> capabilities;

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'credential': credential,
    'familyName': familyName,
    'childName': childName,
    'capabilities': capabilities.map((c) => c.wireName).toList(),
  };
}

final childSessionProvider = AsyncNotifierProvider<ChildSession, PairedDevice?>(ChildSession.new);

class ChildSession extends AsyncNotifier<PairedDevice?> {
  static const storageKey = 'child.pairedDevice';
  static const _key = storageKey;

  /// Set when the backend reports this device was unlinked, so the welcome screen can explain why.
  bool wasUnlinkedRemotely = false;

  @override
  Future<PairedDevice?> build() async {
    final raw = await ref.read(keyValueStoreProvider).read(_key);
    if (raw == null) return null;
    try {
      return PairedDevice.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      await ref.read(keyValueStoreProvider).delete(_key);
      return null;
    }
  }

  /// Redeems [code] after the child has reviewed and accepted the request.
  Future<void> pair({required String code, required PairingPreview preview, required String deviceName}) async {
    final info = await ref.read(deviceInfoProvider).describe();
    final redeemed = await ref
        .read(deviceApiProvider)
        .redeem(pairingCode: code, deviceName: deviceName, deviceModel: info.model, appVersion: info.appVersion);
    final device = PairedDevice(
      deviceId: redeemed.deviceId,
      credential: redeemed.deviceCredential,
      familyName: preview.familyName,
      childName: preview.childDisplayName,
      capabilities: preview.requestedCapabilities,
    );
    await ref.read(keyValueStoreProvider).write(_key, jsonEncode(device.toJson()));
    wasUnlinkedRemotely = false;
    state = AsyncData(device);
  }

  /// Child-initiated unlink. Local data is removed even if the server cannot be reached.
  Future<void> unlink() async {
    final device = state.value;
    if (device != null) {
      try {
        await ref.read(deviceApiProvider).unlinkSelf(device.deviceId, device.credential);
      } on ApiException catch (e) {
        if (!e.isUnauthorized && !e.isNetworkError) rethrow;
      }
    }
    await _clear();
  }

  /// The backend rejected our credential: a parent unlinked this device.
  Future<void> unlinkedRemotely() async {
    wasUnlinkedRemotely = true;
    await _clear();
  }

  Future<void> _clear() async {
    // An unlinked phone shares nothing: stop background check-ins and remove the notice too.
    try {
      await ref.read(backgroundSchedulerProvider).cancel();
      await ref.read(statusNoticeProvider).hide();
    } on Object {
      // Plugins can be unavailable (tests, other platforms); the background job also stops itself.
    }
    await ref.read(keyValueStoreProvider).delete(BackgroundFlag.key);
    await ref.read(keyValueStoreProvider).delete(_key);
    state = const AsyncData(null);
  }
}

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size;
import 'package:fs_core/fs_core.dart';
import 'package:parent_app/app.dart';
import 'package:parent_app/core/parent_api.dart';
import 'package:parent_app/core/providers.dart';

/// In-memory backend for widget tests. Does not pretend to be a device capability.
class FakeParentApi implements ParentApi {
  final users = <String, String>{}; // email -> password
  Family? family;
  final devices = <Device>[];
  int _ids = 0;
  String _id(String p) => '$p-${_ids++}';

  /// Device that "redeems" the next pairing code the first time devices are listed after it.
  Device? deviceToAppearOnNextPoll;

  TokenPair _tokens() => TokenPair(
    accessToken: 'access-${_ids++}',
    accessTokenExpiresAt: clock.now().add(const Duration(minutes: 15)),
    refreshToken: 'refresh-${_ids++}',
    refreshTokenExpiresAt: clock.now().add(const Duration(days: 30)),
  );

  @override
  Future<TokenPair> register({required String email, required String password, required String displayName}) async {
    users[email] = password;
    return _tokens();
  }

  @override
  Future<TokenPair> login({required String email, required String password}) async {
    if (users[email] != password) {
      throw const ApiException(statusCode: 401, code: 'INVALID_CREDENTIALS', message: 'Invalid email or password');
    }
    return _tokens();
  }

  @override
  Future<void> logout(String refreshToken) async {}

  @override
  Future<Me> me() async =>
      const Me(id: 'u1', email: 'p@example.com', displayName: 'Pat', emailVerified: false, mfaEnabled: false);

  @override
  Future<List<FamilySummary>> listFamilies() async =>
      family == null ? [] : [FamilySummary(id: family!.id, name: family!.name)];

  @override
  Future<Family> getFamily(String familyId) async => family!;

  @override
  Future<Family> createFamily(String name) async {
    family = Family(
      id: _id('f'),
      name: name,
      members: const [FamilyMember(id: 'm-parent', displayName: 'Pat', role: MemberRole.parent)],
    );
    return family!;
  }

  @override
  Future<FamilyMember> createChild(String familyId, String displayName) async {
    final child = FamilyMember(id: _id('c'), displayName: displayName, role: MemberRole.childProfile);
    family = Family(id: family!.id, name: family!.name, members: [...family!.members, child]);
    return child;
  }

  @override
  Future<List<Device>> listDevices(String familyId) async {
    final next = deviceToAppearOnNextPoll;
    if (next != null && lastPairing != null) {
      devices.add(next);
      deviceToAppearOnNextPoll = null;
    }
    return devices.where((d) => d.status != DeviceStatus.revoked).toList();
  }

  @override
  Future<Device> getDevice(String deviceId) async => devices.firstWhere((d) => d.id == deviceId);

  @override
  Future<Device> confirmDevice(String deviceId) async => _replace(deviceId, DeviceStatus.active);

  @override
  Future<void> unlinkDevice(String deviceId) async => _replace(deviceId, DeviceStatus.revoked);

  PairingRequestCreated? lastPairing;

  @override
  Future<PairingRequestCreated> createPairingRequest(
    String familyId,
    String childProfileId,
    List<Capability> capabilities,
  ) async {
    lastPairing = PairingRequestCreated(
      pairingRequestId: _id('pr'),
      pairingCode: 'AB12-CD34-EF56',
      qrPayload: 'familysafety://pair?code=AB12-CD34-EF56',
      expiresAt: clock.now().add(const Duration(minutes: 5)),
      requestedCapabilities: capabilities,
    );
    return lastPairing!;
  }

  Device _replace(String id, DeviceStatus status) {
    final i = devices.indexWhere((d) => d.id == id);
    final d = devices[i];
    devices[i] = Device(
      id: d.id,
      familyId: d.familyId,
      childProfileId: d.childProfileId,
      platform: d.platform,
      deviceName: d.deviceName,
      deviceModel: d.deviceModel,
      status: status,
      lastSeenAt: d.lastSeenAt,
      confirmedAt: status == DeviceStatus.active ? clock.now() : d.confirmedAt,
    );
    return devices[i];
  }
}

Device pendingDevice({required String familyId, required String childId, String id = 'd-1'}) => Device(
  id: id,
  familyId: familyId,
  childProfileId: childId,
  platform: 'ANDROID',
  deviceName: "Sam's phone",
  deviceModel: 'Pixel 9',
  status: DeviceStatus.pendingConfirmation,
  lastSeenAt: clock.now(),
);

/// Pumps the real app wired to [api]. [signedIn] pre-populates a stored session.
Future<InMemoryKeyValueStore> pumpApp(WidgetTester tester, FakeParentApi api, {bool signedIn = false}) async {
  // Phone-sized viewport (412x915 logical), like a typical Android handset.
  tester.view.physicalSize = const Size(1236, 2745);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final store = InMemoryKeyValueStore();
  if (signedIn) {
    store.values['parent.accessToken'] = 'access';
    store.values['parent.refreshToken'] = 'refresh';
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [keyValueStoreProvider.overrideWithValue(store), parentApiProvider.overrideWithValue(api)],
      child: const ParentApp(),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

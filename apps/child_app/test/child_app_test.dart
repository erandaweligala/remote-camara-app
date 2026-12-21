import 'dart:convert';

import 'package:child_app/app.dart';
import 'package:child_app/core/device_api.dart';
import 'package:child_app/core/device_info.dart';
import 'package:child_app/core/providers.dart';
import 'package:child_app/core/status_signals.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

class FakeDeviceApi implements DeviceApi {
  String validCode = 'AB12-CD34-EF56';
  DeviceStatus status = DeviceStatus.pendingConfirmation;
  bool revoked = false;
  final unlinkCalls = <String>[];
  final sent = <StatusReading>[];
  bool statusPaused = false;
  List<Capability> consented = const [Capability.deviceStatus];

  List<CapabilityStatus> _capabilities() => [
    for (final c in consented)
      CapabilityStatus(
        c,
        c != Capability.deviceStatus
            ? CapabilityState.unsupported
            : statusPaused
            ? CapabilityState.pausedByChild
            : CapabilityState.available,
      ),
  ];

  DeviceLiveStatus _live() => DeviceLiveStatus(
    deviceId: 'd-1',
    online: !statusPaused,
    capabilities: _capabilities(),
    heartbeatInterval: const Duration(seconds: 60),
  );

  @override
  Future<DeviceLiveStatus> sendStatus(String deviceId, String credential, StatusReading reading) async {
    if (statusPaused) {
      throw const ApiException(statusCode: 409, code: 'CAPABILITY_NOT_SHARED', message: 'paused');
    }
    sent.add(reading);
    return _live();
  }

  @override
  Future<DeviceLiveStatus> setSharing(
    String deviceId,
    String credential,
    Capability capability, {
    required bool paused,
  }) async {
    statusPaused = paused;
    return _live();
  }

  Map<String, Object?>? redeemedWith;

  @override
  Future<PairingPreview> preview(String pairingCode) async {
    if (pairingCode != validCode) {
      throw const ApiException(
        statusCode: 400,
        code: 'PAIRING_TOKEN_INVALID',
        message: 'Pairing code is invalid or has expired',
      );
    }
    return PairingPreview(
      familyName: 'The Pereras',
      childDisplayName: 'Sam',
      requestedCapabilities: const [Capability.deviceStatus, Capability.location],
      expiresAt: clock.now().add(const Duration(minutes: 5)),
    );
  }

  @override
  Future<PairingRedeemed> redeem({
    required String pairingCode,
    required String deviceName,
    String? deviceModel,
    String? appVersion,
  }) async {
    redeemedWith = {'code': pairingCode, 'name': deviceName, 'model': deviceModel};
    return const PairingRedeemed(
      deviceId: 'd-1',
      familyId: 'f-1',
      status: DeviceStatus.pendingConfirmation,
      deviceCredential: 'fsd_secret',
    );
  }

  @override
  Future<Device> getSelf(String deviceId, String credential) async {
    if (revoked || credential != 'fsd_secret') {
      throw const ApiException(statusCode: 401, code: 'INVALID_DEVICE_CREDENTIAL', message: 'revoked');
    }
    return Device(
      id: deviceId,
      familyId: 'f-1',
      childProfileId: 'c-1',
      platform: 'ANDROID',
      deviceName: "Sam's phone",
      status: status,
      capabilities: _capabilities(),
    );
  }

  @override
  Future<void> unlinkSelf(String deviceId, String credential) async {
    unlinkCalls.add(deviceId);
    revoked = true;
  }
}

class FakeStatusSignals implements StatusSignals {
  @override
  Future<StatusReading> read() async =>
      const StatusReading(batteryPercent: 81, charging: true, networkType: NetworkType.wifi);
}

class FakeDeviceInfo implements DeviceInfoSource {
  @override
  Future<DeviceDescription> describe() async => const DeviceDescription(model: 'Google Pixel 9', appVersion: '0.1.0');
}

const _sessionKey = 'child.pairedDevice';

Future<InMemoryKeyValueStore> pumpChild(
  WidgetTester tester,
  FakeDeviceApi api, {
  bool paired = false,
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(1236, 2745);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final store = InMemoryKeyValueStore();
  if (paired) {
    store.values[_sessionKey] = jsonEncode({
      'deviceId': 'd-1',
      'credential': 'fsd_secret',
      'familyName': 'The Pereras',
      'childName': 'Sam',
      'capabilities': ['DEVICE_STATUS'],
    });
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        keyValueStoreProvider.overrideWithValue(store),
        deviceApiProvider.overrideWithValue(api),
        deviceInfoProvider.overrideWithValue(FakeDeviceInfo()),
        statusSignalsProvider.overrideWithValue(FakeStatusSignals()),
      ],
      child: const ChildApp(),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
  return store;
}

void main() {
  testWidgets('enter code -> review request -> agree -> waiting -> linked', (tester) async {
    final api = FakeDeviceApi();
    final store = await pumpChild(tester, api);

    expect(find.text('Link this phone to your family'), findsOneWidget);
    await tester.tap(find.byKey(const Key('welcome.enterCode')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('code.input')), 'AB12-CD34-EF56');
    await tester.tap(find.byKey(const Key('code.continue')));
    await tester.pumpAndSettle();

    // Consent: the child sees who is asking and for what before anything happens.
    expect(find.text('The Pereras'), findsOneWidget);
    expect(find.text('wants to link this phone to Sam'), findsOneWidget);
    expect(find.text('Location'), findsOneWidget);
    expect(find.text(Capability.location.description), findsOneWidget);
    expect(api.redeemedWith, isNull);

    await tester.tap(find.byKey(const Key('consent.accept')));
    // The waiting screen shows an indeterminate spinner, so pump frames instead of settling.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(api.redeemedWith, {'code': 'AB12-CD34-EF56', 'name': "Sam's phone", 'model': 'Google Pixel 9'});
    expect(store.values[_sessionKey], contains('fsd_secret'), reason: 'credential kept in secure storage');

    expect(find.text('Waiting for parent'), findsOneWidget);
    expect(find.text('Ask your parent to confirm this phone in their app.'), findsOneWidget);

    api.status = DeviceStatus.active;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Linked'), findsOneWidget);
    expect(find.text('No camera, microphone, screen or location is in use.'), findsOneWidget);
    expect(api.sent, hasLength(1), reason: 'status starts once the parent confirmed');
  });

  testWidgets('a pending phone sends nothing', (tester) async {
    final api = FakeDeviceApi();
    await pumpChild(tester, api, paired: true, settle: false); // the waiting spinner never settles
    await tester.pump(const Duration(minutes: 2));
    expect(api.sent, isEmpty);
    expect(find.text('Starts once your parent confirms this phone.'), findsOneWidget);
  });

  testWidgets('a linked phone shows exactly what it sent, about once a minute', (tester) async {
    final api = FakeDeviceApi()..status = DeviceStatus.active;
    await pumpChild(tester, api, paired: true);
    expect(api.sent, hasLength(1));
    expect(find.text('Sent just now: 81% charging · Wi-Fi'), findsOneWidget);

    await tester.pump(const Duration(seconds: 61));
    await tester.pump();
    expect(api.sent, hasLength(2));
  });

  testWidgets('the child can pause and resume status sharing', (tester) async {
    final api = FakeDeviceApi()..status = DeviceStatus.active;
    await pumpChild(tester, api, paired: true);
    expect(api.sent, hasLength(1));

    await tester.tap(find.byKey(const Key('home.shareStatus')));
    await tester.pumpAndSettle();
    expect(api.statusPaused, isTrue);
    expect(find.textContaining('Paused. Your parent sees that you paused it'), findsOneWidget);

    await tester.pump(const Duration(minutes: 3));
    expect(api.sent, hasLength(1), reason: 'nothing is sent while paused');

    await tester.tap(find.byKey(const Key('home.shareStatus')));
    await tester.pumpAndSettle();
    expect(api.statusPaused, isFalse);
    expect(api.sent, hasLength(2));
  });

  testWidgets('leaving the app stops sending', (tester) async {
    final api = FakeDeviceApi()..status = DeviceStatus.active;
    await pumpChild(tester, api, paired: true);
    expect(api.sent, hasLength(1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    await tester.pump(const Duration(minutes: 3));
    expect(api.sent, hasLength(1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(api.sent, hasLength(2));
  });

  test('network type prefers the connection that carries traffic', () {
    expect(networkTypeOf([ConnectivityResult.mobile, ConnectivityResult.wifi]), NetworkType.wifi);
    expect(networkTypeOf([ConnectivityResult.mobile]), NetworkType.cellular);
    expect(networkTypeOf([ConnectivityResult.none]), NetworkType.none);
    expect(networkTypeOf([]), NetworkType.none);
    expect(networkTypeOf([ConnectivityResult.vpn]), NetworkType.other);
  });

  testWidgets('invalid code shows an error and pairs nothing', (tester) async {
    final api = FakeDeviceApi();
    final store = await pumpChild(tester, api);
    await tester.tap(find.byKey(const Key('welcome.enterCode')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('code.input')), 'ZZZZ-ZZZZ-ZZZZ');
    await tester.tap(find.byKey(const Key('code.continue')));
    await tester.pumpAndSettle();
    expect(find.text('Pairing code is invalid or has expired'), findsOneWidget);
    expect(store.values, isEmpty);
  });

  testWidgets('short code is rejected locally', (tester) async {
    await pumpChild(tester, FakeDeviceApi());
    await tester.tap(find.byKey(const Key('welcome.enterCode')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('code.input')), 'AB12');
    await tester.tap(find.byKey(const Key('code.continue')));
    await tester.pumpAndSettle();
    expect(find.text('The code has 12 letters and numbers'), findsOneWidget);
  });

  testWidgets('declining returns to welcome without pairing', (tester) async {
    final api = FakeDeviceApi();
    final store = await pumpChild(tester, api);
    await tester.tap(find.byKey(const Key('welcome.enterCode')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('code.input')), 'AB12-CD34-EF56');
    await tester.tap(find.byKey(const Key('code.continue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('consent.decline')));
    await tester.pumpAndSettle();
    expect(find.text('Link this phone to your family'), findsOneWidget);
    expect(api.redeemedWith, isNull);
    expect(store.values, isEmpty);
  });

  testWidgets('child can unlink the phone', (tester) async {
    final api = FakeDeviceApi()..status = DeviceStatus.active;
    final store = await pumpChild(tester, api, paired: true);
    expect(find.text('Linked'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home.unlink')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home.unlink.confirm')));
    await tester.pumpAndSettle();
    expect(api.unlinkCalls, ['d-1']);
    expect(store.values, isEmpty);
    expect(find.text('Link this phone to your family'), findsOneWidget);
  });

  testWidgets('parent-side unlink is detected and explained', (tester) async {
    final api = FakeDeviceApi()..revoked = true;
    final store = await pumpChild(tester, api, paired: true);
    expect(find.textContaining('This phone was unlinked from your family'), findsOneWidget);
    expect(store.values, isEmpty);
  });
}

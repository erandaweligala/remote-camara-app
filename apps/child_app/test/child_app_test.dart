import 'dart:convert';

import 'package:child_app/app.dart';
import 'package:child_app/core/background/background_flag.dart';
import 'package:child_app/core/child_session.dart';
import 'package:child_app/core/background/background_scheduler.dart';
import 'package:child_app/core/background/status_check_in.dart';
import 'package:child_app/core/background/status_notice.dart';
import 'package:child_app/core/device_api.dart';
import 'package:child_app/core/device_info.dart';
import 'package:child_app/core/providers.dart';
import 'package:child_app/core/status_signals.dart';
import 'package:child_app/core/usage/usage_source.dart';
import 'package:child_app/core/usage/usage_sync.dart';
import 'package:fs_usage_stats/fs_usage_stats.dart' show UsageAccessMissing;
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
  bool backgroundReporting = false;
  final backgroundCalls = <bool>[];
  bool usagePaused = false;
  bool? usageAccessOnServer;
  final usageUploads = <({String timezone, Map<DateTime, List<AppUsage>> days})>[];
  final usageAccessReports = <bool>[];
  ApiException? sendError;
  bool rulesPaused = false;
  DeviceRules? rules;
  bool rulesOffline = false;
  int rulesReads = 0;

  @override
  Future<DeviceRules> getRules(String deviceId, String credential) async {
    rulesReads++;
    if (!consented.contains(Capability.screenTimeRules)) {
      throw const ApiException(statusCode: 409, code: 'CAPABILITY_NOT_SHARED', message: 'not paired with rules');
    }
    if (rulesOffline) throw const ApiException(statusCode: 0, code: 'NETWORK', message: 'offline');
    final r = rules ?? DeviceRules(deviceId: deviceId, version: '0-0');
    return DeviceRules.fromJson({...r.toJson(), 'paused': rulesPaused});
  }

  List<CapabilityStatus> _capabilities() => [
    for (final c in consented)
      CapabilityStatus(c, switch (c) {
        Capability.deviceStatus => statusPaused ? CapabilityState.pausedByChild : CapabilityState.available,
        Capability.appUsage =>
          usagePaused
              ? CapabilityState.pausedByChild
              : usageAccessOnServer == true
              ? CapabilityState.available
              : CapabilityState.permissionRequired,
        Capability.screenTimeRules => rulesPaused ? CapabilityState.pausedByChild : CapabilityState.available,
        _ => CapabilityState.unsupported,
      }),
  ];

  DeviceLiveStatus _live() => DeviceLiveStatus(
    deviceId: 'd-1',
    online: !statusPaused,
    capabilities: _capabilities(),
    heartbeatInterval: const Duration(seconds: 60),
    backgroundReporting: backgroundReporting,
  );

  @override
  Future<DeviceLiveStatus> sendStatus(String deviceId, String credential, StatusReading reading) async {
    if (statusPaused) {
      throw const ApiException(statusCode: 409, code: 'CAPABILITY_NOT_SHARED', message: 'paused');
    }
    if (sendError != null) throw sendError!;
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
    if (capability == Capability.appUsage) {
      usagePaused = paused;
      return _live();
    }
    if (capability == Capability.screenTimeRules) {
      rulesPaused = paused;
      return _live();
    }
    statusPaused = paused;
    if (paused) backgroundReporting = false;
    return _live();
  }

  @override
  Future<void> uploadUsage(
    String deviceId,
    String credential, {
    required String timezone,
    required Map<DateTime, List<AppUsage>> days,
  }) async {
    if (usagePaused || !consented.contains(Capability.appUsage)) {
      throw const ApiException(statusCode: 409, code: 'CAPABILITY_NOT_SHARED', message: 'paused');
    }
    usageAccessOnServer = true;
    usageUploads.add((timezone: timezone, days: days));
  }

  @override
  Future<void> reportUsageAccess(String deviceId, String credential, {required bool granted}) async {
    usageAccessReports.add(granted);
    usageAccessOnServer = granted;
  }

  @override
  Future<DeviceLiveStatus> setBackgroundReporting(String deviceId, String credential, {required bool enabled}) async {
    if (enabled && statusPaused) {
      throw const ApiException(statusCode: 409, code: 'CAPABILITY_NOT_SHARED', message: 'paused');
    }
    backgroundCalls.add(enabled);
    backgroundReporting = enabled;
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
      backgroundReporting: backgroundReporting,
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

class FakeStatusNotice implements StatusNotice {
  bool allowed = true;
  bool grantOnRequest = true;
  bool showing = false;
  int requests = 0;
  String? shownFor;

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<bool> requestPermission() async {
    requests++;
    if (grantOnRequest) allowed = true;
    return allowed;
  }

  bool shownWithUsage = false;

  @override
  Future<void> show({required String familyName, bool appUsage = false}) async {
    showing = true;
    shownFor = familyName;
    shownWithUsage = appUsage;
  }

  @override
  Future<void> hide() async => showing = false;
}

class FakeBackgroundScheduler implements BackgroundScheduler {
  Duration? scheduledEvery;
  int cancels = 0;

  bool get scheduled => scheduledEvery != null;

  @override
  Future<void> schedule(Duration every) async => scheduledEvery = every;

  @override
  Future<void> cancel() async {
    cancels++;
    scheduledEvery = null;
  }
}

class FakeUsageSource implements UsageSource {
  bool access = false;
  int settingsOpened = 0;
  final periods = <(DateTime, DateTime)>[];
  List<AppUsage> apps = const [
    AppUsage(packageName: 'com.example.video', label: 'Video', foregroundSeconds: 2700),
    AppUsage(packageName: 'com.example.chat', label: 'Chat', foregroundSeconds: 600),
  ];

  @override
  Future<bool> hasAccess() async => access;

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<String> timeZone() async => 'Asia/Colombo';

  @override
  Future<List<AppUsage>> usageBetween(DateTime start, DateTime end) async {
    if (!access) throw const UsageAccessMissing();
    periods.add((start, end));
    return apps;
  }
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
  FakeStatusNotice? notice,
  FakeBackgroundScheduler? scheduler,
  InMemoryKeyValueStore? store,
  FakeUsageSource? usage,
  List<String> capabilities = const ['DEVICE_STATUS'],
}) async {
  tester.view.physicalSize = const Size(1236, 2745);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  store ??= InMemoryKeyValueStore();
  if (paired) {
    store.values[_sessionKey] = _pairedJsonWith(capabilities);
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        keyValueStoreProvider.overrideWithValue(store),
        deviceApiProvider.overrideWithValue(api),
        deviceInfoProvider.overrideWithValue(FakeDeviceInfo()),
        statusSignalsProvider.overrideWithValue(FakeStatusSignals()),
        statusNoticeProvider.overrideWithValue(notice ?? FakeStatusNotice()),
        backgroundSchedulerProvider.overrideWithValue(scheduler ?? FakeBackgroundScheduler()),
        usageSourceProvider.overrideWithValue(usage ?? FakeUsageSource()),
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

String _pairedJsonWith(List<String> capabilities) => jsonEncode({
  'deviceId': 'd-1',
  'credential': 'fsd_secret',
  'familyName': 'The Pereras',
  'childName': 'Sam',
  'capabilities': capabilities,
});

final _pairedJson = jsonEncode({
  'deviceId': 'd-1',
  'credential': 'fsd_secret',
  'familyName': 'The Pereras',
  'childName': 'Sam',
  'capabilities': ['DEVICE_STATUS'],
});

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

  group('background check-in', () {
    late FakeDeviceApi api;
    late InMemoryKeyValueStore store;
    late FakeStatusNotice notice;
    late FakeBackgroundScheduler scheduler;

    setUp(() async {
      api = FakeDeviceApi()
        ..status = DeviceStatus.active
        ..backgroundReporting = true;
      store = InMemoryKeyValueStore()..values[_sessionKey] = _pairedJson;
      await BackgroundFlag(store).set(on: true);
      notice = FakeStatusNotice();
      scheduler = FakeBackgroundScheduler()..scheduledEvery = const Duration(minutes: 15);
    });

    Future<CheckInOutcome> run() =>
        runStatusCheckIn(store: store, api: api, signals: FakeStatusSignals(), notice: notice, scheduler: scheduler);

    test('sends status and keeps the notice showing', () async {
      expect(await run(), CheckInOutcome.sent);
      expect(api.sent, hasLength(1));
      expect(notice.showing, isTrue);
      expect(notice.shownFor, 'The Pereras');
      expect(scheduler.scheduled, isTrue);
    });

    test('stops when the child turned it off', () async {
      await BackgroundFlag(store).set(on: false);
      expect(await run(), CheckInOutcome.stopped);
      expect(api.sent, isEmpty);
      expect(scheduler.scheduled, isFalse);
    });

    test('stops and tells the server when notifications were blocked', () async {
      notice.allowed = false;
      expect(await run(), CheckInOutcome.stopped);
      expect(api.sent, isEmpty, reason: 'never shares without the visible notice');
      expect(api.backgroundCalls, [false]);
      expect(scheduler.scheduled, isFalse);
      expect(await BackgroundFlag(store).isOn(), isFalse);
    });

    test('stops when sharing was paused (409) or the phone was unlinked (401)', () async {
      api.sendError = const ApiException(statusCode: 409, code: 'CAPABILITY_NOT_SHARED', message: 'paused');
      expect(await run(), CheckInOutcome.stopped);
      expect(notice.showing, isFalse);
      expect(scheduler.scheduled, isFalse);

      await BackgroundFlag(store).set(on: true);
      scheduler.scheduledEvery = const Duration(minutes: 15);
      api.sendError = const ApiException(statusCode: 401, code: 'INVALID_DEVICE_CREDENTIAL', message: 'revoked');
      expect(await run(), CheckInOutcome.stopped);
      expect(scheduler.scheduled, isFalse);
    });

    test('a server error keeps the schedule for the next run', () async {
      api.sendError = const ApiException(statusCode: 503, code: 'UNAVAILABLE', message: 'down');
      expect(await run(), CheckInOutcome.failed);
      expect(scheduler.scheduled, isTrue);
      expect(await BackgroundFlag(store).isOn(), isTrue);
    });
  });

  testWidgets('child turns on background sharing: permission dialog, notice, schedule', (tester) async {
    final api = FakeDeviceApi()..status = DeviceStatus.active;
    final notice = FakeStatusNotice()..allowed = false;
    final scheduler = FakeBackgroundScheduler();
    final store = await pumpChild(tester, api, paired: true, notice: notice, scheduler: scheduler);
    expect(find.text('Off. Your parent only sees status while this app is open.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home.shareBackground')));
    await tester.pumpAndSettle();
    expect(notice.requests, 1);
    expect(api.backgroundCalls, [true]);
    expect(scheduler.scheduledEvery, const Duration(minutes: 15));
    expect(notice.showing, isTrue);
    expect(store.values[BackgroundFlag.key], 'on');
    expect(
      find.text('On. About every 15 minutes. A notification stays on this phone while this is on.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('home.shareBackground')));
    await tester.pumpAndSettle();
    expect(api.backgroundCalls, [true, false]);
    expect(scheduler.scheduled, isFalse);
    expect(notice.showing, isFalse);
    expect(store.values.containsKey(BackgroundFlag.key), isFalse);
  });

  testWidgets('background sharing stays off when notifications are refused', (tester) async {
    final api = FakeDeviceApi()..status = DeviceStatus.active;
    final notice = FakeStatusNotice()
      ..allowed = false
      ..grantOnRequest = false;
    final scheduler = FakeBackgroundScheduler();
    await pumpChild(tester, api, paired: true, notice: notice, scheduler: scheduler);

    await tester.tap(find.byKey(const Key('home.shareBackground')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Notifications are needed'), findsOneWidget);
    expect(api.backgroundCalls, isEmpty);
    expect(scheduler.scheduled, isFalse);
    expect(tester.widget<Switch>(find.byKey(const Key('home.shareBackground'))).value, isFalse);
  });

  testWidgets('pausing status sharing also stops background sharing', (tester) async {
    final api = FakeDeviceApi()
      ..status = DeviceStatus.active
      ..backgroundReporting = true;
    final store = InMemoryKeyValueStore();
    await BackgroundFlag(store).set(on: true);
    final notice = FakeStatusNotice()..showing = true;
    final scheduler = FakeBackgroundScheduler()..scheduledEvery = const Duration(minutes: 15);
    await pumpChild(tester, api, paired: true, notice: notice, scheduler: scheduler, store: store);
    expect(find.byKey(const Key('home.shareBackground')), findsOneWidget);

    await tester.tap(find.byKey(const Key('home.shareStatus')));
    await tester.pumpAndSettle();
    expect(scheduler.scheduled, isFalse);
    expect(notice.showing, isFalse);
    expect(await BackgroundFlag(store).isOn(), isFalse);
    expect(api.backgroundReporting, isFalse);
    expect(find.byKey(const Key('home.shareBackground')), findsNothing);
  });

  testWidgets('a stale "on" from the server is turned off when the phone has it off', (tester) async {
    final api = FakeDeviceApi()
      ..status = DeviceStatus.active
      ..backgroundReporting = true;
    await pumpChild(tester, api, paired: true);
    expect(api.backgroundCalls, [false]);
  });

  testWidgets('unlinking on the phone cancels background sharing', (tester) async {
    final api = FakeDeviceApi()
      ..status = DeviceStatus.active
      ..backgroundReporting = true;
    final store = InMemoryKeyValueStore();
    await BackgroundFlag(store).set(on: true);
    final notice = FakeStatusNotice()..showing = true;
    final scheduler = FakeBackgroundScheduler()..scheduledEvery = const Duration(minutes: 15);
    await pumpChild(tester, api, paired: true, notice: notice, scheduler: scheduler, store: store);

    await tester.tap(find.byKey(const Key('home.unlink')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home.unlink.confirm')));
    await tester.pumpAndSettle();
    expect(scheduler.scheduled, isFalse);
    expect(notice.showing, isFalse);
    expect(store.values, isEmpty);
  });

  group('usage sync', () {
    PairedDevice session(List<Capability> caps) => PairedDevice(
      deviceId: 'd-1',
      credential: 'fsd_secret',
      familyName: 'The Pereras',
      childName: 'Sam',
      capabilities: caps,
    );

    test('sends yesterday and today as whole local days, with the time zone', () async {
      final api = FakeDeviceApi()..consented = const [Capability.deviceStatus, Capability.appUsage];
      final source = FakeUsageSource()..access = true;
      final store = InMemoryKeyValueStore();
      final now = DateTime(2026, 12, 23, 15, 30);
      final result = await withClock(
        Clock.fixed(now),
        () => syncUsage(session: session(const [Capability.appUsage]), api: api, source: source, store: store),
      );
      expect(result.outcome, UsageSyncOutcome.sent);
      expect(result.today.first.label, 'Video');
      expect(source.periods, [
        (DateTime(2026, 12, 22), DateTime(2026, 12, 23)),
        (DateTime(2026, 12, 23), DateTime(2026, 12, 24)),
      ]);
      final upload = api.usageUploads.single;
      expect(upload.timezone, 'Asia/Colombo');
      expect(upload.days.keys, [DateTime(2026, 12, 22), DateTime(2026, 12, 23)]);
      expect(store.values[usageAccessReportedKey], 'granted');
    });

    test('without Usage Access nothing is read and the missing access is reported once', () async {
      final api = FakeDeviceApi()..consented = const [Capability.deviceStatus, Capability.appUsage];
      final source = FakeUsageSource();
      final store = InMemoryKeyValueStore();
      for (var i = 0; i < 2; i++) {
        final r = await syncUsage(
          session: session(const [Capability.appUsage]),
          api: api,
          source: source,
          store: store,
        );
        expect(r.outcome, UsageSyncOutcome.noAccess);
      }
      expect(api.usageAccessReports, [false]);
      expect(api.usageUploads, isEmpty);
      expect(source.periods, isEmpty);
    });

    test('not asked at pairing means nothing is read', () async {
      final source = FakeUsageSource()..access = true;
      final r = await syncUsage(
        session: session(const [Capability.deviceStatus]),
        api: FakeDeviceApi(),
        source: source,
        store: InMemoryKeyValueStore(),
      );
      expect(r.outcome, UsageSyncOutcome.notAsked);
      expect(source.periods, isEmpty);
    });

    test('a pause on the server is respected', () async {
      final api = FakeDeviceApi()
        ..consented = const [Capability.deviceStatus, Capability.appUsage]
        ..usagePaused = true;
      final r = await syncUsage(
        session: session(const [Capability.appUsage]),
        api: api,
        source: FakeUsageSource()..access = true,
        store: InMemoryKeyValueStore(),
      );
      expect(r.outcome, UsageSyncOutcome.paused);
    });
  });

  testWidgets('child is guided to Usage Access settings, then sees exactly what is sent', (tester) async {
    final api = FakeDeviceApi()
      ..status = DeviceStatus.active
      ..consented = const [Capability.deviceStatus, Capability.appUsage];
    final usage = FakeUsageSource();
    await pumpChild(tester, api, paired: true, usage: usage, capabilities: const ['DEVICE_STATUS', 'APP_USAGE']);

    expect(find.text('Only a daily total per app is sent.'), findsOneWidget);
    expect(find.text('Also asked for, not switched on yet:'), findsNothing, reason: 'app usage is a working feature');
    await tester.ensureVisible(find.byKey(const Key('home.usageGrant')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home.usageGrant')));
    await tester.pumpAndSettle();
    expect(usage.settingsOpened, 1);
    expect(api.usageUploads, isEmpty, reason: 'nothing is read before access is granted');
    expect(api.usageAccessReports, [false]);

    // The child allows access in Android settings and comes back.
    usage.access = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(api.usageUploads, hasLength(1));
    expect(find.text('Today so far: 55 min'), findsOneWidget);
    expect(find.text('Video'), findsOneWidget);
    expect(find.text('45 min'), findsOneWidget);
    expect(find.textContaining('Only these daily totals are sent'), findsOneWidget);
  });

  testWidgets('child can pause app usage; nothing more is sent', (tester) async {
    final api = FakeDeviceApi()
      ..status = DeviceStatus.active
      ..consented = const [Capability.deviceStatus, Capability.appUsage];
    final usage = FakeUsageSource()..access = true;
    await pumpChild(tester, api, paired: true, usage: usage, capabilities: const ['DEVICE_STATUS', 'APP_USAGE']);
    expect(api.usageUploads, hasLength(1));

    await tester.ensureVisible(find.byKey(const Key('home.shareUsage')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home.shareUsage')));
    await tester.pumpAndSettle();
    expect(api.usagePaused, isTrue);
    expect(find.textContaining('Paused. Your parent sees that you paused it'), findsOneWidget);

    await tester.pump(const Duration(minutes: 16));
    await tester.pumpAndSettle();
    expect(api.usageUploads, hasLength(1));
    expect(api.statusPaused, isFalse, reason: 'pausing usage leaves device status alone');
  });

  test('background check-in also sends usage and the notice says so', () async {
    final api = FakeDeviceApi()
      ..status = DeviceStatus.active
      ..backgroundReporting = true
      ..consented = const [Capability.deviceStatus, Capability.appUsage];
    final store = InMemoryKeyValueStore()..values[_sessionKey] = _pairedJsonWith(const ['DEVICE_STATUS', 'APP_USAGE']);
    await BackgroundFlag(store).set(on: true);
    final notice = FakeStatusNotice();
    final outcome = await runStatusCheckIn(
      store: store,
      api: api,
      signals: FakeStatusSignals(),
      notice: notice,
      scheduler: FakeBackgroundScheduler()..scheduledEvery = const Duration(minutes: 15),
      usage: FakeUsageSource()..access = true,
    );
    expect(outcome, CheckInOutcome.sent);
    expect(api.usageUploads, hasLength(1));
    expect(notice.shownWithUsage, isTrue);
  });
}

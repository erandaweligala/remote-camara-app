import 'package:flutter_test/flutter_test.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  Future<(FakeParentApi, FakeLiveServer, String)> setUp({
    bool online = true,
    Duration lastSeenAgo = Duration.zero,
    CapabilityState state = CapabilityState.available,
  }) async {
    final api = FakeParentApi();
    await api.createFamily('F');
    final child = await api.createChild(api.family!.id, 'Sam');
    final seen = DateTime.now().subtract(lastSeenAgo);
    api.devices.add(
      Device(
        id: 'd-1',
        familyId: api.family!.id,
        childProfileId: child.id,
        platform: 'ANDROID',
        deviceName: "Sam's phone",
        status: DeviceStatus.active,
        lastSeenAt: seen,
        online: online,
        live: online,
        battery: state == CapabilityState.pausedByChild
            ? null
            : BatteryReading(percent: 81, charging: true, recordedAt: seen),
        network: state == CapabilityState.pausedByChild
            ? null
            : NetworkReading(type: NetworkType.wifi, recordedAt: seen),
        capabilities: [
          CapabilityStatus(Capability.deviceStatus, state),
          const CapabilityStatus(Capability.location, CapabilityState.unsupported),
        ],
      ),
    );
    return (api, FakeLiveServer(), api.family!.id);
  }

  testWidgets('shows battery, network and online state, and says updates are live', (tester) async {
    final (api, live, familyId) = await setUp();
    await pumpApp(tester, api, signedIn: true, live: live);

    expect(find.text('Online'), findsOneWidget);
    expect(find.text('81% · charging'), findsOneWidget);
    expect(find.text('Wi-Fi'), findsOneWidget);
    expect(find.textContaining('Updating live'), findsOneWidget);
    expect(live.received.map((m) => m['type']), containsAllInOrder(['AUTH', 'SUBSCRIBE']));
    expect(live.received.firstWhere((m) => m['type'] == 'SUBSCRIBE')['familyId'], familyId);
  });

  testWidgets('a live event refreshes the device without pulling down', (tester) async {
    final (api, live, familyId) = await setUp();
    await pumpApp(tester, api, signedIn: true, live: live);

    final now = DateTime.now();
    api.updateDevice(
      'd-1',
      (d) => copyDevice(
        d,
        lastSeenAt: now,
        battery: BatteryReading(percent: 14, charging: false, recordedAt: now),
        network: NetworkReading(type: NetworkType.cellular, recordedAt: now),
      ),
    );
    live.event('BATTERY_UPDATED', familyId: familyId, deviceId: 'd-1');
    await tester.pumpAndSettle();

    expect(find.text('14%'), findsOneWidget);
    expect(find.text('Mobile data'), findsOneWidget);
  });

  testWidgets('stale data is labelled with its age and never shown as online', (tester) async {
    final (api, live, _) = await setUp(lastSeenAgo: const Duration(minutes: 10));
    await pumpApp(tester, api, signedIn: true, live: live);

    expect(find.text('Online'), findsNothing);
    expect(find.text('Offline'), findsOneWidget);
    expect(find.text('81% · charging · as of 10 min ago'), findsOneWidget);
  });

  testWidgets('a pause by the child is shown as a pause, with nothing stale left on screen', (tester) async {
    final (api, live, _) = await setUp(online: false, state: CapabilityState.pausedByChild);
    await pumpApp(tester, api, signedIn: true, live: live);

    expect(find.text('Sharing paused'), findsOneWidget);
    expect(find.text('Your child paused status sharing on the device'), findsOneWidget);
    expect(find.byKey(const Key('devices.battery.d-1')), findsNothing);

    await tester.tap(find.text("Sam's phone"));
    await tester.pumpAndSettle();
    expect(find.text('Paused on the device'), findsOneWidget);
    expect(find.text('No reading yet'), findsNWidgets(2));
  });

  testWidgets('when the live connection drops the header says so', (tester) async {
    final (api, live, _) = await setUp();
    await pumpApp(tester, api, signedIn: true, live: live);
    expect(find.textContaining('Updating live'), findsOneWidget);

    live.reachable = false;
    live.dropAll();
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Live updates paused'), findsOneWidget);

    live.reachable = true;
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.textContaining('Updating live'), findsOneWidget);
  });
}

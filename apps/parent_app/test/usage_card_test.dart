import 'package:flutter_test/flutter_test.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  final today = DateTime(2026, 12, 23);
  DateTime ago(int days) => DateTime(today.year, today.month, today.day - days);

  Future<(FakeParentApi, String)> withDevice(CapabilityState usageState) async {
    final api = FakeParentApi();
    await api.createFamily('F');
    final child = await api.createChild(api.family!.id, 'Sam');
    api.devices.add(
      Device(
        id: 'd-1',
        familyId: api.family!.id,
        childProfileId: child.id,
        platform: 'ANDROID',
        deviceName: "Sam's phone",
        status: DeviceStatus.active,
        lastSeenAt: DateTime.now(),
        online: true,
        live: true,
        capabilities: [
          const CapabilityStatus(Capability.deviceStatus, CapabilityState.available),
          CapabilityStatus(Capability.appUsage, usageState),
        ],
      ),
    );
    return (api, api.family!.id);
  }

  UsageSummary summary(List<UsageDay> days) => UsageSummary(
    deviceId: 'd-1',
    state: CapabilityState.available,
    timezone: 'Asia/Colombo',
    from: ago(6),
    to: today,
    lastUploadedAt: DateTime.now().subtract(const Duration(minutes: 5)),
    days: days,
  );

  Future<void> openDetails(WidgetTester tester) async {
    await tester.tap(find.text("Sam's phone"));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('App usage').last);
    await tester.pumpAndSettle();
  }

  testWidgets('shows today, the week chart and the apps of a chosen day; missing days are not zero', (tester) async {
    final (api, _) = await withDevice(CapabilityState.available);
    api.usage['d-1'] = summary([
      UsageDay(
        date: ago(2),
        totalSeconds: 5400,
        apps: const [AppUsage(packageName: 'g', label: 'Game', foregroundSeconds: 5400)],
      ),
      UsageDay(
        date: today,
        totalSeconds: 3300,
        apps: const [
          AppUsage(packageName: 'v', label: 'Video', foregroundSeconds: 2700),
          AppUsage(packageName: 'c', label: 'Chat', foregroundSeconds: 600),
        ],
      ),
    ]);
    await pumpApp(tester, api, signedIn: true);
    await openDetails(tester);

    expect(find.text('Today so far: 55 min'), findsOneWidget);
    expect(find.text('Video'), findsOneWidget);
    expect(find.text('45 min'), findsOneWidget);
    expect(find.textContaining('Updated 5 min ago'), findsOneWidget);
    expect(find.textContaining('as Android reports it'), findsOneWidget);

    await tester.tap(find.byKey(Key('usage.bar.${isoDate(ago(2))}')));
    await tester.pumpAndSettle();
    expect(find.textContaining(': 1 h 30 min'), findsOneWidget);
    expect(find.text('Game'), findsOneWidget);

    await tester.tap(find.byKey(Key('usage.bar.${isoDate(ago(1))}')));
    await tester.pumpAndSettle();
    expect(find.text('Yesterday: no report from the phone'), findsOneWidget);
  });

  testWidgets('long app lists are shortened until asked', (tester) async {
    final (api, _) = await withDevice(CapabilityState.available);
    api.usage['d-1'] = summary([
      UsageDay(
        date: today,
        totalSeconds: 12 * 60,
        apps: [for (var i = 0; i < 12; i++) AppUsage(packageName: 'p$i', label: 'App $i', foregroundSeconds: 60)],
      ),
    ]);
    await pumpApp(tester, api, signedIn: true);
    await openDetails(tester);
    expect(find.text('App 9'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('usage.showAll')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('usage.showAll')));
    await tester.pumpAndSettle();
    expect(find.text('App 11'), findsOneWidget);
  });

  testWidgets('says it is waiting for Usage access, and reads nothing', (tester) async {
    final (api, _) = await withDevice(CapabilityState.permissionRequired);
    await pumpApp(tester, api, signedIn: true);
    await openDetails(tester);
    expect(find.byKey(const Key('usage.permissionRequired')), findsOneWidget);
    expect(api.usageReads, 0);
  });

  testWidgets('a pause by the child is shown as such', (tester) async {
    final (api, _) = await withDevice(CapabilityState.pausedByChild);
    await pumpApp(tester, api, signedIn: true);
    await openDetails(tester);
    expect(find.byKey(const Key('usage.paused')), findsOneWidget);
  });

  testWidgets('a usage event refreshes the card without pulling down', (tester) async {
    final (api, familyId) = await withDevice(CapabilityState.available);
    api.usage['d-1'] = summary(const []);
    final live = FakeLiveServer();
    await pumpApp(tester, api, signedIn: true, live: live);
    await openDetails(tester);
    expect(find.byKey(const Key('usage.empty')), findsOneWidget);

    api.usage['d-1'] = summary([
      UsageDay(
        date: today,
        totalSeconds: 600,
        apps: const [AppUsage(packageName: 'c', label: 'Chat', foregroundSeconds: 600)],
      ),
    ]);
    live.event('USAGE_SUMMARY_UPDATED', familyId: familyId, deviceId: 'd-1');
    await tester.pumpAndSettle();
    expect(find.text('Today so far: 10 min'), findsOneWidget);
  });
}

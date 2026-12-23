import 'package:flutter_test/flutter_test.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  Future<FakeParentApi> withDevice({CapabilityState rulesState = CapabilityState.available, bool usage = false}) async {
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
          if (usage) const CapabilityStatus(Capability.appUsage, CapabilityState.available),
          CapabilityStatus(Capability.screenTimeRules, rulesState),
        ],
      ),
    );
    return api;
  }

  Future<void> openDetails(WidgetTester tester) async {
    await tester.tap(find.text("Sam's phone"));
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('parent sets a daily limit and school-night downtime', (tester) async {
    final api = await withDevice();
    await pumpApp(tester, api, signedIn: true);
    await openDetails(tester);
    await tester.ensureVisible(find.byKey(const Key('rules.limitSummary')));
    expect(find.text('Daily limit: off'), findsOneWidget);
    expect(find.textContaining("can't lock apps"), findsOneWidget);

    await tapKey(tester, 'rules.edit');
    await tapKey(tester, 'rules.limitOn');
    await tapKey(tester, 'rules.limitMinus');
    await tapKey(tester, 'rules.limitMinus');
    expect(find.text('1 h 30 min'), findsOneWidget);

    await tapKey(tester, 'rules.addWindow');
    expect(find.text('Ends the next morning.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('rules.day.7'))); // drop Sunday
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rules.addConfirm')));
    await tester.pumpAndSettle();
    expect(find.text('Mon 21:00 – 07:00 (next day)'), findsOneWidget);
    expect(find.textContaining('Sun '), findsNothing);
    await tapKey(tester, 'rules.remove.0');
    expect(find.text('Mon 21:00 – 07:00 (next day)'), findsNothing);

    await tapKey(tester, 'rules.save');
    final saved = api.rules['d-1']!;
    expect(saved.activeLimitMinutes, 90);
    expect(saved.downtimeEnabled, isTrue);
    expect(saved.windows.map((w) => w.dayOfWeek), [2, 3, 4]);
    expect(saved.windows.first.end, 7 * 60);

    // Back on the details screen, which refetched.
    await tester.ensureVisible(find.byKey(const Key('rules.limitSummary')));
    expect(find.text('Daily limit: 1 h 30 min'), findsOneWidget);
    expect(find.text('Tue 21:00 – 07:00 (next day)'), findsOneWidget);
  });

  testWidgets("the child's pause is shown", (tester) async {
    final api = await withDevice(rulesState: CapabilityState.pausedByChild);
    await pumpApp(tester, api, signedIn: true);
    await openDetails(tester);
    await tester.ensureVisible(find.byKey(const Key('rules.paused')));
    expect(find.byKey(const Key('rules.paused')), findsOneWidget);
  });

  testWidgets('the usage chart marks the daily limit', (tester) async {
    final api = await withDevice(usage: true);
    final today = DateTime(2026, 12, 23);
    api.rules['d-1'] = const DeviceRules(
      deviceId: 'd-1',
      screenTime: ScreenTimeLimit(enabled: true, dailyLimitMinutes: 60),
      version: '1',
    );
    api.usage['d-1'] = UsageSummary(
      deviceId: 'd-1',
      state: CapabilityState.available,
      timezone: 'UTC',
      from: today.subtract(const Duration(days: 6)),
      to: today,
      days: [
        UsageDay(
          date: today,
          totalSeconds: 4000,
          apps: const [AppUsage(packageName: 'g', label: 'Game', foregroundSeconds: 4000)],
        ),
      ],
    );
    await pumpApp(tester, api, signedIn: true);
    await openDetails(tester);
    await tester.ensureVisible(find.byKey(const Key('usage.limit')));
    expect(find.text('Daily limit 1 h; days over it are marked.'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('2026-12-23: 1 h 6 min, over the limit')), findsOneWidget);
  });
}

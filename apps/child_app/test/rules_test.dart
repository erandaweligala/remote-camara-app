import 'dart:convert';

import 'package:child_app/core/background/background_flag.dart';
import 'package:child_app/core/background/status_check_in.dart';
import 'package:child_app/core/child_session.dart';
import 'package:child_app/core/rules/rule_reminders.dart';
import 'package:child_app/core/rules/rules_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import 'child_app_test.dart';

class FakeRuleNotifier implements RuleNotifier {
  final shown = <Reminder>[];

  @override
  Future<void> remind(Reminder reminder) async => shown.add(reminder);
}

DeviceRules rulesWith({int? limit, List<DowntimeWindow> windows = const [], bool paused = false}) => DeviceRules(
  deviceId: 'd-1',
  timezone: 'Asia/Colombo',
  paused: paused,
  screenTime: limit == null ? null : ScreenTimeLimit(enabled: true, dailyLimitMinutes: limit),
  downtimeEnabled: windows.isNotEmpty,
  windows: windows,
  version: '1-1',
);

/// A window covering all of today, whatever time the test runs.
List<DowntimeWindow> allDay(DateTime now) => [
  DowntimeWindow(dayOfWeek: now.weekday, start: 0, end: 23 * 60 + 59),
  DowntimeWindow(dayOfWeek: now.weekday, start: 23 * 60 + 59, end: 0),
];

void main() {
  group('reminders', () {
    // 2026-12-21 is a Monday.
    final monday = DateTime(2026, 12, 21, 18);

    test('almost-up and limit-reached are each shown once a day', () async {
      final store = InMemoryKeyValueStore();
      final rules = rulesWith(limit: 60);
      Future<List<ReminderKind>> at(DateTime now, int seconds) async => [
        for (final r in await dueReminders(rules: rules, now: now, store: store, todaySeconds: seconds)) r.kind,
      ];
      expect(await at(monday, 40 * 60), isEmpty);
      expect(await at(monday, 52 * 60), [ReminderKind.limitSoon]);
      expect(await at(monday, 55 * 60), isEmpty);
      expect(await at(monday, 60 * 60), [ReminderKind.limitReached]);
      expect(await at(monday, 90 * 60), isEmpty);
      expect(await at(monday.add(const Duration(days: 1)), 61 * 60), [ReminderKind.limitReached], reason: 'new day');
    });

    test('limit reminders need usage; downtime does not', () async {
      final store = InMemoryKeyValueStore();
      final rules = rulesWith(
        limit: 30,
        windows: const [DowntimeWindow(dayOfWeek: 1, start: 21 * 60, end: 7 * 60)],
      );
      expect(await dueReminders(rules: rules, now: monday, store: store), isEmpty);
      final night = await dueReminders(rules: rules, now: DateTime(2026, 12, 21, 21, 10), store: store);
      expect(night.single.kind, ReminderKind.downtime);
      expect(night.single.title, 'Downtime until 07:00');
      expect(night.single.body, contains("doesn't lock apps"));
      // Same window after midnight: not shown again.
      expect(await dueReminders(rules: rules, now: DateTime(2026, 12, 22, 6, 30), store: store), isEmpty);
    });

    test('nothing while the child has turned reminders off', () async {
      final r = await dueReminders(
        rules: rulesWith(limit: 30, paused: true),
        now: monday,
        store: InMemoryKeyValueStore(),
        todaySeconds: 3600,
      );
      expect(r, isEmpty);
    });
  });

  group('fetching rules', () {
    PairedDevice session(List<Capability> caps) => PairedDevice(
      deviceId: 'd-1',
      credential: 'fsd_secret',
      familyName: 'The Pereras',
      childName: 'Sam',
      capabilities: caps,
    );

    test('keeps the last copy for offline use', () async {
      final api = FakeDeviceApi()
        ..consented = const [Capability.deviceStatus, Capability.screenTimeRules]
        ..rules = rulesWith(limit: 90);
      final store = InMemoryKeyValueStore();
      final s = session(const [Capability.screenTimeRules]);
      expect((await fetchRules(session: s, api: api, store: store)).outcome, RulesFetchOutcome.fetched);
      api.rulesOffline = true;
      final offline = await fetchRules(session: s, api: api, store: store);
      expect(offline.outcome, RulesFetchOutcome.cached);
      expect(offline.rules!.activeLimitMinutes, 90);
    });

    test('not paired with rules: nothing is read or kept', () async {
      final store = InMemoryKeyValueStore()..values[rulesCacheKey] = jsonEncode(rulesWith(limit: 5).toJson());
      final api = FakeDeviceApi();
      final r = await fetchRules(session: session(const [Capability.deviceStatus]), api: api, store: store);
      expect(r.outcome, RulesFetchOutcome.notAsked);
      expect(api.rulesReads, 0);
      expect(store.values.containsKey(rulesCacheKey), isFalse);
    });
  });

  testWidgets('child sees the limit, time left, downtime now, and that nothing is locked', (tester) async {
    final api = FakeDeviceApi()
      ..status = DeviceStatus.active
      ..consented = const [Capability.deviceStatus, Capability.appUsage, Capability.screenTimeRules]
      ..rules = rulesWith(limit: 120, windows: allDay(DateTime.now()));
    await pumpChild(
      tester,
      api,
      paired: true,
      usage: FakeUsageSource()..access = true,
      capabilities: const ['DEVICE_STATUS', 'APP_USAGE', 'SCREEN_TIME_RULES'],
    );
    await tester.ensureVisible(find.byKey(const Key('home.rulesFooter')));
    await tester.pumpAndSettle();
    expect(find.text('Daily limit: 2 h'), findsOneWidget);
    expect(find.text('1 h 5 min left today.'), findsOneWidget); // 55 min used
    expect(find.byKey(const Key('home.downtimeNow')), findsOneWidget);
    expect(find.textContaining("Family Safety can't lock apps"), findsOneWidget);
    expect(find.textContaining('Turn on background check-ins'), findsOneWidget);
    expect(find.text('Also asked for, not switched on yet:'), findsNothing);
  });

  testWidgets('child can turn reminders off; the parent is told', (tester) async {
    final api = FakeDeviceApi()
      ..status = DeviceStatus.active
      ..consented = const [Capability.deviceStatus, Capability.screenTimeRules]
      ..rules = rulesWith(limit: 60);
    await pumpChild(tester, api, paired: true, capabilities: const ['DEVICE_STATUS', 'SCREEN_TIME_RULES']);
    expect(find.text('Daily limit: 1 h'), findsOneWidget);
    expect(find.textContaining('Keep an eye on your own screen time'), findsOneWidget, reason: 'no usage shared');

    await tester.ensureVisible(find.byKey(const Key('home.shareRules')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home.shareRules')));
    await tester.pumpAndSettle();
    expect(api.rulesPaused, isTrue);
    expect(find.textContaining('Reminders are off. Your parent sees that you turned them off'), findsOneWidget);
  });

  testWidgets('no rules yet is said plainly', (tester) async {
    final api = FakeDeviceApi()
      ..status = DeviceStatus.active
      ..consented = const [Capability.deviceStatus, Capability.screenTimeRules];
    await pumpChild(tester, api, paired: true, capabilities: const ['DEVICE_STATUS', 'SCREEN_TIME_RULES']);
    expect(find.byKey(const Key('home.rulesNone')), findsOneWidget);
  });

  test('background check-in shows a limit reminder once', () async {
    final api = FakeDeviceApi()
      ..status = DeviceStatus.active
      ..backgroundReporting = true
      ..consented = const [Capability.deviceStatus, Capability.appUsage, Capability.screenTimeRules]
      ..rules = rulesWith(limit: 30);
    final store = InMemoryKeyValueStore()
      ..values[ChildSession.storageKey] = jsonEncode({
        'deviceId': 'd-1',
        'credential': 'fsd_secret',
        'familyName': 'The Pereras',
        'childName': 'Sam',
        'capabilities': ['DEVICE_STATUS', 'APP_USAGE', 'SCREEN_TIME_RULES'],
      });
    await BackgroundFlag(store).set(on: true);
    final notifier = FakeRuleNotifier();
    for (var i = 0; i < 2; i++) {
      final outcome = await runStatusCheckIn(
        store: store,
        api: api,
        signals: FakeStatusSignals(),
        notice: FakeStatusNotice(),
        scheduler: FakeBackgroundScheduler()..scheduledEvery = const Duration(minutes: 15),
        usage: FakeUsageSource()..access = true,
        reminders: notifier,
      );
      expect(outcome, CheckInOutcome.sent);
    }
    expect(notifier.shown.map((r) => r.kind), contains(ReminderKind.limitReached));
    expect(notifier.shown.where((r) => r.kind == ReminderKind.limitReached), hasLength(1));
  });
}

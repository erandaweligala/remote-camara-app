import 'package:flutter_test/flutter_test.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:parent_app/core/push/push_messaging.dart';
import 'package:parent_app/core/push/push_registration.dart';

import 'fakes.dart';

void main() {
  Future<FakeParentApi> withDevice({required bool live, required bool background, required Duration seenAgo}) async {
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
        lastSeenAt: DateTime.now().subtract(seenAgo),
        online: true,
        live: live,
        backgroundReporting: background,
        capabilities: const [CapabilityStatus(Capability.deviceStatus, CapabilityState.available)],
      ),
    );
    return api;
  }

  Future<void> openAccount(WidgetTester tester) async {
    await tester.tap(find.text('My Account'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('account.alerts')));
    await tester.pumpAndSettle();
  }

  testWidgets('a phone checking in from the background is shown as such, never as online', (tester) async {
    final api = await withDevice(live: false, background: true, seenAgo: const Duration(minutes: 10));
    await pumpApp(tester, api, signedIn: true);

    expect(find.text('Checking in'), findsOneWidget);
    expect(find.text('Online'), findsNothing);
    expect(find.text('Checked in 10 min ago'), findsOneWidget);

    await tester.tap(find.text("Sam's phone"));
    await tester.pumpAndSettle();
    expect(
      find.text('While the app is open, and about every 15 minutes when it is closed (your child sees a notification)'),
      findsOneWidget,
    );
  });

  testWidgets('a background phone that missed its check-ins is offline', (tester) async {
    final api = await withDevice(live: false, background: true, seenAgo: const Duration(hours: 1));
    await pumpApp(tester, api, signedIn: true);
    expect(find.text('Offline'), findsOneWidget);
    expect(find.text('Checking in'), findsNothing);
  });

  testWidgets('a build without Firebase says alerts are not set up', (tester) async {
    final api = FakeParentApi();
    await api.createFamily('F');
    await pumpApp(tester, api, signedIn: true);
    await openAccount(tester);

    expect(find.textContaining('not set up in this build'), findsOneWidget);
    expect(tester.widget<Switch>(find.byKey(const Key('account.alerts'))).onChanged, isNull);
  });

  testWidgets('a server without push says so', (tester) async {
    final api = FakeParentApi()..pushAvailable = false;
    await api.createFamily('F');
    await pumpApp(tester, api, signedIn: true, push: FakePushMessaging());
    await openAccount(tester);

    expect(find.textContaining('not turned on for this service'), findsOneWidget);
    expect(tester.widget<Switch>(find.byKey(const Key('account.alerts'))).onChanged, isNull);
  });

  testWidgets('turn alerts on, then signing out removes this phone from alerts', (tester) async {
    final api = FakeParentApi();
    await api.createFamily('F');
    final push = FakePushMessaging();
    final store = await pumpApp(tester, api, signedIn: true, push: push);
    await openAccount(tester);

    await tester.tap(find.byKey(const Key('account.alerts')));
    await tester.pumpAndSettle();
    expect(push.permissionRequests, 1);
    expect(api.pushTokens, {'fcm-token-1'});
    expect(store.values[PushRegistration.tokenKey], 'fcm-token-1');
    expect(find.textContaining('On. You get an alert'), findsOneWidget);

    push.refreshes.add('fcm-token-2');
    await tester.pumpAndSettle();
    expect(api.pushTokens, {'fcm-token-2'}, reason: 'the replaced token is removed from the server');

    await tester.ensureVisible(find.byKey(const Key('account.signOut')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account.signOut')));
    await tester.pumpAndSettle();
    expect(api.pushTokens, isEmpty);
    expect(push.deleted, isTrue);
    expect(store.values, isEmpty);
  });

  testWidgets('refused notification permission leaves alerts off', (tester) async {
    final api = FakeParentApi();
    await api.createFamily('F');
    final push = FakePushMessaging()..grant = false;
    await pumpApp(tester, api, signedIn: true, push: push);
    await openAccount(tester);

    await tester.tap(find.byKey(const Key('account.alerts')));
    await tester.pumpAndSettle();
    expect(api.pushTokens, isEmpty);
    expect(find.textContaining('Allow notifications'), findsOneWidget);
    expect(tester.widget<Switch>(find.byKey(const Key('account.alerts'))).value, isFalse);
  });

  test('disabled push never claims support', () async {
    const push = DisabledPushMessaging();
    expect(push.supported, isFalse);
    expect(await push.token(), isNull);
  });
}

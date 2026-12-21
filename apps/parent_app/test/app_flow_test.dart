import 'package:flutter_test/flutter_test.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  testWidgets('signed-out user lands on login and sees API errors', (tester) async {
    final api = FakeParentApi()..users['p@example.com'] = 'correct-horse-battery';
    await pumpApp(tester, api);

    expect(find.text('Sign in to your parent account'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('login.email')), 'p@example.com');
    await tester.enterText(find.byKey(const Key('login.password')), 'wrong');
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();
    expect(find.text('Invalid email or password'), findsOneWidget);
  });

  testWidgets('login -> create family -> empty devices with bottom navigation', (tester) async {
    final api = FakeParentApi()..users['p@example.com'] = 'correct-horse-battery';
    final store = await pumpApp(tester, api);

    await tester.enterText(find.byKey(const Key('login.email')), 'p@example.com');
    await tester.enterText(find.byKey(const Key('login.password')), 'correct-horse-battery');
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();
    expect(store.values['parent.refreshToken'], isNotNull, reason: 'session persisted securely');

    expect(find.text('Create your family'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('family.name')), 'The Pereras');
    await tester.tap(find.byKey(const Key('family.create')));
    await tester.pumpAndSettle();

    expect(find.text('No devices yet'), findsOneWidget);
    for (final label in ['Device', 'Location', 'Family', 'My Account']) {
      expect(find.text(label), findsWidgets);
    }

    await tester.tap(find.text('Location'));
    await tester.pumpAndSettle();
    expect(find.text('Location sharing is not available yet'), findsOneWidget);

    await tester.tap(find.text('My Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account.signOut')));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to your parent account'), findsOneWidget);
    expect(store.values, isEmpty, reason: 'tokens removed on sign-out');
  });

  testWidgets('pairing: create code, detect redeemed device, confirm it', (tester) async {
    final api = FakeParentApi();
    await api.createFamily('The Pereras');
    final child = await api.createChild(api.family!.id, 'Sam');
    api.deviceToAppearOnNextPoll = pendingDevice(familyId: api.family!.id, childId: child.id);
    await pumpApp(tester, api, signedIn: true);

    await tester.tap(find.byKey(const Key('devices.pairFirst')));
    await tester.pumpAndSettle();
    // Single child is preselected; request location as well.
    await tester.tap(find.byKey(const Key('pair.cap.LOCATION')));
    await tester.tap(find.byKey(const Key('pair.create')));
    await tester.pump();
    await tester.pump();

    expect(find.text('AB12-CD34-EF56'), findsOneWidget);
    expect(find.textContaining('Expires in'), findsOneWidget);
    expect(api.lastPairing!.requestedCapabilities, containsAll([Capability.deviceStatus, Capability.location]));

    await tester.pump(const Duration(seconds: 3)); // poll picks up the redeemed device
    await tester.pump();
    expect(find.text('Confirm this device'), findsOneWidget);
    expect(find.text("Sam's phone"), findsOneWidget);

    await tester.tap(find.byKey(const Key('pair.confirm')));
    await tester.pumpAndSettle();
    expect(api.devices.single.status, DeviceStatus.active);
    expect(find.text("Sam's phone is now linked"), findsOneWidget);
  });

  testWidgets('expired pairing code offers a new one', (tester) async {
    final api = FakeParentApi();
    await api.createFamily('F');
    await api.createChild(api.family!.id, 'Sam');
    await pumpApp(tester, api, signedIn: true);

    await tester.tap(find.byKey(const Key('devices.pairFirst')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pair.create')));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(minutes: 5, seconds: 1));
    expect(find.text('Code expired'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pair.recreate')));
    await tester.pump();
    await tester.pump();
    expect(find.text('AB12-CD34-EF56'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
  });

  testWidgets('device details shows honest status and unlinks after confirmation', (tester) async {
    final api = FakeParentApi();
    await api.createFamily('F');
    final child = await api.createChild(api.family!.id, 'Sam');
    api.devices.add(
      Device(
        id: 'd-9',
        familyId: api.family!.id,
        childProfileId: child.id,
        platform: 'ANDROID',
        deviceName: 'Old phone',
        status: DeviceStatus.active,
        lastSeenAt: DateTime.now().subtract(const Duration(hours: 2)),
        online: true, // the server's flag is old news: the last contact decides
        capabilities: const [CapabilityStatus(Capability.deviceStatus, CapabilityState.offline)],
      ),
    );
    await pumpApp(tester, api, signedIn: true);

    expect(find.text('Offline'), findsOneWidget, reason: 'stale device must not show as online');
    expect(find.text('Online'), findsNothing);
    await tester.tap(find.text('Old phone'));
    await tester.pumpAndSettle();
    expect(find.text('Last seen 2 h ago'), findsWidgets);
    expect(find.text('No reading yet'), findsNWidgets(2));
    expect(find.text('Not requested'), findsNWidgets(Capability.values.length - 1));
    expect(find.text('Only while the app is open on the phone'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('device.unlink')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('device.unlink')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('device.unlink.confirm')));
    await tester.pumpAndSettle();
    expect(api.devices.single.status, DeviceStatus.revoked);
    expect(find.text('No devices yet'), findsOneWidget);
  });

  testWidgets('login screen survives 2x text scaling', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester, FakeParentApi());
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('login.submit')), findsOneWidget);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Future<void> signIn(WidgetTester tester, {String password = 'correct-horse-battery'}) async {
  await tester.enterText(find.byKey(const Key('login.email')), 'p@example.com');
  await tester.enterText(find.byKey(const Key('login.password')), password);
  await tester.tap(find.byKey(const Key('login.submit')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('MFA login asks for a code, rejects a wrong one, accepts a recovery code', (tester) async {
    final api = FakeParentApi()
      ..users['p@example.com'] = 'correct-horse-battery'
      ..mfaEnabled = true;
    await api.createFamily('F');
    await pumpApp(tester, api);

    await signIn(tester);
    expect(find.text('Two-step verification'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('mfa.code')), '000000');
    await tester.tap(find.byKey(const Key('mfa.submit')));
    await tester.pumpAndSettle();
    expect(find.text("That code didn't work"), findsOneWidget);

    await tester.tap(find.byKey(const Key('mfa.toggleRecovery')));
    await tester.pumpAndSettle();
    expect(find.text('Enter one of your recovery codes'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('mfa.code')), 'aaaa-bbbb-cccc');
    await tester.tap(find.byKey(const Key('mfa.submit')));
    await tester.pumpAndSettle();
    expect(find.text('No devices yet'), findsOneWidget);
  });

  testWidgets('unverified parent sees a banner and verifies their email', (tester) async {
    final api = FakeParentApi()..emailVerified = false;
    await api.createFamily('F');
    await pumpApp(tester, api, signedIn: true);

    await tester.tap(find.byKey(const Key('devices.verifyBanner')));
    await tester.pumpAndSettle();
    expect(find.textContaining('We sent a 6-digit code to p@example.com'), findsOneWidget);

    await tester.tap(find.byKey(const Key('verifyEmail.resend')));
    await tester.pumpAndSettle();
    expect(api.emailCodesSent, hasLength(1));

    await tester.enterText(find.byKey(const Key('verifyEmail.code')), '111111');
    await tester.tap(find.byKey(const Key('verifyEmail.submit')));
    await tester.pumpAndSettle();
    expect(find.text('That code is wrong'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('verifyEmail.code')), '654321');
    await tester.tap(find.byKey(const Key('verifyEmail.submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('devices.verifyBanner')), findsNothing);
  });

  testWidgets('pairing with an unverified email explains what to do', (tester) async {
    final api = FakeParentApi()..emailVerified = false;
    await api.createFamily('F');
    await api.createChild(api.family!.id, 'Sam');
    await pumpApp(tester, api, signedIn: true);

    await tester.tap(find.byKey(const Key('devices.pairFirst')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pair.create')));
    await tester.pumpAndSettle();
    expect(find.text('Verify your email address first'), findsOneWidget);
    expect(find.byKey(const Key('pair.verifyEmail')), findsOneWidget);
  });

  testWidgets('pairing prompts for the password when a recent sign-in is required', (tester) async {
    final api = FakeParentApi()
      ..users['p@example.com'] = 'correct-horse-battery'
      ..stepUpRequired = true;
    await api.createFamily('F');
    await api.createChild(api.family!.id, 'Sam');
    await pumpApp(tester, api, signedIn: true);

    await tester.tap(find.byKey(const Key('devices.pairFirst')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pair.create')));
    await tester.pumpAndSettle();
    expect(find.text("Confirm it's you"), findsOneWidget);
    expect(find.text('Enter your password to continue.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('stepUp.input')), 'wrong');
    await tester.tap(find.byKey(const Key('stepUp.submit')));
    await tester.pumpAndSettle();
    expect(find.text('Incorrect password'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('stepUp.input')), 'correct-horse-battery');
    await tester.tap(find.byKey(const Key('stepUp.submit')));
    await tester.pump();
    await tester.pump();
    expect(api.stepUps, 1);
    expect(find.text('AB12-CD34-EF56'), findsOneWidget, reason: 'the original action is retried');
    await tester.pageBack();
    await tester.pumpAndSettle();
  });

  testWidgets('cancelling the step-up prompt leaves nothing changed', (tester) async {
    final api = FakeParentApi()..stepUpRequired = true;
    await api.createFamily('F');
    await api.createChild(api.family!.id, 'Sam');
    await pumpApp(tester, api, signedIn: true);

    await tester.tap(find.byKey(const Key('devices.pairFirst')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pair.create')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(api.lastPairing, isNull);
    expect(find.byKey(const Key('pair.create')), findsOneWidget);
  });

  testWidgets('set up two-step verification, save recovery codes, then turn it off with a code', (tester) async {
    final api = FakeParentApi()..users['p@example.com'] = 'correct-horse-battery';
    await api.createFamily('F');
    await pumpApp(tester, api, signedIn: true);

    await tester.tap(find.text('My Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account.mfaSetup')));
    await tester.pumpAndSettle();
    expect(find.text('JBSW Y3DP EHPK 3PXP JBSW Y3DP EHPK 3PXP'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('mfaSetup.code')), '999999');
    await tester.tap(find.byKey(const Key('mfaSetup.confirm')));
    await tester.pumpAndSettle();
    expect(find.text("That code didn't match"), findsOneWidget);

    await tester.enterText(find.byKey(const Key('mfaSetup.code')), FakeParentApi.validTotp);
    await tester.tap(find.byKey(const Key('mfaSetup.confirm')));
    await tester.pumpAndSettle();
    expect(find.text('AAAA-BBBB-CCCC\nDDDD-EEEE-FFFF'), findsOneWidget);
    await tester.tap(find.byKey(const Key('recoveryCodes.done')));
    await tester.pumpAndSettle();
    expect(find.textContaining('On. Signing in needs a code'), findsOneWidget);

    // Turning it off needs a fresh code, not the password.
    api.stepUpRequired = true;
    await tester.tap(find.byKey(const Key('account.mfaOff')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account.mfaOff.confirm')));
    await tester.pumpAndSettle();
    expect(find.textContaining('6-digit code from your authenticator app'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('stepUp.input')), FakeParentApi.validTotp);
    await tester.tap(find.byKey(const Key('stepUp.submit')));
    await tester.pumpAndSettle();
    expect(api.mfaEnabled, isFalse);
    expect(find.textContaining('Off. Add a code'), findsOneWidget);
  });
}

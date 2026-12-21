import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/push/push_registration.dart';
import '../auth/auth_controller.dart';
import '../auth/step_up.dart';
import '../security/recovery_codes_view.dart';

class AccountTab extends ConsumerWidget {
  const AccountTab({super.key, required this.me});

  final Me me;

  Future<void> _turnOffMfa(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Turn off two-step verification?'),
        content: const Text('Your account will be protected by your password only.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            key: const Key('account.mfaOff.confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: FsColors.danger),
            child: const Text('Turn off'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _run(context, ref, () async {
      final done = await withStepUp(context, ref, () async {
        await ref.read(parentApiProvider).disableMfa();
        return true;
      });
      if (done == true) await ref.read(authControllerProvider.notifier).reloadProfile();
    });
  }

  Future<void> _newRecoveryCodes(BuildContext context, WidgetRef ref) async {
    await _run(context, ref, () async {
      final codes = await withStepUp(context, ref, () => ref.read(parentApiProvider).regenerateRecoveryCodes());
      if (codes == null || !context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: SingleChildScrollView(
            child: RecoveryCodesView(codes: codes, onDone: () => Navigator.pop(ctx)),
          ),
        ),
      );
    });
  }

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() action) async {
    try {
      await action();
    } on ApiException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        FsBlueHeader(title: me.displayName, subtitle: me.email),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FsCard(
                title: 'Email',
                child: Row(
                  children: [
                    Icon(
                      me.emailVerified ? Icons.mark_email_read_outlined : Icons.mark_email_unread_outlined,
                      color: me.emailVerified ? FsColors.success : FsColors.warning,
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(me.emailVerified ? 'Verified' : 'Not verified yet')),
                    if (!me.emailVerified)
                      TextButton(
                        key: const Key('account.verifyEmail'),
                        onPressed: () => context.push('/verify-email'),
                        child: const Text('Verify'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FsCard(
                title: 'Two-step verification',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.verified_user_outlined, color: me.mfaEnabled ? FsColors.success : FsColors.muted),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            me.mfaEnabled
                                ? 'On. Signing in needs a code from your authenticator app.'
                                : 'Off. Add a code from an authenticator app when you sign in.',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (!me.mfaEnabled)
                      FilledButton(
                        key: const Key('account.mfaSetup'),
                        onPressed: () => context.push('/mfa/setup'),
                        child: const Text('Set up'),
                      )
                    else ...[
                      OutlinedButton(
                        key: const Key('account.recoveryCodes'),
                        onPressed: () => _newRecoveryCodes(context, ref),
                        child: const Text('Get new recovery codes'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        key: const Key('account.mfaOff'),
                        onPressed: () => _turnOffMfa(context, ref),
                        style: OutlinedButton.styleFrom(foregroundColor: FsColors.danger),
                        child: const Text('Turn off'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const _AlertsCard(),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                key: const Key('account.signOut'),
                onPressed: () => ref.read(authControllerProvider.notifier).logout(),
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Alerts on this phone: when a child pauses sharing, unlinks from the phone, or a phone that checks in
/// in the background goes quiet. Honest about builds or servers where alerts are not set up.
class _AlertsCard extends ConsumerWidget {
  const _AlertsCard();

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool on) async {
    final notifier = ref.read(pushRegistrationProvider.notifier);
    try {
      if (!on) {
        await notifier.disable();
        return;
      }
      final result = await notifier.enable();
      if (!context.mounted) return;
      final message = switch (result) {
        PushEnableResult.enabled => null,
        PushEnableResult.permissionDenied => 'Allow notifications for Family Safety in Android settings to get alerts.',
        PushEnableResult.unavailable => 'Alerts could not be set up on this phone.',
      };
      if (message != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } on ApiException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supported = ref.watch(pushMessagingProvider).supported;
    final server = ref.watch(pushStatusProvider);
    final registered = ref.watch(pushRegistrationProvider).value ?? false;
    final serverReady = server.value?.available ?? false;

    final String detail;
    if (!supported) {
      detail = 'Alerts are not set up in this build of the app. Check the Devices tab for status.';
    } else if (server.isLoading) {
      detail = 'Checking…';
    } else if (!serverReady) {
      detail = 'Alerts are not turned on for this service yet. Check the Devices tab for status.';
    } else {
      detail = registered
          ? 'On. You get an alert when sharing is paused, a phone is unlinked, or a phone stops checking in.'
          : 'Off. Turn on to get an alert when sharing is paused, a phone is unlinked, or a phone stops checking in.';
    }

    return FsCard(
      title: 'Alerts',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.notifications_outlined, color: registered ? FsColors.success : FsColors.muted),
              const SizedBox(width: 12),
              const Expanded(child: Text('Alerts on this phone')),
              Switch(
                key: const Key('account.alerts'),
                value: registered,
                onChanged: supported && (serverReady || registered) ? (on) => _toggle(context, ref, on) : null,
              ),
            ],
          ),
          Text(
            detail,
            key: const Key('account.alertsDetail'),
            style: const TextStyle(color: FsColors.muted),
          ),
        ],
      ),
    );
  }
}

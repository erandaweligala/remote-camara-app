import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';

class AccountTab extends ConsumerWidget {
  const AccountTab({super.key, required this.me});

  final Me me;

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
                title: 'Security',
                child: Column(
                  children: [
                    FsInfoRow(
                      label: 'Email verified',
                      value: me.emailVerified ? 'Yes' : 'Not yet',
                      icon: Icons.mark_email_read_outlined,
                    ),
                    FsInfoRow(
                      label: 'Two-step verification',
                      value: me.mfaEnabled ? 'On' : 'Not set up',
                      icon: Icons.verified_user_outlined,
                    ),
                  ],
                ),
              ),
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

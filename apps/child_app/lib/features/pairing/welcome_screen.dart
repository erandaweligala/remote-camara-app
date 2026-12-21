import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/child_session.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unlinked = ref.read(childSessionProvider.notifier).wasUnlinkedRemotely;
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          const FsBlueHeader(title: 'Family Safety', subtitle: 'Link this phone to your family'),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (unlinked) ...[
                  const FsCard(
                    child: Text(
                      'This phone was unlinked from your family. '
                      'Nothing is being shared any more.',
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                const FsCard(
                  title: 'How it works',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Step(1, 'Your parent shows a pairing code in their app.'),
                      _Step(2, 'You scan it or type it in here.'),
                      _Step(3, 'You see exactly what your parent is asking for, and choose whether to agree.'),
                      _Step(4, 'Each feature asks for its own permission later. You can unlink at any time.'),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  key: const Key('welcome.scan'),
                  onPressed: () => context.push('/scan'),
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan QR code'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'The camera is used only to read the code and nothing is saved.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: FsColors.muted),
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  key: const Key('welcome.enterCode'),
                  onPressed: () => context.push('/enter-code'),
                  child: const Text('Enter code instead'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.text);

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(radius: 12, child: Text('$number', style: const TextStyle(fontSize: 12))),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

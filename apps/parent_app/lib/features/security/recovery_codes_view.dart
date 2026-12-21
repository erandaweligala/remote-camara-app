import 'package:flutter/services.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

/// Shows recovery codes once, with copy and an explicit "saved" acknowledgement.
class RecoveryCodesView extends StatelessWidget {
  const RecoveryCodesView({super.key, required this.codes, required this.onDone});

  final List<String> codes;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return FsCard(
      title: 'Save your recovery codes',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'If you lose your phone, each code lets you sign in once. Store them somewhere safe, '
            'like a password manager. You will not see them again.',
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: FsColors.background, borderRadius: BorderRadius.circular(12)),
            child: SelectableText(
              codes.join('\n'),
              key: const Key('recoveryCodes.list'),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 16, height: 1.6),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: codes.join('\n')));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
              }
            },
            icon: const Icon(Icons.copy),
            label: const Text('Copy codes'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('recoveryCodes.done'),
            onPressed: onDone,
            child: const Text("I've saved these codes"),
          ),
        ],
      ),
    );
  }
}

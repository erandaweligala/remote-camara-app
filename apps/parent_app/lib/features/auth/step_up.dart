import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_controller.dart';

/// Runs [action]; if the server asks for re-authentication, prompts for the password (or MFA code) and
/// retries once. Returns null if the parent cancels the prompt.
Future<T?> withStepUp<T>(BuildContext context, WidgetRef ref, Future<T> Function() action) async {
  try {
    return await action();
  } on ApiException catch (e) {
    if (e.code != ApiErrorCodes.stepUpRequired || !context.mounted) rethrow;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const StepUpDialog(),
    );
    if (confirmed != true) return null;
    return action();
  }
}

class StepUpDialog extends ConsumerStatefulWidget {
  const StepUpDialog({super.key});

  @override
  ConsumerState<StepUpDialog> createState() => _StepUpDialogState();
}

class _StepUpDialogState extends ConsumerState<StepUpDialog> {
  final _input = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  bool get _usesCode => ref.read(authControllerProvider).value?.mfaEnabled ?? false;

  Future<void> _submit() async {
    if (_input.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final notifier = ref.read(authControllerProvider.notifier);
      if (_usesCode) {
        await notifier.stepUp(code: _input.text);
      } else {
        await notifier.stepUp(password: _input.text);
      }
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = _usesCode;
    return AlertDialog(
      title: const Text("Confirm it's you"),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            code
                ? 'Enter the 6-digit code from your authenticator app, or a recovery code.'
                : 'Enter your password to continue.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('stepUp.input'),
            controller: _input,
            autofocus: true,
            obscureText: !code,
            keyboardType: code ? TextInputType.number : TextInputType.visiblePassword,
            decoration: InputDecoration(labelText: code ? 'Code' : 'Password', errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        TextButton(key: const Key('stepUp.submit'), onPressed: _busy ? null : _submit, child: const Text('Confirm')),
      ],
    );
  }
}

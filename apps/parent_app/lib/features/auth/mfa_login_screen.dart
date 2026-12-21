import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_controller.dart';
import 'auth_form.dart';

/// Second sign-in step when two-step verification is on.
class MfaLoginScreen extends ConsumerStatefulWidget {
  const MfaLoginScreen({super.key, required this.challenge});

  final LoginMfaRequired challenge;

  @override
  ConsumerState<MfaLoginScreen> createState() => _MfaLoginScreenState();
}

class _MfaLoginScreenState extends ConsumerState<MfaLoginScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  bool _recovery = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_code.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).completeMfa(widget.challenge.challengeToken, _code.text);
      // The router moves to /home once signed in.
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == ApiErrorCodes.mfaChallengeInvalid) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
        context.go('/login');
        return;
      }
      setState(() {
        _error = e.message;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Two-step verification',
      subtitle: _recovery ? 'Enter one of your recovery codes' : 'Enter the 6-digit code from your authenticator app',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('mfa.code'),
            controller: _code,
            autofocus: true,
            autofillHints: const [AutofillHints.oneTimeCode],
            keyboardType: _recovery ? TextInputType.text : TextInputType.number,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(labelText: _recovery ? 'Recovery code' : 'Code'),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          FormErrorText(_error),
          FilledButton(key: const Key('mfa.submit'), onPressed: _busy ? null : _submit, child: const Text('Verify')),
          TextButton(
            key: const Key('mfa.toggleRecovery'),
            onPressed: _busy ? null : () => setState(() => _recovery = !_recovery),
            child: Text(_recovery ? 'Use authenticator code' : 'Lost your phone? Use a recovery code'),
          ),
          TextButton(onPressed: _busy ? null : () => context.go('/login'), child: const Text('Back to sign in')),
        ],
      ),
    );
  }
}

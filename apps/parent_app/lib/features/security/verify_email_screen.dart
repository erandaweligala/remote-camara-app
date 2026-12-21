import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../auth/auth_controller.dart';

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_code.text.trim().length != 6) {
      setState(() => _error = 'Enter the 6-digit code');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(parentApiProvider).verifyEmail(_code.text.trim());
      await ref.read(authControllerProvider.notifier).reloadProfile();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Email verified')));
      context.pop();
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _busy = false;
      });
    }
  }

  Future<void> _resend() async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await ref.read(parentApiProvider).sendEmailVerification();
      setState(() => _info = 'We sent a new code. Older codes no longer work.');
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authControllerProvider).value?.email ?? 'your email';
    return Scaffold(
      appBar: AppBar(title: const Text('Verify your email')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('We sent a 6-digit code to $email. It expires after 15 minutes.'),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('verifyEmail.code'),
                  controller: _code,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  maxLength: 6,
                  decoration: InputDecoration(labelText: 'Code', errorText: _error),
                  onSubmitted: (_) => _verify(),
                ),
                if (_info != null) ...[Text(_info!), const SizedBox(height: 8)],
                FilledButton(
                  key: const Key('verifyEmail.submit'),
                  onPressed: _busy ? null : _verify,
                  child: const Text('Verify'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  key: const Key('verifyEmail.resend'),
                  onPressed: _busy ? null : _resend,
                  child: const Text('Send a new code'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

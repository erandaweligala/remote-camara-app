import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/providers.dart';
import '../auth/auth_controller.dart';
import '../auth/step_up.dart';
import 'recovery_codes_view.dart';

/// Authenticator-app setup: scan QR (or type the key), confirm with a code, save recovery codes.
class MfaSetupScreen extends ConsumerStatefulWidget {
  const MfaSetupScreen({super.key});

  @override
  ConsumerState<MfaSetupScreen> createState() => _MfaSetupScreenState();
}

class _MfaSetupScreenState extends ConsumerState<MfaSetupScreen> {
  TotpSetup? _setup;
  List<String>? _recoveryCodes;
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final setup = await withStepUp(context, ref, () => ref.read(parentApiProvider).startTotpSetup());
      if (!mounted) return;
      if (setup == null) {
        context.pop();
        return;
      }
      setState(() => _setup = setup);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final codes = await ref.read(parentApiProvider).confirmTotpSetup(_code.text.trim());
      setState(() => _recoveryCodes = codes);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish() async {
    await ref.read(authControllerProvider.notifier).reloadProfile();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Two-step verification is on')));
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_recoveryCodes != null) {
      body = RecoveryCodesView(codes: _recoveryCodes!, onDone: _finish);
    } else if (_setup != null) {
      body = _scanCard(_setup!);
    } else if (_error != null) {
      body = FsErrorView(message: _error!, onRetry: _start);
    } else {
      body = const Padding(padding: EdgeInsets.all(32), child: FsLoadingView());
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Two-step verification')),
      body: ListView(padding: const EdgeInsets.all(16), children: [body]),
    );
  }

  Widget _scanCard(TotpSetup setup) {
    return FsCard(
      title: 'Add Family Safety to your authenticator app',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Scan this QR code with an authenticator app (for example Google Authenticator or '
            'Microsoft Authenticator) on another device, or enter the key by hand.',
          ),
          const SizedBox(height: 12),
          Center(
            child: Semantics(
              label: 'Authenticator setup QR code',
              child: QrImageView(data: setup.otpauthUri, size: 200, backgroundColor: Colors.white),
            ),
          ),
          const SizedBox(height: 8),
          SelectableText(
            setup.groupedSecret,
            key: const Key('mfaSetup.secret'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 16, letterSpacing: 1),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('mfaSetup.code'),
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: InputDecoration(labelText: '6-digit code from the app', errorText: _error),
            onSubmitted: (_) => _confirm(),
          ),
          FilledButton(
            key: const Key('mfaSetup.confirm'),
            onPressed: _busy ? null : _confirm,
            child: const Text('Turn on'),
          ),
        ],
      ),
    );
  }
}

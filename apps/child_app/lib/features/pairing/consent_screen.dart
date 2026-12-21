import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/child_session.dart';
import '../../core/providers.dart';

/// Shows who is asking to link this phone and what they are asking for, before anything is shared.
class ConsentScreen extends ConsumerStatefulWidget {
  const ConsentScreen({super.key, required this.code});

  final String code;

  @override
  ConsumerState<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends ConsumerState<ConsentScreen> {
  late Future<PairingPreview> _preview;
  final _deviceName = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _preview = ref.read(deviceApiProvider).preview(widget.code).then((p) {
      if (_deviceName.text.isEmpty) {
        _deviceName.text = p.childDisplayName.isEmpty ? 'My phone' : "${p.childDisplayName}'s phone";
      }
      return p;
    });
  }

  @override
  void dispose() {
    _deviceName.dispose();
    super.dispose();
  }

  Future<void> _accept(PairingPreview preview) async {
    if (_deviceName.text.trim().isEmpty) {
      setState(() => _error = 'Give this phone a name');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(childSessionProvider.notifier)
          .pair(code: widget.code, preview: preview, deviceName: _deviceName.text.trim());
      // The router moves to /home once the session exists.
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Link this phone?')),
      body: FutureBuilder<PairingPreview>(
        future: _preview,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const FsLoadingView();
          if (snap.hasError) {
            final e = snap.error;
            return FsErrorView(
              message: e is ApiException ? e.message : 'Something went wrong',
              retryLabel: 'Back',
              onRetry: () => context.go('/welcome'),
            );
          }
          return _body(snap.data!);
        },
      ),
    );
  }

  Widget _body(PairingPreview p) {
    final expired = clock.now().isAfter(p.expiresAt);
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        FsBlueHeader(
          title: p.familyName,
          subtitle: p.childDisplayName.isEmpty
              ? 'wants to link this phone'
              : 'wants to link this phone to ${p.childDisplayName}',
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FsCard(
                title: 'Your parent is asking for',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final c in p.requestedCapabilities)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text(c.description, style: const TextStyle(color: FsColors.muted)),
                          ],
                        ),
                      ),
                    const Divider(),
                    const Text(
                      'Nothing is shared until you give each permission on this phone. '
                      'You can see what is active and unlink at any time.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FsCard(
                child: TextField(
                  key: const Key('consent.deviceName'),
                  controller: _deviceName,
                  decoration: const InputDecoration(labelText: 'Name for this phone'),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, style: const TextStyle(color: FsColors.danger)),
                ),
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('consent.accept'),
                onPressed: _busy || expired ? null : () => _accept(p),
                child: Text(expired ? 'Code expired' : 'I agree, link this phone'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                key: const Key('consent.decline'),
                onPressed: _busy ? null : () => context.go('/welcome'),
                child: const Text('No thanks'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

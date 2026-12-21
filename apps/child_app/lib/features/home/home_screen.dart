import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/child_session.dart';
import '../../core/providers.dart';

/// Child home: link status, what is (and is not) being shared, and the unlink control.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.pendingPollInterval = const Duration(seconds: 5)});

  final Duration pendingPollInterval;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  /// Polls only while waiting for the parent to confirm.
  void _syncPolling(Device? device) {
    final pending = device?.status == DeviceStatus.pendingConfirmation;
    if (pending && _poll == null) {
      _poll = Timer.periodic(widget.pendingPollInterval, (_) => ref.invalidate(selfDeviceProvider));
    } else if (!pending && _poll != null) {
      _poll!.cancel();
      _poll = null;
    }
  }

  Future<void> _unlink(PairedDevice session) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unlink this phone?'),
        content: Text(
          '${session.familyName} will no longer be linked to this phone. '
          'Your parent will see that it was unlinked.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            key: const Key('home.unlink.confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Unlink'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(childSessionProvider.notifier).unlink();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(childSessionProvider).value;
    final device = ref.watch(selfDeviceProvider);
    _syncPolling(device.value);
    if (session == null) return const Scaffold(body: FsLoadingView());

    final status = device.value?.status;
    final pending = status == DeviceStatus.pendingConfirmation;
    final ({String label, Color color}) pill = switch (device) {
      AsyncError() => (label: 'Offline', color: FsColors.danger),
      _ when pending => (label: 'Waiting for parent', color: FsColors.warning),
      _ when status == DeviceStatus.active => (label: 'Linked', color: FsColors.success),
      _ => (label: 'Checking…', color: FsColors.muted),
    };

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(selfDeviceProvider.future),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            FsBlueHeader(
              title: 'Family Safety',
              subtitle: 'Linked to ${session.familyName}',
              child: FsStatusPill(label: pill.label, color: pill.color, onDark: true),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (pending) ...[
                    const FsCard(
                      child: Row(
                        children: [
                          SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                          SizedBox(width: 12),
                          Expanded(child: Text('Ask your parent to confirm this phone in their app.')),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (device is AsyncError)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: FsCard(child: Text("Can't reach Family Safety right now. Pull down to try again.")),
                    ),
                  FsCard(
                    title: 'What is shared right now',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.visibility_off_outlined, color: FsColors.success),
                            SizedBox(width: 12),
                            Expanded(child: Text('Nothing. No camera, microphone, screen or location is in use.')),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text('Your parent asked for:', style: TextStyle(fontWeight: FontWeight.w600)),
                        for (final c in session.capabilities)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Expanded(child: Text(c.label)),
                                const CapabilityStateChip(state: CapabilityState.unsupported),
                              ],
                            ),
                          ),
                        const SizedBox(height: 4),
                        const Text(
                          'These features are not switched on yet. Each one will ask for your permission first.',
                          style: TextStyle(color: FsColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FsCard(
                    title: 'Privacy and control',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('You can unlink this phone from your family at any time.'),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          key: const Key('home.unlink'),
                          onPressed: () => _unlink(session),
                          style: OutlinedButton.styleFrom(foregroundColor: FsColors.danger),
                          icon: const Icon(Icons.link_off),
                          label: const Text('Unlink this phone'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

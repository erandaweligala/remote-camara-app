import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import 'device_status_view.dart';

class DeviceDetailsScreen extends ConsumerWidget {
  const DeviceDetailsScreen({super.key, required this.deviceId});

  final String deviceId;

  Future<void> _unlink(BuildContext context, WidgetRef ref, Device device) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unlink this device?'),
        content: Text(
          '${device.deviceName} will be removed from your family and its access revoked. '
          'To manage it again you will need to pair it again.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            key: const Key('device.unlink.confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: FsColors.danger),
            child: const Text('Unlink'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(parentApiProvider).unlinkDevice(device.id);
      ref.invalidate(familyDevicesProvider(device.familyId));
      if (context.mounted) context.pop();
    } on ApiException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final device = ref.watch(deviceProvider(deviceId));
    return Scaffold(
      appBar: AppBar(title: const Text('Device')),
      body: device.when(
        loading: () => const FsLoadingView(),
        error: (e, _) => FsErrorView(
          message: e is ApiException ? e.message : 'Could not load device',
          onRetry: () => ref.invalidate(deviceProvider(deviceId)),
        ),
        data: (d) {
          final badge = deviceStatusBadge(d);
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              FsBlueHeader(
                title: d.deviceName,
                subtitle: lastSeenText(d),
                child: FsStatusPill(label: badge.label, color: badge.color, onDark: true),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FsCard(
                      title: 'Device',
                      child: Column(
                        children: [
                          FsInfoRow(label: 'Platform', value: d.platform, icon: Icons.android),
                          if (d.deviceModel != null)
                            FsInfoRow(label: 'Model', value: d.deviceModel!, icon: Icons.smartphone),
                          if (d.appVersion != null)
                            FsInfoRow(label: 'App version', value: d.appVersion!, icon: Icons.info_outline),
                          if (d.confirmedAt != null)
                            FsInfoRow(label: 'Paired', value: timeAgo(d.confirmedAt!), icon: Icons.link),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const FsCard(
                      title: 'Features',
                      child: Column(
                        children: [
                          _CapabilityRow(Capability.deviceStatus),
                          _CapabilityRow(Capability.appUsage),
                          _CapabilityRow(Capability.screenTimeRules),
                          _CapabilityRow(Capability.location),
                          _CapabilityRow(Capability.screenSharingOnRequest),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    OutlinedButton.icon(
                      key: const Key('device.unlink'),
                      onPressed: () => _unlink(context, ref, d),
                      style: OutlinedButton.styleFrom(foregroundColor: FsColors.danger),
                      icon: const Icon(Icons.link_off),
                      label: const Text('Unlink device'),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// No device feature is wired up in this milestone, so every capability reports "Not available yet".
class _CapabilityRow extends StatelessWidget {
  const _CapabilityRow(this.capability);

  final Capability capability;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(capability.label)),
          const CapabilityStateChip(state: CapabilityState.unsupported),
        ],
      ),
    );
  }
}

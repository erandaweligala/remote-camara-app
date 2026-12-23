import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import 'device_status_view.dart';
import 'rules_card.dart';
import 'usage_card.dart';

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
          final now = ref.watch(clockTickProvider).value ?? DateTime.now();
          final badge = deviceStatusBadge(d, now: now);
          final battery = batteryText(d, now: now);
          final network = networkText(d, now: now);
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              FsBlueHeader(
                title: d.deviceName,
                subtitle: lastSeenText(d, now: now),
                child: FsStatusPill(label: badge.label, color: badge.color, onDark: true),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (d.status == DeviceStatus.active) ...[
                      FsCard(
                        title: 'Status',
                        child: Column(
                          children: [
                            FsInfoRow(
                              key: const Key('device.battery'),
                              label: 'Battery',
                              value: battery ?? 'No reading yet',
                              icon: d.battery == null ? Icons.battery_unknown : batteryIcon(d.battery!),
                            ),
                            FsInfoRow(
                              key: const Key('device.network'),
                              label: 'Network',
                              value: network ?? 'No reading yet',
                              icon: d.network == null ? Icons.network_check : networkIcon(d.network!.type),
                            ),
                            FsInfoRow(
                              label: 'Last sync',
                              value: lastSeenText(d, now: now),
                              icon: Icons.sync,
                            ),
                            FsInfoRow(
                              key: const Key('device.reporting'),
                              label: 'Updates',
                              value: reportingModeText(d),
                              icon: d.backgroundReporting ? Icons.schedule : Icons.phone_android,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (d.stateOf(Capability.appUsage) != null) ...[
                        UsageCard(
                          deviceId: d.id,
                          state: d.stateOf(Capability.appUsage)!,
                          limitMinutes: d.stateOf(Capability.screenTimeRules) == null
                              ? null
                              : ref.watch(rulesProvider(d.id)).value?.activeLimitMinutes,
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (d.stateOf(Capability.screenTimeRules) != null) ...[
                        RulesCard(deviceId: d.id, state: d.stateOf(Capability.screenTimeRules)!),
                        const SizedBox(height: 16),
                      ],
                    ],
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
                    FsCard(
                      title: 'Features',
                      child: Column(children: [for (final c in Capability.values) _CapabilityRow(c, d.stateOf(c))]),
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

/// State as reported by the server; features the child was never asked for show "Not requested".
class _CapabilityRow extends StatelessWidget {
  const _CapabilityRow(this.capability, this.state);

  final Capability capability;
  final CapabilityState? state;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(capability.label)),
          if (state case final s?)
            CapabilityStateChip(key: Key('device.capability.${capability.wireName}'), state: s)
          else
            const FsStatusPill(label: 'Not requested', color: FsColors.muted),
        ],
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../auth/auth_controller.dart';
import 'device_status_view.dart';

class DevicesTab extends ConsumerWidget {
  const DevicesTab({super.key, required this.family});

  final Family family;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(familyDevicesProvider(family.id));
    final emailVerified = ref.watch(authControllerProvider).value?.emailVerified ?? true;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(familyDevicesProvider(family.id).future),
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          FsBlueHeader(
            title: 'Devices',
            subtitle: family.name,
            trailing: IconButton(
              tooltip: 'Add a child device',
              color: Colors.white,
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () => context.push('/pair'),
            ),
          ),
          if (!emailVerified)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: FsCard(
                key: const Key('devices.verifyBanner'),
                onTap: () => context.push('/verify-email'),
                child: const Row(
                  children: [
                    Icon(Icons.mark_email_unread_outlined, color: FsColors.warning),
                    SizedBox(width: 12),
                    Expanded(child: Text('Verify your email address before pairing a device.')),
                    Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: devices.when(
              loading: () => const Padding(padding: EdgeInsets.all(32), child: FsLoadingView()),
              error: (e, _) => FsErrorView(
                message: e is ApiException ? e.message : 'Could not load devices',
                onRetry: () => ref.invalidate(familyDevicesProvider(family.id)),
              ),
              data: (list) => list.isEmpty
                  ? FsCard(
                      child: FsEmptyView(
                        icon: Icons.phone_android,
                        title: 'No devices yet',
                        message: "Pair your child's Android phone to see its status here.",
                        action: FilledButton(
                          key: const Key('devices.pairFirst'),
                          onPressed: () => context.push('/pair'),
                          child: const Text('Pair a device'),
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        for (final d in list) ...[_DeviceCard(device: d, family: family), const SizedBox(height: 12)],
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceCard extends ConsumerWidget {
  const _DeviceCard({required this.device, required this.family});

  final Device device;
  final Family family;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final badge = deviceStatusBadge(device);
    final child = family.members.where((m) => m.id == device.childProfileId).firstOrNull;
    return FsCard(
      onTap: () => context.push('/devices/${device.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.phone_android, color: FsColors.blue),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(device.deviceName, style: Theme.of(context).textTheme.titleMedium),
                    if (child != null) Text(child.displayName, style: const TextStyle(color: FsColors.muted)),
                  ],
                ),
              ),
              FsStatusPill(label: badge.label, color: badge.color),
            ],
          ),
          const SizedBox(height: 8),
          Text(lastSeenText(device), style: const TextStyle(color: FsColors.muted)),
          if (device.status == DeviceStatus.pendingConfirmation) ...[
            const SizedBox(height: 12),
            FilledButton(
              key: Key('devices.confirm.${device.id}'),
              onPressed: () async {
                try {
                  await ref.read(parentApiProvider).confirmDevice(device.id);
                } on ApiException catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                  }
                }
                ref.invalidate(familyDevicesProvider(family.id));
              },
              child: const Text('Confirm this device'),
            ),
          ],
        ],
      ),
    );
  }
}

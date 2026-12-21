import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

/// Honest status for a device: never shows "Online" when the last contact is stale (spec §9.4).
({String label, Color color}) deviceStatusBadge(Device d, {DateTime? now}) {
  switch (d.status) {
    case DeviceStatus.pendingConfirmation:
      return (label: 'Waiting for your confirmation', color: FsColors.warning);
    case DeviceStatus.revoked:
      return (label: 'Unlinked', color: FsColors.muted);
    case DeviceStatus.active:
      return isStale(d.lastSeenAt, now: now)
          ? (label: 'Offline', color: FsColors.danger)
          : (label: 'Online', color: FsColors.success);
  }
}

String lastSeenText(Device d, {DateTime? now}) =>
    d.lastSeenAt == null ? 'Never seen' : 'Last seen ${timeAgo(d.lastSeenAt!, now: now)}';

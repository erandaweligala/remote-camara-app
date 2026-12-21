import 'package:fs_core/fs_core.dart';
import 'package:material_ui/material_ui.dart';

/// Honest status for a device: never "Online" when the last contact is stale (spec §9.4), and a pause by the
/// child is shown as such rather than as a fault.
({String label, Color color}) deviceStatusBadge(Device d, {DateTime? now}) {
  switch (d.status) {
    case DeviceStatus.pendingConfirmation:
      return (label: 'Waiting for your confirmation', color: FsColors.warning);
    case DeviceStatus.revoked:
      return (label: 'Unlinked', color: FsColors.muted);
    case DeviceStatus.active:
      if (d.stateOf(Capability.deviceStatus) == CapabilityState.pausedByChild) {
        return (label: 'Sharing paused', color: FsColors.warning);
      }
      return switch (presenceOf(d, now: now)) {
        Presence.online => (label: 'Online', color: FsColors.success),
        Presence.checkingIn => (label: 'Checking in', color: FsColors.blue),
        Presence.offline => (label: 'Offline', color: FsColors.danger),
      };
  }
}

String lastSeenText(Device d, {DateTime? now}) {
  if (d.stateOf(Capability.deviceStatus) == CapabilityState.pausedByChild) {
    return 'Your child paused status sharing on the device';
  }
  if (d.lastSeenAt == null) return 'Never seen';
  final ago = timeAgo(d.lastSeenAt!, now: now);
  return presenceOf(d, now: now) == Presence.checkingIn ? 'Checked in $ago' : 'Last seen $ago';
}

/// How often the parent can expect news from this device; honest about background check-ins being periodic.
String reportingModeText(Device d) {
  if (d.stateOf(Capability.deviceStatus) == CapabilityState.pausedByChild) return 'Paused by your child';
  return d.backgroundReporting
      ? 'While the app is open, and about every 15 minutes when it is closed (your child sees a notification)'
      : 'Only while the app is open on the phone';
}

/// "81% · charging", with "as of …" whenever the reading is not live.
String? batteryText(Device d, {DateTime? now}) {
  final b = d.battery;
  if (b == null) return null;
  final base = '${b.percent}%${b.charging ? ' · charging' : ''}';
  return isLive(d, now: now) ? base : '$base · as of ${timeAgo(b.recordedAt, now: now)}';
}

String? networkText(Device d, {DateTime? now}) {
  final n = d.network;
  if (n == null) return null;
  return isLive(d, now: now) ? n.type.label : '${n.type.label} · as of ${timeAgo(n.recordedAt, now: now)}';
}

IconData batteryIcon(BatteryReading b) {
  if (b.charging) return Icons.battery_charging_full;
  if (b.percent <= 15) return Icons.battery_alert;
  return Icons.battery_std;
}

IconData networkIcon(NetworkType t) => switch (t) {
  NetworkType.wifi => Icons.wifi,
  NetworkType.cellular => Icons.signal_cellular_alt,
  NetworkType.ethernet => Icons.settings_ethernet,
  NetworkType.none => Icons.signal_wifi_off,
  NetworkType.other => Icons.public,
};

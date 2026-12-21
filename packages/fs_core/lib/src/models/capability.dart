/// Features a parent can request at pairing. Mirrors the backend `Capability` enum.
///
/// Requesting a capability grants nothing by itself: each one still needs the child's
/// consent and its own Android permission on the device.
enum Capability {
  deviceStatus('DEVICE_STATUS', 'Device status', 'Battery level, network type and when the device was last online.'),
  appUsage('APP_USAGE', 'App usage', 'Daily time spent in each app. Requires Usage Access in Android settings.'),
  screenTimeRules('SCREEN_TIME_RULES', 'Screen-time rules', 'Daily limits and downtime schedules set by your parent.'),
  location('LOCATION', 'Location', 'Your shared location. Requires location permission, and you can turn it off.'),
  screenSharingOnRequest(
    'SCREEN_SHARING_ON_REQUEST',
    'Screen sharing on request',
    'Your parent can ask to see your screen. You must approve every session, '
        'and a visible indicator is shown while it is active.',
  );

  const Capability(this.wireName, this.label, this.description);

  final String wireName;
  final String label;
  final String description;

  static Capability? fromWire(String value) {
    for (final c in values) {
      if (c.wireName == value) return c;
    }
    return null;
  }

  /// Parses a JSON list, skipping values this app version does not know.
  static List<Capability> listFromJson(Object? json) =>
      (json as List? ?? const []).map((e) => fromWire('$e')).whereType<Capability>().toList();
}

/// How a capability is currently available on a device (spec §9.4). Mirrors the backend `CapabilityState`.
enum CapabilityState {
  available('AVAILABLE', 'Available'),
  permissionRequired('PERMISSION_REQUIRED', 'Permission required'),
  unsupported('UNSUPPORTED', 'Not available yet'),
  offline('OFFLINE', 'Offline'),
  pausedByChild('PAUSED_BY_CHILD', 'Paused on the device');

  const CapabilityState(this.wireName, this.label);
  final String wireName;
  final String label;

  /// Unknown values from a newer backend are shown as "not available" rather than as working.
  static CapabilityState fromWire(Object? value) =>
      values.firstWhere((s) => s.wireName == value, orElse: () => CapabilityState.unsupported);
}
